# frozen_string_literal: true

require "rails_helper"

# sparc-jux — the Rev 4 catalog seed, re-vendored from oscal-content v1.6.0.
# NIST gave the catalog a new document uuid in that release, and the import
# renames the catalog to NIST's full title, so a lookup by the old uuid or by
# "NIST SP 800-53 Rev 4" alone would create a second Rev 4 catalog on an
# install seeded before. The seed finds it by either uuid.
RSpec.describe "db/seeds/nist_rev4_catalog.rb" do
  let(:seed_path) { Rails.root.join("db/seeds/nist_rev4_catalog.rb") }
  let(:rev4_uuids) { NistOscalContent::REV4_CATALOG_UUIDS }
  let(:rev4_catalogs) do
    ControlCatalog.where(oscal_uuid: rev4_uuids)
                  .or(ControlCatalog.where("metadata_extra->>'catalog_uuid' IN (?)", rev4_uuids))
  end

  before { allow($stdout).to receive(:puts) }

  it "seeds exactly one published Rev 4 catalog, as NIST published it, on a fresh install", :aggregate_failures do
    load seed_path

    expect(rev4_catalogs.count).to eq(1)
    catalog = rev4_catalogs.first
    expect(catalog.oscal_uuid).to eq(NistOscalContent::REV4_V1_6_0_UUID)
    expect(catalog.oscal_version).to eq("1.0.0")
    expect(catalog).to be_published_lifecycle
    expect(catalog.catalog_controls.count).to be > 900
  end

  it "updates an install seeded before v1.6.0 in place, and a second run changes nothing", :aggregate_failures do
    legacy = create(:control_catalog,
                    name: "NIST Special Publication 800-53 Revision 4: Security and Privacy Controls for Federal Information Systems and Organizations",
                    oscal_uuid: NistOscalContent::REV4_LEGACY_UUID, oscal_version: "1.1.1",
                    metadata_extra: { "catalog_uuid" => NistOscalContent::REV4_LEGACY_UUID })

    load seed_path
    expect(ControlCatalog.count).to eq(1)
    expect(legacy.reload.oscal_uuid).to eq(NistOscalContent::REV4_V1_6_0_UUID)
    expect(legacy.oscal_version).to eq("1.0.0")
    controls = legacy.catalog_controls.count

    load seed_path
    expect(ControlCatalog.count).to eq(1)
    expect(rev4_catalogs.pluck(:id)).to eq([ legacy.id ])
    expect(legacy.reload.catalog_controls.count).to eq(controls)
  end

  it "is the section db/seeds.rb runs, at a version that re-runs it on existing installs" do
    seeds = Rails.root.join("db/seeds.rb").read

    expect(seeds).to match(/run_section\("nist_rev4_catalog"\) do\s+load Rails\.root\.join\("db\/seeds\/nist_rev4_catalog\.rb"\)/)
    expect(Gem::Version.new(SeedRunner::CURRENT_VERSIONS.fetch("nist_rev4_catalog"))).to be > Gem::Version.new("3.1.0")
  end
end
