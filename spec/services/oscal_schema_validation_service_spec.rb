require "rails_helper"

RSpec.describe OscalSchemaValidationService do
  describe ".available_schemas" do
    it "returns an array of available schemas" do
      schemas = described_class.available_schemas
      expect(schemas).to be_an(Array)
      expect(schemas).to include(:ssp)
    end
  end

  describe ".validate" do
    it "returns a Result with valid? and errors" do
      result = described_class.validate(:ssp, {})
      expect(result).to respond_to(:valid?)
      expect(result).to respond_to(:errors)
      expect(result.valid?).to be false
    end

    # sparc-jux, D5 — a result reports the release it validated against and
    # the release the document declares, as validate_xml does.
    describe "reporting the release validated" do
      let(:tracked_schema) { JSON.parse(Rails.root.join("lib/oscal_schemas/oscal_catalog_schema.json").read) }
      let(:tracked_release) { tracked_schema["$id"][%r{/oscal/([\d.]+)/}, 1] }
      let(:catalog) do
        { "catalog" => { "uuid" => SecureRandom.uuid,
                         "metadata" => { "title" => "T", "last-modified" => "2026-12-20T00:00:00Z",
                                         "version" => "1", "oscal-version" => "1.0.0" } } }
      end

      before { described_class.clear_cache! }
      after { described_class.clear_cache! }

      it "reports the declared release beside the one validated" do
        result = described_class.validate(:catalog, catalog)

        expect(result.declared_version).to eq("1.0.0")
        expect(result.schema_version).to eq(tracked_release)
        expect(result).to be_substituted
      end

      it "reports no declared release for a document whose metadata is not an object" do
        result = described_class.validate(:catalog, { "catalog" => { "metadata" => "x" } })

        expect(result.declared_version).to be_nil
        expect(result.errors.join).not_to include("Schema validation error")
      end

      it "reports the tracked set's release when no stored schema exists, not the release requested" do
        expect(OscalSchema.count).to eq(0)

        expect(described_class.validate(:catalog, catalog, version: "1.1.3").schema_version).to eq(tracked_release)
      end

      it "reports the release a fallback resolved to on every request, not only the first" do
        OscalSchema.create!(oscal_version: OscalSchema::DEFAULT_VERSION, document_type: "catalog", schema_format: "json",
                            raw_schema: tracked_schema, root_key: "catalog", source_url: "https://example.com/c.json",
                            checksum: Digest::SHA256.hexdigest(tracked_schema.to_json))

        first = described_class.validate(:catalog, catalog, version: "1.0.0")
        second = described_class.validate(:catalog, catalog, version: "1.0.0")

        expect([ first.schema_version, second.schema_version ]).to eq([ OscalSchema::DEFAULT_VERSION ] * 2)
      end
    end
  end
end
