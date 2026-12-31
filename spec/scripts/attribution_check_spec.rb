# frozen_string_literal: true

require "rails_helper"
require "open3"
require "tmpdir"
require "yaml"
require "json"

# sparc-o19 — bin/attribution_check is the ONE definition of what counts as
# AI-assistant attribution (docs/dev/issue_rules.md, "No AI-assistant
# attribution"). The commit-msg hook, the Claude Code PreToolUse guard and the
# PR Checklist workflow all call it, so these examples are the whole contract.
#
# It blocks attribution FORMS, never the bare word: the repo's real history
# names CLAUDE.md, .claude/ paths and a claude/ branch, and those must pass.
RSpec.describe "bin/attribution_check" do
  let(:script) { Rails.root.join("bin/attribution_check").to_s }
  let(:c_locale) { { "LANG" => "C", "LC_ALL" => "C" } }

  def check(text, *args)
    Open3.capture3("ruby", script, *args, stdin_data: text)
  end

  describe "rejects attribution (exit 1, printing the matching line)" do
    {
      "the Claude Code footer and session link from #1461's first body" =>
        "## Test plan\n\nAll green.\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)\n\n" \
        "https://claude.ai/code/session_01AbCdEfGhIjKlMnOpQrStUv\n",
      "a Co-Authored-By trailer naming Claude" =>
        "fix: a thing\n\nCo-Authored-By: Claude Opus 4.6 <noreply@anthropic.com>\n",
      "a lower-case co-authored-by trailer naming Claude" =>
        "fix: a thing\n\nCo-authored-by: Claude Opus 5 (1M context) <noreply@anthropic.com>\n",
      "a co-author trailer with only an anthropic.com address" =>
        "fix: a thing\n\nCo-authored-by: Assistant <bot@anthropic.com>\n",
      "'Generated with Claude Code' without the emoji or link, any casing" =>
        "Body.\n\ngenerated WITH claude code\n",
      "a bare claude.ai/code session URL" =>
        "Body.\n\nhttps://claude.ai/code/session_011CUZxyz\n",
      # Owner decision 2026-12-15: an artifact link is attribution too.
      "a claude.ai/code artifact URL" =>
        "Body.\n\nSee https://claude.ai/code/artifact/c3f0af3e-c6b0-4cd0-94ed-aa6bf6680c7b\n",
      "a Claude-Session trailer" =>
        "fix: a thing\n\nClaude-Session: 3f0c2a\n",
      # A trailer quoted in a PR body or a list is indented; it still counts.
      "an indented co-author trailer" =>
        "Notes:\n\n    Co-authored-by: Claude <noreply@anthropic.com>\n",
      "an indented Claude-Session trailer" =>
        "Notes:\n\n  Claude-Session: 3f0c2a\n",
      "an upper-case session URL" =>
        "Body.\n\nHTTPS://CLAUDE.AI/CODE/SESSION_011CUZXYZ\n",
      "an upper-case artifact URL" =>
        "Body.\n\nHTTPS://CLAUDE.AI/CODE/ARTIFACT/C3F0AF3E\n",
      "the footer with doubled spaces and a tab" =>
        "Body.\n\nGenerated  with\t[Claude   Code](https://claude.com/claude-code)\n",
      # sparc-jg4: `git commit -m` and `-F` record # lines, so a trailer behind
      # a # reaches history. Any run of # and spaces counts (owner decision
      # 2026-12-23: a second # does not hide it either).
      "a co-author trailer behind a # (git commit -m records # lines)" =>
        "fix: a thing\n\n# Co-authored-by: Claude <noreply@anthropic.com>\n",
      "a co-author trailer with only an anthropic.com address, right behind a #" =>
        "fix: a thing\n\n#Co-authored-by: Assistant <bot@anthropic.com>\n",
      "an indented Claude-Session trailer behind a #" =>
        "fix: a thing\n\n  # Claude-Session: x\n",
      "a co-author trailer behind two #" =>
        "fix: a thing\n\n## Co-authored-by: Claude <noreply@anthropic.com>\n",
      "a Claude-Session trailer behind three #" =>
        "fix: a thing\n\n### Claude-Session: 3f0c2a\n",
      "a co-author trailer behind # #" =>
        "fix: a thing\n\n# # Co-authored-by: Claude <noreply@anthropic.com>\n",
      "a Claude-Session trailer behind # #" =>
        "fix: a thing\n\n# # Claude-Session: 3f0c2a\n",
      "a co-author trailer behind a # and a tab" =>
        "fix: a thing\n\n#\tCo-authored-by: Claude <noreply@anthropic.com>\n",
      "a Claude-Session trailer behind a # and a tab" =>
        "fix: a thing\n\n#\tClaude-Session: 3f0c2a\n"
    }.each do |label, text|
      it "rejects #{label}" do
        out, _err, status = check(text)
        expect(status.exitstatus).to eq(1)
        offending = text.lines.map(&:chomp).reject(&:empty?).last
        expect(out).to include(offending)
      end
    end

    # sparc-27a (owner decision 2026-12-25): a character that looks like a
    # space, like nothing or like a # does not hide a trailer either.
    {
      "a Unicode space" =>
        [ 0x00A0, 0x1680, *0x2000..0x200A, 0x202F, 0x205F, 0x3000 ],
      "a zero-width space or joiner" =>
        [ 0x200B, 0x200C, 0x200D, 0x2060, 0xFEFF ],
      "a fullwidth or small number sign" =>
        [ 0xFF03, 0xFE5F ]
    }.each do |label, codepoints|
      it "rejects both trailers behind #{label}, alone or after a #" do
        trailers = [ "Co-authored-by: Claude <a@example.com>", "Claude-Session: 3f0c2a" ]
        lines = codepoints.pack("U*").chars.flat_map do |character|
          trailers.flat_map { |trailer| [ "#{character}#{trailer}", "# #{character}#{trailer}" ] }
        end
        out, _err, status = check(lines.join("\n"))
        expect(status.exitstatus).to eq(1)
        expect(out.b.scan(/^stdin:(\d+):/).flatten.map(&:to_i)).to eq((1..lines.size).to_a)
      end
    end

    it "names the line number of each match" do
      out, _err, status = check("subject\n\nbody\nCo-Authored-By: Claude <noreply@anthropic.com>\n")
      expect(status.exitstatus).to eq(1)
      expect(out).to match(/^stdin:4: Co-Authored-By: Claude/)
    end
  end

  describe "inputs a git client really sends" do
    it "matches under a C locale, with an em dash and an invalid byte in the text" do
      text = "fix: ACME HR — SSP\n\xFF\nCo-Authored-By: Claude <noreply@anthropic.com>\n".b
      out, err, status = Open3.capture3(c_locale, "ruby", script, stdin_data: text, binmode: true)
      expect([ status.exitstatus, err ]).to eq([ 1, "" ])
      expect(out).to start_with("stdin:3: Co-Authored-By: Claude")
    end

    it "passes clean text under a C locale, with an em dash and an invalid byte" do
      out, err, status = Open3.capture3(c_locale, "ruby", script, stdin_data: "docs: CLAUDE.md — ok\n\xFF\n".b, binmode: true)
      expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
    end
  end

  describe "file arguments" do
    around do |example|
      Dir.mktmpdir("attribution-files-") do |dir|
        @dir = dir
        example.run
      end
    end

    def file(name, text) = File.join(@dir, name).tap { |path| File.write(path, text) }

    let(:trailer) { "Co-Authored-By: Claude <noreply@anthropic.com>" }

    it "checks every file it is given, naming each match by file and line, and ignores stdin" do
      clean = file("clean.md", "docs: CLAUDE.md\n")
      dirty = file("dirty.md", "fix\n\n#{trailer}\n")
      out, err, status = check("#{trailer}\n", clean, dirty)
      expect([ status.exitstatus, err ]).to eq([ 1, "" ])
      expect(out).to eq("#{dirty}:3: #{trailer}\n")
    end

    it "passes clean files without reading stdin" do
      out, err, status = check("#{trailer}\n", file("a.md", "docs: CLAUDE.md\n"))
      expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
    end

    it "exits 2 on a file it cannot read" do
      _out, err, status = check("", File.join(@dir, "missing.md"))
      expect(status.exitstatus).to eq(2)
      expect(err).to start_with("attribution_check: No such file or directory")
    end
  end

  describe "exit 1 means a finding and nothing else" do
    { "--commits" => "--commits needs BASE..HEAD", "--github-event" => "--github-event needs the event file" }.each do |flag, message|
      [ [], %w[a b] ].each do |rest|
        it "exits 2 on #{flag} with #{rest.size} arguments instead of 1" do
          out, err, status = check("Co-Authored-By: Claude <noreply@anthropic.com>\n", flag, *rest)
          expect([ status.exitstatus, out, err ]).to eq([ 2, "", "attribution_check: #{message}\n" ])
        end
      end
    end

    it "exits 2 when the standard library will not load" do
      Dir.mktmpdir("attribution-lib-") do |dir|
        File.write(File.join(dir, "json.rb"), "raise LoadError, 'cannot load such file -- json (spec)'\n")
        out, err, status = Open3.capture3("ruby", "-I", dir, script, stdin_data: "Co-Authored-By: Claude <noreply@anthropic.com>\n")
        expect([ status.exitstatus, out ]).to eq([ 2, "" ])
        expect(err).to eq("attribution_check: could not load the standard library: LoadError: cannot load such file -- json (spec)\n")
      end
    end

    it "exits 2 on an unexpected error (Ruby's own crash status would be 1)" do
      Dir.mktmpdir do |dir|
        event = File.join(dir, "event.json")
        File.write(event, '{"pull_request": []}')
        _out, err, status = check("", "--github-event", event)
        expect(status.exitstatus).to eq(2)
        expect(err).to start_with("attribution_check: ")
      end
    end
  end

  describe "accepts text that only names Claude (exit 0, prints nothing)" do
    {
      "a message naming the file CLAUDE.md" =>
        "docs: CLAUDE.md and the wiki's Home name Rails 8.1.4.1\n",
      "a .claude/settings.json path" =>
        "chore: .claude/settings.json runs bd prime at session start\n",
      "a docs(claude) subject" =>
        "docs(claude): the issue import was one-time\n",
      "a merge from a claude/ branch" =>
        "Merge pull request #180 from Rebel-Raiders/claude/reorganize-fedramp-timeline-wkKpw\n",
      "prose about Claude Code working clones and the claude-code-guide agent" =>
        "(.claude/worktrees/* hits are Claude Code working clones; ask the claude-code-guide agent)\n",
      "the dependabot co-author trailer" =>
        "bump rack\n\nCo-authored-by: dependabot[bot] <49699333+dependabot[bot]@users.noreply.github.com>\n",
      "a human co-author trailer" =>
        "fix: a thing\n\nCo-authored-by: Pat Example <pat@example.com>\n",
      # \bclaude\b: a name that only starts with "claude" is a person's.
      "a co-author named Claudette" =>
        "fix: a thing\n\nCo-authored-by: Claudette Smith <claudette@example.com>\n",
      "a co-author whose address only contains anthropic" =>
        "fix: a thing\n\nCo-authored-by: Pat Example <pat@anthropic-studies.example.org>\n",
      # Trailers are matched at the start of a line: prose that names one is not a trailer.
      "prose naming the Co-authored-by: Claude trailer mid-line" =>
        "docs: the hook refuses a Co-authored-by: Claude trailer\n",
      "prose naming the Claude-Session: trailer mid-line" =>
        "docs: the hook refuses a Claude-Session: trailer\n",
      # The link patterns are exact: a session_ id, an artifact/ path, a
      # Claude-Session: trailer and a "generated with" footer, nothing wider.
      "a link to the claude.ai/code artifacts gallery" =>
        "docs: list them at https://claude.ai/code/artifacts\n",
      "a claude.ai/code sessions path without a session id" =>
        "docs: https://claude.ai/code/sessions lists your sessions\n",
      "a line starting with a claude-session- name" =>
        "claude-session-cleanup is the script name\n",
      "'Generated' and 'Claude Code' without 'with' between them" =>
        "Generated Claude Code docs index\n",
      # sparc-jg4: the # allowance is for the trailer forms at the start of a
      # line, nothing wider.
      "the dependabot co-author trailer behind a #" =>
        "bump rack\n\n# Co-authored-by: dependabot[bot] <49699333+dependabot[bot]@users.noreply.github.com>\n",
      "prose naming a ## Co-authored-by: Claude trailer mid-line" =>
        "docs: the hook refuses a ## Co-authored-by: Claude trailer\n",
      # sparc-27a: behind any other character, the line is a quotation or text.
      "a co-author trailer behind #>" =>
        "docs: a thing\n\n#> Co-authored-by: Claude <noreply@anthropic.com>\n",
      "a Claude-Session trailer behind #-" =>
        "docs: a thing\n\n#- Claude-Session: 3f0c2a\n",
      "a co-author trailer behind an accented letter" =>
        "docs: a thing\n\né Co-authored-by: Claude <noreply@anthropic.com>\n",
      "a human co-author with an accented name, behind a non-breaking space" =>
        "fix: a thing\n\n\u00A0Co-authored-by: José Núñez <jose@example.com>\n",
      "a Markdown heading naming CLAUDE.md" =>
        "## CLAUDE.md\n",
      "a # line starting with a claude-session- name" =>
        "# claude-session-cleanup is the script name\n"
    }.each do |label, text|
      it "accepts #{label}" do
        out, err, status = check(text)
        expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
      end
    end
  end

  # The PR Checklist workflow's "No AI attribution" job runs exactly
  # `bin/attribution_check --github-event "$GITHUB_EVENT_PATH"`, so these
  # examples drive that entry point against a real git range and event payload.
  describe "a pull request (--commits and --github-event)" do
    let(:trailer) { "Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>" }
    let(:pr_1462_body) { file_fixture("attribution_check/pr_1462_body.md").read }

    around do |example|
      Dir.mktmpdir("attribution-check-") do |dir|
        @repo = dir
        example.run
      end
    end

    def git(*args)
      out, err, status = Open3.capture3("git", "-C", @repo, *args)
      raise "git #{args.join(' ')}: #{err}" unless status.success?

      out.strip
    end

    # maintenance.auto=false: git commit otherwise starts a detached
    # `git maintenance run --auto`, which can outlive the temp dir (ENOTEMPTY).
    # Each identity is [ name, address ].
    def commit(message, committer: [ "Spec", "spec@example.com" ], author: committer)
      File.write(File.join(@repo, "f.txt"), "#{message}\n", mode: "a")
      git("add", "f.txt")
      git("-c", "user.name=#{committer[0]}", "-c", "user.email=#{committer[1]}", "-c", "core.hooksPath=/dev/null",
          "-c", "maintenance.auto=false", "commit", "-q", "--allow-empty-message", "--author=#{author[0]} <#{author[1]}>", "-m", message)
      git("rev-parse", "HEAD")
    end

    # main has one commit; the PR branch adds three on top of it.
    def build_pr(second_message, base_message: "base")
      git("init", "-q", "-b", "main")
      base = commit(base_message)
      git("checkout", "-q", "-b", "feature")
      commit("one")
      second = commit(second_message)
      head = commit("three")
      { base: base, second: second, head: head }
    end

    def event(body:, base:, head:)
      File.join(@repo, "event.json").tap do |path|
        File.write(path, JSON.generate("pull_request" => { "body" => body,
                                                           "base" => { "sha" => base },
                                                           "head" => { "sha" => head } }))
      end
    end

    def run_in_repo(*args, vars: {})
      Open3.capture3(vars, "ruby", script, *args, chdir: @repo)
    end

    it "rejects an attribution trailer in the second of three commits, naming the commit and line" do
      shas = build_pr("two\n\n#{trailer}")
      out, _err, status = run_in_repo("--commits", "#{shas[:base]}..#{shas[:head]}")
      expect(status.exitstatus).to eq(1)
      expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:second][0, 12]}:3: #{trailer}" ])
    end

    it "rejects an attribution footer in the PR body, naming the body line" do
      shas = build_pr("two")
      body = "#{pr_1462_body}\n🤖 Generated with [Claude Code](https://claude.com/claude-code)\n"
      out, _err, status = run_in_repo("--github-event", event(body: body, **shas.slice(:base, :head)))
      expect(status.exitstatus).to eq(1)
      # A GitHub error annotation (owner decision 2026-12-14: "::error names
      # body line or commit sha+line"), one per match.
      line = pr_1462_body.lines.size + 2
      expect(out.lines.map(&:chomp)).to eq(
        [ "::error title=No AI attribution::PR body:#{line}: 🤖 Generated with [Claude Code](https://claude.com/claude-code)" ]
      )
    end

    it "rejects a trailer in a commit on the PR even when the body is clean, as an annotation" do
      shas = build_pr("two\n\n#{trailer}")
      out, _err, status = run_in_repo("--github-event", event(body: pr_1462_body, **shas.slice(:base, :head)))
      expect(status.exitstatus).to eq(1)
      expect(out.lines.map(&:chomp)).to eq([ "::error title=No AI attribution::commit #{shas[:second][0, 12]}:3: #{trailer}" ])
    end

    # sparc-jg4: a # trailer reaches a commit through `git commit -m`, and a PR
    # body through a pasted message.
    it "rejects a # trailer in a commit, naming the commit and line" do
      shas = build_pr("two\n\n# #{trailer}")
      out, _err, status = run_in_repo("--commits", "#{shas[:base]}..#{shas[:head]}")
      expect(status.exitstatus).to eq(1)
      expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:second][0, 12]}:3: # #{trailer}" ])
    end

    it "rejects a # trailer in the PR body when the commits are clean, as an annotation" do
      shas = build_pr("two")
      body = "#{pr_1462_body}\n# #{trailer}\n"
      out, _err, status = run_in_repo("--github-event", event(body: body, **shas.slice(:base, :head)))
      expect(status.exitstatus).to eq(1)
      line = pr_1462_body.lines.size + 2
      expect(out.lines.map(&:chomp)).to eq([ "::error title=No AI attribution::PR body:#{line}: # #{trailer}" ])
    end

    it "escapes the annotation text as GitHub workflow commands require (% CR LF)" do
      shas = build_pr("two")
      # GitHub bodies end lines with CRLF (chomp drops it); a CR mid-line stays.
      body = "100% done\r\nhttps://claude.ai/code/session_01 at 50%\rtail\r\n"
      out, _err, status = run_in_repo("--github-event", event(body: body, **shas.slice(:base, :head)))
      expect(status.exitstatus).to eq(1)
      expect(out).to eq("::error title=No AI attribution::PR body:2: https://claude.ai/code/session_01 at 50%25%0Dtail\n")
    end

    it "checks only the PR's own commits, so history already on main never fails a PR" do
      # The branch was cut from a main commit that carries a trailer (main's
      # real history has 972 of them), and main moved on after the cut.
      shas = build_pr("two", base_message: "an old main commit\n\n#{trailer}")
      git("checkout", "-q", "main")
      main_tip = commit("main moved on\n\n#{trailer}")
      out, err, status = run_in_repo("--github-event", event(body: pr_1462_body, base: main_tip, head: shas[:head]))
      expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
    end

    it "checks a merge commit's message in the PR range" do
      shas = build_pr("two")
      git("checkout", "-q", "-b", "side", shas[:base])
      # Another file than commit's f.txt, so the merge is clean.
      File.write(File.join(@repo, "side.txt"), "side\n")
      git("add", "side.txt")
      git("-c", "user.name=Spec", "-c", "user.email=spec@example.com", "-c", "core.hooksPath=/dev/null",
          "-c", "maintenance.auto=false", "commit", "-q", "-m", "side work")
      git("checkout", "-q", "feature")
      git("-c", "user.name=Spec", "-c", "user.email=spec@example.com", "-c", "core.hooksPath=/dev/null",
          "-c", "maintenance.auto=false", "merge", "-q", "--no-ff", "side", "-m", "Merge side\n\n#{trailer}")
      merge = git("rev-parse", "HEAD")
      out, _err, status = run_in_repo("--commits", "#{shas[:base]}..#{merge}")
      expect(status.exitstatus).to eq(1)
      expect(out.lines.map(&:chomp)).to eq([ "commit #{merge[0, 12]}:3: #{trailer}" ])
    end

    it "checks a commit reached only through a merge's second parent" do
      shas = build_pr("two")
      git("checkout", "-q", "-b", "side", shas[:base])
      File.write(File.join(@repo, "side.txt"), "side\n")
      git("add", "side.txt")
      git("-c", "user.name=Spec", "-c", "user.email=spec@example.com", "-c", "core.hooksPath=/dev/null",
          "-c", "maintenance.auto=false", "commit", "-q", "-m", "side work\n\n#{trailer}")
      side = git("rev-parse", "HEAD")
      git("checkout", "-q", "feature")
      git("-c", "user.name=Spec", "-c", "user.email=spec@example.com", "-c", "core.hooksPath=/dev/null",
          "-c", "maintenance.auto=false", "merge", "-q", "--no-ff", "side", "-m", "Merge side")
      merge = git("rev-parse", "HEAD")
      out, _err, status = run_in_repo("--commits", "#{shas[:base]}..#{merge}")
      expect(status.exitstatus).to eq(1)
      expect(out.lines.map(&:chomp)).to eq([ "commit #{side[0, 12]}:3: #{trailer}" ])
    end

    it "names matches in commit order, oldest first" do
      git("init", "-q", "-b", "main")
      base = commit("base")
      first = commit("one\n\n#{trailer}")
      commit("two")
      third = commit("three\n\n#{trailer}")
      out, _err, status = run_in_repo("--commits", "#{base}..#{third}")
      expect(status.exitstatus).to eq(1)
      expect(out.lines.map(&:chomp)).to eq([ "commit #{first[0, 12]}:3: #{trailer}", "commit #{third[0, 12]}:3: #{trailer}" ])
    end

    # GitHub sends "body": null for a PR opened with no description.
    { "null" => { "body" => nil }, "absent" => {} }.each do |label, body_field|
      it "checks the commits of a PR whose body is #{label}" do
        shas = build_pr("two\n\n#{trailer}")
        payload = { "pull_request" => body_field.merge("base" => { "sha" => shas[:base] }, "head" => { "sha" => shas[:head] }) }
        path = File.join(@repo, "event.json").tap { |p| File.write(p, JSON.generate(payload)) }
        out, err, status = run_in_repo("--github-event", path)
        expect([ status.exitstatus, err ]).to eq([ 1, "" ])
        expect(out.lines.map(&:chomp)).to eq([ "::error title=No AI attribution::commit #{shas[:second][0, 12]}:3: #{trailer}" ])
      end

      it "passes a PR whose body is #{label} and whose commits are clean" do
        shas = build_pr("two")
        payload = { "pull_request" => body_field.merge("base" => { "sha" => shas[:base] }, "head" => { "sha" => shas[:head] }) }
        path = File.join(@repo, "event.json").tap { |p| File.write(p, JSON.generate(payload)) }
        out, err, status = run_in_repo("--github-event", path)
        expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
      end
    end

    it "passes #1462's real body with clean commits" do
      shas = build_pr("two")
      out, err, status = run_in_repo("--github-event", event(body: pr_1462_body, **shas.slice(:base, :head)))
      expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
    end

    it "is exactly what the required No AI attribution job runs, on every PR event" do
      workflow = YAML.load_file(Rails.root.join(".github/workflows/pr-checklist.yml"))
      job = workflow["jobs"].values.find { |j| j["name"] == "No AI attribution" }
      expect(job["steps"].map { |s| s["run"] }.compact).to eq([ 'ruby bin/attribution_check --github-event "$GITHUB_EVENT_PATH"' ])
      checkout = job["steps"].find { |s| s["uses"].to_s.start_with?("actions/checkout@") }
      expect(checkout["with"]).to include("fetch-depth" => 0, "persist-credentials" => false)
      # YAML reads the bare key `on` as true.
      expect(workflow[true]["pull_request"]["types"]).to eq(%w[opened edited synchronize reopened])
      expect(workflow["permissions"]).to eq("contents" => "read")
      rules = JSON.parse(Rails.root.join(".github/required-checks.json").read)["rules"]
      expect(rules).to include(a_hash_including("checkName" => "No AI attribution", "alwaysRequired" => true,
                                                "workflow" => ".github/workflows/pr-checklist.yml"))
    end

    # sparc-27a — a commit made under an assistant's identity is attribution
    # even when its message is clean: the word in the name, or the address.
    describe "the author and committer of each commit" do
      let(:assistant) { [ "Claude", "noreply@anthropic.com" ] }
      let(:person) { [ "Spec", "spec@example.com" ] }

      # main has one commit, made as `base`; the PR adds one, made as `who`.
      def one_commit_pr(message = "a clean message", base: {}, **who)
        git("init", "-q", "-b", "main")
        base_sha = commit("base", **base)
        git("checkout", "-q", "-b", "feature")
        { base: base_sha, head: commit(message, **who) }
      end

      def check_pr(shas, **) = run_in_repo("--commits", "#{shas[:base]}..#{shas[:head]}", **)

      it "rejects a commit authored and committed as an assistant, naming each, with a clean message" do
        shas = one_commit_pr(committer: assistant)
        out, _err, status = check_pr(shas)
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:head][0, 12]}: author: Claude <noreply@anthropic.com>",
                                               "commit #{shas[:head][0, 12]}: committer: Claude <noreply@anthropic.com>" ])
      end

      it "rejects an author whose name holds the word, whatever the address, and names only the author" do
        shas = one_commit_pr(author: [ "claude opus 5 (1M context)", "dev@example.com" ])
        out, _err, status = check_pr(shas)
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:head][0, 12]}: author: claude opus 5 (1M context) <dev@example.com>" ])
      end

      it "rejects a committer at the assistant's address, whatever the name, and names only the committer" do
        shas = one_commit_pr(committer: [ "Build Agent", "Agent@Anthropic.com" ], author: person)
        out, _err, status = check_pr(shas)
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:head][0, 12]}: committer: Build Agent <Agent@Anthropic.com>" ])
      end

      # Assignee's decision on sparc-27a, with its cost stated there: a person
      # whose name holds the word is refused as an author, as a co-author
      # trailer naming them already is.
      it "rejects a person whose name holds the word as a word, as the co-author test already does" do
        shas = one_commit_pr(author: [ "Jean-Claude Dupont", "jc@example.com" ])
        out, _err, status = check_pr(shas)
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:head][0, 12]}: author: Jean-Claude Dupont <jc@example.com>" ])
        _out, _err, trailer_status = check("fix\n\nCo-authored-by: Jean-Claude Dupont <jc@example.com>\n")
        expect(trailer_status.exitstatus).to eq(1)
      end

      it "names the identity before the message lines of the same commit" do
        shas = one_commit_pr("two\n\n#{trailer}", author: assistant)
        out, _err, status = check_pr(shas)
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:head][0, 12]}: author: Claude <noreply@anthropic.com>",
                                               "commit #{shas[:head][0, 12]}:3: #{trailer}" ])
      end

      it "rejects an assistant-authored commit on the PR as an annotation, with a clean body" do
        shas = one_commit_pr(author: assistant)
        out, _err, status = run_in_repo("--github-event", event(body: "Fixes it.", **shas))
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp))
          .to eq([ "::error title=No AI attribution::commit #{shas[:head][0, 12]}: author: Claude <noreply@anthropic.com>" ])
      end

      it "rejects an assistant-committed commit on the PR as an annotation, naming only the committer" do
        shas = one_commit_pr(committer: assistant, author: person)
        out, _err, status = run_in_repo("--github-event", event(body: "Fixes it.", **shas))
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp))
          .to eq([ "::error title=No AI attribution::commit #{shas[:head][0, 12]}: committer: Claude <noreply@anthropic.com>" ])
      end

      it "tests the identity the commit records, not the one a .mailmap shows in its place" do
        shas = one_commit_pr(author: assistant)
        File.write(File.join(@repo, ".mailmap"), "Spec <spec@example.com> Claude <noreply@anthropic.com>\n")
        out, _err, status = check_pr(shas)
        expect(status.exitstatus).to eq(1)
        expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:head][0, 12]}: author: Claude <noreply@anthropic.com>" ])
      end

      it "reads a name that is not ASCII under a C locale, and still names an assistant beside it" do
        shas = one_commit_pr(committer: assistant, author: [ "José Müller", "jm@example.com" ])
        out, err, status = check_pr(shas, vars: c_locale)
        expect([ status.exitstatus, err ]).to eq([ 1, "" ])
        expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:head][0, 12]}: committer: Claude <noreply@anthropic.com>" ])
      end

      it "does not fail a PR for an assistant-authored commit already on the target branch" do
        shas = one_commit_pr(base: { committer: assistant })
        out, _err, status = run_in_repo("--github-event", event(body: "Fixes it.", **shas))
        expect([ status.exitstatus, out ]).to eq([ 0, "" ])
      end

      {
        "dependabot" => [ "dependabot[bot]", "49699333+dependabot[bot]@users.noreply.github.com" ],
        "GitHub's web committer" => [ "GitHub", "noreply@github.com" ],
        "a person whose name only starts with the word" => [ "Claudette Colvin", "cc@example.com" ],
        "a person whose name only ends with the word" => [ "Marieclaude Roy", "mr@example.com" ],
        "a person whose address, not name, holds the word" => [ "C. Monet", "claude@example.com" ],
        "an address at a domain that only ends like the assistant's" => [ "Dev", "dev@notanthropic.com" ]
      }.each do |label, who|
        it "accepts #{label} as author and committer" do
          shas = one_commit_pr(committer: who)
          out, _err, status = check_pr(shas)
          expect([ status.exitstatus, out ]).to eq([ 0, "" ])
        end
      end
    end

    # What the check reads is the commit, not how this user has git show one.
    describe "under the user's own git settings" do
      # Signs anything, and names the word when asked to verify, as the real
      # gpg does for a signer whose name or address holds it.
      def sign_commits
        gpg = File.join(@repo, "fake-gpg")
        File.write(gpg, <<~SH)
          #!/bin/sh
          case "$*" in
            *--verify*) echo 'gpg: Good signature from "C. Monet <claude@example.com>"' >&2; echo '[GNUPG:] GOODSIG 0 C. Monet' ;;
            *) echo '[GNUPG:] SIG_CREATED D' >&2; printf '%s\n' '-----BEGIN PGP SIGNATURE-----' '' 'eA==' '-----END PGP SIGNATURE-----' ;;
          esac
        SH
        File.chmod(0o755, gpg)
        { "gpg.format" => "openpgp", "gpg.program" => gpg, "user.signingkey" => "x", "commit.gpgsign" => "true" }.each { |k, v| git("config", k, v) }
      end

      it "accepts a clean signed commit when git log is set to show signatures" do
        git("init", "-q", "-b", "main")
        base = commit("base")
        sign_commits
        head = commit("a clean message", committer: [ "C. Monet", "claude@example.com" ])
        git("config", "log.showSignature", "true")
        expect(Open3.capture2e("git", "log", "-1", chdir: @repo).first).to include("Good signature")

        out, err, status = run_in_repo("--commits", "#{base}..#{head}")
        expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
      end

      it "reports a name that is not ASCII as it is when git log is set to another encoding" do
        git("init", "-q", "-b", "main")
        base = commit("base")
        head = commit("a clean message", committer: [ "Spec", "spec@example.com" ], author: [ "José Claude", "jc@example.com" ])
        git("config", "i18n.logOutputEncoding", "ISO-8859-1")
        out, err, status = run_in_repo("--commits", "#{base}..#{head}")
        expect([ status.exitstatus, err ]).to eq([ 1, "" ])
        expect(out.dup.force_encoding("UTF-8")).to eq("commit #{head[0, 12]}: author: José Claude <jc@example.com>\n")
      end
    end

    it "reads a range of several commits whole, one with an empty message, and an empty range" do
      shas = build_pr("two\n\n#{trailer}")
      commit("")
      last = commit("last\n\n#{trailer}")
      out, err, status = run_in_repo("--commits", "#{shas[:base]}..#{last}")
      expect([ status.exitstatus, err ]).to eq([ 1, "" ])
      expect(out.lines.map(&:chomp)).to eq([ "commit #{shas[:second][0, 12]}:3: #{trailer}", "commit #{last[0, 12]}:3: #{trailer}" ])

      out, err, status = run_in_repo("--commits", "#{last}..#{last}")
      expect([ status.exitstatus, out, err ]).to eq([ 0, "", "" ])
    end

    it "exits 2, not 0, when git's answer is not in the form it reads" do
      build_pr("two")
      fake_bin = File.join(@repo, "fake-bin").tap { |d| Dir.mkdir(d) }
      File.write(File.join(fake_bin, "git"), "#!/bin/sh\necho 'commit 0123456789ab'\n")
      File.chmod(0o755, File.join(fake_bin, "git"))
      out, err, status = run_in_repo("--commits", "main..feature", vars: { "PATH" => "#{fake_bin}:#{ENV.fetch('PATH')}" })
      expect([ status.exitstatus, out ]).to eq([ 2, "" ])
      expect(err).to include("git rev-list answered in a form not known here")
    end

    it "exits 2, not 0, when the range cannot be read" do
      build_pr("two")
      _out, err, status = run_in_repo("--commits", "nosuchref..HEAD")
      expect(status.exitstatus).to eq(2)
      expect(err).to include("attribution_check: git rev-list")
    end
  end
end
