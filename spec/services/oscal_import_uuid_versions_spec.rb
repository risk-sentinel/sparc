require "rails_helper"

# sparc-30c.1 — every OSCAL JSON import path keeps a version 4 or version 5
# document uuid from the source file and replaces any other version, as
# OSCAL 1.2.3's UUIDDatatype requires. Each case feeds a real fixture through
# its parser, so a parser that stopped honouring the source uuid fails here.
RSpec.describe "OSCAL import keeps the document uuid versions OSCAL allows" do
  fixtures = Rails.root.join("spec/fixtures/files")

  import_paths = {
    "SSP" => { parser: "SspJsonParserService", factory: [ :ssp_document, { status: "processing" } ],
               file: fixtures.join("ssp/oscal_leveraging-example_ssp.json"), root: "system-security-plan" },
    "SAP" => { parser: "SapJsonParserService", factory: [ :sap_document, { file_type: "json", status: "processing" } ],
               file: fixtures.join("sap/ifa_assessment-plan.json"), root: "assessment-plan" },
    "SAR" => { parser: "SarJsonParserService", factory: [ :sar_document, :oscal_import, { status: "processing" } ],
               file: fixtures.join("sar/ifa_assessment-results.json"), root: "assessment-results" },
    "POA&M" => { parser: "PoamJsonParserService", factory: [ :poam_document, {} ],
                 file: fixtures.join("poam/ifa_plan-of-action-and-milestones.json"), root: "plan-of-action-and-milestones" },
    "CDEF" => { parser: "CdefJsonParserService", factory: [ :cdef_document, { file_type: "json", status: "processing" } ],
                file: fixtures.join("components/example-component-definition.json"), root: "component-definition" },
    "profile" => { parser: "ProfileJsonParserService", factory: [ :profile_document, {} ],
                   file: fixtures.join("profiles/NIST_SP-800-53_rev5_LOW-baseline_profile.json"), root: "profile" },
    "resolved profile" => { parser: "ProfileJsonParserService", factory: [ :profile_document, {} ],
                            file: fixtures.join("profiles/small-resolved-profile-catalog.json"), root: "catalog" }
  }.freeze

  def import_with_uuid(path, uuid)
    hash = JSON.parse(File.read(path[:file]))
    hash.fetch(path[:root])["uuid"] = uuid
    file = Rails.root.join("tmp", "oscal_import_uuid_#{SecureRandom.hex(4)}.json")
    File.write(file, JSON.dump(hash))
    document = create(*path[:factory])
    path[:parser].constantize.new(document, file.to_s).parse
    document.reload
  ensure
    FileUtils.rm_f(file) if file
  end

  def stored_uuid(document)
    document.has_attribute?(:oscal_uuid) ? document.oscal_uuid : document.uuid
  end

  import_paths.each do |label, path|
    describe "#{label} import (#{path[:parser]})" do
      it "keeps a version 4 source uuid" do
        uuid = SecureRandom.uuid
        expect(stored_uuid(import_with_uuid(path, uuid))).to eq(uuid)
      end

      it "keeps a version 5 source uuid" do
        uuid = Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, "https://example.org/oscal/#{label}/#{SecureRandom.hex(4)}")
        expect(uuid[14]).to eq("5")
        expect(stored_uuid(import_with_uuid(path, uuid))).to eq(uuid)
      end

      it "replaces a version 7 source uuid and records the original and why" do
        uuid = "01934f5e-7c2a-7b3d-9e4f-#{SecureRandom.hex(6)}"
        document = import_with_uuid(path, uuid)
        expect(stored_uuid(document)).not_to eq(uuid)
        expect(stored_uuid(document)).to match(BackMatterResource::OSCAL_UUID_REGEX)
        expect(document.import_metadata).to include("original_uuid" => uuid, "uuid_replace_reason" => "non_rfc4122_format")
      end
    end
  end
end
