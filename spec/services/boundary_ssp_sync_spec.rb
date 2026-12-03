# frozen_string_literal: true

require "rails_helper"

# #1412 — the facts a boundary and its SSP share, mirrored both ways.
RSpec.describe BoundarySspSync do
  let(:boundary) { create(:authorization_boundary) }
  let!(:ssp)     { create(:ssp_document, authorization_boundary: boundary) }
  let(:profile)  { create(:profile_document) }

  def meta(record, key) = (record.reload.boundary_metadata || {})[key]

  describe "an SSP edit reaches the boundary" do
    it "mirrors each shared field" do
      ssp.update!(security_objective_confidentiality: "fips-199-high",
                  security_objective_integrity: "fips-199-moderate",
                  security_objective_availability: "fips-199-low",
                  authorization_boundary_description: "Everything behind the ALB",
                  profile_document_id: profile.id,
                  system_name_short: "ACME",
                  date_authorized: Date.new(2026, 11, 30))

      boundary.reload
      expect(boundary.slice(:security_objective_confidentiality, :security_objective_integrity,
                            :security_objective_availability)).to eq(
        "security_objective_confidentiality" => "fips-199-high",
        "security_objective_integrity" => "fips-199-moderate",
        "security_objective_availability" => "fips-199-low"
      )
      expect(boundary.authorization_boundary_description).to eq("Everything behind the ALB")
      expect(boundary.profile_document_id).to eq(profile.id)
      expect(meta(boundary, "short_name")).to eq("ACME")
      expect(meta(boundary, "authorization_date")).to eq("2026-11-30")
    end

    it "mirrors a value cleared on the SSP" do
      ssp.update!(system_name_short: "ACME")
      ssp.update!(system_name_short: "")
      expect(meta(boundary, "short_name")).to be_nil
    end

    it "overwrites the boundary's earlier value (the latest edit wins)" do
      boundary.update!(security_objective_integrity: "fips-199-low")
      ssp.reload.update!(security_objective_integrity: "fips-199-high")
      expect(boundary.reload.security_objective_integrity).to eq("fips-199-high")
    end
  end

  describe "a boundary edit reaches its SSPs" do
    it "mirrors each shared field to every editable SSP" do
      other = create(:ssp_document, authorization_boundary: boundary)
      boundary.update!(security_objective_availability: "fips-199-high",
                       authorization_boundary_description: "New description",
                       profile_document_id: profile.id)
      boundary.short_name = "BND"
      boundary.authorization_date = Date.new(2026, 12, 1)
      boundary.save!

      [ ssp, other ].each do |doc|
        doc.reload
        expect(doc.security_objective_availability).to eq("fips-199-high")
        expect(doc.authorization_boundary_description).to eq("New description")
        expect(doc.profile_document_id).to eq(profile.id)
        expect(doc.system_name_short).to eq("BND")
        expect(doc.date_authorized).to eq(Date.new(2026, 12, 1))
      end
    end

    it "does not touch fields the boundary save did not change" do
      ssp.update_columns(system_name_short: "KEEP")
      boundary.update!(security_objective_confidentiality: "fips-199-low")
      expect(ssp.reload.system_name_short).to eq("KEEP")
    end
  end

  describe "a published SSP is frozen" do
    before do
      ssp.update!(security_objective_confidentiality: "fips-199-moderate")
      ssp.update_columns(lifecycle_status: "published")
    end

    it "keeps its published values when the boundary changes, and the difference is reported" do
      boundary.reload.update!(security_objective_confidentiality: "fips-199-high")

      expect(ssp.reload.security_objective_confidentiality).to eq("fips-199-moderate")
      diff = described_class.differences(boundary.reload, ssp)
      expect(diff.map(&:field)).to eq([ :security_objective_confidentiality ])
    end

    it "is not the SSP the boundary describes when an editable copy exists" do
      copy = create(:ssp_document, authorization_boundary: boundary)
      expect(boundary.current_ssp_document).to eq(copy)
    end
  end

  describe "fill-blank only" do
    it "an import fills the boundary's blanks and never overwrites a recorded value" do
      boundary.update!(security_objective_integrity: "fips-199-low")
      ssp.reload
      ssp.boundary_sync_mode = :fill_blank
      ssp.update!(security_objective_integrity: "fips-199-high", system_name_short: "IMPORTED")

      boundary.reload
      expect(boundary.security_objective_integrity).to eq("fips-199-low")
      expect(meta(boundary, "short_name")).to eq("IMPORTED")
      expect(described_class.differences(boundary, ssp.reload).map(&:field)).to eq([ :security_objective_integrity ])
    end

    it "a new SSP takes the boundary's values and gives its own only where the boundary is blank" do
      boundary.update!(security_objective_confidentiality: "fips-199-moderate")
      fresh = create(:ssp_document, authorization_boundary: boundary,
                                    security_objective_confidentiality: "fips-199-high",
                                    system_name_short: "NEW")

      expect(boundary.reload.security_objective_confidentiality).to eq("fips-199-moderate")
      expect(meta(boundary, "short_name")).to eq("NEW")
      expect(described_class.differences(boundary, fresh.reload).map(&:field)).to eq([ :security_objective_confidentiality ])
    end

    it "fill_blanks copies each way and leaves a disagreement on both sides" do
      boundary.update_columns(security_objective_confidentiality: "fips-199-low",
                              security_objective_integrity: "fips-199-moderate")
      ssp.update_columns(security_objective_integrity: "fips-199-high",
                         security_objective_availability: "fips-199-high")

      written = described_class.fill_blanks(boundary.reload, ssp.reload)

      expect(written).to eq(boundary: { security_objective_availability: "fips-199-high" },
                            ssp: { security_objective_confidentiality: "fips-199-low" })
      expect(boundary.reload.security_objective_integrity).to eq("fips-199-moderate")
      expect(ssp.reload.security_objective_integrity).to eq("fips-199-high")
      expect(described_class.fill_blanks(boundary, ssp)).to eq(boundary: {}, ssp: {})
    end
  end

  describe "information types" do
    it "the boundary reads its current SSP's types, however they were created" do
      ssp.ssp_information_types.create!(uuid: SecureRandom.uuid, title: "Mission data", description: "d",
                                        confidentiality_impact_base: "fips-199-high")
      expect(boundary.information_types.count).to eq(1)
      expect(boundary.security_categorization).to eq("fips-199-high")
    end

    it "an adjusted value overrides the provisional one in the categorization" do
      ssp.ssp_information_types.create!(uuid: SecureRandom.uuid, title: "Mission data", description: "d",
                                        availability_impact_base: "fips-199-high",
                                        availability_impact_selected: "fips-199-low")
      expect(boundary.security_objective(:availability)).to eq("fips-199-low")
    end
  end
end
