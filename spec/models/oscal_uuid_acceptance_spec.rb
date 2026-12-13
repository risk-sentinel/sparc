require "rails_helper"

# OSCAL's UUIDDatatype is "a type 4 ('random' or 'pseudorandom') or type 5 UUID
# per RFC 4122" (lib/oscal_schemas/*_schema.json, version position [45]). Every
# model that validates an OSCAL UUID must accept exactly that: v4 and v5, and
# nothing else. Until this was fixed they accepted v4 only, so a valid v5 UUID
# from another tool was refused.
RSpec.describe "OSCAL UUID acceptance" do
  v4 = "3f1c2b9a-8d4e-4a6b-9c2d-1e5f7a8b9c0d"
  v5 = Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, "https://example.org/oscal/ssp")
  rejected = {
    "v1" => "f7e6d5c4-b3a2-11f0-8877-665544332211",
    "v3" => Digest::UUID.uuid_v3(Digest::UUID::URL_NAMESPACE, "https://example.org/oscal/ssp"),
    "v7" => "01934f5e-7c2a-7b3d-9e4f-5a6b7c8d9e0f",
    "a wrong variant" => "3f1c2b9a-8d4e-4a6b-0c2d-1e5f7a8b9c0d",
    "not a UUID" => "not-a-uuid"
  }

  it "matches the pattern NIST publishes for OSCAL 1.2.3" do
    schema = JSON.parse(Rails.root.join("lib/oscal_schemas/oscal_ssp_schema.json").read)
    nist = Regexp.new(schema.dig("definitions", "UUIDDatatype", "pattern"))
    expect(v5[14]).to eq("5")
    [ v4, v5, *rejected.values ].each do |candidate|
      expect(candidate.match?(BackMatterResource::OSCAL_UUID_REGEX)).to eq(candidate.match?(nist)), candidate
    end
  end

  {
    back_matter_resource: :uuid,
    authorization_boundary: :uuid,
    catalog_control_part: :uuid,
    cdef_control_statement: :uuid,
    leveraged_authorization: :uuid,
    leveraged_authorization_component: :uuid,
    ssp_control_statement: :uuid,
    ssp_control_statement_inheritance: :source_uuid
  }.each do |factory, attribute|
    describe factory.to_s do
      def uuid_errors(factory, attribute, value)
        record = build(factory, attribute => value)
        record.valid?
        record.errors[attribute]
      end

      it "accepts a v4 and a v5 #{attribute}" do
        expect(uuid_errors(factory, attribute, v4)).to be_empty
        expect(uuid_errors(factory, attribute, v5)).to be_empty
      end

      rejected.each do |label, value|
        it "rejects #{label} as #{attribute}" do
          expect(uuid_errors(factory, attribute, value)).not_to be_empty
        end
      end
    end
  end
end
