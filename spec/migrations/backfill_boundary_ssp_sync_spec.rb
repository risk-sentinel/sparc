# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261202120000_backfill_boundary_ssp_sync.rb")

# #1412 — existing installs: fill each side's blanks from the other, leave a
# disagreement on both sides for a person, never write a published SSP.
RSpec.describe BackfillBoundarySspSync do
  subject(:migration) { described_class.new }

  before { allow(migration).to receive(:say) }

  around do |example|
    DeferredDataMigration.executing!
    example.run
  ensure
    DeferredDataMigration.idle!
  end

  let(:boundary) { create(:authorization_boundary) }
  let!(:ssp)     { create(:ssp_document, authorization_boundary: boundary) }

  # The state the past left behind: values on one side only, written without
  # the mirror (update_columns), as every save before this release was.
  before do
    ssp.update_columns(security_objective_confidentiality: "fips-199-high",
                       security_objective_integrity: "fips-199-high",
                       system_name_short: "ACME")
    boundary.update_columns(security_objective_integrity: "fips-199-low",
                            security_objective_availability: "fips-199-moderate")
  end

  it "fills each side's blanks and leaves the disagreement on both" do
    migration.up

    boundary.reload
    ssp.reload
    expect(boundary.security_objective_confidentiality).to eq("fips-199-high")
    expect(boundary.boundary_metadata["short_name"]).to eq("ACME")
    expect(ssp.security_objective_availability).to eq("fips-199-moderate")
    expect(boundary.security_objective_integrity).to eq("fips-199-low")
    expect(ssp.security_objective_integrity).to eq("fips-199-high")
  end

  it "is idempotent" do
    migration.up
    before_second = [ boundary.reload.attributes, ssp.reload.attributes.except("updated_at") ]
    migration.up
    expect([ boundary.reload.attributes, ssp.reload.attributes.except("updated_at") ]).to eq(before_second)
  end

  it "never writes a published SSP" do
    ssp.update_columns(lifecycle_status: "published")
    migration.up
    expect(ssp.reload.security_objective_availability).to be_nil
    expect(boundary.reload.security_objective_confidentiality).to be_nil
  end
end
