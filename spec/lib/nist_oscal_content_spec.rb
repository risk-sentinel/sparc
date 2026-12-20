# frozen_string_literal: true

require "rails_helper"
require "digest"

# sparc-jux — SPARC's vendored NIST SP 800-53 baselines and Rev 4 artifacts are
# byte-for-byte copies of usnistgov/oscal-content release v1.6.0, recorded in
# one sidecar. These examples keep the files, the sidecar and the control
# selections in agreement: a hand edit, a partial re-vendor or a sidecar that
# was not updated fails here.
RSpec.describe NistOscalContent do
  let(:provenance) { described_class.provenance }

  it "names the oscal-content release the files come from" do
    expect(provenance).to include(
      "source_repository" => "https://github.com/usnistgov/oscal-content",
      "source_release_tag" => "v1.6.0",
      "source_commit" => "f0de6d8d8c059d374f15e0ae07508d82e370fc1d"
    )
  end

  described_class.files.each do |path, entry|
    it "#{path} is byte-for-byte what the sidecar records" do
      bytes = Rails.root.join(path).binread

      expect(Digest::SHA256.hexdigest(bytes)).to eq(entry.fetch("sha256"))
      expect(bytes.bytesize).to eq(entry.fetch("bytes"))
      expect(entry.fetch("source_path")).to start_with("nist.gov/SP800-53/")
    end
  end

  # Every NIST SP 800-53 file in the repository is either recorded here or
  # deliberately elsewhere, so a new copy cannot arrive unrecorded.
  it "records every vendored NIST SP 800-53 baseline and Rev 4 file" do
    tracked = Dir.chdir(Rails.root) do
      Dir.glob("{db/seeds/oscal,lib/data/catalogs,spec/fixtures/files/{catalogs,profiles}}/**/*")
         .select { |f| File.file?(f) && f.match?(/SP-800-53_rev[45]|nist_rev5_\w+_baseline_profile/i) }
    end
    elsewhere = tracked.select do |f|
      f.match?(/tailored_profile|provenance/) ||
        f.start_with?("lib/data/catalogs/NIST_SP-800-53_rev5_catalog") || # NistCatalogSource
        f.start_with?("spec/fixtures/files/catalogs/NIST_SP-800-53_rev5_catalog") # not vendored from a release
    end

    expect(described_class.files.keys).to match_array(tracked - elsewhere)
  end

  # The control selection each baseline makes, recorded from the files SPARC
  # carried before the v1.6.0 re-vendor (count, sha256 of the sorted ids).
  # PRIVACY is new: its expectation is NIST's own resolved catalog.
  let(:selections) do
    {
      "rev5/LOW" => [ 149, "16d594167d2c2653d30882c37f9f1092487c2f38492a5ee8f5afd542652b72b1" ],
      "rev5/MODERATE" => [ 287, "12f7996496605dc0b111ccc70d2e72104f3a153d8dd1d20909419407c2460b4d" ],
      "rev5/HIGH" => [ 370, "6064c37eecfacd16c5ab55581cf492de9c23a91e13c6fc96640d7e75323aaf7d" ],
      "rev5/PRIVACY" => [ 96, "116897fff30ed839a361087fe8efb97c2274be14e10da2b4b1d801a05233ceed" ],
      "rev4/LOW" => [ 124, "0342a5433d1093bd87cc5116ab640beedacca26ded826a9d45e0e710d0e75dfa" ],
      "rev4/MODERATE" => [ 261, "6b7d9db13fff8c63cd2fc0c7694f5d5179755625af47a8588539b2dd827c1b90" ],
      "rev4/HIGH" => [ 343, "218133a11223dbc8711b0c03403bfda2356f7fc8e62301fddf3a541da1fdcecf" ]
    }
  end

  def selected_ids(doc)
    if doc["profile"]
      doc["profile"]["imports"].flat_map { |i| Array(i["include-controls"]).flat_map { |c| c["with-ids"] } }.sort
    else
      catalog_ids(doc["catalog"]).sort
    end
  end

  def catalog_ids(node)
    Array(node["groups"]).flat_map { |g| catalog_ids(g) } +
      Array(node["controls"]).flat_map { |c| [ c["id"], *catalog_ids(c) ] }
  end

  described_class.files.each_key do |path|
    match = File.basename(path).match(/rev([45])_(LOW|MODERATE|HIGH|PRIVACY)-baseline/) ||
            File.basename(path).match(/nist_rev(5)_(low|moderate)_baseline_profile/)
    next unless match && path.end_with?(".json")

    key = "rev#{match[1]}/#{match[2].upcase}"
    it "#{path} selects the same #{key} controls as before" do
      ids = selected_ids(JSON.parse(Rails.root.join(path).read))
      count, digest = selections.fetch(key)

      expect([ ids.size, Digest::SHA256.hexdigest(ids.join("\n")) ]).to eq([ count, digest ])
    end
  end

  # The HIGH fixture was hand-edited in 2026-03 (its back-matter resource was
  # renamed, so its import pointed at nothing). As vendored, every profile's
  # import names a back-matter resource of its own file.
  described_class.files.each_key do |path|
    next unless path.end_with?("_profile.json")

    it "#{path} imports a back-matter resource of its own file" do
      profile = JSON.parse(Rails.root.join(path).read)["profile"]
      resources = Array(profile.dig("back-matter", "resources")).map { |r| "##{r['uuid']}" }

      expect(profile["imports"].map { |i| i["href"] }).to all(be_in(resources))
    end
  end

  describe "REV4_CATALOG_UUIDS" do
    it "holds the Rev 4 catalog's document uuid as vendored and the one installs seeded before v1.6.0 carry" do
      vendored = JSON.parse(described_class.rev4_catalog_path.read).dig("catalog", "uuid")

      expect(described_class::REV4_CATALOG_UUIDS).to eq([ described_class::REV4_LEGACY_UUID, vendored ])
      expect(described_class::REV4_LEGACY_UUID).to eq("b954d3b7-d2c7-453b-8eb2-459e8d3b8462")
    end
  end
end
