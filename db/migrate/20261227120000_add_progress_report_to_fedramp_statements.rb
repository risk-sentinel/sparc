# frozen_string_literal: true

# sparc-8gw — what FedRAMP's VDR/VER migration Progress Report (Mini-SDR)
# needs of an answer beyond its status and explanation: the corrective action
# plan, the customer risk and compensations, and an explicit Not Applicable
# (FedrampStatement#progress_report). Existing answers get an empty one.
class AddProgressReportToFedrampStatements < ActiveRecord::Migration[8.1]
  def change
    add_column :fedramp_statements, :progress_report, :jsonb, default: {}, null: false
  end
end
