# frozen_string_literal: true

# #989 — the contract every OSCAL export service signs up to.
#
# Eight services expose BOTH `#export` (schema-validated) and
# `#export_unvalidated` (no validation). Four of them — SAP, SAR, catalog and
# mapping — had specs that never called the validated method once, so the
# schema-validation guarantee was untested on those paths. Nothing was broken:
# all four succeeded when measured. That is precisely the risk. A guarantee no
# test asserts is one a regression can remove silently.
#
# ── The worked example ─────────────────────────────────────────────────────
#
# #988. `oscal_ssp_export_inheritance_spec.rb` asserted the SSP's
# `leveraged-authorizations` array through `export_unvalidated` only. A
# `LeveragedAuthorization` with no `date_authorized` produced an entry missing an
# OSCAL-required property, and the spec passed — because it checked the SHAPE of
# the field it cared about — while the whole suite stayed green, because nothing
# exercised the validated path. It surfaced on a real deployment, as every SSP
# export bouncing to `?oscal_validation_failed=1`.
#
# `export_unvalidated` proves a document has the right shape.
# `export` proves it is a legal OSCAL document.
# Asserting only the first is how a structurally-plausible, schema-invalid
# artifact ships.
#
# ── Both paths are preserved, deliberately ─────────────────────────────────
#
# This does NOT replace `export_unvalidated` coverage and must not be used to.
# The two methods exist for different jobs: `export_unvalidated` is the right
# tool for asserting one field's shape without paying for schema validation, and
# for callers that skip validation on purpose. What these examples add is proof
# that the two are actually different, so neither can quietly become the other.
#
# ── Usage ──────────────────────────────────────────────────────────────────
#
#   it_behaves_like "an OSCAL export with validated and unvalidated paths",
#     model_type: :catalog,
#     service: -> { described_class.new(catalog) }
#
# `model_type` is the symbol the service passes to
# `OscalSchemaValidationService.validate!` — asserting it means a service cannot
# validate its output against the WRONG schema and still pass.
#
# `record` (sparc-jux, owner decision D5) is the record the service exports. A
# record stored at an OSCAL release SPARC carries no schema for (NIST's Rev 4
# catalog declares 1.0.0) exports declaring, and validated against, the
# service's default release — what an export declares is always the release it
# was validated against. `default_version` and `kept_version` differ only for
# mappings, whose schemas start at 1.2.0.
#
# The version asserted is the one REQUESTED of the validator: that is what
# selects the schema on an install. In test the request is vacuous (one tracked
# schema set, no oscal_schemas rows), so `schema_version` is never asserted here.
RSpec.shared_examples "an OSCAL export with validated and unvalidated paths" do |model_type:, service:, record:,
                                                                                default_version: OscalSchema::DEFAULT_VERSION,
                                                                                kept_version: "1.1.3"|
  let(:export_service) { instance_exec(&service) }

  describe "the version declared is the version validated (D5)" do
    def requested_versions
      requested = []
      allow(OscalSchemaValidationService).to receive(:validate).and_wrap_original do |original, type, data, **opts|
        requested << opts[:version]
        original.call(type, data, **opts)
      end
      requested
    end

    def declared_and_validated(svc)
      requested = requested_versions
      document = JSON.parse(svc.export)
      [ document.values.first.dig("metadata", "oscal-version"), *requested.uniq ]
    end

    it "declares the release it validated against" do
      declared, validated, *others = declared_and_validated(export_service)

      expect(others).to be_empty
      expect(declared).to eq(validated)
      expect(OscalSchema::SUPPORTED_VERSIONS).to include(validated)
    end

    it "validates #validation_result at the release #export declares" do
      requested = requested_versions
      declared = JSON.parse(export_service.export_unvalidated).values.first.dig("metadata", "oscal-version")

      export_service.validation_result

      expect(requested).to eq([ declared ])
    end

    it "declares and validates #{default_version} for a record stored at a release SPARC cannot validate" do
      instance_exec(&record).update_column(:oscal_version, "1.0.0")
      svc = instance_exec(&service)

      expect(declared_and_validated(svc)).to eq([ default_version, default_version ])
    end

    it "keeps a supported stored release" do
      instance_exec(&record).update_column(:oscal_version, kept_version)
      svc = instance_exec(&service)

      expect(declared_and_validated(svc)).to eq([ kept_version, kept_version ])
    end
  end

  describe "#export — the validated path (#989)" do
    it "produces schema-valid OSCAL for a well-formed record" do
      expect { export_service.export }.not_to raise_error
    end

    it "validates against the #{model_type} schema, not merely some schema" do
      allow(OscalSchemaValidationService).to receive(:validate!).and_call_original

      export_service.export

      expect(OscalSchemaValidationService)
        .to have_received(:validate!).with(model_type, anything, hash_including(:version))
    end

    # The alerting half. An export that cannot produce a legal document must
    # REFUSE, not hand back a payload — that refusal is what the UI turns into
    # `?oscal_validation_failed=1` rather than shipping a bad artifact.
    #
    # The validator is stubbed rather than fed a hand-broken document: what is
    # under test here is that this service PROPAGATES the alert. Whether the
    # validator itself detects a given defect is
    # oscal_schema_validation_service_spec's job, and duplicating it per service
    # would test the schema eight times and the propagation never.
    it "raises rather than returning a payload when validation fails" do
      allow(OscalSchemaValidationService).to receive(:validate!)
        .and_raise(OscalValidationError, "OSCAL #{model_type} validation failed:\nsynthetic")

      expect { export_service.export }.to raise_error(OscalValidationError, /synthetic/)
    end
  end

  describe "#export_unvalidated — the unvalidated path (#989)" do
    it "returns parseable JSON" do
      expect { JSON.parse(export_service.export_unvalidated) }.not_to raise_error
    end

    # The assertion that keeps the two methods honest. If this ever fails,
    # `export_unvalidated` has started validating and the cheap path is gone; if
    # the validated examples above fail while this passes, validation has been
    # dropped from `export`. Neither can drift into the other unnoticed.
    it "does not validate, which is the whole reason it exists" do
      allow(OscalSchemaValidationService).to receive(:validate!).and_call_original

      export_service.export_unvalidated

      expect(OscalSchemaValidationService).not_to have_received(:validate!)
    end

    it "still returns a payload when validation would have refused one" do
      allow(OscalSchemaValidationService).to receive(:validate!)
        .and_raise(OscalValidationError, "synthetic")

      expect(export_service.export_unvalidated).to be_present
    end
  end
end
