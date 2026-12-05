# frozen_string_literal: true

require "rails_helper"

# #1421 — two gaps a live pull found, on both release lines:
#   * an SSP with C/I/A objectives exported no security-sensitivity-level, so a
#     consumer treated a Moderate system as Low;
#   * a SAR with no linked SAP exported `import-ap: "#"`, which traces to nothing.
# Both directions for each rule.
RSpec.describe "OSCAL export: sensitivity level and assessment plan (#1421)" do
  describe "SSP security-sensitivity-level" do
    let(:boundary) { create(:authorization_boundary) }

    def level_for(ssp)
      JSON.parse(OscalSspExportService.new(ssp.reload).export_unvalidated)
          .dig("system-security-plan", "system-characteristics", "security-sensitivity-level")
    end

    it "is the high water mark of the SSP's own objectives when none is recorded" do
      ssp = create(:ssp_document, authorization_boundary: boundary,
                                  security_objective_confidentiality: "fips-199-low",
                                  security_objective_integrity: "fips-199-moderate",
                                  security_objective_availability: "fips-199-low")
      expect(level_for(ssp)).to eq("fips-199-moderate")
    end

    it "is HIGH when any one objective is HIGH" do
      ssp = create(:ssp_document, authorization_boundary: boundary,
                                  security_objective_confidentiality: "fips-199-low",
                                  security_objective_integrity: "fips-199-low",
                                  security_objective_availability: "fips-199-high")
      expect(level_for(ssp)).to eq("fips-199-high")
    end

    it "keeps a recorded level, even one the objectives would not give" do
      ssp = create(:ssp_document, authorization_boundary: boundary,
                                  security_sensitivity_level: "fips-199-high",
                                  security_objective_confidentiality: "fips-199-low")
      expect(level_for(ssp)).to eq("fips-199-high")
    end

    it "is omitted when there are no objectives and none is recorded" do
      ssp = create(:ssp_document, authorization_boundary: boundary)
      ssp.update_columns(security_objective_confidentiality: nil, security_objective_integrity: nil,
                         security_objective_availability: nil, security_sensitivity_level: nil)
      expect(level_for(ssp)).to be_nil
    end
  end

  describe "SAR import-ap" do
    let(:boundary) { create(:authorization_boundary) }

    def import_ap(sar)
      JSON.parse(OscalSarExportService.new(sar.reload).export_unvalidated).dig("assessment-results", "import-ap", "href")
    end

    it "names the linked SAP" do
      sap = create(:sap_document, authorization_boundary: boundary)
      sar = create(:sar_document, authorization_boundary: boundary, sap_document: sap)
      expect(import_ap(sar)).to eq("uuid:#{sap.uuid}")
    end

    it "keeps an imported SAR's own href ahead of the boundary's plan" do
      # The SAP arrives after the SAR, so the SAR is not linked to it on save.
      sar = create(:sar_document, authorization_boundary: boundary, import_ap_href: "https://example.org/ap.json")
      create(:sap_document, authorization_boundary: boundary)
      expect(import_ap(sar)).to eq("https://example.org/ap.json")
    end

    it "falls back to the boundary's SAP when the SAR was never linked" do
      sar = create(:sar_document, authorization_boundary: boundary)
      sap = create(:sap_document, authorization_boundary: boundary)
      expect(sar.reload.sap_document).to be_nil
      expect(import_ap(sar)).to eq("uuid:#{sap.uuid}")
    end

    it "refuses the validated export when there is no plan anywhere, saying why" do
      sar = create(:sar_document, authorization_boundary: boundary)
      expect { OscalSarExportService.new(sar).export }
        .to raise_error(OscalValidationError, /no assessment plan.*Link or generate an assessment plan/m)
    end

    it "does not refuse once the boundary has a plan" do
      create(:sap_document, authorization_boundary: boundary)
      sar = create(:sar_document, authorization_boundary: boundary)
      expect { OscalSarExportService.new(sar).export }.not_to raise_error
    end
  end
end
