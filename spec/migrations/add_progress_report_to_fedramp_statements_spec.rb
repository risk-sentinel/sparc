# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261227120000_add_progress_report_to_fedramp_statements.rb")

# sparc-8gw — a FedRAMP answer gains progress_report: what the VDR/VER
# migration Progress Report (Mini-SDR) needs beyond the answer itself. An
# existing answer gets an empty one: nothing is filled in for it. DDL is
# transactional, so each example's changes roll back with it.
RSpec.describe AddProgressReportToFedrampStatements do
  subject(:migration) { described_class.new }

  before { allow(migration).to receive(:say) }

  def connection = ActiveRecord::Base.connection

  it "adds an empty progress_report to every answer, and fills in nothing for an existing one" do
    boundary = create(:authorization_boundary, :fedramp)
    migration.migrate(:down)
    expect(connection.column_exists?(:fedramp_statements, :progress_report)).to be(false)
    connection.execute(<<~SQL.squish)
      INSERT INTO fedramp_statements (authorization_boundary_id, kind, rule_id, status, tests, evidence, created_at, updated_at)
      VALUES (#{boundary.id}, 'frr', 'VDR-CSO-DET', 'Implemented', '[]', '[]', now(), now())
    SQL

    migration.migrate(:up)

    column = connection.columns(:fedramp_statements).find { |c| c.name == "progress_report" }
    expect(column).to have_attributes(type: :jsonb, null: false, default: "{}")
    expect(connection.select_value("SELECT progress_report::text FROM fedramp_statements WHERE rule_id = 'VDR-CSO-DET'")).to eq("{}")
  end

  # issue_rules.md migration rule 5: a re-run must not fail on the column.
  it "runs again without error once the column exists" do
    expect(connection.column_exists?(:fedramp_statements, :progress_report)).to be(true)
    expect { migration.migrate(:up) }.not_to raise_error
  end
end
