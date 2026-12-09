require "rails_helper"
require Rails.root.join("scripts/ci/build_license_inventory.rb")

RSpec.describe LicenseInventoryBuilder do
  let(:policy) do
    {
      "enforce" => false,
      "allowlist" => [ "MIT", "Apache-2.0", "BSD-3-Clause" ],
      "warn_list" => [ "GPL-3.0-only", "AGPL-3.0-only" ],
      "blocklist" => [ "BUSL-1.1", "SSPL-1.0" ],
      "unmapped_action" => "warn",
      "skip_patterns" => [ "^\\./.*" ]
    }
  end

  let(:dispositions) { [] }

  def sbom(*components)
    {
      "bomFormat" => "CycloneDX",
      "specVersion" => "1.6",
      "components" => components
    }
  end

  def write_sbom(path, *components)
    File.write(path, sbom(*components).to_json)
    path
  end

  def component(name, version: "1.0.0", license_id: nil, license_name: nil, expression: nil)
    licenses =
      if license_id
        [ { "license" => { "id" => license_id, "url" => "https://opensource.org/licenses/#{license_id}" } } ]
      elsif license_name
        [ { "license" => { "name" => license_name } } ]
      elsif expression
        [ { "expression" => expression } ]
      end

    base = { "name" => name, "version" => version, "type" => "library", "purl" => "pkg:gem/#{name}@#{version}" }
    base["licenses"] = licenses if licenses
    base
  end

  around(:each) do |example|
    Dir.mktmpdir do |dir|
      @tmpdir = dir
      example.run
    end
  end

  describe "#build" do
    it "tallies summary stats correctly" do
      path = write_sbom("#{@tmpdir}/ruby.json",
        component("a", license_id: "MIT"),
        component("b", license_id: "Apache-2.0"),
        component("c")) # no license
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions).build

      expect(report[:summary]).to include(
        total_components: 3,
        with_licenses: 2,
        without_licenses: 1,
        coverage_pct: 66.67,
        unique_licenses: 2
      )
    end

    it "groups by license sorted by count desc with disposition labels" do
      path = write_sbom("#{@tmpdir}/ruby.json",
        component("a", license_id: "MIT"),
        component("b", license_id: "MIT"),
        component("c", license_id: "GPL-3.0-only"),
        component("d", license_id: "BUSL-1.1"))
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions).build

      keys = report[:by_license].keys
      expect(keys.first).to eq("MIT")
      expect(report[:by_license]["MIT"][:disposition]).to eq("OK")
      expect(report[:by_license]["GPL-3.0-only"][:disposition]).to eq("WARN")
      expect(report[:by_license]["BUSL-1.1"][:disposition]).to eq("BLOCK")
    end

    it "extracts ids from CycloneDX license-shape variants" do
      path = write_sbom("#{@tmpdir}/ruby.json",
        component("a", license_id: "MIT"),
        component("b", license_name: "MIT-ish"),
        component("c", expression: "MIT OR Apache-2.0"))
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions).build

      licenses = report[:by_component].map { |r| r[:license] }
      expect(licenses).to contain_exactly("MIT", "MIT-ish", "MIT")
      # Expression should split into both -- second license is in all_licenses
      expression_row = report[:by_component].find { |r| r[:name] == "c" }
      expect(expression_row[:all_licenses]).to contain_exactly("MIT", "Apache-2.0")
    end

    it "skips components matching policy skip_patterns" do
      path = write_sbom("#{@tmpdir}/ruby.json",
        component("./vendored/thing", license_id: nil),
        component("real-gem", license_id: "MIT"))
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions).build

      action_items_names = report[:action_items].map { |a| a[:name] }
      expect(action_items_names).not_to include("./vendored/thing")
    end

    # Issue #481 — purl-based skip filter for ecosystems where component
    # names are bare package names (e.g. PyPI) and name-only patterns
    # can't filter the whole ecosystem.
    it "skips components matching policy skip_purls (purl-based filter)" do
      purl_policy = policy.merge("skip_purls" => [ "^pkg:pypi/" ])
      path = write_sbom("#{@tmpdir}/mixed.json",
        component("py-test-dep", license_id: nil).merge("purl" => "pkg:pypi/py-test-dep@1.0.0"),
        component("real-gem", license_id: "MIT").merge("purl" => "pkg:gem/real-gem@1.0.0"))
      File.write("#{@tmpdir}/mixed.json", {
        "bomFormat" => "CycloneDX",
        "components" => [
          { "name" => "py-test-dep", "version" => "1.0.0", "purl" => "pkg:pypi/py-test-dep@1.0.0" },
          { "name" => "real-gem", "version" => "1.0.0", "purl" => "pkg:gem/real-gem@1.0.0",
            "licenses" => [ { "license" => { "id" => "MIT" } } ] }
        ]
      }.to_json)

      report = described_class.new(sboms: { mixed: "#{@tmpdir}/mixed.json" }, policy: purl_policy, dispositions: dispositions).build

      action_items_names = report[:action_items].map { |a| a[:name] }
      expect(action_items_names).not_to include("py-test-dep")
      expect(action_items_names).not_to include("real-gem")   # has license
    end

    it "skip_purls does not affect components without a purl" do
      purl_policy = policy.merge("skip_purls" => [ "^pkg:pypi/" ])
      File.write("#{@tmpdir}/no-purl.json", {
        "bomFormat" => "CycloneDX",
        "components" => [
          { "name" => "no-purl-component", "version" => "1.0.0" }  # purl absent
        ]
      }.to_json)

      report = described_class.new(sboms: { no_purl: "#{@tmpdir}/no-purl.json" }, policy: purl_policy, dispositions: dispositions).build

      # Without a purl, skip_purls is a no-op; component falls through to
      # unmapped per the policy.
      expect(report[:action_items].length).to eq(1)
      expect(report[:action_items].first[:name]).to eq("no-purl-component")
    end

    it "generates action items for unmapped components per unmapped_action" do
      path = write_sbom("#{@tmpdir}/ruby.json", component("nameless"))
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions).build

      expect(report[:action_items].length).to eq(1)
      expect(report[:action_items].first).to include(severity: :unmapped, reason: a_string_including("No license"))
    end

    it "treats unknown licenses (not in any list) as warn" do
      path = write_sbom("#{@tmpdir}/ruby.json", component("a", license_id: "Some-Unknown-License-1.0"))
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions).build

      ai = report[:action_items].first
      expect(ai[:severity]).to eq(:warn)
      expect(ai[:reason]).to match(/not on allowlist/i)
    end

    it "respects per-component dispositions (accepted suppresses action item)" do
      path = write_sbom("#{@tmpdir}/ruby.json", component("gpl-gem", license_id: "GPL-3.0-only"))
      disp = [ { "name" => "gpl-gem", "disposition" => "accepted", "rationale" => "..." } ]
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: disp).build

      expect(report[:action_items]).to be_empty
      row = report[:by_component].first
      expect(row[:disposition]).to eq("accepted")
    end

    it "treats `replace` disposition as a remaining action item until resolved" do
      path = write_sbom("#{@tmpdir}/ruby.json", component("busl-gem", license_id: "BUSL-1.1"))
      disp = [ { "name" => "busl-gem", "disposition" => "replace", "target_component" => "fork-gem" } ]
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: disp).build

      ai = report[:action_items].first
      expect(ai[:severity]).to eq(:warn)
      expect(ai[:reason]).to match(/Replace pending.*fork-gem/)
    end

    it "version-specific dispositions only match the listed version" do
      path = write_sbom("#{@tmpdir}/ruby.json",
        component("v-gem", version: "1.0.0", license_id: "AGPL-3.0-only"),
        component("v-gem", version: "2.0.0", license_id: "AGPL-3.0-only"))
      disp = [ { "name" => "v-gem", "version" => "1.0.0", "disposition" => "accepted", "rationale" => "1.x only" } ]
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: disp).build

      # v1 should be accepted, v2 still triggers warn.
      v1 = report[:by_component].find { |r| r[:version] == "1.0.0" }
      v2 = report[:by_component].find { |r| r[:version] == "2.0.0" }
      expect(v1[:disposition]).to eq("accepted")
      expect(v2[:severity]).to eq(:warn)
    end

    it "tracks source SBOM on each component row" do
      ruby = write_sbom("#{@tmpdir}/ruby.json", component("gem-a", license_id: "MIT"))
      fs   = write_sbom("#{@tmpdir}/trivy-fs.json", component("os-pkg", license_id: "Apache-2.0"))
      report = described_class.new(sboms: { ruby: ruby, "trivy-fs": fs }, policy: policy, dispositions: dispositions).build

      sources = report[:by_component].map { |r| [ r[:name], r[:source] ] }
      expect(sources).to contain_exactly([ "gem-a", "ruby" ], [ "os-pkg", "trivy-fs" ])
    end
  end

  describe "#to_markdown" do
    it "produces a human-readable report with action item table when items exist" do
      path = write_sbom("#{@tmpdir}/ruby.json",
        component("clean", license_id: "MIT"),
        component("gpl", license_id: "GPL-3.0-only"))
      builder = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions)
      md = builder.to_markdown(builder.build)

      expect(md).to include("# SPARC License Inventory")
      expect(md).to include("## Summary")
      expect(md).to include("## License Distribution")
      expect(md).to include("## Action Items")
      expect(md).to include("`gpl`")
      expect(md).to include("`GPL-3.0-only`")
    end

    it "emits a no-action-items message when policy is clean" do
      path = write_sbom("#{@tmpdir}/ruby.json", component("a", license_id: "MIT"))
      builder = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions)
      md = builder.to_markdown(builder.build)

      expect(md).to include("No action items needed".sub("needed", "")).or include("None")
    end
  end

  # Issue #472 — merged-SBOM output
  describe "#merged_sbom" do
    it "produces a valid CycloneDX 1.6 document with all components" do
      ruby = write_sbom("#{@tmpdir}/ruby.json",
        component("gem-a", license_id: "MIT"),
        component("gem-b", license_id: "Apache-2.0"))
      builder = described_class.new(sboms: { ruby: ruby }, policy: policy, dispositions: dispositions)
      builder.build
      merged = builder.merged_sbom

      expect(merged["bomFormat"]).to eq("CycloneDX")
      expect(merged["specVersion"]).to eq("1.6")
      expect(merged["components"].length).to eq(2)
      expect(merged.dig("metadata", "tools").first["name"]).to eq("sparc/build_license_inventory.rb")
    end

    it "deduplicates components by purl across multiple SBOMs" do
      ruby = write_sbom("#{@tmpdir}/ruby.json",
        component("nokogiri", version: "1.19.3", license_id: "MIT"))
      trivy_container = write_sbom("#{@tmpdir}/container.json",
        component("nokogiri", version: "1.19.3", license_id: "MIT"))
      builder = described_class.new(
        sboms: { ruby: ruby, "trivy-container": trivy_container },
        policy: policy, dispositions: dispositions
      )
      builder.build
      merged = builder.merged_sbom

      # One row (deduplicated), with source SBOMs listed
      expect(merged["components"].length).to eq(1)
      source_prop = merged["components"].first["properties"].find { |p| p["name"] == "sparc:source-sboms" }
      sources = source_prop["value"].split(",")
      expect(sources).to contain_exactly("ruby", "trivy-container")
    end

    it "treats different versions of the same gem as distinct components" do
      ruby = write_sbom("#{@tmpdir}/ruby.json",
        component("rails", version: "8.1.2", license_id: "MIT"),
        component("rails", version: "8.1.3", license_id: "MIT"))
      builder = described_class.new(sboms: { ruby: ruby }, policy: policy, dispositions: dispositions)
      builder.build
      merged = builder.merged_sbom

      expect(merged["components"].length).to eq(2)
      versions = merged["components"].map { |c| c["version"] }
      expect(versions).to contain_exactly("8.1.2", "8.1.3")
    end

    it "uses name+version+type as fallback dedup key when purl is missing" do
      sbom1 = {
        "bomFormat" => "CycloneDX",
        "components" => [
          { "name" => "no-purl-gem", "version" => "1.0.0", "type" => "library" }
        ]
      }
      sbom2 = {
        "bomFormat" => "CycloneDX",
        "components" => [
          { "name" => "no-purl-gem", "version" => "1.0.0", "type" => "library" }
        ]
      }
      File.write("#{@tmpdir}/a.json", sbom1.to_json)
      File.write("#{@tmpdir}/b.json", sbom2.to_json)

      builder = described_class.new(
        sboms: { a: "#{@tmpdir}/a.json", b: "#{@tmpdir}/b.json" },
        policy: policy, dispositions: dispositions
      )
      builder.build
      expect(builder.merged_sbom["components"].length).to eq(1)
    end

    it "records git_sha in the metadata properties" do
      ruby = write_sbom("#{@tmpdir}/ruby.json", component("a", license_id: "MIT"))
      builder = described_class.new(sboms: { ruby: ruby }, policy: policy, dispositions: dispositions, git_sha: "deadbeef")
      builder.build

      sha_prop = builder.merged_sbom.dig("metadata", "properties").find { |p| p["name"] == "sparc:git-sha" }
      expect(sha_prop["value"]).to eq("deadbeef")
    end
  end

  # Issue #475 — license-alias canonicalization + cross-SBOM dedup
  describe "license normalization and dedup polish" do
    it "canonicalizes non-SPDX aliases (Apache 2.0 -> Apache-2.0)" do
      path = write_sbom("#{@tmpdir}/ruby.json",
        component("foo", license_name: "Apache 2.0"),
        component("bar", license_name: "MIT License"),
        component("baz", license_name: "public-domain"))
      report = described_class.new(sboms: { ruby: path }, policy: policy, dispositions: dispositions).build

      licenses = report[:by_component].map { |r| r[:license] }
      expect(licenses).to contain_exactly("Apache-2.0", "MIT", "CC0-1.0")
    end

    it "deduplicates rows across SBOMs by purl, preferring the row with a license" do
      ruby = write_sbom("#{@tmpdir}/ruby.json",
        component("aws-sdk-s3", version: "1.222.0", license_id: "MIT"))
      trivy = write_sbom("#{@tmpdir}/trivy.json",
        # Same purl, but Trivy didn't capture a license -- a real case from CI.
        component("aws-sdk-s3", version: "1.222.0", license_id: nil))
      report = described_class.new(
        sboms: { ruby: ruby, "trivy-container": trivy },
        policy: policy, dispositions: dispositions
      ).build

      # One row remains, the one WITH the license. Source includes both SBOMs.
      expect(report[:summary][:total_components]).to eq(1)
      row = report[:by_component].first
      expect(row[:license]).to eq("MIT")
      expect(row[:source]).to eq("ruby,trivy-container")
    end

    it "does not double-count action items when both SBOMs see the same component" do
      ruby = write_sbom("#{@tmpdir}/ruby.json",
        component("gpl-gem", version: "1.0.0", license_id: "GPL-3.0-only"))
      trivy = write_sbom("#{@tmpdir}/trivy.json",
        component("gpl-gem", version: "1.0.0", license_id: nil))
      report = described_class.new(
        sboms: { ruby: ruby, "trivy-container": trivy },
        policy: policy, dispositions: dispositions
      ).build

      # Only one action item; the dedup preserves the license-bearing row.
      expect(report[:action_items].length).to eq(1)
      expect(report[:action_items].first[:license]).to eq("GPL-3.0-only")
    end
  end

  # The command-line entry point CI runs (sca workflow): argument parsing, the
  # policy and disposition files, the outputs, and the exit code.
  describe "main" do
    def write_policy(enforce: false)
      path = "#{@tmpdir}/license-policy.yml"
      File.write(path, { "policy" => policy.merge("enforce" => enforce) }.to_yaml)
      path
    end

    # Returns [exit code, stdout]; the progress lines on stderr are swallowed.
    def run_main(*argv)
      original_out, original_err = $stdout, $stderr
      $stdout, $stderr = StringIO.new, StringIO.new
      code = LicenseInventoryCLI.main(argv)
      [ code, $stdout.string ]
    ensure
      $stdout, $stderr = original_out, original_err
    end

    it "writes the JSON, Markdown and merged SBOM, applies the dispositions file, and exits 0" do
      sbom_path = write_sbom("#{@tmpdir}/ruby.json",
        component("a", license_id: "MIT"), component("busl-gem", license_id: "BUSL-1.1"))
      disp_path = "#{@tmpdir}/dispositions.yml"
      File.write(disp_path, { "dispositions" => [
        { "name" => "busl-gem", "disposition" => "replace", "target_component" => "fork-gem" }
      ] }.to_yaml)
      out_json = "#{@tmpdir}/inventory.json"
      out_md = "#{@tmpdir}/inventory.md"
      out_sbom = "#{@tmpdir}/merged.json"

      code, = run_main("--sbom", "ruby:#{sbom_path}", "--policy", write_policy,
        "--dispositions", disp_path, "--out-json", out_json, "--out-md", out_md,
        "--out-merged-sbom", out_sbom, "--git-sha", "abc1234")

      expect(code).to eq(0)
      report = JSON.parse(File.read(out_json))
      expect(report["git_sha"]).to eq("abc1234")
      expect(report.dig("summary", "total_components")).to eq(2)
      expect(report["action_items"].first["reason"]).to match(/Replace pending.*fork-gem/)
      expect(File.read(out_md)).to include("Git SHA: `abc1234`")
      expect(JSON.parse(File.read(out_sbom))["components"].map { |c| c["name"] }).to contain_exactly("a", "busl-gem")
    end

    it "prints the JSON to stdout when no --out-json is given, with no dispositions file" do
      sbom_path = write_sbom("#{@tmpdir}/ruby.json", component("a", license_id: "MIT"))

      code, out = run_main("--sbom", "ruby:#{sbom_path}", "--policy", write_policy,
        "--dispositions", "#{@tmpdir}/absent.yml")

      expect(code).to eq(0)
      expect(JSON.parse(out).dig("summary", "total_components")).to eq(1)
    end

    it "exits 1 when enforce is on and a component is on the blocklist" do
      sbom_path = write_sbom("#{@tmpdir}/ruby.json", component("busl-gem", license_id: "BUSL-1.1"))

      code, = run_main("--sbom", "ruby:#{sbom_path}", "--policy", write_policy(enforce: true),
        "--dispositions", "#{@tmpdir}/absent.yml", "--out-json", "#{@tmpdir}/out.json")

      expect(code).to eq(1)
    end

    it "exits 0 with the same blocklisted component when enforce is off" do
      sbom_path = write_sbom("#{@tmpdir}/ruby.json", component("busl-gem", license_id: "BUSL-1.1"))

      code, = run_main("--sbom", "ruby:#{sbom_path}", "--policy", write_policy(enforce: false),
        "--dispositions", "#{@tmpdir}/absent.yml", "--out-json", "#{@tmpdir}/out.json")

      expect(code).to eq(0)
    end

    it "exits 2 when the policy file is missing" do
      sbom_path = write_sbom("#{@tmpdir}/ruby.json", component("a", license_id: "MIT"))

      expect {
        expect(LicenseInventoryCLI.main([ "--sbom", "ruby:#{sbom_path}", "--policy", "#{@tmpdir}/none.yml" ])).to eq(2)
      }.to output(/Policy file not found/).to_stderr
    end

    it "exits 2 when none of the given SBOMs exist, naming the missing ones" do
      expect {
        expect(LicenseInventoryCLI.main([ "--sbom", "ruby:#{@tmpdir}/gone.json", "--policy", write_policy ])).to eq(2)
      }.to output(/Skipping missing SBOMs: ruby.*No SBOMs found/m).to_stderr
    end

    it "refuses an --sbom argument without NAME:PATH" do
      expect { LicenseInventoryCLI.main([ "--sbom", "ruby-only", "--policy", write_policy ]) }
        .to raise_error(ArgumentError, /--sbom expects NAME:PATH/)
    end
  end
end
