# frozen_string_literal: true

require "rails_helper"

# sparc-dh6 — usnistgov/OSCAL#2312: NIST's OSCAL 1.2.0–1.2.3 JSON Schemas stopped
# requiring flags that 1.1.3 and the XSDs require (parameter id, party uuid and
# type, import href, set-parameter param-id, assessment-subject type). SPARC
# overlays those `required` lists in memory; the pinned files are untouched.
#
# Each document is a real fixture (or SPARC's own mapping export) with one flag
# removed or one element added without it, validated through
# OscalSchemaValidationService. The test database holds no oscal_schemas rows,
# so each release case stores the tracked schema under that release: the
# validator resolves to the release named, and the overlay is chosen by it.
RSpec.describe OscalRequiredFlagsOverlay do
  fixtures = Rails.root.join("spec/fixtures/files")
  fixture = ->(path) { JSON.parse(fixtures.join(path).read) }
  without = ->(hash, key) { hash.delete(key) || raise("the fixture has no #{key} to remove") }

  # The first object in `node` listed under `key` and carrying `flag`, with its pointer.
  first_carrying = lambda do |node, key, flag, pointer = ""|
    case node
    when Hash
      list = node[key]
      return [ list.first, "#{pointer}/#{key}/0" ] if list.is_a?(Array) && list.first.is_a?(Hash) && list.first.key?(flag)

      node.each { |k, v| (found = first_carrying.(v, key, flag, "#{pointer}/#{k}")) && (return found) }
    when Array
      node.each_with_index { |v, i| (found = first_carrying.(v, key, flag, "#{pointer}/#{i}")) && (return found) }
    end
    nil
  end

  bases = {
    catalog: -> { fixture.("catalogs/NIST_SP-800-53_rev5_catalog.json") },
    profile: -> { fixture.("profiles/NIST_SP-800-53_rev5_MODERATE-tailored_profile.json") },
    ssp: -> { fixture.("ssp/oscal_leveraging-example_ssp.json") },
    component_definition: -> { fixture.("components/example-component-definition.json") },
    assessment_plan: -> { fixture.("sap/ifa_assessment-plan-example.json") },
    assessment_results: -> { fixture.("sar/ifa_assessment-results-example.json") },
    poam: -> { fixture.("poam/ifa_plan-of-action-and-milestones.json") },
    mapping: lambda {
      mapping = create(:control_mapping)
      create(:control_mapping_entry, control_mapping: mapping)
      JSON.parse(OscalMappingExportService.new(mapping.reload).export_unvalidated)
    }
  }

  party_cases = bases.keys.product(%w[uuid type]).map do |model, flag|
    [ model, "party", flag, lambda { |doc|
      party = { "uuid" => SecureRandom.uuid, "type" => "organization", "name" => "Example" }
      party.delete(flag)
      doc.values.first["metadata"]["parties"] = [ party ]
      "/#{doc.keys.first}/metadata/parties/0"
    } ]
  end
  # The POA&M fixture's only `subjects` are observation subject-references
  # (still required by NIST), so its assessment subject is added where a POA&M
  # carries one: an observation origin's related task.
  poam_subject_case = [ :poam, "assessment-subject", "type", lambda { |doc|
    doc["plan-of-action-and-milestones"]["observations"][0]["origins"] = [ {
      "actors" => [ { "type" => "tool", "actor-uuid" => SecureRandom.uuid } ],
      "related-tasks" => [ { "task-uuid" => SecureRandom.uuid, "subjects" => [ { "include-all" => {} } ] } ]
    } ]
    "/plan-of-action-and-milestones/observations/0/origins/0/related-tasks/0/subjects/0"
  } ]
  subject_cases = %i[assessment_plan assessment_results].map do |model|
    [ model, "assessment-subject", "type", lambda { |doc|
      subject, pointer = first_carrying.(doc, "subjects", "type") || first_carrying.(doc, "assessment-subjects", "type")
      raise "no assessment subject in the #{model} fixture" unless subject

      without.(subject, "type")
      pointer
    } ]
  end
  cases = party_cases + subject_cases + [ poam_subject_case ] + [
    [ :catalog, "parameter", "id", lambda { |doc|
      doc["catalog"]["params"] = [ { "label" => "an organization-defined value" } ]
      "/catalog/params/0"
    } ],
    [ :profile, "parameter", "id", lambda { |doc|
      doc["profile"]["modify"]["alters"] = [ { "control-id" => "ac-1", "adds" => [ { "params" => [ { "label" => "x" } ] } ] } ]
      "/profile/modify/alters/0/adds/0/params/0"
    } ],
    [ :profile, "import", "href", lambda { |doc|
      without.(doc["profile"]["imports"][0], "href")
      "/profile/imports/0"
    } ],
    [ :profile, "set-parameter", "param-id", lambda { |doc|
      without.(doc["profile"]["modify"]["set-parameters"][0], "param-id")
      "/profile/modify/set-parameters/0"
    } ]
  ]

  let(:tracked_schema) do
    ->(model) { JSON.parse(Rails.root.join("lib/oscal_schemas", OscalSchemaValidationService::SCHEMA_MAP.fetch(model)[:file]).read) }
  end

  # The tracked schema, stored as a schema row for `release`.
  def store_schema(model, release, raw)
    OscalSchema.create!(oscal_version: release, document_type: OscalSchema.resolve_document_type(model), schema_format: "json",
                        raw_schema: raw, root_key: OscalSchemaValidationService::SCHEMA_MAP.fetch(model)[:root_key],
                        source_url: "https://example.com/#{model}-#{release}.json", checksum: Digest::SHA256.hexdigest(raw.to_json))
  end

  before { OscalSchemaValidationService.clear_cache! }
  after { OscalSchemaValidationService.clear_cache! }

  cases.each do |model, element, flag, mutate|
    describe "#{model}: #{element} without #{flag}" do
      it "is valid with the flag present" do
        result = OscalSchemaValidationService.validate(model, instance_exec(&bases.fetch(model)))

        expect(result).to be_valid, result.errors.first(3).inspect
      end

      it "passes NIST's own 1.2.3 JSON Schema (the defect)" do
        doc = instance_exec(&bases.fetch(model))
        mutate.(doc)

        expect(JSONSchemer.schema(OscalSchema.preprocess_schema(tracked_schema.(model))).valid?(doc)).to be(true)
      end

      described_class::RELEASES.each do |release|
        it "is rejected at #{release}, naming the element" do
          store_schema(model, release, tracked_schema.(model))
          doc = instance_exec(&bases.fetch(model))
          pointer = mutate.(doc)

          result = OscalSchemaValidationService.validate(model, doc, version: release)

          expect(result.schema_version).to eq(release)
          expect(result).not_to be_valid
          expect(result.errors).to include("#{pointer}: missing required properties: #{flag}")
        end
      end

      it "is untouched at 1.1.3: the overlay is for the 1.2.x releases only" do
        store_schema(model, "1.1.3", tracked_schema.(model))
        doc = instance_exec(&bases.fetch(model))
        mutate.(doc)

        result = OscalSchemaValidationService.validate(model, doc, version: "1.1.3")

        expect(result.schema_version).to eq("1.1.3")
        expect(result).to be_valid, result.errors.first(3).inspect
      end
    end
  end

  # A stored row whose preprocessed schema was cached before this overlay
  # existed (a preserved database) still gets it: the overlay is applied when
  # the schema is loaded for validation, never written into the row.
  it "applies to a stored row whose preprocessed schema is already cached, and leaves the row as stored" do
    row = store_schema(:profile, "1.2.3", tracked_schema.(:profile))
    row.ensure_preprocessed!
    cached = row.reload.preprocessed_schema.deep_dup
    doc = instance_exec(&bases.fetch(:profile))
    without.(doc["profile"]["imports"][0], "href")

    result = OscalSchemaValidationService.validate(:profile, doc, version: "1.2.3")

    expect(result.errors).to include("/profile/imports/0: missing required properties: href")
    expect(row.reload.preprocessed_schema).to eq(cached)
  end

  # Every definition the overlay names exists in each tracked 1.2.3 schema that
  # defines it, so a renamed definition cannot leave a flag silently unchecked.
  it "finds every definition it names in the tracked schemas" do
    applied = OscalSchemaValidationService::SCHEMA_MAP.keys.to_h do |model|
      [ model, described_class.targets_in(tracked_schema.(model)).map { |t| t[:required] }.sort ]
    end

    common = [ %w[id], %w[uuid type] ]
    expect(applied).to eq(
      catalog: common, profile: (common + [ %w[href], %w[param-id] ]).sort, ssp: common, component_definition: common,
      assessment_plan: (common + [ %w[type] ]).sort, assessment_results: (common + [ %w[type] ]).sort,
      poam: (common + [ %w[type] ]).sort, mapping: common
    )
  end
end
