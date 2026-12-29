# frozen_string_literal: true

require "rails_helper"

# sparc-k26.1 — every FedRAMP record SPARC stores carries the FedRAMP
# Consolidated Rules release in force when it was saved (owner 2026-12-26:
# point-in-time context for review). SPARC sets it; a client never does.
RSpec.describe "FedrampRulesVersioned: the FedRAMP rules release on each record" do
  let(:boundary) { create(:authorization_boundary, :fedramp) }

  records = {
    "FedrampStatement" => ->(b) { b.fedramp_statements.new(kind: "frr", rule_id: "SDR-CSO-FRR", status: "Implemented") },
    "FedrampIncident" => ->(b) { b.fedramp_incidents.new(tracking_id: "INC-1") },
    "FedrampSignificantChange" => ->(b) { b.fedramp_significant_changes.new(change_type: "Routine", description: "Rotate keys") },
    "FedrampVulnerabilityEvaluation" => ->(b) { b.fedramp_vulnerability_evaluations.new(control_id: "CVE-2026-0001", pain_rating: 2) },
    "FedrampOngoingReport" => lambda { |b|
      doc = { "reportType" => "OCR" }
      b.fedramp_ongoing_reports.new(period_from: Date.new(2026, 10, 1), period_to: Date.new(2026, 12, 31), document: doc,
                                    sha256: Digest::SHA256.hexdigest(JSON.generate(doc)))
    }
  }.freeze

  # A field each record type lets a user change, and its new value.
  edits = {
    "FedrampStatement" => [ :implementation, "Recorded in the SDR." ],
    "FedrampIncident" => [ :coordinator, "On-call lead" ],
    "FedrampSignificantChange" => [ :description, "Rotate keys yearly" ],
    "FedrampVulnerabilityEvaluation" => [ :pain_rating, 1 ]
  }.freeze

  records.each do |model, build|
    describe model do
      it "stamps the FedRAMP rules release in force when the record is saved" do
        record = build.(boundary)
        record.save!
        expect(record.reload.rules_version).to eq(FedrampRules.version)
        expect(record.rules_version).to eq("CR26.v33")
      end

      it "takes no release from the caller, on create or on a later save" do
        record = build.(boundary)
        record.rules_version = "CR99.v01"
        record.save!
        expect(record.reload.rules_version).to eq("CR26.v33")

        record.rules_version = "CR99.v01"
        record.save
        expect(record.reload.rules_version).to eq("CR26.v33")
      end

      next unless edits.key?(model)

      it "moves to the release in force when the record changes under a later release, and not on a save that changes nothing" do
        record = build.(boundary)
        record.save!
        allow(FedrampRules).to receive(:version).and_return("CR26.v34")

        record.save!
        expect(record.reload.rules_version).to eq("CR26.v33")

        field, value = edits.fetch(model)
        record.update!(field => value)
        expect(record.reload.rules_version).to eq("CR26.v34")
      end
    end
  end
end
