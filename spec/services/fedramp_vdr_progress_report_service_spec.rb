# frozen_string_literal: true

require "rails_helper"
require "csv"

# sparc-8gw — FedRAMP's VDR/VER migration Progress Report (Mini-SDR, format
# 0.2.0; NTC-0017), written from the boundary's answers to the 37 VDR/VER
# rules and validated against the vendored schema. An incomplete set is
# refused with what is missing; nothing is defaulted (owner decisions
# 2026-12-26).
RSpec.describe FedrampVdrProgressReportService do
  let(:as_of) { Date.new(2026, 12, 27) }
  let(:profile) { { certification_type: "20x", certification_path: "Program", certification_class: "B" } }
  let(:boundary) do
    create(:authorization_boundary, :fedramp_overview_ready).tap { |b| b.update!(fedramp_package: profile) }.reload
  end
  let(:service) { described_class.new(boundary.reload, as_of: as_of) }
  let(:ids) { FedrampVdrMigrationSchema.rule_ids }

  # Every rule that applies answered Implemented, with an explanation.
  def answer_all = answer_vdr_rules(boundary)

  def answer(id, **attributes)
    statement = boundary.fedramp_statements.find_or_initialize_by(kind: "frr", rule_id: id)
    statement.update!(**attributes)
    statement
  end

  def responses = described_class.new(boundary.reload, as_of: as_of).call["responses"]
  def gaps = described_class.new(boundary.reload, as_of: as_of).gaps

  it "builds a Mini-SDR for a boundary that validates against implementation-status 0.2.0" do
    answer_all
    doc = service.call
    expect(doc["metadata"]).to eq("schemaVersion" => "0.2.0", "rulesVersion" => "CR26.v33",
                                  "providerName" => "Example Provider", "offeringName" => "Example Cloud",
                                  "framework" => "20x", "class" => "B", "asOfDate" => "2026-12-27",
                                  "fedrampId" => "FR2400000001")
    expect(doc["responses"].keys).to eq(ids)
    expect(doc["responses"]["VDR-CSO-DET"]).to eq("status" => "Fully Implemented", "explanation" => "How VDR-CSO-DET is met.")
    expect(FedrampVdrMigrationSchema.errors(doc)).to eq([])
  end

  # The other framework's rule does not apply, and FedRAMP's schema requires
  # it to be Not Applicable; SPARC says so in FedRAMP's own terms.
  it "writes the other framework's rule as Not Applicable, citing FedRAMP's scoping" do
    answer_all
    sentence = "VDR-TFR-MVF applies only to Rev5 offerings (FedRAMP Consolidated Rules CR26.v33)."
    expect(service.call["responses"]["VDR-TFR-MVF"]).to eq(
      "status" => "Not Applicable", "explanation" => sentence,
      "correctiveActionPlan" => { "capStatus" => "Not Applicable", "capStatusExplanation" => sentence }
    )
  end

  {
    "20x Class C" => [ { certification_type: "20x", certification_path: "Program", certification_class: "C" }, "VDR-TFR-MVF", "Rev5" ],
    "Rev5 Class B" => [ { certification_type: "Rev5", certification_path: "Agency", certification_class: "B" }, "VDR-TFR-MVX", "20x" ],
    "Rev5 Class C" => [ { certification_type: "Rev5", certification_path: "Agency", certification_class: "C" }, "VDR-TFR-MVX", "20x" ],
    "Rev5 Class D" => [ { certification_type: "Rev5", certification_path: "Agency", certification_class: "D" }, "VDR-TFR-MVX", "20x" ]
  }.each do |name, (package, forced, other)|
    context "for #{name}" do
      let(:profile) { package }

      it "answers the 36 rules that apply, writes #{forced} as Not Applicable, and validates" do
        expect(answer_all.size).to eq(36)
        doc = service.call
        expect(doc["metadata"]).to include("framework" => package[:certification_type], "class" => package[:certification_class])
        expect(doc["responses"][forced]["explanation"]).to start_with("#{forced} applies only to #{other} offerings")
        expect(doc["responses"].values.count { |r| r["status"] == "Fully Implemented" }).to eq(36)
        expect(FedrampVdrMigrationSchema.errors(doc)).to eq([])
      end
    end
  end

  it "maps each SPARC status to FedRAMP's, one for one" do
    expect(described_class::STATUS.keys).to match_array(FedrampStatement.statuses)
    expect(described_class::STATUS.values).to eq([ "Fully Implemented", "Partially Implemented", "Not Implemented" ])
  end

  it "carries each corrective action plan, the risks and compensations, and the provider's own Not Applicable" do
    answer_all
    answer("VDR-CSO-DFR", status: nil, implementation: "No agency data is stored.",
                          progress_report: { not_applicable: true, cap_status_explanation: "Not applicable to this offering." })
    answer("VER-EVA-ELX", status: "Partially Implemented",
                          progress_report: { cap_status: "In Progress", cap_status_explanation: "Tooling rollout.",
                                             cap_target_date: "2027-02-01", cap_explanation: "Scanner in two regions of three.",
                                             cap_confidence: "75", customer_risk: "Low.", provider_compensation: "Manual review.",
                                             agency_compensation: "None needed." })
    answer("VER-RPT-HLO", status: "Not Implemented",
                          progress_report: { cap_status: "Pending Plan", cap_status_explanation: "Awaiting FedRAMP guidance.",
                                             customer_risk: "None.", provider_compensation: "Quarterly summary.",
                                             agency_compensation: "None." })
    answer("VER-TFR-MRH", progress_report: { cap_status: "Completed", cap_status_explanation: "Shipped.",
                                             cap_completed_date: "2026-12-01", cap_explanation: "Monthly history export." })
    doc = described_class.new(boundary.reload, as_of: as_of).call
    expect(doc["responses"]["VDR-CSO-DFR"]).to eq(
      "status" => "Not Applicable", "explanation" => "No agency data is stored.",
      "correctiveActionPlan" => { "capStatus" => "Not Applicable", "capStatusExplanation" => "Not applicable to this offering." }
    )
    expect(doc["responses"]["VER-EVA-ELX"]).to eq(
      "status" => "Partially Implemented", "explanation" => "How VER-EVA-ELX is met.",
      "correctiveActionPlan" => { "capStatus" => "In Progress", "capStatusExplanation" => "Tooling rollout.",
                                  "capTargetDate" => "2027-02-01", "capExplanation" => "Scanner in two regions of three.",
                                  "capConfidence" => 75 },
      "customerRisk" => "Low.", "providerCompensation" => "Manual review.", "agencyCompensation" => "None needed."
    )
    expect(doc["responses"]["VER-RPT-HLO"]["correctiveActionPlan"]).to eq("capStatus" => "Pending Plan",
                                                                         "capStatusExplanation" => "Awaiting FedRAMP guidance.")
    expect(doc["responses"]["VER-TFR-MRH"]).to include("status" => "Fully Implemented",
                                                       "correctiveActionPlan" => { "capStatus" => "Completed",
                                                                                   "capStatusExplanation" => "Shipped.",
                                                                                   "capCompletedDate" => "2026-12-01",
                                                                                   "capExplanation" => "Monthly history export." })
    expect(FedrampVdrMigrationSchema.errors(doc)).to eq([])
  end

  # A plan that moved on keeps its earlier fields in SPARC; the report writes
  # only those FedRAMP's format takes for the plan's status.
  it "writes only the plan fields its status takes" do
    answer_all
    answer("VER-TFR-MRH", progress_report: { cap_status: "Completed", cap_status_explanation: "Shipped.",
                                             cap_completed_date: "2026-12-01", cap_explanation: "Done.",
                                             cap_target_date: "2026-11-30", cap_confidence: 90 })
    expect(responses["VER-TFR-MRH"]["correctiveActionPlan"].keys)
      .to eq(%w[capStatus capStatusExplanation capCompletedDate capExplanation])
  end

  describe "#gaps" do
    it "is empty when the report can be filed" do
      answer_all
      expect(gaps).to eq([])
    end

    it "names each rule not answered, and an answer with no explanation, never defaulting either" do
      answered = answer_all
      boundary.fedramp_statements.find_by!(rule_id: "VDR-CSO-RES").destroy!
      answer("VDR-CSO-AKE", implementation: "")
      answer("VDR-CSO-SIR", status: nil)
      expect(gaps).to eq([
        "2 VDR/VER rules not answered: VDR-CSO-RES, VDR-CSO-SIR",
        "1 VDR/VER rule with no explanation (the answer's implementation text): VDR-CSO-AKE"
      ])
      expect { described_class.new(boundary.reload, as_of: as_of).call }
        .to raise_error(described_class::Incomplete) { |e| expect(e.gaps).to eq(gaps) }
      expect(answered.size).to eq(36)
    end

    it "names the plans, risks and compensations FedRAMP requires and that are missing" do
      answer_all
      answer("VER-EVA-ELX", status: "Partially Implemented")
      answer("VER-EVA-EIR", status: "Not Implemented", progress_report: { cap_status: "Planned", customer_risk: "Low." })
      answer("VDR-CSO-DFR", status: nil, implementation: "No agency data.", progress_report: { not_applicable: true })
      answer("VER-TFR-MRH", progress_report: { cap_status: "Completed", cap_status_explanation: "Shipped." })
      expect(gaps).to eq([
        "1 rule Partially or Not Implemented with no corrective action plan: VER-EVA-ELX",
        "2 corrective action plans with no status explanation: VDR-CSO-DFR, VER-EVA-EIR",
        "1 Planned or In Progress plan missing its target date, explanation or confidence: VER-EVA-EIR",
        "1 Completed plan missing its completed date or explanation: VER-TFR-MRH",
        "2 rules Partially or Not Implemented missing the customer risk, provider compensation or agency " \
        "compensation: VER-EVA-ELX, VER-EVA-EIR"
      ])
    end

    it "names a plan whose status FedRAMP's format does not allow for the rule's status" do
      answer_all
      answer("VER-TFR-MRH", progress_report: { cap_status: "Planned", cap_status_explanation: "x", cap_target_date: "2027-01-01",
                                               cap_explanation: "x", cap_confidence: 50 })
      answer("VDR-CSO-DFR", status: nil, implementation: "No agency data.",
                            progress_report: { not_applicable: true, cap_status: "Planned", cap_status_explanation: "x" })
      answer("VER-EVA-ELX", status: "Not Implemented",
                            progress_report: { cap_status: "Not Applicable", cap_status_explanation: "x", customer_risk: "x",
                                               provider_compensation: "x", agency_compensation: "x" })
      expect(gaps).to eq([
        "1 rule Fully Implemented with a plan that is not Completed: VER-TFR-MRH",
        "1 rule Not Applicable with a plan that is not Not Applicable: VDR-CSO-DFR",
        "1 rule FedRAMP makes mandatory with a plan that is Not Applicable: VER-EVA-ELX"
      ])
    end

    # A rule FedRAMP makes mandatory for one class may have been answered Not
    # Applicable under another (VDR-TFR-MVF on Rev5 Class B, then Class C).
    it "names an answer Not Applicable for a rule the profile now makes mandatory" do
      boundary.update!(fedramp_package: { certification_type: "Rev5", certification_path: "Agency", certification_class: "B" })
      answer_all
      answer("VDR-TFR-MVF", status: nil, progress_report: { not_applicable: true, cap_status_explanation: "Class B." })
      boundary.update!(fedramp_package: { certification_class: "C" })
      expect(gaps).to eq([ "1 rule FedRAMP makes mandatory recorded as Not Applicable: VDR-TFR-MVF" ])
    end

    it "asks for the profile, a class FedRAMP's report takes, and the provider's names and FedRAMP ID" do
      boundary.update!(fedramp_package: { certification_class: "" })
      expect(gaps).to eq([ "Set the FedRAMP certification type, path and class" ])

      boundary.update!(fedramp_package: { certification_class: "A" })
      expect(gaps).to eq([ "FedRAMP's Progress Report takes Rev5 Classes B, C and D and 20x Classes B and C; " \
                           "this boundary is 20x Class A" ])

      boundary.update!(fedramp_package: { certification_class: "B", provider_name: "", package_id: "" })
      answer_all
      expect(gaps).to eq([ "Record the boundary's FedRAMP provider name and FedRAMP ID (its FedRAMP section)" ])
    end

    it "refuses a rules release FedRAMP's format does not accept" do
      answer_all
      allow(FedrampRules).to receive(:version).and_return("CR26.v35")
      expect(gaps).to eq([ "FedRAMP's Progress Report format 0.2.0 does not accept the rules release SPARC reads, " \
                           "CR26.v35 (it accepts 2026.11.02.01, CR26.v33, CR26.v34)" ])
    end
  end

  it "raises InvalidReport, never returning the report, when its own output fails the schema" do
    answer_all
    allow(FedrampVdrMigrationSchema).to receive(:errors).and_return([ { pointer: "/metadata", message: "bad" } ])
    expect { service.call }.to raise_error(FedrampVulnerabilityReportService::InvalidReport)
  end

  # sparc-k26.1 — answers given under another release are listed to review,
  # and never stop the report.
  it "lists the answers to review, and still writes the report" do
    answer_all
    boundary.fedramp_statements.where(rule_id: "VDR-CSO-DET").update_all(rules_version: "CR26.v32")
    boundary.fedramp_statements.where(rule_id: "VER-TFR-NRI").update_all(rules_version: nil)
    fresh = described_class.new(boundary.reload, as_of: as_of)
    expect(fresh.to_review).to eq([ "1 answer given under another release (CR26.v32): VDR-CSO-DET",
                                    "1 answer with no release recorded: VER-TFR-NRI" ])
    expect(fresh.gaps).to eq([])
    expect(FedrampVdrMigrationSchema.errors(fresh.call)).to eq([])
  end

  describe "#csv" do
    it "writes FedRAMP's 22 columns, one row per rule in FedRAMP's order, that read back to the JSON's responses" do
      answer_all
      answer("VER-EVA-ELX", status: "Partially Implemented",
                            progress_report: { cap_status: "In Progress", cap_status_explanation: "Rollout, \"phase 2\".",
                                               cap_target_date: "2027-02-01", cap_explanation: "Two of three\nregions.",
                                               cap_confidence: 62.5, customer_risk: "Low.", provider_compensation: "Manual.",
                                               agency_compensation: "None." })
      fresh = described_class.new(boundary.reload, as_of: as_of)
      json = fresh.call
      rows = CSV.parse(fresh.csv, headers: true)
      expect(rows.headers).to eq(FedrampVdrMigrationSchema.csv_columns)
      expect(rows.map { |r| r["ruleId"] }).to eq(ids)
      expect(rows.map { |r| r.to_h.slice(*json["metadata"].keys) }.uniq).to eq([ json["metadata"] ])

      cap_keys = %w[capStatus capStatusExplanation capTargetDate capExplanation capConfidence capCompletedDate]
      read_back = rows.to_h do |r|
        cap = r.to_h.slice(*cap_keys).compact_blank
        cap["capConfidence"] = Float(cap["capConfidence"]) if cap["capConfidence"]
        response = r.to_h.slice("status", "explanation", "customerRisk", "providerCompensation", "agencyCompensation").compact_blank
        response["correctiveActionPlan"] = cap if cap.any?
        [ r["ruleId"], response ]
      end
      expect(read_back).to eq(json["responses"])
    end

    it "refuses an incomplete set the same way as the JSON" do
      expect { service.csv }.to raise_error(described_class::Incomplete)
    end
  end
end
