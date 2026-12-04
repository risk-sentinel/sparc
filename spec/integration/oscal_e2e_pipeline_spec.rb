# frozen_string_literal: true

require "rails_helper"

# End-to-end OSCAL pipeline proof (#817) — stages 1 to 3.
#
# SPARC already has per-service specs for every exporter and parser, a
# cross-cutting compliance audit, and UUID round-trip stability checks. They all
# pass. What none of them can catch is a broken SEAM: nothing proves that stage
# N's OUTPUT is a valid stage N+1 INPUT. This spec drives the stages in order,
# against the real vanilla NIST catalog, and fails loudly where the chain parts.
#
#   Stage 1  vanilla NIST 800-53 rev5 catalog  → CatalogImportService
#   Stage 2  SPARC organization-defined params → OdpImportService
#   Stage 3  three baselines + resolution      → OscalResolvedProfileCatalogService
#
# Stages 4-6 (boundary, authorization artifacts, ATO package) land in later
# slices; see docs/dev/817_oscal_e2e_design.md.
#
# COST: the vanilla catalog is 10 MB / 2318 controls and takes ~28s to import.
# It is imported ONCE for the whole file, in before(:context). Transactional
# fixtures do NOT wrap before(:context), so it is torn down explicitly.
RSpec.describe "OSCAL end-to-end pipeline (#817)", :oscal_pipeline do
  # #952 — SSP/SAP/SAR must belong to an authorization boundary.
  let(:pipeline_boundary) { create(:authorization_boundary) }
  CATALOG_FIXTURE = Rails.root.join(
    "spec/fixtures/files/catalogs/NIST_SP-800-53_rev5_catalog.json"
  ).freeze

  before(:context) do
    @catalog = CatalogImportService.call(
      File.open(CATALOG_FIXTURE), File.basename(CATALOG_FIXTURE)
    )
    @catalog = @catalog[:catalog] if @catalog.is_a?(Hash)
    @exports = {}
  end

  after(:context) do
    # before(:context) writes outside the per-example transaction, so it would
    # otherwise leak into every later spec file in the run.
    ProfileDocument.where(control_catalog_id: @catalog&.id).destroy_all
    @catalog&.destroy! # a refused destroy must fail here, not leave the catalog for every later spec
  end

  let(:catalog) { @catalog }

  # The catalog as exported, made once for the file: nothing below changes the
  # catalog, and seven examples each exported all of it again to read the same
  # document. Frozen, so an example that tried to edit it in place would fail.
  let(:catalog_export) { @exports[:catalog] ||= OscalCatalogExportService.new(catalog).export.freeze }

  # ── Stage 1 — the vanilla catalog is the ground truth ────────────────────
  describe "Stage 1 — vanilla NIST SP 800-53 rev5 catalog" do
    it "imports the whole catalog, not a subset" do
      # 20 families is the rev5 structure. Asserting the shape rather than an
      # exact control count keeps this from breaking on a catalog revision
      # while still catching a truncated or partial import.
      expect(catalog.control_families.count).to eq(20)
      expect(catalog.catalog_controls.count).to be > 2000

      # Every family must actually carry controls — a family row with nothing
      # under it is the signature of an import that gave up part-way.
      empty = catalog.control_families.left_joins(:catalog_controls)
                     .group("control_families.id")
                     .having("COUNT(catalog_controls.id) = 0").count
      expect(empty).to be_empty, "families imported with no controls: #{empty.keys.inspect}"
    end

    it "round-trips to schema-valid OSCAL in JSON and YAML" do
      json = catalog_export

      expect_valid_json_and_yaml(json, model_type: :catalog, label: "Stage 1 catalog")
    end

    it "produces well-formed XML carrying the catalog payload" do
      json = catalog_export
      xml = OscalExportFormatService.to_xml(json, :catalog)

      # Well-formedness and payload survival are a separate question from XSD
      # conformance (below) — #816 showed the converter can raise outright.
      doc = Nokogiri::XML(xml)
      expect(doc.errors).to be_empty
      expect(doc.root.name).to eq("catalog")
      expect(doc.xpath("//*[local-name()='group']").size).to eq(20)
    end

    it "round-trips to XSD-valid OSCAL XML" do
      json = catalog_export
      expect_valid_xml(json, model_type: :catalog, label: "Stage 1 catalog")
    end

    it "carries the controls through the export, not just the metadata" do
      data = JSON.parse(catalog_export)
      groups = data.dig("catalog", "groups") || []

      expect(groups.size).to eq(20)
      exported_controls = groups.sum { |g| (g["controls"] || []).size }
      expect(exported_controls).to be > 200,
        "catalog exported #{exported_controls} top-level controls — payload was dropped"
    end

    it "REJECTS a catalog whose required metadata is missing" do
      json = catalog_export

      expect_rejected_by_schema(json, model_type: :catalog, label: "Stage 1 catalog") do |data|
        data["catalog"].delete("metadata")
      end
    end

    it "REJECTS a catalog carrying a non-UUID document id" do
      json = catalog_export

      expect_rejected_by_schema(json, model_type: :catalog, label: "Stage 1 catalog") do |data|
        data["catalog"]["uuid"] = "not-a-uuid"
      end
    end

    it "REJECTS a document validated as the WRONG model type" do
      # A catalog is not a profile. If the validator accepted this, every
      # positive assertion in this file would be worthless.
      json = catalog_export
      result = OscalSchemaValidationService.validate_json(:profile, json)

      expect(result.valid?).to be(false),
        "the profile schema accepted a catalog document"
    end
  end

  # ── Stage 3 — baselines selected FROM the stage 1 catalog ────────────────
  #
  # These are the NIST SP 800-53 rev5 Low/Moderate/High baselines, which ship
  # as fixtures. They are NOT FedRAMP's baselines: FedRAMP's rev5 profiles live
  # in GSA/fedramp-automation, which returns 404 (checked authenticated and
  # anonymous, both orgs), so they cannot be committed as fixtures. Calling a
  # NIST baseline "FedRAMP" would be a lie about this spec's own coverage — see
  # decision D1 in docs/dev/817_oscal_e2e_design.md.
  describe "Stage 3 — baselines and profile resolution" do
    BASELINES = {
      "LOW" => "NIST_SP-800-53_rev5_LOW-baseline_profile.json",
      "MODERATE" => "NIST_SP-800-53_rev5_MODERATE-baseline_profile.json",
      "HIGH" => "NIST_SP-800-53_rev5_HIGH-baseline_profile.json"
    }.freeze

    # Control ids the fixture baseline selects, straight from the OSCAL profile.
    def baseline_control_ids(filename)
      data = JSON.parse(Rails.root.join("spec/fixtures/files/profiles", filename).read)
      data.dig("profile", "imports")
          .flat_map { |i| i["include-controls"] || [] }
          .flat_map { |i| i["with-ids"] || [] }
    end

    def build_baseline(level)
      profile = create(:profile_document, name: "NIST rev5 #{level}", baseline_level: level,
                                          control_catalog: catalog)
      ProfileControlSelectionService.new(profile).update(baseline_control_ids(BASELINES.fetch(level)))
      profile.reload
    end

    it "selects each baseline's controls out of the imported catalog" do
      BASELINES.each_key do |level|
        profile = build_baseline(level)
        requested = baseline_control_ids(BASELINES.fetch(level))

        # Selection resolves against the catalog, so a control the baseline
        # names but the catalog lacks is silently dropped. Assert the overlap
        # is total — a partial selection is a broken seam between stages 1 and 3.
        missing = requested - profile.profile_controls.pluck(:control_id)
        expect(missing).to be_empty,
          "#{level}: #{missing.size} baseline controls absent from the catalog — #{missing.first(5).inspect}"
      end
    end

    it "produces cumulative baselines — LOW ⊂ MODERATE ⊂ HIGH" do
      # A genuine property of the 800-53 baselines, and a strong signal that
      # selection is driven by the profile rather than by chance: each level
      # must be a strict superset of the one below it.
      low = baseline_control_ids(BASELINES["LOW"]).to_set
      moderate = baseline_control_ids(BASELINES["MODERATE"]).to_set
      high = baseline_control_ids(BASELINES["HIGH"]).to_set

      expect(low).to be < moderate, "LOW is not a strict subset of MODERATE"
      expect(moderate).to be < high, "MODERATE is not a strict subset of HIGH"
      expect([ low.size, moderate.size, high.size ]).to eq([ 149, 287, 370 ])
    end

    it "exports each baseline as a schema-valid OSCAL profile (JSON + YAML)" do
      BASELINES.each_key do |level|
        profile = build_baseline(level)
        json = OscalProfileExportService.new(profile).export

        expect_valid_json_and_yaml(json, model_type: :profile, label: "Stage 3 #{level} profile")
      end
    end

    it "resolves each baseline into a schema-valid OSCAL catalog" do
      # Profile resolution is the seam that matters most here: the resolved
      # output is a CATALOG, so it must satisfy the catalog schema, not the
      # profile schema it came from.
      BASELINES.each_key do |level|
        profile = build_baseline(level)
        json = OscalResolvedProfileCatalogService.new(profile).export

        expect_valid_json_and_yaml(json, model_type: :catalog, label: "Stage 3 #{level} resolved")
      end
    end

    it "carries every selected control into the resolved catalog" do
      profile = build_baseline("LOW")
      selected = profile.profile_controls.pluck(:control_id).to_set

      data = JSON.parse(OscalResolvedProfileCatalogService.new(profile).export)
      # #999 — walked, not flat-mapped. An enhancement is now nested inside its
      # parent control, which is what a conformant resolved catalog looks like;
      # reading only `group["controls"]` reported 18 selected controls as
      # "dropped" when every one of them was present, one level down. That is
      # the same mistake the six production consumers were making.
      resolved = ResolvedCatalog.wrap(data).control_ids.to_set

      expect(selected - resolved).to be_empty,
        "resolution dropped #{(selected - resolved).size} controls the profile selected"
    end

    # #999 — the structure, asserted against NIST's own published resolved
    # profile catalog rather than against what SPARC happens to emit.
    it "nests enhancements inside their parent control, the way NIST does" do
      profile = build_baseline("LOW")
      data = JSON.parse(OscalResolvedProfileCatalogService.new(profile).export)
      groups = data.dig("catalog", "groups")

      top_level = groups.flat_map { |g| g["controls"] || [] }
      nested    = top_level.flat_map { |c| c["controls"] || [] }

      expect(nested).not_to be_empty,
        "no enhancement is nested — the catalog is still a flat list of siblings"

      # Every nested control is an enhancement of the control it sits inside.
      nested_pairs = top_level.flat_map { |parent| (parent["controls"] || []).map { |c| [ parent["id"], c["id"] ] } }
      nested_pairs.each do |parent_id, child_id|
        expect(child_id).to start_with("#{parent_id}."),
          "#{child_id} is nested inside #{parent_id}, which is not its parent"
      end

      # And no enhancement is left at the top level while its parent is present.
      top_ids = top_level.map { |c| c["id"] }.to_set
      orphaned = top_ids.select { |id| id =~ /\A([a-z]+-\d+)\.\d+\z/ && top_ids.include?($1) }
      expect(orphaned).to be_empty,
        "#{orphaned.size} enhancements sit beside their parent instead of inside it"
    end

    # ── #999: measured against NIST's own published resolved catalog ────────
    #
    # The point of these is that the reference is not SPARC's own output. NIST
    # publishes the canonical result of profile resolution, two of which are
    # committed under spec/fixtures/files/profiles/, and the structural claims
    # below are read off THOSE files rather than asserted from memory. When the
    # issue was filed, SPARC's MODERATE resolved catalog matched NIST's HIGH on
    # root keys, group count and param keys, and differed on exactly two things:
    # 0 nested enhancements against 182, and 0 of 287 controls carrying links
    # against 188 of 188.
    describe "conformance with NIST's published resolved catalog" do
      let(:reference) do
        JSON.parse(Rails.root.join(
          "spec/fixtures/files/profiles/NIST_SP-800-53_rev5_LOW-baseline-resolved-profile_catalog.json"
        ).read).fetch("catalog")
      end
      let(:resolved) do
        JSON.parse(OscalResolvedProfileCatalogService.new(build_baseline("LOW")).export).fetch("catalog")
      end

      def controls_of(catalog)
        catalog["groups"].flat_map { |g| g["controls"] || [] }
      end

      def nested_of(catalog)
        controls_of(catalog).flat_map { |c| c["controls"] || [] }
      end

      it "carries the same top-level keys" do
        expect(resolved.keys).to match_array(reference.keys)
      end

      it "nests enhancements, as the reference does" do
        expect(nested_of(reference)).not_to be_empty, "the reference fixture no longer exercises this"
        expect(nested_of(resolved)).not_to be_empty
      end

      it "carries links on its controls, as the reference does" do
        ref_with_links = controls_of(reference).count { |c| c["links"].present? }
        got_with_links = controls_of(resolved).count { |c| c["links"].present? }

        expect(ref_with_links).to be > 0, "the reference fixture no longer exercises this"
        expect(got_with_links).to be > 0,
          "no control carries links — the references to source material did not survive resolution"
      end

      it "emits reference links, not only related ones" do
        rels = controls_of(resolved).flat_map { |c| c["links"] || [] }.map { |l| l["rel"] }.uniq
        expect(rels).to include("reference")
      end

      # The property that makes back-matter worth carrying, and the one the
      # reference satisfies exactly: on NIST's LOW and MODERATE resolved
      # catalogs, 128 of 128 and 138 of 138 reference hrefs land in back-matter
      # with none dangling.
      it "leaves no reference href dangling, as the reference does" do
        [ [ "reference fixture", reference ], [ "SPARC output", resolved ] ].each do |label, catalog|
          carried = Array(catalog.dig("back-matter", "resources")).map { |r| r["uuid"] }.to_set
          referenced = (controls_of(catalog) + nested_of(catalog))
                       .flat_map { |c| c["links"] || [] }
                       .select { |l| l["rel"] == "reference" }
                       .map { |l| l["href"].to_s.delete_prefix("#") }
                       .to_set

          expect(referenced).not_to be_empty, "#{label}: nothing references back-matter at all"
          expect(referenced - carried).to be_empty,
            "#{label}: #{(referenced - carried).size} reference hrefs resolve to nothing in back-matter"
        end
      end

      # The other direction of #959's rule: back-matter exists to resolve the
      # references the document makes, so a resource nothing points at must not
      # be dragged along.
      it "carries no promoted resource that nothing in the document references" do
        carried = Array(resolved.dig("back-matter", "resources"))
        referenced = (controls_of(resolved) + nested_of(resolved))
                     .flat_map { |c| c["links"] || [] }
                     .select { |l| l["rel"] == "reference" }
                     .map { |l| l["href"].to_s.delete_prefix("#") }
                     .to_set

        # The three SPARC identity resources (source profile, source catalog,
        # SPARC itself) are referenced from metadata rather than from a control.
        promoted = carried.select { |r| r["title"] != "SPARC Document Source" }
                          .reject { |r| [ resolved.dig("metadata", "links", 0, "href")&.delete_prefix("#") ].compact.include?(r["uuid"]) }

        stray = promoted.map { |r| r["uuid"] }.to_set - referenced - [ catalog.oscal_uuid ].compact.to_set
        expect(stray).to be_empty,
          "#{stray.size} back-matter resources are carried that nothing references"
      end
    end

    it "REJECTS a profile with no import — a baseline that selects nothing" do
      profile = create(:profile_document, name: "empty", baseline_level: "LOW",
                                          control_catalog: catalog)
      json = OscalProfileExportService.new(profile).export_unvalidated

      expect_rejected_by_schema(json, model_type: :profile, label: "Stage 3 empty profile") do |data|
        data["profile"]["imports"] = []
      end
    end
  end

  # ── Stage 2 — SPARC organization-defined parameters ──────────────────────
  #
  # Sequenced after stage 3 in the file because ODPs are applied TO a baseline,
  # so the baseline has to exist first. The pipeline order is unchanged.
  describe "Stage 2 — organization-defined parameters" do
    let(:profile) do
      p = create(:profile_document, name: "ODP target", baseline_level: "LOW",
                                    control_catalog: catalog)
      ids = JSON.parse(Rails.root.join(
        "spec/fixtures/files/profiles/NIST_SP-800-53_rev5_LOW-baseline_profile.json"
      ).read).dig("profile", "imports").flat_map { |i| i["include-controls"] || [] }
        .flat_map { |i| i["with-ids"] || [] }
      ProfileControlSelectionService.new(p).update(ids)
      p.reload
    end

    # #817 requires the ODP importer exercised on every format it accepts.
    # The three fixtures carry the SAME parameters, so a per-format difference
    # can only be a parser fault.
    %w[json yaml xml].each do |format|
      it "imports organization-defined parameters from #{format.upcase}" do
        content = Rails.root.join("spec/fixtures/files/odp/sample_odp.#{format}").read
        payload = OdpImportService.parse(content: content, format: format)

        expect(payload[:parameters]).to be_present,
          "#{format}: parsed no parameters out of the ODP fixture"

        result = OdpImportService.new(profile).apply(payload)
        expect(result).to be_present
      end
    end

    it "previews without writing, so an operator sees the diff first" do
      content = Rails.root.join("spec/fixtures/files/odp/sample_odp.json").read
      payload = OdpImportService.parse(content: content, format: "json")

      fields = -> { ProfileControlField.where(profile_control_id: profile.profile_controls.select(:id))
                                       .order(:id).pluck(:id, :field_value) }
      before_values = fields.call
      preview = OdpImportService.new(profile).preview(payload)

      expect(preview[:rows]).to be_present
      expect(preview[:stats]).to include(:total)
      expect(fields.call).to eq(before_values),
        "preview wrote to the database — it must be non-destructive"
    end

    it "REJECTS an unsupported ODP format" do
      expect {
        OdpImportService.parse(content: "irrelevant", format: "docx")
      }.to raise_error(OdpImportService::ImportError, /Unsupported format/)
    end

    it "REJECTS an empty ODP file" do
      expect {
        OdpImportService.parse(content: "   ", format: "json")
      }.to raise_error(OdpImportService::ImportError, /Empty file/)
    end

    it "REJECTS malformed JSON rather than importing nothing silently" do
      expect {
        OdpImportService.parse(content: "{not json", format: "json")
      }.to raise_error(OdpImportService::ImportError)
    end
  end

  # ── Stage 4 — the authorization boundary, from the full ECS CDEF set ─────
  #
  # These are the 19 real ECS Fargate component definitions from sparc-iac,
  # sanitized into spec/fixtures/files/components/ecs_boundary/ by
  # scripts/sanitize_ecs_cdefs.rb. Using the real set matters: hand-built
  # minimal CDEFs pass trivially and taught us nothing in #816.
  #
  # Every import here runs with `validate: true` — the path a customer upload
  # takes. The trusted-pipeline `validate: false` escape hatch exists for AWS
  # Labs ingest and is deliberately NOT used, because a CDEF that only imports
  # unvalidated is a CDEF a customer cannot upload.
  describe "Stage 4 — authorization boundary from the ECS Fargate CDEF set" do
    ECS_CDEF_DIR = Rails.root.join("spec/fixtures/files/components/ecs_boundary").freeze

    def ecs_cdef_paths
      Dir.glob(ECS_CDEF_DIR.join("component-definition-*.json")).sort
    end

    def import_cdef(path)
      doc = create(:cdef_document, name: File.basename(path, ".json"),
                                   file_type: "json", original_filename: File.basename(path))
      CdefJsonParserService.new(doc, path).parse(validate: true)
      doc.reload
    end

    it "ships the whole ECS boundary, not a sample of it" do
      expect(ecs_cdef_paths.size).to eq(19)
    end

    it "imports every ECS component definition through the validating path" do
      failures = []
      ecs_cdef_paths.each do |path|
        import_cdef(path)
      rescue StandardError => e
        failures << "#{File.basename(path)}: #{e.class} — #{e.message}"
      end

      expect(failures).to be_empty,
        "ECS CDEFs a customer could not upload:\n  #{failures.join("\n  ")}"
    end

    it "imports controls, not just document shells" do
      empty = []
      ecs_cdef_paths.each do |path|
        doc = import_cdef(path)
        empty << File.basename(path) if doc.cdef_controls.empty?
      end

      expect(empty).to be_empty,
        "component definitions that imported with zero controls: #{empty.inspect}"
    end

    it "assembles the full set into one authorization boundary" do
      ab = create(:authorization_boundary)
      boundary = create(:boundary, authorization_boundary: ab)

      ecs_cdef_paths.each do |path|
        BoundaryCdefDocument.create!(boundary: boundary, cdef_document: import_cdef(path))
      end

      # cdef_documents reaches through Boundary, so this also proves the
      # AuthorizationBoundary → Boundary → CdefDocument chain is wired.
      expect(ab.cdef_documents.distinct.count).to eq(19)
    end

    it "exports an imported ECS component definition as valid OSCAL (JSON + YAML)" do
      doc = import_cdef(ecs_cdef_paths.first)
      json = OscalComponentDefinitionExportService.new(doc).export

      expect_valid_json_and_yaml(json, model_type: :component_definition,
                                       label: "Stage 4 #{doc.name}")
    end

    it "REJECTS a component definition whose required metadata is missing" do
      doc = import_cdef(ecs_cdef_paths.first)
      json = OscalComponentDefinitionExportService.new(doc).export

      expect_rejected_by_schema(json, model_type: :component_definition,
                                      label: "Stage 4 #{doc.name}") do |data|
        data["component-definition"].delete("metadata")
      end
    end

    # #817's import matrix: CDEFs must be ingestible from JSON, YAML, XML and
    # XCCDF. JSON is covered above by the whole ECS set; these cover the rest.
    describe "the import matrix" do
      it "imports a component definition from YAML" do
        path = Rails.root.join("spec/fixtures/files/components/example-component-definition.yaml").to_s
        doc = create(:cdef_document, file_type: "yaml", original_filename: File.basename(path))

        CdefYamlParserService.new(doc, path).parse(validate: true)

        expect(doc.reload.cdef_controls).to be_present
      end

      it "imports a component definition from OSCAL XML" do
        path = Rails.root.join("spec/fixtures/files/components/example-component-definition.xml").to_s
        doc = create(:cdef_document, file_type: "xml", original_filename: File.basename(path))

        CdefXccdfParserService.new(doc, path).parse(validate: true)

        expect(doc.reload.cdef_controls).to be_present
      end

      it "imports a STIG from XCCDF" do
        path = Rails.root.join("spec/fixtures/files/components/test-stig-xccdf.xml").to_s
        doc = create(:cdef_document, file_type: "xccdf", cdef_type: "disa_stig",
                                     original_filename: File.basename(path))

        CdefXccdfParserService.new(doc, path).parse(validate: true)

        expect(doc.reload.cdef_controls).to be_present
      end

      it "REJECTS a file whose content does not match its declared format" do
        # A JSON catalog handed to the XML parser must fail deliberately, not
        # import as an empty shell — a silent no-op reads as a successful
        # upload to the operator.
        path = Rails.root.join("spec/fixtures/files/catalogs/basic-catalog.yaml").to_s
        doc = create(:cdef_document, file_type: "xml", original_filename: "basic-catalog.yaml")

        imported_controls = begin
          CdefXccdfParserService.new(doc, path).parse(validate: true)
          doc.reload.cdef_controls.count
        rescue StandardError
          :raised
        end

        expect(imported_controls).to satisfy { |r| r == :raised || r.zero? },
          "a YAML catalog was imported as an XML component definition"
      end
    end
  end

  # ── Stage 5 — the authorization artifacts ────────────────────────────────
  #
  # SSP, SAP, SAR and POA&M, generated FROM the stage 3 baseline rather than
  # built by hand. That is the point: each generator consumes the previous
  # stage's output, so these examples cover seams no per-service spec can.
  describe "Stage 5 — authorization artifacts" do
    # SspFromProfileService and SarFromProfileService refuse a profile that is
    # unpublished OR unresolved — you cannot build an authorization artifact
    # from a draft baseline, or from one whose controls have never been
    # resolved against the catalog.
    #
    # This mirrors ProfileDocumentsController#before_publish_lifecycle, which
    # runs OscalResolvedProfileCatalogService and stores the result on publish.
    # Reproducing the real publish behaviour is the point: stage 3's RESOLUTION
    # output is stage 5's input, and that is the seam under test.
    let(:baseline) do
      profile = create(:profile_document, name: "Stage 5 baseline", baseline_level: "LOW",
                                          control_catalog: catalog)
      ids = JSON.parse(Rails.root.join(
        "spec/fixtures/files/profiles/NIST_SP-800-53_rev5_LOW-baseline_profile.json"
      ).read).dig("profile", "imports").flat_map { |i| i["include-controls"] || [] }
        .flat_map { |i| i["with-ids"] || [] }
      ProfileControlSelectionService.new(profile).update(ids)

      resolved = OscalResolvedProfileCatalogService.new(profile.reload).export
      profile.update!(resolved_catalog_json: JSON.parse(resolved), lifecycle_status: "published")
      profile.reload
    end

    # A POA&M with authored content OSCAL actually requires. #816 established
    # that a missing risk/statement or finding/target is fixed in the DATA,
    # never with an exporter fallback — a synthesised statement yields a
    # schema-valid POA&M that misrepresents the risk, which is worse than a
    # failed export. Mirrors db/seeds/sample_artifacts.rb.
    #
    # The deadline is RELATIVE to the run. It was the literal 2026-10-01, and on
    # that day `hdf amend verify` began rejecting the derived amendment as
    # expired, failing the round-trip example on every branch at once. A fixture
    # that means "a commitment still in force" has to stay in the future; the
    # overdue case is pinned on its own, below, by passing a past deadline.
    def authored_poam(deadline: 1.year.from_now.beginning_of_day)
      poam = create(:poam_document, authorization_boundary: create(:authorization_boundary))
      item = PoamItem.create!(
        poam_document: poam, title: "Incident response plan not tested in 12 months",
        description: "The IR plan has not been exercised within the past year.",
        poam_item_uuid: SecureRandom.uuid, risk_status: "remediating",
        impact: "medium", likelihood: "low", row_order: 0
      )
      risk = PoamRisk.create!(
        poam_document: poam, title: "Risk: untested incident response plan",
        uuid: SecureRandom.uuid,
        description: "Risk associated with an untested incident response plan.",
        statement: "An untested incident response plan is unproven under load: response times, " \
                   "escalation paths and contact accuracy remain unverified, so the organization " \
                   "cannot demonstrate it can contain an incident within its stated objectives.",
        status: "remediating", likelihood: "low", impact: "medium",
        # A POA&M is a time commitment, so a risk without a deadline is an
        # incomplete one. hdf-cli 3.4.1 enforces this: 3.3.2 silently invented
        # "conversion time + 1 year", 3.4.1 fails loud instead (#764). The
        # deadline is authored here for the same reason risk/statement is —
        # it is substantive content, not something a tool should invent.
        deadline: deadline
      )
      finding = PoamFinding.create!(
        poam_document: poam, title: "Finding: IR exercise overdue",
        uuid: SecureRandom.uuid,
        description: "Last IR exercise was conducted 18 months ago.",
        target_data: {
          "type" => "statement-id", "target-id" => "ir-3_smt",
          "title" => "Assessment objective for IR-3",
          "description" => "Last IR exercise was conducted 18 months ago.",
          "status" => { "state" => "not-satisfied" }
        }
      )
      PoamItemRisk.create!(poam_item: item, poam_risk: risk)
      PoamItemFinding.create!(poam_item: item, poam_finding: finding)
      poam.reload
    end

    describe "SSP" do
      it "is generated from the baseline and carries its controls" do
        ssp = SspFromProfileService.new(baseline, name: "ECS Fargate SSP", authorization_boundary: pipeline_boundary).create

        expect(ssp).to be_persisted
        selected = baseline.profile_controls.pluck(:control_id).to_set
        carried = ssp.ssp_controls.pluck(:control_id).to_set

        expect(selected - carried).to be_empty,
          "SSP generation dropped #{(selected - carried).size} controls the baseline selected"
      end

      it "exports as a schema-valid OSCAL system-security-plan (JSON + YAML)" do
        ssp = SspFromProfileService.new(baseline, name: "ECS Fargate SSP", authorization_boundary: pipeline_boundary).create
        json = OscalSspExportService.new(ssp).export

        expect_valid_json_and_yaml(json, model_type: :ssp, label: "Stage 5 SSP")
      end

      it "REJECTS an SSP missing its system-characteristics" do
        ssp = SspFromProfileService.new(baseline, name: "ECS Fargate SSP", authorization_boundary: pipeline_boundary).create
        json = OscalSspExportService.new(ssp).export

        expect_rejected_by_schema(json, model_type: :ssp, label: "Stage 5 SSP") do |data|
          data["system-security-plan"].delete("system-characteristics")
        end
      end
    end

    describe "SAP" do
      it "is generated from the SSP and exports as a valid assessment-plan" do
        ssp = SspFromProfileService.new(baseline, name: "ECS Fargate SSP", authorization_boundary: pipeline_boundary).create
        sap = SapGeneratorService.new(name: "ECS Fargate SAP", ssp_document: ssp).generate

        expect(sap).to be_persisted
        json = OscalAssessmentPlanExportService.new(sap).export
        expect_valid_json_and_yaml(json, model_type: :assessment_plan, label: "Stage 5 SAP")
      end

      it "REJECTS an assessment-plan with no import-ssp" do
        ssp = SspFromProfileService.new(baseline, name: "ECS Fargate SSP", authorization_boundary: pipeline_boundary).create
        sap = SapGeneratorService.new(name: "ECS Fargate SAP", ssp_document: ssp).generate
        json = OscalAssessmentPlanExportService.new(sap).export

        expect_rejected_by_schema(json, model_type: :assessment_plan, label: "Stage 5 SAP") do |data|
          data["assessment-plan"].delete("import-ssp")
        end
      end
    end

    describe "SAR" do
      # #1421 — assessment results import the plan they report on; the pipeline
      # boundary has one, as it would after Stage 5's SAP.
      before { create(:sap_document, authorization_boundary: pipeline_boundary) }

      it "is generated from the baseline and exports as valid assessment-results" do
        sar = SarFromProfileService.new(baseline, name: "ECS Fargate SAR", authorization_boundary: pipeline_boundary).create

        expect(sar).to be_persisted
        json = OscalSarExportService.new(sar).export
        expect_valid_json_and_yaml(json, model_type: :assessment_results, label: "Stage 5 SAR")
      end

      it "REJECTS assessment-results with no results" do
        sar = SarFromProfileService.new(baseline, name: "ECS Fargate SAR", authorization_boundary: pipeline_boundary).create
        json = OscalSarExportService.new(sar).export

        expect_rejected_by_schema(json, model_type: :assessment_results, label: "Stage 5 SAR") do |data|
          data["assessment-results"]["results"] = []
        end
      end
    end

    # ── HDF ingestion — the assessment side of the import matrix ──────────
    #
    # This runs the REAL hdf-cli (3.4.1, baked into the image), not a stubbed
    # runner. Stubbing it would prove only that our wrapper calls a method;
    # the question #817 asks is whether scan output actually becomes valid
    # OSCAL, and that lives in the converter we do not own.
    describe "HDF scan results" do
      let(:hdf_fixture) { Rails.root.join("spec/fixtures/files/hdf/sample-results.hdf.json").to_s }

      # These drive the REAL hdf-cli, so they need the binary. The container
      # image compiles it from source (the hdf-builder stage in Dockerfile,
      # pinned to HDF_LIBS_VERSION), and
      # so does a local dev setup; the GitHub Actions runner does NOT, so
      # without this they fail with Errno::ENOENT there.
      #
      # Skipping is deliberate and visible — reported NOT RUN with the reason,
      # never silently green — and mirrors how this suite already handles
      # Chrome-dependent system specs. It is a stopgap: #835 tracks installing
      # hdf-cli in CI so these actually run there, which is where they earn
      # their keep on an hdf-libs version bump.
      def hdf_cli_available?
        ENV["PATH"].to_s.split(File::PATH_SEPARATOR)
                   .any? { |dir| File.executable?(File.join(dir, "hdf")) }
      end

      before do
        unless hdf_cli_available?
          skip "hdf-cli not on PATH. The container image compiles it in; " \
               "locally, script/dev/install-hdf.sh provisions one. The CI " \
               "runner has neither (see #835). " \
               "Run these in the image: docker compose exec web bundle exec rspec"
        end
      end

      # Driven through HdfRunner rather than the service, because the service
      # now REFUSES to return this document (#831 — it is not schema-valid).
      # The conversion itself still works and produces the right shape, and
      # that seam is worth pinning independently of the validation gate: if the
      # CLI stopped converting at all, the failure should say so rather than
      # looking like a schema problem.
      it "converts HDF results into an OSCAL assessment-results document" do
        oscal = HdfRunner.new.convert(hdf_fixture, from: "hdf", to: "oscal-sar")

        expect(oscal).to have_key("assessment-results")
        expect(oscal.dig("assessment-results", "results")).to be_present
      end

      # #831 — SPARC no longer hands back OSCAL that fails NIST's own schema.
      #
      # ── This assertion was inverted on 2026-08-19, exactly as designed ─────
      #
      # It used to assert the conversion was REFUSED. hdf-cli through 3.4.1
      # emitted assessment-results missing required properties
      # (reviewed-controls, finding/description, characterization/origin, plus
      # an empty prop.value) — upstream defect mitre/hdf-libs#184 — and SPARC
      # could not repair that without INVENTING what the assessment reviewed,
      # which would have been schema-valid and untrue.
      #
      # The refusal carried a failure message telling whoever saw it to swap in
      # the positive assertion when #184 landed, so the improvement would be
      # noticed rather than sitting unclaimed. **3.5.1 fixed it, this example
      # failed on cue, and this is that swap.**
      #
      # So it now pins the opposite guarantee, which is the one that matters to
      # a user: the translation SUCCEEDS and what comes back satisfies the NIST
      # schema in both JSON and YAML. If a future hdf-cli regresses #184, this
      # goes red rather than quietly shipping invalid OSCAL again.
      it "returns schema-valid assessment-results from hdf-cli" do
        oscal = HdfOscalTranslationService.new.hdf_to_oscal_sar(hdf_fixture)

        expect_valid_json_and_yaml(JSON.generate(oscal),
                                   model_type: :assessment_results,
                                   label: "Stage 5 hdf-cli SAR")
      end

      # The gate must reject for the RIGHT reason. Given output the schema
      # accepts, the same path returns it — so the rejection above is the
      # schema talking, not the gate refusing everything.
      it "returns the document when it does satisfy the schema" do
        runner = instance_double(HdfRunner)
        valid_sar = JSON.parse(
          Rails.root.join("spec/fixtures/files/sar/ifa_assessment-results.json").read
        )
        allow(runner).to receive(:convert).and_return(valid_sar)

        result = HdfOscalTranslationService.new(runner: runner).hdf_to_oscal_sar(hdf_fixture)

        expect(result).to have_key("assessment-results")
      end

      # OSCAL POA&M is sourced from HDF **Amendments**, not from raw HDF: the
      # direct hdf -> oscal-poam converter was removed in 3.2.0 by design
      # (mitre/hdf-libs#104). These two examples pin BOTH halves of that
      # contract, so neither the removal nor the replacement can regress
      # unnoticed.
      it "refuses raw HDF -> POA&M, which is removed upstream by design" do
        expect {
          HdfOscalTranslationService.new.hdf_to_oscal_poam(hdf_fixture)
        }.to raise_error(HdfRunner::Error, /no converter found/)
      end

      it "produces a POA&M from HDF Amendments — the supported route" do
        # Round-trip through the pair, starting from SPARC'S OWN export: an
        # OSCAL POA&M converts to HDF Amendments, and those amendments convert
        # back to an OSCAL POA&M. Both directions run, so a regression in
        # either converter surfaces here — and starting from our export means
        # this also proves what SPARC emits is consumable by the toolchain,
        # which a canned fixture could not.
        service = HdfOscalTranslationService.new

        amendments = Tempfile.create([ "sparc-poam-", ".json" ]) do |src|
          src.write(OscalPoamExportService.new(authored_poam).export)
          src.flush
          service.oscal_poam_to_hdf_amendments(src.path).amendments
        end
        expect(amendments).to be_present

        Tempfile.create([ "amendments-", ".json" ]) do |f|
          f.write(JSON.generate(amendments))
          f.flush

          round_tripped = service.oscal_poam_from_hdf_amendments(f.path)
          expect(round_tripped).to have_key("plan-of-action-and-milestones")
        end
      end

      # ── #1208: an OVERDUE risk converts (owner, option C) ──────────────────
      #
      # Real hdf-cli, end to end. 3.7.2 is explicit that an expired amendment
      # fails `amend verify` with no flag to pass it, and `amend apply` refuses
      # any document holding one. So by default the overdue amendment is left
      # out and reported, and the document returned verifies; on request the
      # whole document comes back. This used to be pinned as a refusal of the
      # whole POA&M ("verification failed: 1 expired").
      describe "a POA&M with an overdue risk (#1208)" do
        # A second item, overdue, beside authored_poam's current one.
        def poam_with_overdue_item
          poam = authored_poam
          item = PoamItem.create!(poam_document: poam, title: "Access review overdue",
                                  description: "Quarterly access review missed.", poam_item_uuid: SecureRandom.uuid,
                                  risk_status: "remediating", impact: "medium", likelihood: "low", row_order: 1)
          risk = PoamRisk.create!(poam_document: poam, title: "Risk: stale access", uuid: SecureRandom.uuid,
                                  description: "Accounts not reviewed.",
                                  statement: "Unreviewed accounts may retain access no longer needed, so " \
                                             "least privilege cannot be demonstrated for the review period.",
                                  status: "remediating", likelihood: "low", impact: "medium",
                                  deadline: 1.day.ago.beginning_of_day)
          finding = PoamFinding.create!(poam_document: poam, title: "Finding: AC-2 review missed",
                                        uuid: SecureRandom.uuid, description: "Review missed.",
                                        target_data: { "type" => "statement-id", "target-id" => "ac-2_smt",
                                                       "title" => "Objective for AC-2",
                                                       "description" => "Review missed.",
                                                       "status" => { "state" => "not-satisfied" } })
          PoamItemRisk.create!(poam_item: item, poam_risk: risk)
          PoamItemFinding.create!(poam_item: item, poam_finding: finding)
          poam.reload
        end

        def convert(poam, **opts)
          Tempfile.create([ "sparc-poam-overdue-", ".json" ]) do |src|
            src.write(OscalPoamExportService.new(poam).export)
            src.flush
            HdfOscalTranslationService.new.oscal_poam_to_hdf_amendments(src.path, **opts)
          end
        end

        def verify_with_hdf(amendments)
          Tempfile.create([ "amendments-", ".json" ]) do |f|
            f.write(JSON.generate(amendments))
            f.flush
            HdfRunner.new.amend_verify(f.path)
          end
        end

        it "converts by default, leaving the overdue amendment out, and what it returns verifies" do
          result = convert(poam_with_overdue_item)

          expect(result.amendments["overrides"].size).to eq(1)
          expect(result.overdue_requirement_ids.size).to eq(1)
          expect(result.overdue_included).to be(false)
          expect(verify_with_hdf(result.amendments)).to be(true)
        end

        it "returns the whole document on request, which hdf-cli then refuses as expired" do
          result = convert(poam_with_overdue_item, include_overdue: true)

          expect(result.amendments["overrides"].size).to eq(2)
          expect(result.overdue_included).to be(true)
          expect { verify_with_hdf(result.amendments) }
            .to raise_error(HdfRunner::Error, /verification failed: 1 expired/)
        end

        it "refuses with the remedy when the only risk is overdue" do
          expect { convert(authored_poam(deadline: 1.day.ago)) }
            .to raise_error(HdfOscalTranslationService::OverdueAmendmentsError, /include_overdue=true/)
        end
      end

      # ── mitre/hdf-libs#236, pinned at its MINIMUM ─────────────────────────
      #
      # The example above starts from SPARC's own POA&M export, which is rich
      # enough that hdf-cli 3.5.1 already produced schema-valid output from it.
      # That is precisely why it never caught #236: the defect showed on a
      # MINIMAL amendments document, where the converter emitted a risk with no
      # `statement`, an empty prop value and an empty party name.
      #
      # Measured on the committed reproducer, same input, both binaries:
      #   3.5.1 -> INVALID (3 violations on OSCAL 1.1.2, 7 on 1.2.2)
      #   3.7.0 -> VALID on both
      #
      # Upstream closed #236 on 2026-09-08 and the fix ships in 3.7.0, so this
      # pins the minimum rather than only the comfortable case. If a future
      # hdf-cli regresses it, this goes red instead of the endpoint quietly
      # returning 502 again.
      it "produces schema-valid OSCAL from a MINIMAL amendments document (hdf-libs#236)" do
        minimal = Rails.root.join("tests/api/fixtures/sample.hdf-amendments.json")
        expect(minimal).to exist, "the #236 reproducer fixture is missing"

        oscal = HdfOscalTranslationService.new.oscal_poam_from_hdf_amendments(minimal.to_s)

        expect_valid_json_and_yaml(JSON.generate(oscal),
                                   model_type: :poam,
                                   label: "Stage 5 hdf-cli POA&M (minimal, #236)")
      end

      # Enrichment is exercised against a document the schema accepts, because
      # the service will not return one it rejects (#831). Using real hdf-cli
      # output here would fail on the upstream converter defect rather than on
      # anything to do with evidence merging, which is what this pins.
      it "merges boundary evidence into OSCAL back-matter" do
        ab = create(:authorization_boundary)
        evidence = create(:evidence, authorization_boundary: ab)
        runner = instance_double(HdfRunner)
        allow(runner).to receive(:convert).and_return(
          JSON.parse(Rails.root.join("spec/fixtures/files/sar/ifa_assessment-results.json").read)
        )

        oscal = HdfOscalTranslationService.new(runner: runner)
                                          .hdf_to_oscal_sar(hdf_fixture, boundary: ab)
        resources = oscal.dig("assessment-results", "back-matter", "resources") || []

        expect(resources).to be_present,
          "boundary evidence was not merged into back-matter"
        expect(resources.map { |r| r["uuid"] }).to include(evidence.uuid)
      end
    end

    describe "POA&M" do
      it "exports as a schema-valid plan-of-action-and-milestones (JSON + YAML)" do
        json = OscalPoamExportService.new(authored_poam).export

        expect_valid_json_and_yaml(json, model_type: :poam, label: "Stage 5 POA&M")
      end

      it "REJECTS a POA&M with no items — the schema requires at least one" do
        # The OSCAL POA&M root requires uuid, metadata and poam-items, and
        # poam-items has minItems 1: a plan of action with no actions in it is
        # not a plan. (system-id is NOT required — worth stating, because it
        # reads like it ought to be.)
        json = OscalPoamExportService.new(authored_poam).export

        expect_rejected_by_schema(json, model_type: :poam, label: "Stage 5 POA&M") do |data|
          data["plan-of-action-and-milestones"]["poam-items"] = []
        end
      end

      it "REJECTS a POA&M whose risk carries no statement (#816 guard)" do
        # The #816 guard, pinned: OSCAL requires risk/statement, and the
        # exporter must never invent one.
        json = OscalPoamExportService.new(authored_poam).export

        expect_rejected_by_schema(json, model_type: :poam, label: "Stage 5 POA&M") do |data|
          data["plan-of-action-and-milestones"]["risks"].each { |r| r.delete("statement") }
        end
      end
    end
  end

  # ── S6 — the negative sweep ──────────────────────────────────────────────
  #
  # Stages 1-5 each carry their own reject cases. This closes the two gaps
  # #817 names explicitly and that per-stage assertions cannot cover, because
  # both are about combinations ACROSS types:
  #
  #   "wrong-schema-for-type"  — validating a document as the wrong model
  #   "unsupported combinations handled deliberately (clear rejection, not a
  #    crash)" — feeding a parser a format it does not serve
  describe "S6 — cross-type negative sweep" do
    # One known-good document per OSCAL model, from committed fixtures rather
    # than generated, so this sweep is cheap and independent of the pipeline
    # stages above — a failure here is about SCHEMA SELECTION, not generation.
    MODEL_FIXTURES = {
      catalog: "profiles/small-resolved-profile-catalog.json",
      profile: "profiles/NIST_SP-800-53_rev5_LOW-baseline_profile.json",
      ssp: "ssp/oscal_leveraging-example_ssp.json",
      assessment_plan: "sap/ifa_assessment-plan.json",
      assessment_results: "sar/ifa_assessment-results.json",
      poam: "poam/ifa_plan-of-action-and-milestones.json",
      component_definition: "components/example-component-definition.json"
    }.freeze

    def fixture_json(relative)
      Rails.root.join("spec/fixtures/files", relative).read
    end

    # The control. If a fixture does not satisfy its OWN schema, every
    # cross-type rejection below could be explained by the fixture being bad
    # rather than by the validator selecting correctly.
    it "each fixture is valid against its OWN model schema" do
      MODEL_FIXTURES.each do |model, path|
        result = OscalSchemaValidationService.validate_json(model, fixture_json(path))

        expect(result.valid?).to be(true),
          -> { "#{path} is not valid #{model}: #{Array(result.errors).first(3).join('; ')}" }
      end
    end

    # #827. Every OSCAL model has a `download_xml` route, and before #827 every
    # one of them emitted schema-invalid XML: the converter walked the parsed
    # JSON in insertion order while each XSD assembly is an `xs:sequence` with a
    # mandated child order. Catalog alone is not enough coverage — the defect
    # was in shared traversal code, and the models differ in which parts of it
    # they exercise (grouped arrays, simpleContent fields, markup-line versus
    # markup-multiline prose, elements renamed between JSON and XML).
    it "converts every model to XSD-valid OSCAL XML" do
      invalid = MODEL_FIXTURES.filter_map do |model, path|
        xml = OscalExportFormatService.to_xml(fixture_json(path), model)
        result = OscalSchemaValidationService.validate_xml(model, xml)

        "#{model}: #{Array(result.errors).first(3).join('; ')}" unless result.valid?
      end

      expect(invalid).to be_empty,
        "these models did not produce XSD-valid XML:\n  #{invalid.join("\n  ")}"
    end

    # The negative for the assertion above. The XSD is the only thing standing
    # behind it, so if it accepted anything well-formed, "converts every model
    # to XSD-valid XML" would pass no matter what the converter emitted. Damage
    # ONLY the element order — content, attributes and namespaces stay valid —
    # so nothing but the sequence rule can be doing the rejecting.
    it "REJECTS XML whose elements are well-formed but out of sequence" do
      xml = OscalExportFormatService.to_xml(fixture_json(MODEL_FIXTURES[:catalog]), :catalog)
      expect(OscalSchemaValidationService.validate_xml(:catalog, xml).valid?).to be(true),
        "precondition failed: the catalog fixture must convert to valid XML first"

      doc = Nokogiri::XML(xml)
      metadata = doc.at_xpath("//*[local-name()='metadata']")
      title = metadata.at_xpath("./*[local-name()='title']")
      last_modified = metadata.at_xpath("./*[local-name()='last-modified']")
      title.add_previous_sibling(last_modified.dup)
      last_modified.remove

      result = OscalSchemaValidationService.validate_xml(:catalog, doc.to_xml)

      expect(result.valid?).to be(false),
        "the XSD accepted <metadata> with last-modified before title — it is not enforcing sequence order"
    end

    it "REJECTS every document validated as a model it is not" do
      # 7 models × 6 wrong schemas = 42 combinations. A validator that ignored
      # its model_type argument, or defaulted to a permissive schema, would
      # pass every positive assertion in this file and fail only here.
      accepted = []

      MODEL_FIXTURES.each do |actual_model, path|
        json = fixture_json(path)

        MODEL_FIXTURES.each_key do |candidate_model|
          next if candidate_model == actual_model

          result = OscalSchemaValidationService.validate_json(candidate_model, json)
          accepted << "#{actual_model} accepted as #{candidate_model}" if result.valid?
        end
      end

      expect(accepted).to be_empty,
        "the validator accepted documents as the wrong model:\n  #{accepted.join("\n  ")}"
    end

    it "REJECTS malformed input for every model rather than accepting a shell" do
      malformed = {
        "empty object" => "{}",
        "null root" => "null",
        "array root" => "[]",
        "right key, empty body" => '{"catalog": {}}'
      }

      accepted = []
      MODEL_FIXTURES.each_key do |model|
        malformed.each do |label, payload|
          result = OscalSchemaValidationService.validate_json(model, payload)
          accepted << "#{model} accepted #{label}" if result.valid?
        end
      end

      expect(accepted).to be_empty,
        "the validator accepted malformed input:\n  #{accepted.join("\n  ")}"
    end

    it "does not CRASH on malformed input — it reports invalid" do
      # The distinction matters: a raised exception surfaces to an API caller
      # as a 500, an invalid result as a 422. #817 asks for deliberate
      # rejection, which means the former is a bug even though both "fail".
      [ "not json at all", "{unclosed", '{"catalog": ', "\u0000" ].each do |payload|
        expect {
          OscalSchemaValidationService.validate_json(:catalog, payload)
        }.not_to raise_error, "validator crashed instead of rejecting: #{payload.inspect}"
      end
    end

    # The ODP constraint case #817 calls out by name. A selection value outside
    # the baseline's allowed choices must not reach the database.
    it "REJECTS an ODP selection whose value is not an allowed choice" do
      profile = create(:profile_document, name: "ODP constraint target", baseline_level: "LOW",
                                          control_catalog: catalog)
      ProfileControlSelectionService.new(profile).update(%w[ac-1 ac-2])

      payload = OdpImportService.parse(
        content: { selections: [ { select_id: "ac-2_prm_1", selected: [ "not-an-allowed-choice" ] } ] }.to_json,
        format: "json"
      )
      preview = OdpImportService.new(profile.reload).preview(payload)

      statuses = preview[:rows].map(&:status)
      expect(statuses).to all(satisfy { |s| %w[invalid unknown].include?(s) }),
        "an out-of-range ODP choice was previewed as an acceptable change: #{statuses.inspect}"
    end
  end
end
