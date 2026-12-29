# frozen_string_literal: true

require "rails_helper"
require "csv"
require "digest"

# sparc-8gw — FedRAMP's VDR/VER migration Progress Report (Mini-SDR) format is
# vendored verbatim from FedRAMP/vdr-migration, with its provenance in a
# sidecar. These examples keep the files, the sidecar and what SPARC reads
# from them in agreement: a hand edit, a partial re-vendor or a stale sidecar
# fails here.
RSpec.describe "vendored FedRAMP VDR/VER migration format (Mini-SDR)" do
  let(:dir) { Rails.root.join("lib/data/fedramp/vdr-migration") }
  let(:provenance) { JSON.parse(dir.join("implementation-status.provenance.json").read) }
  let(:schema) { FedrampVdrMigrationSchema }

  it "pins every file in the directory, byte for byte" do
    on_disk = Dir[dir.join("*")].map { |p| File.basename(p) } - [ "implementation-status.provenance.json" ]
    expect(on_disk).to match_array(provenance["files"].keys)
    provenance["files"].each do |file, pin|
      bytes = dir.join(file).binread
      expect([ file, Digest::SHA256.hexdigest(bytes), bytes.bytesize ]).to eq([ file, pin["sha256"], pin["bytes"] ])
    end
  end

  it "records the schema it vendors: its id, format version and the rules releases it accepts" do
    expect(schema.document["$id"]).to eq(provenance["schema_id"])
    expect(schema.schema_version).to eq("0.2.0")
    expect(schema.schema_version).to eq(provenance["schema_version"])
    expect(schema.rules_versions).to eq(provenance["rules_versions_accepted"])
    expect(schema.rules_versions).to include(FedrampRules.version)
  end

  it "refuses a schema whose bytes differ from the pin" do
    allow(File).to receive(:binread).and_call_original
    allow(File).to receive(:binread).with(dir.join("implementation-status.schema.json")).and_return("{}")
    schema.reset!
    expect { schema.document }.to raise_error(FedrampVdrMigrationSchema::Error, /does not match the pinned/)
  ensure
    schema.reset!
  end

  it "refuses a schema the sidecar does not pin" do
    allow(File).to receive(:read).and_call_original
    allow(File).to receive(:read).with(dir.join("implementation-status.provenance.json")).and_return('{"files": {}}')
    schema.reset!
    expect { schema.document }.to raise_error(
      FedrampVdrMigrationSchema::Error,
      "implementation-status.schema.json has no pin in implementation-status.provenance.json"
    )
  ensure
    schema.reset!
  end

  it "reads the 37 rules, in FedRAMP's order, every one of them in the vendored FedRAMP rules" do
    expect(schema.rule_ids.size).to eq(37)
    expect(schema.rule_ids.first(3)).to eq(%w[VDR-CSO-DET VDR-CSO-RES VDR-CSO-FAV])
    expect(schema.rule_ids.last).to eq("VER-TFR-NRI")
    expect(schema.rule_ids.reject { |id| FedrampRules.raw_rule(id) }).to eq([])
  end

  it "reads the 14 rules that can never be Not Applicable" do
    expect(schema.mandatory_rule_ids).to eq(%w[VDR-CSO-DET VDR-CSO-RES VDR-CSO-FAV VDR-TFR-NMV VER-EVA-ELX VER-EVA-EIR
                                               VER-EVA-EPA VER-EVA-AIA VER-RPT-PER VER-RPT-VDT VER-RPT-AVI VER-RPT-NID
                                               VER-TFR-MHR VER-TFR-MAV])
  end

  # The schema's top-level conditions: each framework's own rule, and the
  # other framework's rule that must be Not Applicable.
  {
    %w[Rev5 B] => [ %w[], %w[VDR-TFR-MVX] ],
    %w[Rev5 C] => [ %w[VDR-TFR-MVF], %w[VDR-TFR-MVX] ],
    %w[Rev5 D] => [ %w[VDR-TFR-MVF], %w[VDR-TFR-MVX] ],
    %w[20x B] => [ %w[VDR-TFR-MVX], %w[VDR-TFR-MVF] ],
    %w[20x C] => [ %w[VDR-TFR-MVX], %w[VDR-TFR-MVF] ]
  }.each do |(framework, klass), (mandatory, forced)|
    it "for #{framework} Class #{klass}, makes #{mandatory.presence || 'no other rule'} mandatory and forces #{forced} Not Applicable" do
      expect(schema.profile_mandatory_rule_ids(framework, klass)).to eq(mandatory)
      expect(schema.forced_not_applicable_rule_ids(framework, klass)).to eq(forced)
    end
  end

  it "offers Classes B, C and D for Rev5, and B and C for 20x" do
    expect(schema.frameworks).to eq(%w[Rev5 20x])
    expect(schema.classes("Rev5")).to eq(%w[B C D])
    expect(schema.classes("20x")).to eq(%w[B C])
  end

  it "reads the statuses and corrective action plan statuses" do
    expect(schema.statuses).to eq([ "Fully Implemented", "Partially Implemented", "Not Implemented", "Not Applicable" ])
    expect(schema.cap_statuses).to eq([ "Planned", "In Progress", "Pending Plan", "Completed", "Not Applicable" ])
  end

  it "reads the CSV's 22 columns, in the CSV Schema's order, the same as the blank template's header" do
    template = CSV.read(dir.join("implementation-status.csv"), headers: true)
    expect(schema.csv_columns.size).to eq(22)
    expect(schema.csv_columns).to eq(template.headers)
    expect(template.map { |row| row["ruleId"] }).to eq(schema.rule_ids)
  end
end
