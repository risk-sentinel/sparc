# frozen_string_literal: true

require "rails_helper"

# sparc-8rw — a FedRAMP 20x KSI's page shows the force FedRAMP gives it for
# each class, in FedRAMP's words, as the import stored it; a control with no
# force by class (any NIST control) shows none.
RSpec.describe "Catalog control page: KSI force by class", type: :request do
  let(:admin) { create(:user, :admin) }
  let!(:catalog) { create(:control_catalog, name: "FedRAMP 20x Key Security Indicators", source: "FedRAMP 20x", version: "CR26.v33") }
  let!(:theme) { create(:control_family, control_catalog: catalog, code: "SVC", name: "Service Configuration") }
  let!(:ksi) do
    theme.catalog_controls.create!(control_id: "ksi-svc-vcm", title: "Validating Communications",
                                   guidance_data: { "fedramp" => { "force_by_class" => { "A" => "MAY", "B" => "MAY", "C" => "MUST", "D" => "MUST" } } })
  end
  let!(:plain) { theme.catalog_controls.create!(control_id: "ksi-svc-old", title: "Imported before force by class") }

  def html = Nokogiri::HTML(response.body)

  before do
    allow(SparcConfig).to receive(:any_auth_enabled?).and_return(true)
    sign_in_as(admin)
  end

  it "lists each class with the force FedRAMP gives the indicator, using the existing badge" do
    get control_catalog_control_path(catalog, ksi.control_id)
    expect(response).to have_http_status(:ok)

    rows = html.css("[data-testid='ksi-force-by-class'] [data-ksi-class]").to_h { |r| [ r["data-ksi-class"], r.text.squish ] }
    expect(rows).to eq("A" => "Class A MAY", "B" => "Class B MAY", "C" => "Class C MUST", "D" => "Class D MUST")
    expect(html.css("[data-testid='ksi-force-by-class'] .badge").map { |b| b["class"] }.uniq).to eq([ "badge bg-secondary" ])
    expect(html.at_css("dt:contains('Force by class')")).to be_present
  end

  it "shows no force by class for a control that has none" do
    get control_catalog_control_path(catalog, plain.control_id)
    expect(response).to have_http_status(:ok)
    expect(html.at_css("[data-testid='ksi-force-by-class']")).to be_nil
    expect(response.body).not_to include("Force by class")
  end
end
