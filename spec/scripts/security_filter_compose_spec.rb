# frozen_string_literal: true

require "rails_helper"
require "json"
require "open3"
require "yaml"

# A PR runs the security scans only when it changes a path that security.yml's
# app_code filter names, and waits for them only when required-checks.json names
# it too. Both listed docker-compose*.yml while every compose file here is .yaml.
RSpec.describe "Security Scanning's path filter and the compose files" do
  let(:workflow) { ".github/workflows/security.yml" }
  let(:compose_files) do
    tracked, status = Open3.capture2("git", "-C", Rails.root.to_s, "ls-files")
    expect(status).to be_success
    tracked.lines(chomp: true).grep(%r{(\A|/)(docker-)?compose[^/]*\.ya?ml\z})
  end
  let(:app_code) do
    steps = YAML.safe_load(Rails.root.join(workflow).read).dig("jobs", "changes", "steps")
    YAML.safe_load(steps.filter_map { |step| step.dig("with", "filters") }.first).fetch("app_code")
  end
  let(:rules) do
    JSON.parse(Rails.root.join(".github/required-checks.json").read).fetch("rules")
        .select { |rule| rule["workflow"] == workflow && rule["filterPathSpec"] }
  end

  def missed_by(patterns)
    compose_files.reject { |path| patterns.any? { |pattern| File.fnmatch?(pattern, path, File::FNM_PATHNAME) } }
  end

  it "finds the compose files" do
    expect(compose_files).to include("docker-compose.yaml", "compose.dev.yaml", "dev/ubi9/compose.oidc-okta.yaml")
  end

  it "runs the scans for every compose file" do
    expect(missed_by(app_code)).to eq([])
  end

  it "makes a PR wait for the same paths" do
    expect(rules).not_to be_empty
    expect(rules.map { |rule| rule["filterPathSpec"] }).to all(match_array(app_code))
  end
end
