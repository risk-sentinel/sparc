# frozen_string_literal: true

# sparc-k26.1 — the FedRAMP rules release each FedRAMP record was saved under
# (FedrampRulesVersioned). Existing rows stay null: the release they were
# saved under was never recorded, and is not guessed.
#
# Idempotent (docs/dev/issue_rules.md, migration rules 1 and 5): each column
# is added only where it is missing, so a re-run after a partial failure
# completes the rest.
class AddRulesVersionToFedrampRecords < ActiveRecord::Migration[8.1]
  TABLES = %i[fedramp_statements fedramp_incidents fedramp_significant_changes
              fedramp_ongoing_reports fedramp_vulnerability_evaluations].freeze

  def up
    TABLES.each { |table| add_column table, :rules_version, :string unless column_exists?(table, :rules_version) }
  end

  def down
    TABLES.each { |table| remove_column table, :rules_version if column_exists?(table, :rules_version) }
  end
end
