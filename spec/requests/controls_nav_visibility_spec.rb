# frozen_string_literal: true

require "rails_helper"

# #726 — the Controls layer (catalogs, baselines, mappings) must be hidden and
# read-gated for unauthenticated users when auth is enabled, unless a deployment
# opts into public sharing via SPARC_PUBLIC_CATALOGS. (NIST AC-3)
RSpec.describe "Controls layer visibility (#726)", type: :request do
  let(:user) { create(:user) }
  # The control library's entry in the header's Library menu (1.18.0-rf #1295;
  # the classic header's Controls dropdown until #1297).
  def control_library_offered? = Nokogiri::HTML(response.body).at_css("[data-testid=shell-library-item][data-item=control_catalogs]").present?

  # Index paths for the three Controls-layer read controllers.
  READ_PATHS = {
    "catalogs"  => "/control_catalogs",
    "baselines" => "/profile_documents",
    "mappings"  => "/control_mappings"
  }.freeze

  def enable_auth(public_catalogs:)
    allow(SparcConfig).to receive(:any_auth_enabled?).and_return(true)
    allow(SparcConfig).to receive(:public_catalogs?).and_return(public_catalogs)
  end

  describe "read access" do
    context "when auth is enabled and SPARC_PUBLIC_CATALOGS is off (secure-by-default)" do
      before { enable_auth(public_catalogs: false) }

      READ_PATHS.each do |label, path|
        it "redirects an unauthenticated guest away from #{label}" do
          get path
          expect(response).to have_http_status(:found)
          expect(response).to redirect_to(login_path)
        end

        it "allows a signed-in user to read #{label}" do
          sign_in_as(user)
          get path
          expect(response).to have_http_status(:ok)
        end
      end
    end

    context "when SPARC_PUBLIC_CATALOGS is on" do
      before { enable_auth(public_catalogs: true) }

      READ_PATHS.each do |label, path|
        it "allows an unauthenticated guest to read #{label}" do
          get path
          expect(response).to have_http_status(:ok)
        end
      end
    end

    # #1327 — this was "no auth method enabled (backward compatible): any guest
    # reads". With no sign-in method the library follows SPARC_PUBLIC_CATALOGS
    # alone, exactly as for any signed-out visitor.
    context "with no sign-in method configured" do
      include_context "no sign-in method configured"

      READ_PATHS.each do |label, path|
        it "sends a guest to sign in for #{label} when sharing is off" do
          allow(SparcConfig).to receive(:public_catalogs?).and_return(false)
          get path
          expect(response).to redirect_to(login_path)
        end

        it "lets a guest read #{label} when SPARC_PUBLIC_CATALOGS is on" do
          allow(SparcConfig).to receive(:public_catalogs?).and_return(true)
          get path
          expect(response).to have_http_status(:ok)
        end
      end
    end
  end

  describe "the header's control library entry" do
    before { allow(SparcConfig).to receive(:enable_local_login?).and_return(true) }

    it "is hidden on the login page for a guest when auth is on and sharing is off" do
      enable_auth(public_catalogs: false)
      get login_path
      expect(response).to have_http_status(:ok)
      expect(control_library_offered?).to be(false)
    end

    it "is shown on the login page when SPARC_PUBLIC_CATALOGS is on" do
      enable_auth(public_catalogs: true)
      get login_path
      expect(control_library_offered?).to be(true)
    end

    it "is shown for a signed-in user" do
      enable_auth(public_catalogs: false)
      sign_in_as(user)
      get "/control_catalogs"
      expect(control_library_offered?).to be(true)
    end
  end
end
