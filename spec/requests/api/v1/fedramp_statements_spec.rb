# frozen_string_literal: true

require "rails_helper"

# #1390 — GET/PUT /api/v1/authorization_boundaries/:id/fedramp_statements.
RSpec.describe "API v1 FedRAMP statements", type: :request do
  let(:boundary) { create(:authorization_boundary, :fedramp) }
  let(:base) { "/api/v1/authorization_boundaries/#{boundary.id}/fedramp_statements" }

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
  let(:writer) { user_with({ "evidence.read" => true, "evidence.write" => true }) }

  before { allow(SparcConfig).to receive(:any_auth_enabled?).and_return(true) }

  it "401s without a token" do
    get base
    expect(response).to have_http_status(:unauthorized)
  end

  it "lists the applicable rules with the profile, answered or not" do
    boundary.fedramp_statements.create!(kind: "frr", rule_id: "SDR-CSO-FRR", status: "Implemented")
    get base, headers: headers_for(reader)
    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body["meta"]).to include("kind" => "frr", "certification_type" => "20x", "certification_path" => "Program",
                                    "certification_class" => "B", "sdr_version" => 1, "answered" => 1,
                                    "total" => boundary.fedramp_applicable_rules.size)
    sdr = body["data"].find { |r| r["rule_id"] == "SDR-CSO-FRR" }
    expect(sdr).to include("family" => "SDR", "force" => "MUST")
    expect(sdr.dig("answer", "status")).to eq("Implemented")
    expect(body["data"].find { |r| r["rule_id"] == "VER-RPT-VDT" }["answer"]).to be_nil
  end

  it "lists the KSIs" do
    get base, params: { kind: "ksi" }, headers: headers_for(reader)
    expect(response.parsed_body["meta"]["total"]).to eq(46)
    expect(response.parsed_body["data"].first).to include("theme", "controls")
  end

  # sparc-8rw — each KSI's force for the boundary's 20x class; null without one.
  it "gives each KSI the force for the boundary's 20x class, and null for Rev5 or without a class" do
    get base, params: { kind: "ksi" }, headers: headers_for(reader)
    forces = response.parsed_body["data"].to_h { |r| [ r["rule_id"], r["force"] ] }
    expect(forces.values.tally).to eq("MUST" => 40, "MAY" => 6)
    expect(forces["KSI-SVC-VCM"]).to eq("MAY")
    expect(forces["KSI-CED-RAT"]).to eq("MUST")

    get "#{base}/ksi/KSI-SVC-VCM", headers: headers_for(reader)
    expect(response.parsed_body["data"]).to include("rule_id" => "KSI-SVC-VCM", "force" => "MAY")

    boundary.update!(fedramp_package: boundary.fedramp_package.merge("certification_type" => "Rev5"))
    get base, params: { kind: "ksi" }, headers: headers_for(reader)
    rows = response.parsed_body["data"]
    expect(rows.size).to eq(46)
    expect(rows.map { |r| r.fetch("force") }.uniq).to eq([ nil ])

    boundary.update!(fedramp_package: boundary.fedramp_package.merge("certification_type" => "20x", "certification_class" => ""))
    get base, params: { kind: "ksi" }, headers: headers_for(reader)
    expect(response.parsed_body["data"].map { |r| r.fetch("force") }.uniq).to eq([ nil ])
  end

  # sparc-2ud — answers to rules that no longer apply are reported, never dropped.
  it "reports answers to rules FedRAMP removed or no longer applies, apart from the rules that apply, and keeps them" do
    boundary.fedramp_statements.create!(kind: "frr", rule_id: "CDS-UTC-AAD", status: "Implemented", implementation: "Done.")
    boundary.fedramp_statements.create!(kind: "frr", rule_id: "SDR-CSO-FRR", status: "Implemented")

    get base, headers: headers_for(reader)

    body = response.parsed_body
    expect(body["meta"]).to include("rules_version" => "CR26.v33", "answered" => 1, "orphaned" => 1)
    expect(body["data"].map { |r| r["rule_id"] }).not_to include("CDS-UTC-AAD")
    expect(body["orphaned"].sole).to include("kind" => "frr", "rule_id" => "CDS-UTC-AAD", "reason" => "removed")
    expect(body["orphaned"].sole["answer"]).to include("status" => "Implemented", "implementation" => "Done.")
    expect(boundary.fedramp_statements.find_by(rule_id: "CDS-UTC-AAD")).to be_present
  end

  it "reports an answer to a rule that no longer applies to the boundary's class as not_applicable" do
    boundary.update!(fedramp_package: boundary.fedramp_package.merge("certification_class" => "A"))
    boundary.fedramp_statements.create!(kind: "frr", rule_id: "VER-TFR-EVU", status: "Implemented") # CR26.v33: Classes B-D

    get base, headers: headers_for(reader)

    body = response.parsed_body
    expect(body["orphaned"].sole).to include("kind" => "frr", "rule_id" => "VER-TFR-EVU", "reason" => "not_applicable")
    expect(body["data"].map { |r| r["rule_id"] }).not_to include("VER-TFR-EVU")
    expect(body["meta"]).to include("orphaned" => 1, "answered" => 0)
  end

  it "lists no orphaned answers when every answer applies" do
    boundary.fedramp_statements.create!(kind: "frr", rule_id: "SDR-CSO-FRR", status: "Implemented")
    get base, headers: headers_for(reader)
    expect(response.parsed_body).to include("orphaned" => [])
    expect(response.parsed_body["meta"]).to include("orphaned" => 0)
  end

  it "records a statement (201, then 200), changing only the fields sent, and audits it" do
    path = "#{base}/ksi/KSI-CED-RAT"
    expect {
      put path, params: { fedramp_statement: { status: "Partially Implemented", tests: [ "quarterly" ] } },
                headers: headers_for(writer), as: :json
    }.to change { AuditEvent.where(action: "fedramp_statement_recorded").count }.by(1)
    expect(response).to have_http_status(:created)

    put path, params: { fedramp_statement: { implementation: "Training is reviewed." } }, headers: headers_for(writer), as: :json
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig("data", "answer")).to include("status" => "Partially Implemented",
                                                                  "tests" => [ "quarterly" ],
                                                                  "rules_version" => "CR26.v33", # sparc-k26.1
                                                                  "implementation" => "Training is reviewed.")
    get path, headers: headers_for(reader)
    expect(response.parsed_body.dig("data", "answer", "implementation")).to eq("Training is reviewed.")
  end

  it "422s for a rule that does not apply, a status the schema lacks, or an unknown field" do
    put "#{base}/frr/FRC-CSF-BSL", params: { fedramp_statement: { status: "Implemented" } }, headers: headers_for(writer), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to include("does not apply")

    put "#{base}/frr/SDR-CSO-FRR", params: { fedramp_statement: { status: "Done" } }, headers: headers_for(writer), as: :json
    expect(response).to have_http_status(:unprocessable_content)

    put "#{base}/frr/SDR-CSO-FRR", params: { fedramp_statement: { owner: "x" } }, headers: headers_for(writer), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(boundary.fedramp_statements).to be_empty
  end

  # sparc-8gw — a VDR/VER rule's answer takes what FedRAMP's migration
  # Progress Report adds: merged, so a field not sent is kept.
  describe "progress_report" do
    let(:path) { "#{base}/frr/VER-EVA-ELX" }

    it "records the plan, risks and compensations, merging, and returns them" do
      put path, params: { fedramp_statement: { status: "Partially Implemented", implementation: "Two regions of three.",
                                               progress_report: { cap_status: "Planned", cap_status_explanation: "Rollout.",
                                                                  cap_target_date: "2027-02-01", cap_confidence: 70 } } },
                headers: headers_for(writer), as: :json
      expect(response).to have_http_status(:created)
      put path, params: { fedramp_statement: { progress_report: { customer_risk: "Low.", cap_confidence: "" } } },
                headers: headers_for(writer), as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.dig("data", "answer", "progress_report")).to eq(
        "cap_status" => "Planned", "cap_status_explanation" => "Rollout.", "cap_target_date" => "2027-02-01",
        "customer_risk" => "Low."
      )
    end

    it "422s a key the report does not have, a rule that is not a VDR/VER rule, and Not Applicable on a mandatory rule" do
      put path, params: { fedramp_statement: { progress_report: { cap_owner: "x" } } }, headers: headers_for(writer), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["details"]).to include("Unrecognized field: progress_report.cap_owner")

      put "#{base}/frr/SDR-CSO-FRR", params: { fedramp_statement: { progress_report: { cap_status: "Planned" } } },
                                     headers: headers_for(writer), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to include("recorded only for the VDR/VER migration rules")

      put path, params: { fedramp_statement: { progress_report: { not_applicable: true } } }, headers: headers_for(writer), as: :json
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["error"]).to include("VER-EVA-ELX can never be Not Applicable")
      expect(boundary.fedramp_statements).to be_empty
    end

    it "returns an empty progress_report for an answer without one" do
      put "#{base}/frr/SDR-CSO-FRR", params: { fedramp_statement: { status: "Implemented" } }, headers: headers_for(writer), as: :json
      expect(response.parsed_body.dig("data", "answer", "progress_report")).to eq({})
    end
  end

  # sparc-k26.1 — SPARC sets the release; a client cannot.
  it "422s a client-sent rules_version and records nothing" do
    put "#{base}/frr/SDR-CSO-FRR", params: { fedramp_statement: { status: "Implemented", rules_version: "CR99.v01" } },
                                   headers: headers_for(writer), as: :json
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.to_s).to include("rules_version")
    expect(boundary.fedramp_statements).to be_empty
  end

  it "401s before it reads the path, and 422s an unknown kind once authenticated" do
    get "#{base}/nope/NOT-A-RULE"
    expect(response).to have_http_status(:unauthorized)
    get "#{base}/nope/SDR-CSO-FRR", headers: headers_for(reader)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to include("kind must be one of")
  end

  it "403s a reader on PUT and a stranger on GET" do
    put "#{base}/frr/SDR-CSO-FRR", params: { fedramp_statement: { status: "Implemented" } }, headers: headers_for(reader), as: :json
    expect(response).to have_http_status(:forbidden)
    get base, headers: headers_for(user_with({ "evidence.read" => true }, on: create(:authorization_boundary)))
    expect(response).to have_http_status(:forbidden)
  end

  it "422s while FedRAMP is off for the boundary" do
    boundary.update!(fedramp_enabled: false)
    get base, headers: headers_for(reader)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["error"]).to include("FedRAMP is not enabled")
  end

  it "also gates the FedRAMP reports and evaluations while FedRAMP is off" do
    boundary.update!(fedramp_enabled: false, fedramp_package_overview_uri: "https://provider.example/cpo.json")
    admin = headers_for(create(:user, :admin))
    get "/api/v1/authorization_boundaries/#{boundary.id}/fedramp/vulnerability_detail_report", headers: admin
    expect(response).to have_http_status(:unprocessable_content)
    get "/api/v1/authorization_boundaries/#{boundary.id}/fedramp_evaluations", headers: admin
    expect(response).to have_http_status(:unprocessable_content)
  end
end
