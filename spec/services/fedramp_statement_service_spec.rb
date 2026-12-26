# frozen_string_literal: true

require "rails_helper"

# sparc-2ud — a re-vendored rules release can remove a rule, or stop applying
# one to the boundary's class, after the boundary has answered it. The answer
# is reported, read-only, never deleted, and never written into the Security
# Decision Record (which carries only what applies).
RSpec.describe FedrampStatementService do
  let(:boundary) { create(:authorization_boundary, :fedramp) } # 20x, Program, Class B
  let(:service) { described_class.new(boundary) }

  def answer(kind, rule_id, status: "Implemented")
    boundary.fedramp_statements.create!(kind: kind, rule_id: rule_id, status: status)
  end

  def class_a!
    boundary.update!(fedramp_package: boundary.fedramp_package.merge("certification_class" => "A"))
  end

  describe "#orphaned" do
    it "is empty when every answer is to a rule that applies" do
      answer("frr", "SDR-CSO-FRR")
      expect(service.orphaned("frr")).to eq([])
    end

    it "reports an answer to a rule FedRAMP's rules no longer have, as removed" do
      gone = answer("frr", "CDS-UTC-AAD")
      answer("frr", "SDR-CSO-FRR")

      orphans = service.orphaned("frr")

      expect(FedrampRules.raw_rule("CDS-UTC-AAD")).to be_nil
      expect(orphans.map(&:rule_id)).to eq([ "CDS-UTC-AAD" ])
      expect(orphans.first).to have_attributes(reason: :removed, statement: gone)
    end

    it "reports an answer to a rule that no longer applies to the boundary's class, as not applicable" do
      class_a!
      answer("frr", "VER-TFR-EVU") # CR26.v33 states it for Classes B–D only

      orphans = service.orphaned("frr")

      expect(FedrampRules.raw_rule("VER-TFR-EVU")).to be_present
      expect(orphans.map { |o| [ o.rule_id, o.reason ] }).to eq([ [ "VER-TFR-EVU", :not_applicable ] ])
    end

    it "leaves out a blank answer (no status and no text), which records nothing" do
      boundary.fedramp_statements.create!(kind: "frr", rule_id: "CDS-UTC-AAD")
      expect(service.orphaned("frr")).to eq([])
    end

    it "reports only removed rules while the certification profile is incomplete, since nothing applies yet" do
      boundary.update!(fedramp_package: {})
      answer("frr", "CDS-UTC-AAD")
      answer("frr", "SDR-CSO-FRR")

      expect(service.orphaned("frr").map { |o| [ o.rule_id, o.reason ] }).to eq([ [ "CDS-UTC-AAD", :removed ] ])
    end

    it "reports an answer to a KSI FedRAMP no longer publishes, as removed" do
      answer("ksi", "KSI-OLD-GONE")
      answer("ksi", "KSI-CED-RAT")

      expect(service.orphaned("ksi").map { |o| [ o.rule_id, o.reason ] }).to eq([ [ "KSI-OLD-GONE", :removed ] ])
    end

    it "changes nothing it reports" do
      answer("frr", "CDS-UTC-AAD")
      expect { service.orphaned("frr") }.not_to change(FedrampStatement, :count)
    end

    it "lists orphans by rule id" do
      answer("frr", "FRC-CLA-MFR")
      answer("frr", "CDS-UTC-AAD")
      expect(service.orphaned("frr").map(&:rule_id)).to eq(%w[CDS-UTC-AAD FRC-CLA-MFR])
    end
  end
end
