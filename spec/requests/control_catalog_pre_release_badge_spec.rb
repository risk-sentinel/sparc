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

  # The catalog's own card (card view) or row (table view) in the list, and
  # whether it carries the Pre-release badge element.
  def badge_in_list?(catalog, view)
    get control_catalogs_path(view: view)
    expect(response).to have_http_status(:ok)
    link = Nokogiri::HTML(response.body).css("a").find { |a| a.text.strip == catalog.name }
    expect(link).to be_present, "#{catalog.name} is not in the #{view} list"
    holder = link.ancestors.find { |n| n.name == "tr" || n["class"].to_s.split.include?("sparc-item-card") }
    expect(holder).to be_present
    holder.css("span.badge").any? { |badge| badge.text.strip == CollectionCardHelper::NIST_PRE_RELEASE_LABEL }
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
      note = page.css("[data-testid='nist-pre-release-note']")
      expect(note.size).to eq(1)
      expect(note.text).to include(NistCatalogSource.source_commit.first(8), "no NIST release carries")
      # Not the 2026 corrections, which NIST released in v1.6.0.
      expect(note.text).not_to include("SA-15(13)")
    end

    # v1 has one page layout. A signed-in reader and a signed-out reader on a
    # deployment that shares its catalogs (SPARC_PUBLIC_CATALOGS) both get it,
    # and each sees the badge and the note once.
    it "shows the badge and the note once, signed in and signed out" do
      { signed_in: "sparc-mt-05", signed_out: "sparc-mt-05" }.each do |who, layout_class|
        if who == :signed_out
          # sign_in_as stubs these two, so a signed-out reader overrides them.
          allow_any_instance_of(ApplicationController).to receive(:current_user).and_return(nil)
          allow_any_instance_of(ApplicationController).to receive(:signed_in?).and_return(false)
          allow(SparcConfig).to receive(:public_catalogs?).and_return(true)
        end
        get control_catalog_path(unreleased.url_id)
        expect(response).to have_http_status(:ok), who.to_s
        page = Nokogiri::HTML(response.body)
        expect(page.css("[data-testid='nist-pre-release-badge']").size).to eq(1), who.to_s
        note = page.css("[data-testid='nist-pre-release-note']")
        expect(note.size).to eq(1), who.to_s
        expect(note.first["class"].split).to include(layout_class), who.to_s
        expect(note.text).to include("no NIST release carries", NistCatalogSource.source_commit.first(8))
      end
    end

    it "badges the unreleased catalog in the list, in card and table view, and no other" do
      unreleased
      develop
      %w[card table].each do |view|
        expect(badge_in_list?(unreleased, view)).to be(true), view
        expect(badge_in_list?(develop, view)).to be(false), view
      end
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
      %w[card table].each { |view| expect(badge_in_list?(bundled, view)).to be(false), view }

      expect(api_flags(bundled, develop)).to eq([ false, false ])
    end
  end
end
