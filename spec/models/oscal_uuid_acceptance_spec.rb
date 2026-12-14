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

  # One definition: a second hand-written copy of the version-position pattern
  # is how a v4-only check survived the first pass of this fix.
  # Any hex spelling ([0-9a-f], \h, [[:xdigit:]]), any spelling of the
  # version (4, [45], [54], [4-5], [1-5], (4|5), (?:4|5)), and Ruby, ERB or
  # JavaScript. JSON Schema files are data (NIST's own schemas carry the
  # pattern), so they are not scanned.
  it "is the only UUID version pattern in app/ and lib/" do
    hex = '(?:\\[0-9a-f|\\\\h|\\[\\[:xdigit:)'
    version = '(?:4|\\[45\\]|\\[54\\]|\\[4-5\\]|\\[1-5\\]|\\((?:\\?:)?[45]\\|[45]\\))'
    version_pattern = /(?:\{4\}|\\h\{4\}|:\]\]\{4\})-#{version}#{hex}/i
    copies = Rails.root.glob("{app,lib}/**/*.{rb,erb,js}").select do |path|
      path.read.match?(version_pattern)
    end
    expect(copies.map { |path| path.relative_path_from(Rails.root).to_s })
      .to eq([ "app/models/back_matter_resource.rb" ])
  end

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
      # The format validator's error, not any error: a presence or uniqueness
      # failure on the same attribute must not pass for a format rejection.
      def format_errors(factory, attribute, value)
        record = build(factory, attribute => value)
        record.valid?
        record.errors.details[attribute].select { |detail| detail[:error] == :invalid }
      end

      it "accepts a v4 and a v5 #{attribute}" do
        expect(format_errors(factory, attribute, v4)).to be_empty
        expect(format_errors(factory, attribute, v5)).to be_empty
      end

      rejected.each do |label, value|
        it "rejects #{label} as #{attribute} with a format error" do
          expect(format_errors(factory, attribute, value)).not_to be_empty
        end
      end
    end
  end
end
