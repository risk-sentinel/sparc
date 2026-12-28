# frozen_string_literal: true

require "rails_helper"
require "csv"

# sparc-8gw — GET /api/v1/authorization_boundaries/:id/fedramp/progress_report
# [?format=csv]: FedRAMP's VDR/VER migration Progress Report (Mini-SDR),
# validated against the vendored schema, or 422 with what is missing.
RSpec.describe "API v1 FedRAMP VDR/VER migration Progress Report", type: :request do
  let(:boundary) do
    create(:authorization_boundary, :fedramp_overview_ready).tap do |b|
      b.update!(fedramp_package: { certification_type: "20x", certification_path: "Program", certification_class: "B" })
    end
  end
  let(:path) { "/api/v1/authorization_boundaries/#{boundary.id}/fedramp/progress_report" }
  let(:action) { "fedramp_vdr_progress_report_exported" }

  def headers_for(user)
    { "Authorization" => "Bearer #{ApiToken.generate!(user: user, name: SecureRandom.hex(4)).plaintext_token}" }
  end

  def user_with(permissions, on: boundary)
    user = create(:user)
    role = create(:role, :authorization_boundary_scoped, permissions: permissions)
    create(:user_role, user: user, role: role, authorization_boundary_id: on.id)
    user
  end

  let(:reader) { user_with({ "evidence.read" => true }) }

  before { allow(SparcConfig).to receive(:any_auth_enabled?).and_return(true) }

  it "401s without a token" do
    get path
    expect(response).to have_http_status(:unauthorized)
  end

  it "403s a user with no evidence.read on this boundary, even one who holds it on another" do
    get path, headers: headers_for(user_with({ "evidence.read" => true }, on: create(:authorization_boundary)))
    expect(response).to have_http_status(:forbidden)
  end

  it "422s with what is missing, never a partial report, and audits nothing" do
    expect { get path, headers: headers_for(reader) }.not_to(change { AuditEvent.where(action: action).count })
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to start_with("The VDR/VER migration Progress Report is not complete")
    expect(response.parsed_body["details"]).to eq([ "36 VDR/VER rules not answered: VDR-CSO-DET, VDR-CSO-RES, VDR-CSO-FAV, " \
                                                    "VDR-CSO-DFR, VDR-CSO-ADT, VDR-CSO-DAC, VDR-CSO-MSP, VDR-CSO-AKE, " \
                                                    "VDR-CSO-SIR, VDR-TFR-NMV, and 26 more" ])
  end

  context "with every rule answered" do
    before { answer_vdr_rules(boundary) }

    it "serves the report as JSON, valid against the schema, named with its release, and audits it" do
      expect { get path, headers: headers_for(reader) }.to change { AuditEvent.where(action: action).count }.by(1)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/json")
      doc = response.parsed_body
      expect(doc["metadata"]).to include("schemaVersion" => "0.2.0", "rulesVersion" => "CR26.v33", "framework" => "20x")
      expect(FedrampVdrMigrationSchema.errors(doc)).to eq([])
      expect(response.headers["Content-Disposition"]).to include("attachment", "#{boundary.slug}-fedramp-vdr-progress-CR26.v33.json")
      expect(response.headers["X-SPARC-Progress-To-Review"]).to eq("0")
      expect(AuditEvent.where(action: action).last.metadata)
        .to include("format" => "json", "rules_version" => "CR26.v33", "to_review" => 0, "responses" => 37)
    end

    it "serves the same report as FedRAMP's CSV with ?format=csv" do
      get path, params: { format: "csv" }, headers: headers_for(reader)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"]).to include("attachment", "#{boundary.slug}-fedramp-vdr-progress-CR26.v33.csv")
      rows = CSV.parse(response.body, headers: true)
      expect(rows.headers).to eq(FedrampVdrMigrationSchema.csv_columns)
      expect(rows.map { |r| r["ruleId"] }).to eq(FedrampVdrMigrationSchema.rule_ids)
      expect(AuditEvent.where(action: action).last.metadata).to include("format" => "csv")
    end

    it "422s a format it does not write" do
      get path, params: { format: "xml" }, headers: headers_for(reader)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to eq("format must be json or csv")
    end

    # sparc-k26.1 — warn, not block.
    it "counts the answers given under another release, and still serves the report" do
      boundary.fedramp_statements.where(rule_id: "VDR-CSO-DET").update_all(rules_version: "CR26.v32")
      get path, headers: headers_for(reader)
      expect(response).to have_http_status(:ok)
      expect(response.headers["X-SPARC-Progress-To-Review"]).to eq("1")
    end
  end

  it "422s while FedRAMP is off for the boundary" do
    boundary.update!(fedramp_enabled: false)
    get path, headers: headers_for(reader)
    expect(response).to have_http_status(:unprocessable_content)
  end
end
