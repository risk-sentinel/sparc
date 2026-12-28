# frozen_string_literal: true

# sparc-8gw — what FedRAMP's VDR/VER migration Progress Report (Mini-SDR)
# needs of an answer beyond its status and explanation: the corrective action
# plan, the customer risk and compensations, and an explicit Not Applicable
# (FedrampStatement#progress_report). Existing answers get an empty one.
#
# Idempotent (docs/dev/issue_rules.md, migration rules 1, 2 and 5): added
# only where missing, with a default, so existing rows need no backfill.
class AddProgressReportToFedrampStatements < ActiveRecord::Migration[8.1]
  def up
    return if column_exists?(:fedramp_statements, :progress_report)

    add_column :fedramp_statements, :progress_report, :jsonb, default: {}, null: false
  end

  def down
    remove_column :fedramp_statements, :progress_report if column_exists?(:fedramp_statements, :progress_report)
  end
end
