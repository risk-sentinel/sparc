# frozen_string_literal: true

require "rails_helper"

# sparc-8gw — what a VDR/VER rule's answer adds for FedRAMP's migration
# Progress Report (Mini-SDR): the corrective action plan, the customer risk
# and compensations, and an explicit Not Applicable. Values are checked
# against the vendored format; whether the set is complete enough to file is
# the report's question (FedrampVdrProgressReportService#gaps), not a save
# error, so an answer can be filled in over time.
RSpec.describe FedrampStatement, "#progress_report" do
  let(:boundary) { create(:authorization_boundary, :fedramp) } # 20x Program Class B
  let(:statement) { boundary.fedramp_statements.new(kind: "frr", rule_id: "VDR-CSO-DFR", status: "Partially Implemented") }

  def errors_for(**report)
    statement[:progress_report] = {} # each example's values alone, not merged with the last
    statement.progress_report = report
    statement.validate
    statement.errors[:progress_report]
  end

  it "keeps what it is given, merging: a key sent blank is removed and a key not sent is kept" do
    statement.progress_report = { cap_status: "Planned", cap_target_date: "2027-01-31", customer_risk: " Low. " }
    statement.progress_report = { "customer_risk" => "", "cap_confidence" => "80" }
    expect(statement.progress_report).to eq("cap_status" => "Planned", "cap_target_date" => "2027-01-31", "cap_confidence" => 80)
  end

  it "drops a key the format does not have" do
    statement.progress_report = { cap_status: "Planned", owner: "x" }
    expect(statement.progress_report).to eq("cap_status" => "Planned")
  end

  it "keeps Not Applicable only when it is set, and reads it" do
    statement.status = nil
    statement.progress_report = { not_applicable: "1" }
    expect(statement.progress_report).to eq("not_applicable" => true)
    expect(statement).to be_progress_not_applicable
    statement.progress_report = { not_applicable: "0" }
    expect(statement.progress_report).to eq({})
    expect(statement).not_to be_progress_not_applicable
  end

  it "keeps a confidence that is not a number as given, and refuses it" do
    expect(errors_for(cap_confidence: "high")).to eq([ "confidence must be a number from 0 to 100" ])
    expect(errors_for(cap_confidence: "101")).to eq([ "confidence must be a number from 0 to 100" ])
    expect(errors_for(cap_confidence: "62.5")).to eq([])
    expect(statement.progress_report["cap_confidence"]).to eq(62.5)
  end

  it "takes the plan statuses FedRAMP's format has, and dates in the form YYYY-MM-DD" do
    expect(errors_for(cap_status: "Someday")).to eq([ "plan status must be one of: Planned, In Progress, Pending Plan, Completed, Not Applicable" ])
    expect(errors_for(cap_status: "Completed", cap_completed_date: "12/20/2026")).to eq([ "completed date must be a date in the form YYYY-MM-DD" ])
    expect(errors_for(cap_status: "Planned", cap_target_date: "2027-02-30")).to eq([ "target date must be a date in the form YYYY-MM-DD" ])
    expect(errors_for(cap_status: "Completed", cap_completed_date: "2026-12-20", cap_explanation: "Done.")).to eq([])
  end

  it "limits each text to the answer's length" do
    expect(errors_for(customer_risk: "x" * (described_class::MAX_TEXT + 1))).to eq([ "customer risk is too long (at most 20000 characters)" ])
  end

  it "is recorded only for the 37 VDR/VER migration rules" do
    other = boundary.fedramp_statements.new(kind: "frr", rule_id: "SDR-CSO-FRR", progress_report: { cap_status: "Planned" })
    ksi = boundary.fedramp_statements.new(kind: "ksi", rule_id: "KSI-CED-RAT", progress_report: { cap_status: "Planned" })
    [ other, ksi ].each do |s|
      expect(s).not_to be_valid
      expect(s.errors[:progress_report]).to eq([ "is recorded only for the VDR/VER migration rules" ])
    end
    expect(boundary.fedramp_statements.new(kind: "frr", rule_id: "SDR-CSO-FRR")).to be_valid
  end

  it "refuses Not Applicable beside an implementation status" do
    expect(errors_for(not_applicable: true)).to eq([ "a rule that is Not Applicable has no implementation status; clear the status" ])
  end

  # FedRAMP's 14 rules that can never be Not Applicable, and the rule the
  # profile's framework makes mandatory (VDR-TFR-MVX for 20x).
  it "refuses Not Applicable for a rule FedRAMP makes mandatory, and takes it for another" do
    %w[VDR-CSO-DET VER-TFR-MAV VDR-TFR-MVX].each do |rule_id|
      s = boundary.fedramp_statements.new(kind: "frr", rule_id: rule_id, progress_report: { not_applicable: true })
      expect(s).not_to be_valid
      expect(s.errors[:progress_report]).to eq([ "#{rule_id} can never be Not Applicable (FedRAMP's Mini-SDR)" ])
    end
    s = boundary.fedramp_statements.new(kind: "frr", rule_id: "VDR-CSO-DFR", implementation: "No agency data.", progress_report: { not_applicable: true })
    expect(s).to be_valid
  end

  it "takes Not Applicable for VDR-TFR-MVF on Rev5 Class B, which FedRAMP does not make mandatory there, and refuses it on Class C" do
    boundary.update!(fedramp_package: { certification_type: "Rev5", certification_path: "Agency", certification_class: "B" })
    na = ->(b) { described_class.new(authorization_boundary: b, kind: "frr", rule_id: "VDR-TFR-MVF", progress_report: { not_applicable: true }) }
    expect(na.(boundary.reload)).to be_valid
    boundary.update!(fedramp_package: { certification_class: "C" })
    expect(na.(boundary.reload)).not_to be_valid
  end

  # Gate 17: the callbacks a progress_report change triggers.
  it "stamps the release in force on a change, and does not count up the SDR version, which carries none of it" do
    statement.save!
    version = boundary.reload.fedramp_sdr_version
    allow(FedrampRules).to receive(:version).and_return("CR26.v34")
    statement.update!(progress_report: { cap_status: "Pending Plan", cap_status_explanation: "Scoping." })
    expect(statement.reload.rules_version).to eq("CR26.v34")
    expect(boundary.reload.fedramp_sdr_version).to eq(version)
  end
end
