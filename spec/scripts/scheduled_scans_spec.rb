# frozen_string_literal: true

require "rails_helper"
require "json"
require "open3"
require "tmpdir"
require "yaml"

# The two scripts in .github/workflows/scheduled-scans.yml, run with stand-ins for
# gh and date: they run unattended, so a break would show only as silence.
RSpec.describe ".github/workflows/scheduled-scans.yml" do
  around { |example| Dir.mktmpdir { |dir| @dir = dir and example.run } }

  let(:workflow) { YAML.safe_load(Rails.root.join(".github/workflows/scheduled-scans.yml").read) }

  before { today_is "2027-01-10" }

  def stand_in(name, script)
    File.write("#{@dir}/#{name}", "#!/bin/bash\n#{script}\n")
    File.chmod(0o755, "#{@dir}/#{name}")
  end

  # Not `let`: some examples run a job twice.
  def calls = File.exist?("#{@dir}/calls") ? File.readlines("#{@dir}/calls", chomp: true) : []
  def body = File.read("#{@dir}/body")

  def today_is(date) = stand_in("date", "echo #{date}")

  # gh with this scan and these open issues. An argument it does not expect is an
  # error; what it is asked to change goes to `calls`, and the --body text to `body`.
  def gh_with(scan: nil, issues: [], jobs: "- security_gate", event: "schedule", branch: "main", user: "")
    File.write("#{@dir}/runs", JSON.generate([ scan ].compact))
    File.write("#{@dir}/issues", JSON.generate(issues.map { |issue| { user: { login: "github-actions[bot]" } }.merge(issue) }))
    stand_in "gh", <<~BASH
      case "$*" in
        "run list --workflow security.yml --branch #{branch} --event #{event} --user #{user} --limit 1 "*) cat "#{@dir}/runs" ;;
        "run view 42 "*) echo "#{jobs}" ;;
        "api --paginate repos/o/r/issues?state=open&per_page=100") cat "#{@dir}/issues" ;;
        "workflow run "*) echo "$*" >> "#{@dir}/calls" ;;
        "issue create "*|"issue comment "*)
          echo "${*:1:$#-1}" >> "#{@dir}/calls"; printf '%s' "${@: -1}" > "#{@dir}/body" ;;
        *) echo "unexpected: gh $*" >&2; exit 1 ;;
      esac
    BASH
  end

  def scan(conclusion, status: "completed", day: "2027-01-10")
    { databaseId: 42, createdAt: "#{day}T09:20:00Z", status:, conclusion:, url: "https://example.test/42" }
  end

  # Runs a job's only step the way Actions does; `${{ }}` values come from `env`.
  def run_job(name, env = {})
    step = workflow.dig("jobs", name, "steps").first
    settings = workflow["env"].merge(step["env"] || {}).reject { |_key, value| value.include?("${{") }
    output, status = Open3.capture2e(settings.merge(env, "GH_REPO" => "o/r", "PATH" => "#{@dir}:#{ENV.fetch('PATH')}"),
                                     "bash", "-e", "-c", step["run"])
    expect(status).to be_success, output
    output
  end

  # With the values the matrix has for the branch.
  def check(branch = "main")
    leg = workflow.dig("jobs", "alert", "strategy", "matrix", "include").find { |entry| entry["branch"] == branch }
    run_job("alert", "BRANCH" => branch, "EVENT" => leg["event"], "STARTED_BY" => leg["user"])
  end

  it "runs each job on a schedule the workflow has" do
    # YAML 1.1 reads the key `on` as true.
    crons = workflow[true]["schedule"].map { |entry| "github.event.schedule == '#{entry['cron']}'" }
    expect(workflow["jobs"].values.map { |job| job["if"] }).to match_array(crons)
  end

  describe "v1" do
    before { gh_with }

    it "starts security.yml on release-v1 through the last day of v1 support" do
      today_is "2027-02-01"
      run_job("v1")
      expect(calls).to eq([ "workflow run security.yml --ref release-v1" ])
    end

    it "starts nothing after that day, and says so" do
      today_is "2027-02-02"
      expect(run_job("v1")).to include("::warning::v1 support ended")
      expect(calls).to eq([])
    end
  end

  describe "alert" do
    it "does nothing when today's scan succeeded" do
      gh_with scan: scan("success")
      check
      expect(calls).to eq([])
    end

    it "opens an issue assigned to the owner, with the run and the jobs that failed" do
      gh_with scan: scan("failure"), issues: [ { number: 7, title: "Daily security scan failed on release-v1" } ]
      check
      expect(calls).to eq([ "issue create --title Daily security scan failed on main --assignee clem-field --body" ])
      expect(body).to include("https://example.test/42", "Result: failure", "- security_gate")
    end

    it "comments on the branch's issue when one is open" do
      gh_with scan: scan("failure"), issues: [ { number: 7, title: "Daily security scan failed on release-v1" },
                                               { number: 6, title: "Daily security scan failed on main", pull_request: {} },
                                               { number: 8, title: "Daily security scan failed on main", user: { login: "someone" } },
                                               { number: 9, title: "Daily security scan failed on main" } ]
      check
      expect(calls).to eq([ "issue comment 9 --body" ])
    end

    it "alerts on a cancelled scan, and on one still running" do
      gh_with scan: scan("cancelled"), jobs: ""
      check
      expect(body).to include("Result: cancelled", "none listed")

      gh_with scan: scan("", status: "in_progress")
      check
      expect(body).to include("Result: in_progress")
      expect(calls.size).to eq(2)
    end

    it "alerts when no scan started today" do
      gh_with scan: scan("success", day: "2027-01-09")
      check
      expect(body).to eq("No scan of main started on 2027-01-10.")
    end

    it "looks for the scan the v1 job started, until v1 support ends" do
      gh_with scan: scan("failure"), branch: "release-v1", event: "workflow_dispatch",
              user: "github-actions[bot]"
      check("release-v1")
      expect(calls).to eq([ "issue create --title Daily security scan failed on release-v1 --assignee clem-field --body" ])

      today_is "2027-02-02"
      check("release-v1")
      expect(calls.size).to eq(1)
    end
  end
end
