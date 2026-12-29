# frozen_string_literal: true

# sparc-8gw — answers every VDR/VER migration rule that applies to the
# boundary's profile, so its Progress Report (Mini-SDR) can be filed. Returns
# the rule ids answered.
module FedrampProgressReportHelpers
  def answer_vdr_rules(boundary, status: "Implemented")
    ids = boundary.fedramp_applicable_rules.map(&:id) & FedrampVdrMigrationSchema.rule_ids
    ids.each do |id|
      boundary.fedramp_statements.create!(kind: "frr", rule_id: id, status: status, implementation: "How #{id} is met.")
    end
    ids
  end
end

RSpec.configure { |config| config.include FedrampProgressReportHelpers }
