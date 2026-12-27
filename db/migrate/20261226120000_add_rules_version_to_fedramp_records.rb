# frozen_string_literal: true

# sparc-k26.1 — the FedRAMP rules release each FedRAMP record was saved under
# (FedrampRulesVersioned). Existing rows stay null: the release they were
# saved under was never recorded, and is not guessed.
class AddRulesVersionToFedrampRecords < ActiveRecord::Migration[8.1]
  TABLES = %i[fedramp_statements fedramp_incidents fedramp_significant_changes
              fedramp_ongoing_reports fedramp_vulnerability_evaluations].freeze

  def change
    TABLES.each { |table| add_column table, :rules_version, :string }
  end
end
