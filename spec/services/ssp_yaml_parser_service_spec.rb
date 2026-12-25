require "rails_helper"

RSpec.describe SspYamlParserService do
  let(:fixture_path) { Rails.root.join("spec/fixtures/files/ssp/ifa_ssp-example.yaml") }
  let(:document) { create(:ssp_document, file_type: "yaml", status: "processing") }
  let(:service) { described_class.new(document, fixture_path.to_s) }

  describe "#parse" do
    it "parses the YAML file and creates controls" do
      service.parse
      document.reload

      expect(document.ssp_controls.count).to be > 0
    end

    it "creates controls with control_ids" do
      service.parse
      document.reload

      control_ids = document.ssp_controls.pluck(:control_id).compact
      expect(control_ids).not_to be_empty
    end

    it "sets OSCAL version from metadata" do
      service.parse
      document.reload

      expect(document.oscal_version).to be_present
      expect(document.oscal_version).to eq("1.1.2")
    end

    it "sets document metadata" do
      service.parse
      document.reload

      expect(document.oscal_version).to be_present
    end

    it "reads valid YAML without errors" do
      expect { service.parse }.not_to raise_error
    end

    # sparc-d54: psych before 5.5 (ruby/psych#801) shifted the first line of a
    # UTF-8 string that starts with a byte order mark one column right, so the
    # root mapping ended at line 2 and every later root key was silently
    # dropped. With a leading "$schema" key that is the whole
    # system-security-plan. Editors on Windows commonly save YAML with a BOM.
    context "when the file starts with a UTF-8 byte order mark and a $schema key" do
      let(:bom_file) do
        file = Tempfile.new([ "ssp_bom", ".yaml" ])
        file.binmode
        file.write("\xEF\xBB\xBF".b)
        file.write("$schema: https://github.com/usnistgov/OSCAL/releases/download/v1.1.2/oscal_ssp_schema.json\n")
        file.write(File.binread(fixture_path))
        file.flush
        file
      end
      let(:service) { described_class.new(document, bom_file.path) }

      after { bom_file.close! }

      it "imports the same controls and metadata as the file without one" do
        plain_document = create(:ssp_document, file_type: "yaml", status: "processing")
        described_class.new(plain_document, fixture_path.to_s).parse

        service.parse

        expect(document.reload.ssp_controls.pluck(:control_id))
          .to match_array(plain_document.reload.ssp_controls.pluck(:control_id))
        expect(document.ssp_controls.count).to be > 0
        expect(document.oscal_version).to eq("1.1.2")
      end
    end
  end
end
