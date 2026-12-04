# frozen_string_literal: true

require "rails_helper"

# #1412 — the reported flow: a user corrects the SSP on Enrich, returns to the
# boundary, and its adoption guide must show what they entered. And the other
# direction: an edit on the boundary's form shows on the SSP's Enrich page.
RSpec.describe "Boundary and SSP stay in step (#1412)", type: :request do
  let(:user)      { create(:user, :admin) }
  let(:boundary)  { create(:authorization_boundary) }
  let!(:ssp)      { create(:ssp_document, authorization_boundary: boundary) }

  before { sign_in_as(user) }

  def guide_row(key)
    BoundaryReadinessService.new(boundary.reload).sections.find { |s| s.key == key }
  end

  def enrich(extra = {})
    patch update_enrich_ssp_document_path(ssp), params: {
      ssp_document: {
        name: ssp.name,
        security_objective_confidentiality: "fips-199-high",
        security_objective_integrity: "fips-199-moderate",
        security_objective_availability: "fips-199-low",
        information_types: [ {
          title: "Mission data", description: "Operational records",
          confidentiality_impact_base: "fips-199-moderate", confidentiality_impact_selected: "fips-199-high",
          confidentiality_impact_adjustment: "Aggregation raises the impact",
          integrity_impact_base: "fips-199-moderate",
          availability_impact_base: "fips-199-low"
        } ]
      }.merge(extra)
    }
  end

  it "the reported case: C/I/A and an information type entered on Enrich reach the adoption guide" do
    expect(guide_row(:classification).status).to eq(:absent)

    enrich
    # v2 (#1340): a good Enrich save stays on the page, where you were.
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("SSP enrichment data saved.")

    type = ssp.reload.ssp_information_types.sole
    expect(type.availability_impact_base).to eq("fips-199-low")
    expect(type.confidentiality_impact_selected).to eq("fips-199-high")
    expect(type.confidentiality_impact_adjustment).to eq("Aggregation raises the impact")

    row = guide_row(:classification)
    expect(row.status).to eq(:complete)
    expect(row.count).to eq(1)
    expect(row.detail).to start_with("High (high water mark)")

    get authorization_boundary_path(boundary)
    expect(response.body).to include("High (high water mark)")
  end

  it "objectives that contradict the information types are reported, not hidden" do
    enrich(security_objective_confidentiality: "fips-199-low")

    row = guide_row(:classification)
    expect(row.status).to eq(:partial)
    expect(row.detail).to include("CONTRADICT the information types")
  end

  it "Enrich offers availability and the adjusted values for every objective" do
    ssp.ssp_information_types.create!(uuid: SecureRandom.uuid, title: "T", description: "d")
    get enrich_ssp_document_path(ssp)

    %w[confidentiality integrity availability].each do |o|
      expect(response.body).to include(%(name="ssp_document[information_types][][#{o}_impact_base]"))
      expect(response.body).to include(%(name="ssp_document[information_types][][#{o}_impact_selected]"))
      expect(response.body).to include(%(name="ssp_document[information_types][][#{o}_impact_adjustment]"))
    end
  end

  it "a baseline chosen on the SSP fills the guide's baseline row" do
    profile = create(:profile_document, name: "Moderate baseline")
    ssp.update!(profile_document: profile)

    row = guide_row(:profile)
    expect(row.status).to eq(:complete)
    expect(row.detail).to eq("Moderate baseline")
  end

  it "an edit on the boundary's form shows on the SSP's Enrich page" do
    patch authorization_boundary_path(boundary), params: {
      authorization_boundary: { authorization_boundary_description: "Edited on the boundary",
                                authorization_date: "2026-12-01" }
    }

    ssp.reload
    expect(ssp.authorization_boundary_description).to eq("Edited on the boundary")
    expect(ssp.date_authorized).to eq(Date.new(2026, 12, 1))

    get enrich_ssp_document_path(ssp)
    expect(response.body).to include("Edited on the boundary")
  end

  it "the boundary page reports a field the boundary and SSP disagree on" do
    boundary.update_columns(security_objective_integrity: "fips-199-low")
    ssp.update_columns(security_objective_integrity: "fips-199-high")

    get authorization_boundary_path(boundary)
    expect(response.body).to include("Integrity objective")
    expect(guide_row(:classification).detail).to include("the SSP records different objectives")
  end
end
