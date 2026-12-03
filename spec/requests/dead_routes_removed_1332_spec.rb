# frozen_string_literal: true

require "rails_helper"

# #1332 — routes that pointed at actions which never existed (or, for the SSP
# and SAP `edit`, at an action with no template) are gone. Each looked like a
# feature and answered 404 or an error; the SSP "Editor" was documented as the
# place to edit an SSP and was never reachable.
#
# Both directions: the dead routes no longer route, and the pages that DO edit
# these documents still do.
RSpec.describe "Dead routes removed (#1332)", type: :request do
  def routes?(method, path)
    Rails.application.routes.recognize_path(path, method: method)
    true
  rescue ActionController::RoutingError
    false
  end

  removed = {
    "the SSP editor that was documented but never routed" => [ :get, "/ssp_documents/1/editor" ],
    "the SAR editor route with no action" => [ :get, "/sar_documents/1/editor" ],
    "SSP edit (no template)" => [ :get, "/ssp_documents/1/edit" ],
    "SAP edit (no template)" => [ :get, "/sap_documents/1/edit" ],
    "SAR edit (no action)" => [ :get, "/sar_documents/1/edit" ],
    "POA&M edit (no action)" => [ :get, "/poam_documents/1/edit" ],
    "baseline edit (no action)" => [ :get, "/profile_documents/1/edit" ],
    "baseline update via PATCH (no action)" => [ :patch, "/profile_documents/1" ],
    "baseline update via PUT (no action)" => [ :put, "/profile_documents/1" ],
    "SSP import_json (no action)" => [ :post, "/ssp_documents/import_json" ],
    "SAR import_json (no action)" => [ :post, "/sar_documents/import_json" ],
    "SAP import_json (no action)" => [ :post, "/sap_documents/import_json" ],
    "nested family list (no action)" => [ :get, "/control_catalogs/1/control_families" ],
    "nested control list (no action)" => [ :get, "/control_families/1/catalog_controls" ]
  }

  kept = {
    "the SSP page" => [ :get, "/ssp_documents/1" ],
    "saving an SSP control" => [ :patch, "/ssp_documents/1" ],
    "Enrich" => [ :get, "/ssp_documents/1/enrich" ],
    "the SAR per-control edit" => [ :get, "/sar_documents/1/edit_control/2" ],
    "saving a SAP control" => [ :patch, "/sap_documents/1" ],
    "the baseline page" => [ :get, "/profile_documents/1" ],
    "adding a family to a catalog" => [ :post, "/control_catalogs/1/control_families" ],
    "batch-adding controls to a family" => [ :get, "/control_families/1/catalog_controls/batch_new" ]
  }

  removed.each do |label, (verb, path)|
    it "no longer routes #{label}: #{verb.upcase} #{path}" do
      expect(routes?(verb, path)).to be(false)
    end
  end

  kept.each do |label, (verb, path)|
    it "still routes #{label}: #{verb.upcase} #{path}" do
      expect(routes?(verb, path)).to be(true)
    end
  end

  it "answers 404 for the SSP editor a guide used to point at" do
    admin = create(:user, :admin)
    ssp = create(:ssp_document)
    sign_in_as(admin)

    get "/ssp_documents/#{ssp.slug}/editor"
    expect(response).to have_http_status(:not_found)
  end

  it "sends a failed SSP save back to the SSP, not to an edit page that never existed" do
    admin = create(:user, :admin)
    ssp = create(:ssp_document)
    sign_in_as(admin)
    allow_any_instance_of(SspUpdateService).to receive(:update_control).and_raise(StandardError, "boom")

    patch "/ssp_documents/#{ssp.slug}", params: { control_id: 0, fields: {} }
    expect(response).to redirect_to(ssp_document_path(ssp))
    expect(flash[:error]).to include("boom")
  end
end
