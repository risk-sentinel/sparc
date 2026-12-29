# frozen_string_literal: true

require "rails_helper"

# #1390 — the boundary's FedRAMP page (FedrampStatementsController), the
# FedRAMP switch on the boundary, and what it hides until it is on.
RSpec.describe "Boundary FedRAMP page", type: :request do
  let(:boundary) { create(:authorization_boundary, :fedramp) }
  let(:page_path) { fedramp_authorization_boundary_path(boundary) }

  def user_with(permissions, on: boundary)
    user = create(:user)
    role = create(:role, :authorization_boundary_scoped, permissions: permissions)
    create(:user_role, user: user, role: role, authorization_boundary_id: on.id)
    user
  end

  def html = Nokogiri::HTML(response.body)

  before { allow(SparcConfig).to receive(:any_auth_enabled?).and_return(true) }

  describe "GET the page" do
    it "lists the rules that apply to the profile, with their force, and the KSI count" do
      sign_in_as(user_with({ "evidence.read" => true }))
      get page_path
      expect(response).to have_http_status(:ok)
      rules = html.css("[data-testid='fedramp-entry']").map { |e| e["data-fedramp-rule"] }
      expect(rules).to match_array(boundary.fedramp_applicable_rules.map(&:id))
      expect(html.at_css("[data-testid='fedramp-tab-ksi']").text).to include("(46)")
      expect(html.at_css("[data-testid='fedramp-entry-form']")).to be_nil # read-only without evidence.write
      expect(html.css("[data-testid='fedramp-release']")).to be_empty # sparc-k26.1: nothing answered, no release to name
    end

    # sparc-2ud — answers to rules a newer FedRAMP release removed, or no longer
    # applies to the boundary's class, are shown apart and read-only.
    it "shows answers to rules that no longer apply, with why, read-only even to a writer" do
      boundary.fedramp_statements.create!(kind: "frr", rule_id: "CDS-UTC-AAD", status: "Implemented", implementation: "Done.")
      sign_in_as(user_with({ "evidence.read" => true, "evidence.write" => true }))

      get page_path

      section = html.at_css("[data-testid='fedramp-orphaned']")
      expect(section).to be_present
      row = section.at_css("[data-fedramp-orphan='CDS-UTC-AAD']")
      expect(row.text).to include("CDS-UTC-AAD", "Implemented", "Done.", "no longer in FedRAMP's rules")
      expect(row.at_css("[data-testid='fedramp-release']").text).to eq("Answered under CR26.v33") # sparc-k26.1
      expect(section.css("form, textarea, input, select")).to be_empty
      expect(html.css("[data-testid='fedramp-entry']").map { |e| e["data-fedramp-rule"] }).not_to include("CDS-UTC-AAD")
      expect(html.text).to include("FedRAMP Consolidated Rules CR26.v33")
    end

    it "says why an answer to a rule the boundary's class no longer has does not apply" do
      boundary.update!(fedramp_package: boundary.fedramp_package.merge("certification_class" => "A"))
      statement = boundary.fedramp_statements.create!(kind: "frr", rule_id: "VER-TFR-EVU", status: "Implemented") # CR26.v33: Classes B-D
      FedrampStatement.where(id: statement.id).update_all(rules_version: nil) # sparc-k26.1: saved before SPARC stored it
      sign_in_as(user_with({ "evidence.read" => true }))

      get page_path

      row = html.at_css("[data-testid='fedramp-orphaned'] [data-fedramp-orphan='VER-TFR-EVU']")
      expect(row.text).to include("does not apply to a 20x Program Class A provider")
      expect(row.text).not_to include("no longer in FedRAMP's rules")
      expect(row.at_css("[data-testid='fedramp-release']").text).to eq("Release not recorded")
    end

    it "shows no such section when every answer applies" do
      boundary.fedramp_statements.create!(kind: "frr", rule_id: "SDR-CSO-FRR", status: "Implemented")
      sign_in_as(user_with({ "evidence.read" => true }))
      get page_path
      expect(html.at_css("[data-testid='fedramp-orphaned']")).to be_nil
    end

    it "lists the KSIs, with their controls" do
      sign_in_as(create(:user, :admin))
      get page_path, params: { kind: "ksi" }
      entry = html.at_css("[data-fedramp-rule='KSI-CED-RAT']")
      expect(entry.text).to include("Reviewing All Training", "at-2")
      expect(entry.at_css("textarea[name='fedramp_statement[tests_text]']")).to be_present
    end

    # sparc-8rw — each KSI shows the force FedRAMP gives it for the boundary's
    # 20x class, in FedRAMP's words, with the badge the rules tab uses.
    describe "the KSI force for the boundary's class" do
      def ksi_forces
        html.css("[data-testid='fedramp-entry']").to_h do |e|
          [ e["data-fedramp-rule"], e.at_css("[data-testid='fedramp-entry-force']")&.text ]
        end
      end

      def show_ksis_for(package)
        boundary.update!(fedramp_package: boundary.fedramp_package.merge(package))
        sign_in_as(create(:user, :admin))
        get page_path, params: { kind: "ksi" }
      end

      it "marks the six indicators Class B makes optional as MAY, and the other 40 MUST" do
        show_ksis_for("certification_class" => "B")
        expect(ksi_forces.values.tally).to eq("MUST" => 40, "MAY" => 6)
        expect(ksi_forces.select { |_, f| f == "MAY" }.keys)
          .to match_array(%w[KSI-CNA-EIS KSI-MLA-ALA KSI-MLA-EVC KSI-SVC-PRR KSI-SVC-RUD KSI-SVC-VCM])
        expect(html.at_css("[data-fedramp-rule='KSI-CNA-EIS'] [data-testid='fedramp-entry-force']")["class"]).to eq("badge bg-secondary")
      end

      it "shows Class A's 43 MAY and 3 MUST, and Class C all MUST" do
        show_ksis_for("certification_class" => "A")
        expect(ksi_forces.select { |_, f| f == "MUST" }.keys).to match_array(%w[KSI-CMT-LMC KSI-CNA-RNT KSI-SVC-SIN])
        expect(ksi_forces.values.tally).to eq("MUST" => 3, "MAY" => 43)

        show_ksis_for("certification_class" => "C")
        expect(ksi_forces.values.tally).to eq("MUST" => 46)
      end

      it "shows no KSI force for a Rev5 boundary, which FedRAMP's KSIs do not profile, or an incomplete profile" do
        show_ksis_for("certification_type" => "Rev5", "certification_class" => "B")
        expect(ksi_forces.size).to eq(46)
        expect(ksi_forces.values.uniq).to eq([ nil ])

        show_ksis_for("certification_type" => "20x", "certification_class" => "")
        expect(ksi_forces.values.uniq).to eq([ nil ])
      end
    end

    it "asks for the profile when it is incomplete" do
      boundary.update!(fedramp_package: { certification_class: "" })
      sign_in_as(create(:user, :admin))
      get page_path
      expect(html.at_css("[data-testid='fedramp-profile-incomplete']")).to be_present
      expect(html.css("[data-testid='fedramp-entry']")).to be_empty
    end

    it "sends the boundary back, saying why, while FedRAMP is off" do
      boundary.update!(fedramp_enabled: false)
      sign_in_as(create(:user, :admin))
      get page_path
      expect(response).to redirect_to(authorization_boundary_path(boundary))
      expect(flash[:error]).to include("FedRAMP is not enabled")
    end

    it "refuses a user without evidence.read on the boundary" do
      sign_in_as(user_with({ "evidence.read" => true }, on: create(:authorization_boundary)))
      get page_path
      expect(response).to redirect_to(root_path)
    end
  end

  describe "the Security Decision Record card" do
    before { sign_in_as(create(:user, :admin)) }

    it "offers the download and lists what FedRAMP still requires" do
      boundary.update!(fedramp_package_overview_uri: "https://trust.example/cpo.json")
      get page_path
      link = html.at_css("[data-testid='fedramp-download-sdr']")
      expect(link["href"]).to eq(fedramp_security_decision_record_authorization_boundary_path(boundary))
      expect(html.at_css("[data-testid='fedramp-sdr-gaps']").text).to include("FedRAMP rules not answered", "Link an SSP")
      expect(html.at_css("[data-testid='fedramp-sdr-review']")).to be_nil # sparc-k26.1: nothing to review

      get link["href"]
      expect(response.headers["Content-Disposition"]).to include("attachment", "fedramp-sdr-CR26.v33.json")
      expect(JSON.parse(response.body)["metadata"]).to include("version" => "0")
      expect(AuditEvent.where(action: "fedramp_security_decision_record_exported").sole.metadata)
        .to include("rules_version" => "CR26.v33", "to_review" => 0) # sparc-k26.1
    end

    # sparc-k26.1, owner decision (3) "A" — a list apart from what FedRAMP
    # still requires; the download is not blocked.
    it "lists apart the answers given under another release or with none recorded, and still downloads" do
      boundary.update!(fedramp_package_overview_uri: "https://trust.example/cpo.json")
      rules = boundary.fedramp_applicable_rules.first(2).map(&:id)
      rules.each { |id| boundary.fedramp_statements.create!(kind: "frr", rule_id: id, status: "Implemented") }
      boundary.fedramp_statements.where(rule_id: rules[0]).update_all(rules_version: "CR26.v32")
      boundary.fedramp_statements.where(rule_id: rules[1]).update_all(rules_version: nil)

      get page_path
      review = html.at_css("[data-testid='fedramp-sdr-review']")
      expect(review.css("li").map { |li| li.text.strip }).to eq([
        "1 answer given under another release (CR26.v32): #{rules[0]}",
        "1 answer with no release recorded: #{rules[1]}"
      ])
      expect(html.at_css("[data-testid='fedramp-sdr-review-heading']").text.strip).to eq("To review:")
      expect(html.at_css("[data-testid='fedramp-sdr-gaps']").text).not_to include("release")

      get fedramp_security_decision_record_authorization_boundary_path(boundary)
      expect(response).to have_http_status(:ok)
      expect(AuditEvent.where(action: "fedramp_security_decision_record_exported").sole.metadata).to include("to_review" => 2)
    end

    it "explains why there is no download without an overview address, and returns here on a refusal" do
      get page_path
      expect(html.at_css("[data-testid='fedramp-sdr-unavailable']")).to be_present
      expect(html.at_css("[data-testid='fedramp-download-sdr']")).to be_nil

      get fedramp_security_decision_record_authorization_boundary_path(boundary)
      expect(response).to redirect_to(page_path)
      expect(flash[:error]).to include("FedRAMP report not produced")
    end
  end

  describe "PATCH a statement" do
    let(:writer) { user_with({ "evidence.read" => true, "evidence.write" => true }) }
    let(:rule_id) { "SDR-CSO-FRR" }

    it "records it, audits it, counts up the SDR version and returns to the rule" do
      sign_in_as(writer)
      expect {
        patch fedramp_statement_authorization_boundary_path(boundary, kind: "frr", rule_id: rule_id),
              params: { fedramp_statement: { status: "Implemented", implementation: "SPARC writes it." } }
      }.to change { AuditEvent.where(action: "fedramp_statement_recorded").count }.by(1)
      expect(response).to redirect_to(fedramp_authorization_boundary_path(boundary, kind: "frr", anchor: "fedramp-#{rule_id}"))
      statement = boundary.fedramp_statements.find_by!(rule_id: rule_id)
      expect(statement).to have_attributes(status: "Implemented", implementation: "SPARC writes it.", updated_by: writer)
      expect(boundary.reload.fedramp_sdr_version).to eq(1)

      # sparc-k26.1 — the answer names its release, and the one in force once the rules move on.
      get fedramp_authorization_boundary_path(boundary, kind: "frr")
      entry = html.at_css("[data-testid='fedramp-entry'][data-fedramp-rule='#{rule_id}']")
      expect(entry.at_css("[data-testid='fedramp-release']").text).to eq("Answered under CR26.v33")
      allow(FedrampRules).to receive(:version).and_return("CR26.v34")
      get fedramp_authorization_boundary_path(boundary, kind: "frr")
      entry = html.at_css("[data-testid='fedramp-entry'][data-fedramp-rule='#{rule_id}']")
      expect(entry.at_css("[data-testid='fedramp-release']").text).to eq("Answered under CR26.v33 · the rules are now CR26.v34")
    end

    # sparc-8gw — a VDR/VER rule's form takes the Progress Report's additions;
    # another rule's form does not offer them.
    it "records a VDR/VER rule's plan from its form, and offers the fields only on those rules" do
      sign_in_as(writer)
      get fedramp_authorization_boundary_path(boundary, kind: "frr")
      vdr = html.at_css("[data-fedramp-rule='VDR-CSO-DFR'] [data-testid='fedramp-progress-fields']")
      expect(vdr.css("select[name='fedramp_statement[progress_report][cap_status]'] option").map(&:text))
        .to eq([ "Not recorded", "Planned", "In Progress", "Pending Plan", "Completed", "Not Applicable" ])
      expect(vdr.at_css("input[type='checkbox'][name='fedramp_statement[progress_report][not_applicable]']")).to be_present
      mandatory = html.at_css("[data-fedramp-rule='VDR-CSO-DET'] [data-testid='fedramp-progress-fields']")
      expect(mandatory.at_css("input[name='fedramp_statement[progress_report][not_applicable]']")).to be_nil
      expect(html.at_css("[data-fedramp-rule='#{rule_id}'] [data-testid='fedramp-progress-fields']")).to be_nil

      patch fedramp_statement_authorization_boundary_path(boundary, kind: "frr", rule_id: "VDR-CSO-DFR"),
            params: { fedramp_statement: { status: "", implementation: "No agency data is stored.",
                                           progress_report: { not_applicable: "1", cap_status: "",
                                                              cap_status_explanation: "Not applicable to this offering.",
                                                              cap_confidence: "" } } }
      expect(flash[:success]).to eq("Saved VDR-CSO-DFR.")
      statement = boundary.fedramp_statements.find_by!(rule_id: "VDR-CSO-DFR")
      expect(statement.progress_report).to eq("not_applicable" => true,
                                              "cap_status_explanation" => "Not applicable to this offering.")

      get fedramp_authorization_boundary_path(boundary, kind: "frr")
      entry = html.at_css("[data-fedramp-rule='VDR-CSO-DFR']")
      expect(entry.at_css("[data-testid='fedramp-entry-status']").text.strip).to eq("Not Applicable")
      expect(entry.at_css("input[name='fedramp_statement[progress_report][not_applicable]'][checked]")).to be_present
    end

    # sparc-k26.1 — SPARC sets the release; a value sent with the form is ignored.
    it "ignores a rules_version sent with the form and stamps the release in force" do
      sign_in_as(writer)
      patch fedramp_statement_authorization_boundary_path(boundary, kind: "frr", rule_id: rule_id),
            params: { fedramp_statement: { status: "Implemented", rules_version: "CR99.v01" } }
      expect(boundary.fedramp_statements.find_by!(rule_id: rule_id).rules_version).to eq("CR26.v33")
    end

    it "takes a KSI's tests one per line and its evidence rows, and clears them when every row goes" do
      sign_in_as(writer)
      path = fedramp_statement_authorization_boundary_path(boundary, kind: "ksi", rule_id: "KSI-CED-RAT")
      patch path, params: { fedramp_statement: { tests_text: "quarterly review\n\nLMS report\n", evidence_listed: "1",
                                                 evidence: [ { evidence_type: "Report", description: "LMS", location: "",
                                                               last_updated: "2026-11-01", text: "" } ] } }
      statement = boundary.fedramp_statements.find_by!(kind: "ksi")
      expect(statement.tests).to eq([ "quarterly review", "LMS report" ])
      expect(statement.evidence).to eq([ { "evidence_type" => "Report", "description" => "LMS", "last_updated" => "2026-11-01" } ])

      patch path, params: { fedramp_statement: { tests_text: "", evidence_listed: "1" } }
      expect(statement.reload).to have_attributes(tests: [], evidence: [])
    end

    it "refuses a rule that does not apply to the profile, saying why" do
      sign_in_as(writer)
      patch fedramp_statement_authorization_boundary_path(boundary, kind: "frr", rule_id: "FRC-CSF-BSL"),
            params: { fedramp_statement: { status: "Implemented" } }
      expect(flash[:error]).to include("FRC-CSF-BSL not saved", "does not apply to a 20x Program Class B provider")
      expect(boundary.fedramp_statements).to be_empty
    end

    it "refuses a reader without evidence.write" do
      sign_in_as(user_with({ "evidence.read" => true }))
      patch fedramp_statement_authorization_boundary_path(boundary, kind: "frr", rule_id: rule_id),
            params: { fedramp_statement: { status: "Implemented" } }
      expect(boundary.fedramp_statements).to be_empty
    end
  end

  describe "the FedRAMP switch" do
    before { sign_in_as(create(:user, :admin)) }

    it "shows the FedRAMP menu entry only once FedRAMP is on" do
      get authorization_boundary_path(boundary)
      expect(html.at_css("[data-boundary-action='fedramp']")["href"]).to eq(page_path)
      boundary.update!(fedramp_enabled: false)
      get authorization_boundary_path(boundary)
      expect(html.at_css("[data-boundary-action='fedramp']")).to be_nil
    end

    it "hides the triage page's FedRAMP card and evaluation column while it is off" do
      boundary.update!(fedramp_enabled: false)
      get triage_authorization_boundary_path(boundary)
      expect(html.at_css("[data-testid='triage-fedramp-reports']")).to be_nil
      expect(html.css("th").map(&:text)).not_to include("FedRAMP evaluation")

      boundary.update!(fedramp_enabled: true)
      get triage_authorization_boundary_path(boundary)
      expect(html.at_css("[data-testid='triage-fedramp-reports']")).to be_present
      expect(html.css("th").map(&:text)).to include("FedRAMP evaluation")
    end

    it "is saved from the edit form with the profile" do
      plain = create(:authorization_boundary)
      patch authorization_boundary_path(plain),
            params: { authorization_boundary: { fedramp_enabled: "true",
                                                fedramp_package: { certification_type: "Rev5", certification_path: "Agency",
                                                                   certification_class: "C" } } }
      expect(plain.reload).to be_fedramp_enabled
      expect(plain.fedramp_profile).to eq(%w[Rev5 Agency C])
    end

    it "refuses a profile FedRAMP does not offer" do
      plain = create(:authorization_boundary)
      patch authorization_boundary_path(plain),
            params: { authorization_boundary: { fedramp_package: { certification_type: "Rev5", certification_path: "Program",
                                                                   certification_class: "A" } } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(flash[:error]).to include("Class A is offered only as a 20x Program certification")

      patch authorization_boundary_path(plain),
            params: { authorization_boundary: { fedramp_package: { certification_type: "20x", certification_path: "Agency",
                                                                   certification_class: "B" } } }
      expect(flash[:error]).to include("The Agency path is offered only for Rev5")
    end
  end
end
