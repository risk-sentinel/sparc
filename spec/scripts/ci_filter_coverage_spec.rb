# frozen_string_literal: true

require "rails_helper"
require "json"
require "open3"
require "yaml"

# sparc-cl4 — ci.yml runs a check on a PR only when the PR changes a path the
# check's filter names. A file the filter misses is never checked in CI, and the
# skipped job looks like a pass. Covered here: what RuboCop and Ruff inspect,
# and the git hooks. Not covered: the other files the specs read (Dockerfile,
# say).
RSpec.describe "ci.yml path filters" do
  root = Rails.root

  let(:ci) { YAML.load_file(root.join(".github/workflows/ci.yml")) }
  let(:filters) do
    step = ci.dig("jobs", "changes", "steps").find { |s| s["uses"].to_s.start_with?("dorny/paths-filter@") }
    YAML.safe_load(step.dig("with", "filters"))
  end

  # The pattern shapes the filters use, with the meaning paths-filter gives
  # them. Any other shape raises: a guess here could report a gap as covered.
  def covers?(pattern, path)
    case pattern
    when %r{\A([\w./-]+/)\*\*\z} then path.start_with?($1)
    when /\A\*\*(\.\w+)\z/       then path.end_with?($1)
    when /\A([\w.-]+)\*\z/       then path.start_with?($1) && !path.include?("/")
    when %r{\A[\w./-]+\z}        then path == pattern
    else raise ArgumentError, "unknown filter pattern #{pattern.inspect}: teach covers? what it matches"
    end
  end

  def missed_by(filter, paths)
    paths.reject { |path| filters.fetch(filter).any? { |pattern| covers?(pattern, path) } }
  end

  it "runs RuboCop for every file RuboCop inspects, and for its configuration" do
    out, err, status = Open3.capture3("bin/rubocop", "-L", chdir: root.to_s)
    expect(status).to be_success, err
    inspected = out.lines(chomp: true)
    expect(inspected).to include("Rakefile", "config.ru")

    expect(missed_by("app_code", inspected + [ ".rubocop.yml" ])).to eq([])
  end

  it "runs the specs for a change to a git hook" do
    hooks = Dir.glob(".githooks/**/*", base: root)
    expect(hooks).to include(".githooks/pre-commit", ".githooks/lib/env.sh")

    expect(missed_by("app_code", hooks)).to eq([])
  end

  it "runs Ruff for every path it checks, and for a change to its pinned version" do
    commands = ci.dig("jobs", "python_lint", "steps").filter_map { |step| step["run"] }
    expect(commands).to include(a_string_matching(/ruff==/))
    # Any argument that exists on disk is a path Ruff checks: a file as itself,
    # a directory for the Python files in it.
    arguments = commands.flat_map(&:lines).grep(/\bruff check\b/).flat_map(&:split)
    checked = arguments.select { |argument| root.join(argument).exist? }
    expect(checked).not_to be_empty
    paths = checked.map { |path| root.join(path).directory? ? Pathname(path).join("any.py").to_s : path }

    expect(missed_by("python", paths + [ ".github/workflows/ci.yml" ])).to eq([])
  end

  # validate-required-checks-sync.yml only warns when a path is in the filter
  # and not here, and then a PR can merge without waiting for the check.
  it "requires lint and test for the same paths that run them" do
    rules = JSON.parse(root.join(".github/required-checks.json").read).fetch("rules")

    %w[lint test].each do |check|
      rule = rules.find { |r| r["checkName"] == check }
      expect(rule.fetch("filterPathSpec")).to match_array(filters.fetch("app_code")), check
    end
  end

  it "refuses a pattern whose meaning it does not know" do
    [ "app/*/x.rb", "!app/**", "**/*.rb", "{a,b}", "app/**/*.rb" ].each do |pattern|
      expect { covers?(pattern, "app/x.rb") }.to raise_error(ArgumentError, /unknown filter pattern/), pattern
    end
  end
end
