# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261226120000_add_rules_version_to_fedramp_records.rb")

# sparc-k26.1 — the five FedRAMP record tables gain rules_version. A record
# saved before this release was recorded under no known release: it stays
# null ("release not recorded"), never backfilled or guessed. DDL is
# transactional, so each example's changes roll back with it.
RSpec.describe AddRulesVersionToFedrampRecords do
  subject(:migration) { described_class.new }

  before { allow(migration).to receive(:say) }

  def connection = ActiveRecord::Base.connection

  it "adds a nullable rules_version to each FedRAMP record table, and leaves existing rows without one" do
    boundary = create(:authorization_boundary, :fedramp)
    migration.migrate(:down)
    described_class::TABLES.each { |t| expect(connection.column_exists?(t, :rules_version)).to be(false), t.to_s }
    connection.execute(<<~SQL.squish)
      INSERT INTO fedramp_statements (authorization_boundary_id, kind, rule_id, status, tests, evidence, created_at, updated_at)
      VALUES (#{boundary.id}, 'frr', 'SDR-CSO-FRR', 'Implemented', '[]', '[]', now(), now())
    SQL

    migration.migrate(:up)

    expect(described_class::TABLES).to eq(%i[fedramp_statements fedramp_incidents fedramp_significant_changes
                                             fedramp_ongoing_reports fedramp_vulnerability_evaluations])
    described_class::TABLES.each do |t|
      column = connection.columns(t).find { |c| c.name == "rules_version" }
      expect(column).to have_attributes(type: :string, null: true, default: nil), t.to_s
    end
    expect(connection.select_value("SELECT rules_version FROM fedramp_statements WHERE rule_id = 'SDR-CSO-FRR'")).to be_nil
  end

  # issue_rules.md migration rule 5: a re-run after a partial failure.
  it "completes a partial run, and runs again without error" do
    migration.migrate(:down)
    connection.add_column :fedramp_incidents, :rules_version, :string

    expect { migration.migrate(:up) }.not_to raise_error
    described_class::TABLES.each { |t| expect(connection.column_exists?(t, :rules_version)).to be(true), t.to_s }
    expect { migration.migrate(:up) }.not_to raise_error
  end
end
