# frozen_string_literal: true

require "rails_helper"

# #1228 — a catalog carrying NIST's unreleased content says so on its page, in
# the catalog list and in the API; any other catalog does not. The bundled
# catalog has been NIST's release v1.6.0 since 2026-10-22 (the pinned commit
# is that release), so with the sidecar as committed nothing is flagged.
RSpec.describe "NIST pre-release flag on catalogs (#1228)", type: :request do
  let(:admin) { create(:user, :admin) }
  let(:develop) { create(:control_catalog, name: "Invented develop copy", oscal_uuid: NistCatalogSource::DEVELOP_UUID, status: "completed") }
  # A catalog from a pinned file no NIST release carries yet (none today).
  let(:unreleased_uuid) { SecureRandom.uuid }
  let(:unreleased) { create(:control_catalog, name: "Invented unreleased copy", oscal_uuid: unreleased_uuid, status: "completed") }
  let(:bundled) { create(:control_catalog, name: "Invented bundled copy", oscal_uuid: NistCatalogSource::MAIN_1_2_3_UUID, status: "completed") }
  let(:other)   { create(:control_catalog, name: "Invented other catalog", status: "completed") }

  before do
    allow(SparcConfig).to receive(:any_auth_enabled?).and_return(true)
    sign_in_as(admin)
  end

  def api_flags(*catalogs)
    headers = { "Authorization" => "Bearer #{ApiToken.generate!(user: admin, name: SecureRandom.hex(4)).plaintext_token}" }
    catalogs.map do |catalog|
      get "/api/v1/control_catalogs/#{catalog.id}", headers: headers
      expect(response).to have_http_status(:ok)
      JSON.parse(response.body).dig("data", "nist_pre_release")
    end
  end

  def badge_on_page(catalog)
    get control_catalog_path(catalog.url_id)
    expect(response).to have_http_status(:ok)
    Nokogiri::HTML(response.body).at_css("[data-testid='nist-pre-release-badge']")
  end

  context "while the sidecar calls the source pre-release" do
    before do
      allow(NistCatalogSource).to receive(:pre_release?).and_return(true)
      stub_const("NistCatalogSource::PRE_RELEASE_UUIDS", [ unreleased_uuid ].freeze)
    end

    it "shows the badge and the commit on the page of a catalog built from the unreleased file" do
      get control_catalog_path(unreleased.url_id)
      expect(response).to have_http_status(:ok)

      page = Nokogiri::HTML(response.body)
      expect(page.at_css("[data-testid='nist-pre-release-badge']")&.text).to eq("Pre-release")
      expect(page.at_css("[data-testid='nist-pre-release-note']").text).to include(NistCatalogSource.source_commit.first(8))
    end

    it "shows no badge on any other catalog" do
      expect(badge_on_page(other)).to be_nil
    end

    it "reports the flag in the API" do
      expect(api_flags(unreleased, develop, other)).to eq([ true, false, false ])
    end
  end

  context "with the sidecar as committed (NIST release v1.6.0)" do
    it "flags nothing: no badge on the bundled catalog's page or in the list, and false in the API" do
      expect(NistCatalogSource.pre_release?).to be(false)
      expect(badge_on_page(bundled)).to be_nil

      bundled
      get control_catalogs_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Invented bundled copy")
      expect(response.body).not_to include("Includes NIST corrections not yet in a NIST release")

      expect(api_flags(bundled, develop)).to eq([ false, false ])
    end
  end
end
