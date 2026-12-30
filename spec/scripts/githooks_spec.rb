# frozen_string_literal: true

require "rails_helper"
require "open3"
require "tmpdir"
require "fileutils"
require "yaml"

# sparc-o19 — the repo git hooks in .githooks/ (enabled by bin/install-git-hooks,
# which bin/setup runs).
#
# Each example makes real `git commit` calls in a throwaway repository holding
# the real hooks, the real bin/attribution_check and the real workflow files the
# pins are read from. gitleaks, bin/rubocop and uvx are fakes that log what they
# were handed and fail on a marker, so the examples prove the HOOKS' behaviour
# (staged content only, CI's pins, every failure refusing the commit) and run on
# any machine. The real tools are proven live (card notes).
RSpec.describe ".githooks" do
  root = Rails.root
  trailer = "Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
  dash = %w[/bin/dash /usr/bin/dash].find { |p| File.executable?(p) }

  def read_pin(workflow, step_name, pattern)
    steps = YAML.load_file(Rails.root.join(".github/workflows", workflow))["jobs"].values.flat_map { |job| job["steps"] || [] }
    steps.find { |step| step["name"] == step_name }.fetch("run")[pattern, 1]
  end

  let(:gitleaks_pin) { read_pin("security.yml", "Install Gitleaks", /GITLEAKS_VERSION="([0-9.]+)"/) }
  let(:ruff_pin) { read_pin("ci.yml", "Install ruff", /ruff==([0-9.]+)/) }
  # nil: the hooks keep their own #!/bin/sh (the dash leg below overrides it).
  let(:hook_interpreter) { nil }

  around do |example|
    Dir.mktmpdir("githooks-") do |dir|
      @tmp = dir
      example.run
    end
  end

  let(:repo) { File.join(@tmp, "repo") }
  let(:home) { File.join(@tmp, "home") }
  let(:log) { File.join(@tmp, "tools.log") }
  # A PATH without the Ruby toolchain: what a git GUI that skips the login
  # shell passes. The hook must find ruby (via rvm's ~/.rvm/wrappers/default)
  # and gitleaks (via ~/.local/bin) itself.
  let(:bare_path) { "/usr/bin:/bin" }
  # Tools a user's login shell puts on PATH (MacPorts' /opt/local/bin, say)
  # but a bare hook environment lacks. The fake uvx lives only here.
  let(:login_bin) { File.join(@tmp, "login-bin") }

  def write(path, content, mode: nil)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
    File.chmod(mode, path) if mode
  end

  # gitleaks: `version` prints FAKE_GITLEAKS_VERSION; `git` fails when the
  # STAGED diff holds FAKE_SECRET.
  def install_fake_gitleaks(version)
    write(File.join(home, ".local/bin/gitleaks"), <<~SH, mode: 0o755)
      #!/bin/sh
      if [ "$1" = version ]; then echo "#{version}"; exit 0; fi
      echo "gitleaks $*" >> "#{log}"
      if git diff --cached | grep -q FAKE_SECRET; then echo "leak: FAKE_SECRET" >&2; exit 1; fi
    SH
  end

  def install_fakes(gitleaks_version: gitleaks_pin)
    install_fake_gitleaks(gitleaks_version)
    # ruby through rvm's real default-wrapper dir under HOME, not through PATH.
    FileUtils.mkdir_p(File.join(home, ".rvm/wrappers/default"))
    File.symlink(RbConfig.ruby, File.join(home, ".rvm/wrappers/default/ruby"))
    # uvx: logs its arguments (and stdin, for --stdin-filename); fails on RUFF_BAD.
    write(File.join(login_bin, "uvx"), <<~SH, mode: 0o755)
      #!/bin/sh
      echo "uvx $*" >> "#{log}"
      case "$*" in *--stdin-filename*) body=$(cat); echo "stdin: $body" >> "#{log}"; printf '%s' "$body" | grep -q RUFF_BAD && exit 1; exit 0 ;; esac
      shift 2; for a in "$@"; do case "$a" in -*) ;; *) grep -q RUFF_BAD "$a" && exit 1 ;; esac; done; exit 0
    SH
    # bin/rubocop: -L lists the repo's .rb files; otherwise logs and fails on OFFENCE.
    write(File.join(repo, "bin/rubocop"), <<~SH, mode: 0o755)
      #!/bin/sh
      if [ "$1" = -L ]; then git -c core.quotePath=false ls-files --cached --others --exclude-standard | grep '\\.rb$'; exit 0; fi
      echo "rubocop $*" >> "#{log}"
      case "$*" in *--stdin*) body=$(cat); echo "stdin: $body" >> "#{log}"; printf '%s' "$body" | grep -q OFFENCE && exit 1; exit 0 ;; esac
      for a in "$@"; do case "$a" in -*) ;; *) grep -q OFFENCE "$a" && exit 1 ;; esac; done; exit 0
    SH
  end

  # A fake login shell: `$SHELL -lc CMD` runs CMD with the login PATH, as a
  # user's bash/zsh profile would set it.
  def login_shell(path_dirs, name: "login-shell")
    File.join(@tmp, name).tap do |sh|
      write(sh, "#!/bin/sh\n[ \"$1\" = -lc ] || exit 64\nPATH=\"#{path_dirs}\" exec /bin/sh -c \"$2\"\n", mode: 0o755)
    end
  end

  def env
    { "HOME" => home, "PATH" => bare_path, "SHELL" => login_shell("#{login_bin}:/usr/bin:/bin"),
      "GIT_CONFIG_GLOBAL" => File.join(@tmp, "gitconfig"),
      "GIT_CONFIG_NOSYSTEM" => "1", "GIT_AUTHOR_NAME" => "Spec", "GIT_AUTHOR_EMAIL" => "spec@example.com",
      "GIT_COMMITTER_NAME" => "Spec", "GIT_COMMITTER_EMAIL" => "spec@example.com" }
  end

  # `vars` are set on top of `env`, for the examples that need another PATH.
  def sh(*cmd, dir: repo, stdin: "", vars: {})
    Open3.capture3(env.merge(vars), *cmd, chdir: dir, stdin_data: stdin)
  end

  def git!(*args, dir: repo)
    out, err, status = sh("git", *args, dir: dir)
    raise "git #{args.join(' ')}: #{err}" unless status.success?

    out
  end

  def commit(message, dir: repo, vars: {})
    sh("git", "commit", "-q", "-m", message, dir: dir, vars: vars)
  end

  # The real bin/ scripts named, copied into dir/bin; returns dir.
  def copy_bins(dir, *bins)
    FileUtils.mkdir_p(File.join(dir, "bin"))
    bins.each { |b| FileUtils.cp(Rails.root.join("bin", b), File.join(dir, "bin")) }
    dir
  end

  def commits(dir: repo)
    git!("rev-list", "--count", "HEAD", dir: dir).to_i
  end

  before do
    FileUtils.mkdir_p(repo)
    # git commit starts `git maintenance run --auto --detach`, which can still be
    # writing under .git/objects when the temp dir is removed (ENOTEMPTY).
    write(File.join(@tmp, "gitconfig"), "[maintenance]\n\tauto = false\n")
    sh("git", "init", "-q", "-b", "main")
    FileUtils.cp_r(root.join(".githooks"), repo)
    if hook_interpreter
      %w[commit-msg pre-commit].each do |hook|
        file = File.join(repo, ".githooks", hook)
        File.write(file, File.read(file).sub(%r{\A#!/bin/sh\n}) { "#!#{hook_interpreter}\n" })
      end
    end
    copy_bins(repo, "attribution_check", "install-git-hooks")
    FileUtils.mkdir_p(File.join(repo, ".github/workflows"))
    %w[security.yml ci.yml].each { |w| FileUtils.cp(root.join(".github/workflows", w), File.join(repo, ".github/workflows")) }
    FileUtils.cp(root.join(".gitleaks.toml"), repo)
    install_fakes
    git!("add", "-A")
    git!("-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "base")
    _out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks")
    raise err unless status.success?
    File.delete(log) if File.exist?(log)
  end

  def stage(path, content)
    write(File.join(repo, path), content)
    git!("add", "--", path)
  end

  def tool_log
    File.exist?(log) ? File.read(log) : ""
  end

  # The hooks say #!/bin/sh, which is bash on macOS and dash on Debian and
  # Ubuntu (CI's runners). Every hook example runs twice: as written, and with
  # the shebang pointed at dash, so a bashism fails here on any host that has
  # dash, macOS included (/bin/dash). Without dash the leg is skipped locally
  # and fails in CI.
  { "/bin/sh" => nil, "dash" => dash }.each do |name, interpreter|
    context "run by #{name}", skip: (name == "dash" && !interpreter && !ENV["CI"] && "dash is not installed") do
      let(:hook_interpreter) { name == "dash" ? (interpreter or raise "dash is required in CI and was not found") : nil }

      it "runs the hooks under #{name}" do
        shebangs = %w[commit-msg pre-commit].map { |h| File.foreach(File.join(repo, ".githooks", h)).first.chomp }
        expect(shebangs).to eq([ "#!#{hook_interpreter || '/bin/sh'}" ] * 2)
      end

      describe "commit-msg" do
        it "refuses a message carrying an attribution trailer, and records nothing" do
          stage("a.txt", "a\n")
          _out, err, status = commit("fix: a thing\n\n#{trailer}")
          expect(status).not_to be_success
          expect(err).to include("stdin:3: #{trailer}",
                                 "the commit message carries assistant attribution (line above, counted from the top of the message).",
                                 "Remove it and commit again. See docs/dev/issue_rules.md; --no-verify is not a workaround: CI checks every commit on the PR.")
          expect(commits).to eq(1)
        end

        it "accepts a message that only names CLAUDE.md" do
          stage("a.txt", "a\n")
          _out, err, status = commit("docs: CLAUDE.md names Rails 8.1.4.1")
          expect([ status.success?, err ]).to eq([ true, "" ])
          expect(commits).to eq(2)
        end

        it "checks comment lines, which `git commit -m` records" do
          # A session link is attribution anywhere on a line, so a # in front
          # does not hide it from the record.
          link = "# see https://claude.ai/code/session_01Abc"
          stage("a.txt", "a\n")
          _out, err, status = commit("fix: a thing\n\n#{link}")
          expect(status).not_to be_success
          expect(err).to include("stdin:3: #{link}", "the commit message carries assistant attribution")
          expect(commits).to eq(1)
        end

        # sparc-jg4: the trailer forms are matched at the start of a line, and a
        # # in front must not hide one: `git commit -m` records the line.
        it "refuses a -m message whose only attribution is a # trailer, and records nothing" do
          hidden = "# #{trailer}"
          stage("a.txt", "a\n")
          _out, err, status = commit("fix: a thing\n\n#{hidden}")
          expect(status).not_to be_success
          expect(err).to include("stdin:3: #{hidden}", "the commit message carries assistant attribution")
          expect(commits).to eq(1)
        end

        it "passes git's own editor comments" do
          message = File.join(@tmp, "MSG")
          write(message, "fix: a thing\n\n# Please enter the commit message for your changes. Lines starting\n" \
                         "# with '#' will be ignored, and an empty message aborts the commit.\n#\n" \
                         "# On branch main\n# Changes to be committed:\n#\tnew file:   CLAUDE.md\n#\n")
          _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
          expect([ status.success?, err ]).to eq([ true, "" ])
        end

        it "checks a message with backslashes in it whole" do
          # Single quotes keep the backslashes; `echo` would stop at \c.
          subject = 'fix: path C:\code\new'
          expect(subject).to include("\\c")
          stage("a.txt", "a\n")
          _out, err, status = commit("#{subject}\n\n#{trailer}")
          expect(status).not_to be_success
          expect(err).to include("the commit message carries assistant attribution")
        end

        # git's scissors line is exactly this; near misses are ordinary lines
        # that git records, so they must not cut the check short.
        scissors = "# #{'-' * 24} >8 #{'-' * 24}"
        {
          "a short dash run" => "# --- >8 ---",
          "25 dashes" => "# #{'-' * 25} >8 #{'-' * 25}",
          "trailing text" => "#{scissors} x",
          "a leading space" => " #{scissors}",
          "another comment character" => scissors.sub("#", ";")
        }.each do |kind, near_miss|
          it "does not treat a scissors near miss (#{kind}) as the scissors" do
            message = File.join(@tmp, "MSG")
            write(message, "fix: a thing\n\n#{near_miss}\n#{trailer}\n")
            _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
            expect(status).not_to be_success
            expect(err).to include("the commit message carries assistant attribution")
          end
        end

        it "does not treat any one-character edit of the scissors line as the scissors" do
          # Every deletion, repetition and replacement of a single character,
          # so a loosened pattern (fewer or more dashes, optional spaces, any
          # character for 8, a tab for the space) cannot pass unnoticed.
          variants = scissors.each_char.with_index.flat_map do |char, i|
            [ scissors[0, i] + scissors[i + 1..],
              scissors[0, i] + char + scissors[i..],
              scissors[0, i] + (char == "-" ? "=" : (char == " " ? "\t" : "x")) + scissors[i + 1..] ]
          end.uniq - [ scissors ]
          message = File.join(@tmp, "MSG")
          passed = variants.select do |variant|
            write(message, "fix: a thing\n\n#{variant}\n#{trailer}\n")
            sh(File.join(repo, ".githooks/commit-msg"), message)[2].success?
          end
          expect(variants.size).to eq(70) # 55 characters; edits inside a dash run coincide
          expect(passed).to eq([])
        end

        it "checks lines after git's editor instructions, which `git commit -m` records" do
          stage("a.txt", "a\n")
          _out, err, status = commit("fix: a thing\n\n# Please enter the commit message for your changes.\n#{trailer}")
          expect(status).not_to be_success
          expect(err).to include("the commit message carries assistant attribution")
        end

        it "ignores a `commit -v` diff below the scissors line, as git does" do
          # A diff context line starts with a space, so a trailer quoted in a file
          # being committed (this spec has some) would match if it were checked.
          message = File.join(@tmp, "MSG")
          write(message, "fix: a thing\n\n# ------------------------ >8 ------------------------\n" \
                         "# Do not modify or remove the line above.\ndiff --git a/x b/x\n #{trailer}\n")
          _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
          expect([ status.success?, err ]).to eq([ true, "" ])
        end

        it "ignores the whole diff, however far below the scissors line" do
          message = File.join(@tmp, "MSG")
          write(message, "fix: a thing\n\n#{scissors}\n" + Array.new(20) { |i| " line #{i}\n" }.join + " #{trailer}\n")
          _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
          expect([ status.success?, err ]).to eq([ true, "" ])
        end

        it "cuts at a scissors line on the first line too" do
          message = File.join(@tmp, "MSG")
          write(message, "#{scissors}\n #{trailer}\n")
          _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
          expect([ status.success?, err ]).to eq([ true, "" ])
        end

        it "still refuses a trailer above the scissors line" do
          message = File.join(@tmp, "MSG")
          write(message, "fix: a thing\n\n#{trailer}\n# ------------------------ >8 ------------------------\ndiff\n")
          _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
          expect(status).not_to be_success
          expect(err).to include("the commit message carries assistant attribution")
        end

        it "reports a checker that cannot run as such, never as attribution, and refuses" do
          # The real checker turns every error into exit 2 (its spec proves it).
          write(File.join(repo, "bin/attribution_check"), "warn 'attribution_check: boom'\nexit 2\n")
          stage("a.txt", "a\n")
          _out, err, status = commit("fix: clean message")
          expect(status).not_to be_success
          expect(err).to include("attribution_check: boom", "bin/attribution_check could not run its self-test (exit 2, above), so the message was not checked")
          expect(err).not_to include("carries assistant attribution")
        end

        # 127 is what a missing ruby gives; 3 is any other code.
        [ 127, 3 ].each do |code|
          it "refuses when the self-test exits #{code} even if the message run would pass" do
            # Only the self-test's own refusal can stop this commit.
            write(File.join(repo, "bin/attribution_check"),
                  "exit #{code} if $stdin.read.include?('noreply@anthropic.com')\nexit 0\n")
            stage("a.txt", "a\n")
            _out, err, status = commit("fix: clean message")
            expect(status).not_to be_success
            expect(err).to include("bin/attribution_check could not run its self-test (exit #{code}, above), so the message was not checked")
            expect(commits).to eq(1)
          end
        end

        it "self-tests the checker even for an empty message" do
          write(File.join(repo, "bin/attribution_check"), "warn 'attribution_check: boom'\nexit 2\n")
          message = File.join(@tmp, "MSG")
          write(message, "")
          _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
          expect(status).not_to be_success
          expect(err).to include("could not run its self-test (exit 2, above)")
        end

        it "reports a directory in the checker's place as missing" do
          File.delete(File.join(repo, "bin/attribution_check"))
          FileUtils.mkdir_p(File.join(repo, "bin/attribution_check"))
          message = File.join(@tmp, "MSG")
          write(message, "fix: clean message\n")
          _out, err, status = sh(File.join(repo, ".githooks/commit-msg"), message)
          expect(status).not_to be_success
          expect(err).to include("commit-msg: bin/attribution_check is missing, so the message was not checked")
          expect(err).not_to include("carries assistant attribution")
        end

        # 2 is the real checker's could-not-check code; 3 proves the hook prints the
        # code it got rather than assuming 2.
        [ 2, 3 ].each do |code|
          it "reports a checker that passes its self-test but exits #{code} on this message as such, and refuses" do
            # Flags the self-test trailer, then fails on the real message.
            write(File.join(repo, "bin/attribution_check"),
                  "exit 1 if $stdin.read.include?('noreply@anthropic.com')\nwarn 'attribution_check: boom'\nexit #{code}\n")
            stage("a.txt", "a\n")
            _out, err, status = commit("fix: clean message")
            expect(status).not_to be_success
            expect(err).to include("attribution_check: boom", "bin/attribution_check could not run (exit #{code}, above), so the message was not checked")
            expect(err).not_to include("carries assistant attribution", "self-test")
          end
        end

        it "reports a missing checker as such, not as attribution (ruby exits 1 for a missing script)" do
          File.delete(File.join(repo, "bin/attribution_check"))
          stage("a.txt", "a\n")
          _out, err, status = commit("fix: clean message")
          expect(status).not_to be_success
          expect(err).to include("commit-msg: bin/attribution_check is missing, so the message was not checked")
          expect(err).not_to include("carries assistant attribution")
        end

        # A checker that exits 0 on everything would let attribution through
        # silently, so the hook first runs it on a known trailer.
        {
          "empty" => ->(_real) { "" },
          "cut off before its entry point" => ->(real) { real[/\A.*?(?=^if \$PROGRAM_NAME == __FILE__$)/m] }
        }.each do |kind, gut|
          it "refuses when the checker is #{kind} and passes a known trailer, saying so" do
            path = File.join(repo, "bin/attribution_check")
            gutted = gut.call(File.read(path))
            expect(gutted).not_to be_nil
            File.write(path, gutted)
            stage("a.txt", "a\n")
            _out, err, status = commit("fix: x\n\n#{trailer}")
            expect(status).not_to be_success
            expect(err).to include("commit-msg: bin/attribution_check failed its self-test (exit 0 on a known trailer), so the message was not checked")
            expect(err).not_to include("carries assistant attribution")
            expect(commits).to eq(1)
          end
        end

        it "works in a git worktree" do
          worktree = File.join(@tmp, "wt")
          git!("worktree", "add", "-q", "-b", "wt", worktree)
          write(File.join(worktree, "b.txt"), "b\n")
          git!("add", "b.txt", dir: worktree)
          _out, _err, refused = commit("fix\n\n#{trailer}", dir: worktree)
          File.delete(log) if File.exist?(log)
          write(File.join(worktree, "app/w.rb"), "fine\n")
          git!("add", "app/w.rb", dir: worktree)
          _out, err, accepted = commit("fix: clean", dir: worktree)
          expect([ refused.success?, accepted.success?, err ]).to eq([ false, true, "" ])
          # pre-commit's checks really ran in the worktree, not just commit-msg.
          expect(tool_log).to include("gitleaks git --pre-commit --staged", "rubocop --force-exclusion app/w.rb")
        end

        it "refuses in a git worktree when a staged file fails a check" do
          worktree = File.join(@tmp, "wt2")
          git!("worktree", "add", "-q", "-b", "wt2", worktree)
          write(File.join(worktree, "app/bad.rb"), "OFFENCE\n")
          git!("add", "app/bad.rb", dir: worktree)
          _out, err, status = commit("feat: bad", dir: worktree)
          expect(status).not_to be_success
          expect(err).to include("rubocop offences")
        end
      end

      describe "pre-commit" do
        it "refuses a staged secret (gitleaks on the staged diff, with the repo config)" do
          stage("app/x.rb", "TOKEN = 'FAKE_SECRET'\n")
          _out, err, status = commit("feat: x")
          expect(status).not_to be_success
          expect(err).to include("gitleaks found a secret")
          expect(tool_log).to include("gitleaks git --pre-commit --staged --redact --no-banner --config .gitleaks.toml .")
        end

        it "refuses when gitleaks is not CI's pinned version, naming the pin" do
          install_fake_gitleaks("8.0.0")
          stage("a.txt", "a\n")
          _out, err, status = commit("feat: x")
          expect(status).not_to be_success
          expect(err).to include("gitleaks #{gitleaks_pin} is required (CI's pin); found 8.0.0")
        end

        it "refuses a rubocop offence in a staged file, and passes a clean one" do
          stage("app/bad.rb", "OFFENCE\n")
          _out, _err, refused = commit("feat: bad")
          git!("rm", "-q", "--cached", "app/bad.rb")
          stage("app/good.rb", "good\n")
          _out, err, accepted = commit("feat: good")
          expect([ refused.success?, accepted.success?, err ]).to eq([ false, true, "" ])
        end

        it "refuses, rather than skipping rubocop, when bin/rubocop cannot list its targets" do
          write(File.join(repo, "bin/rubocop"), "#!/bin/sh\nexit 1\n", mode: 0o755)
          stage("app/r.rb", "fine\n")
          _out, err, status = commit("feat: r")
          expect(status).not_to be_success
          expect(err).to include("bin/rubocop could not list its target files")
        end

        it "lints only staged files rubocop targets: not unstaged edits, not non-Ruby files" do
          stage("app/untouched.rb", "clean\n")
          git!("-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "tracked")
          File.delete(log) if File.exist?(log)
          write(File.join(repo, "app/untouched.rb"), "OFFENCE, edited but not staged\n")
          stage("app/one.rb", "one\n")
          stage("README.md", "OFFENCE in prose\n")
          _out, err, status = commit("feat: one")
          expect([ status.success?, err ]).to eq([ true, "" ])
          expect(tool_log.lines.grep(/^rubocop /)).to eq([ "rubocop --force-exclusion app/one.rb\n" ])
        end

        it "checks the staged copy of a partly staged file, not the working tree" do
          stage("app/p.rb", "OFFENCE\n")
          write(File.join(repo, "app/p.rb"), "fixed in the working tree only\n")
          _out, _err, status = commit("feat: p")
          expect(status).not_to be_success
          expect(tool_log).to include("rubocop --force-exclusion --stdin app/p.rb", "stdin: OFFENCE")
        end

        it "passes a partly staged file whose staged copy is clean" do
          stage("app/q.rb", "clean\n")
          write(File.join(repo, "app/q.rb"), "OFFENCE not staged\n")
          _out, err, status = commit("feat: q")
          expect([ status.success?, err ]).to eq([ true, "" ])
        end

        it "checks a file that was renamed and edited (git status R)" do
          body = (1..20).map { |i| "line_#{i} = #{i}\n" }.join
          stage("app/old.rb", body)
          git!("-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "tracked")
          File.delete(log) if File.exist?(log)
          git!("mv", "app/old.rb", "app/new.rb")
          stage("app/new.rb", body.sub("line_20 = 20", "OFFENCE"))
          expect(git!("diff", "--cached", "--name-status")).to start_with("R")
          _out, err, status = commit("refactor: rename")
          expect(status).not_to be_success
          expect(err).to include("rubocop offences")
          expect(tool_log.lines.grep(/^rubocop /)).to eq([ "rubocop --force-exclusion app/new.rb\n" ])
        end

        it "checks a staged path with glob characters as itself, not as the files it would match" do
          stage("app/a.rb", "clean\n")
          stage("app/b.rb", "clean\n")
          git!("-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "tracked")
          File.delete(log) if File.exist?(log)
          stage("app/[ab].rb", "OFFENCE\n")
          _out, err, status = commit("feat: bracketed name")
          expect(status).not_to be_success
          expect(err).to include("rubocop offences")
          expect(tool_log.lines.grep(/^rubocop /)).to eq([ "rubocop --force-exclusion app/[ab].rb\n" ])
        end

        it "checks a symlink replaced by a file (git status T) for secrets" do
          FileUtils.mkdir_p(File.join(repo, "app"))
          File.symlink("elsewhere", File.join(repo, "app/link.rb"))
          git!("add", "app/link.rb")
          git!("-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "tracked link")
          File.delete(log) if File.exist?(log)
          File.delete(File.join(repo, "app/link.rb"))
          stage("app/link.rb", "FAKE_SECRET\n")
          expect(git!("diff", "--cached", "--name-status")).to start_with("T")
          _out, err, status = commit("chore: link to file")
          expect(status).not_to be_success
          expect(err).to include("gitleaks found a secret")
        end

        it "passes a commit that only deletes files, or is empty, without running a tool" do
          stage("app/gone.rb", "OFFENCE\n")
          git!("-c", "core.hooksPath=/dev/null", "commit", "-q", "-m", "tracked")
          File.delete(log) if File.exist?(log)
          git!("rm", "-q", "app/gone.rb")
          _out, err, deleted = commit("chore: remove gone.rb")
          _out, err_empty, empty = sh("git", "commit", "-q", "--allow-empty", "-m", "chore: empty")
          expect([ deleted.success?, err, empty.success?, err_empty ]).to eq([ true, "", true, "" ])
          expect(tool_log).to eq("")
        end

        it "checks the staged copy of a partly staged suite .py file under its own name" do
          stage("tests/api/test_p.py", "RUFF_BAD\n")
          write(File.join(repo, "tests/api/test_p.py"), "fixed in the working tree only\n")
          _out, err, status = commit("test: p")
          expect(status).not_to be_success
          expect(err).to include("ruff findings in the staged copy of tests/api/test_p.py")
          expect(tool_log.lines.grep(/^uvx /)).to eq([ "uvx ruff@#{ruff_pin} check --force-exclude --stdin-filename tests/api/test_p.py -\n" ])
        end

        it "handles a staged path with spaces and an em dash" do
          stage("app/ACME HR — x.rb", "OFFENCE\n")
          _out, _err, status = commit("feat: spaced")
          expect(status).not_to be_success
          expect(tool_log).to include("rubocop --force-exclusion app/ACME HR — x.rb")
        end

        it "runs ruff at CI's pin on staged suite .py files only, and refuses findings" do
          stage("tests/api/test_x.py", "RUFF_BAD\n")
          stage("scripts/other.py", "RUFF_BAD\n")
          _out, err, status = commit("test: x")
          expect(status).not_to be_success
          expect(err).to include("ruff findings")
          expect(tool_log.lines.grep(/^uvx /)).to eq([ "uvx ruff@#{ruff_pin} check --force-exclude tests/api/test_x.py\n" ])
        end

        it "finds uv through the user's login shell when the hook's PATH lacks it" do
          stage("tests/api/test_w.py", "clean\n")
          _out, err, status = commit("test: w")
          expect([ status.success?, err ]).to eq([ true, "" ])
          expect(tool_log).to include("uvx ruff@#{ruff_pin} check --force-exclude tests/api/test_w.py")
        end

        it "is not confused by a login profile that prints text" do
          noisy = File.join(@tmp, "noisy-shell")
          write(noisy, "#!/bin/sh\necho 'Welcome! PATH=/nowhere'\nPATH=\"#{login_bin}:/usr/bin:/bin\" exec /bin/sh -c \"$2\"\n", mode: 0o755)
          stage("tests/api/test_v.py", "clean\n")
          _out, err, status = Open3.capture3(env.merge("SHELL" => noisy), "git", "commit", "-q", "-m", "test: v", chdir: repo)
          expect([ status.success?, err ]).to eq([ true, "" ])
        end

        it "refuses staged Python when uv is missing, saying so rather than reporting findings" do
          File.delete(File.join(login_bin, "uvx"))
          stage("tests/api/test_z.py", "clean\n")
          _out, err, status = commit("test: z")
          expect(status).not_to be_success
          expect(err).to include("uv (uvx) is required to run ruff #{ruff_pin}")
          expect(err).not_to include("ruff findings")
        end

        it "runs every check and reports each failure, not only the first" do
          stage("app/bad.rb", "TOKEN = 'FAKE_SECRET' # OFFENCE\n")
          stage("tests/ui-smoke/test_y.py", "RUFF_BAD\n")
          _out, err, status = commit("feat: all bad")
          expect(status).not_to be_success
          expect(err).to include("gitleaks found a secret", "rubocop offences", "ruff findings")
        end
      end

      describe "pins (the hooks and CI cannot run different versions)" do
        it "reads gitleaks and ruff versions from the workflow lines CI installs them with" do
          out, err, status = Open3.capture3(env, hook_interpreter || "sh", "-c", ". .githooks/lib/env.sh && gitleaks_pin && ruff_pin", chdir: root.to_s)
          expect([ status.success?, err ]).to eq([ true, "" ])
          expect(out.lines.map(&:chomp)).to eq([ gitleaks_pin, ruff_pin ])
        end

        it "keeps no version number of its own in any hook file" do
          hook_files = Dir[root.join(".githooks/**/*")].select { |f| File.file?(f) }
          expect(hook_files.grep_v(/\.githooks\/(pre-commit|commit-msg|lib\/env\.sh)$/)).to eq([])
          expect(hook_files.flat_map { |f| File.read(f).scan(/\b\d+\.\d+\.\d+\b/) }).to eq([])
        end
      end

      # sparc-27a — a hook runs the Ruby .ruby-version names, wherever that Ruby
      # is: a contributor whose terminal has it on PATH is not handed a version
      # manager's default instead, and a git GUI's bare PATH still finds it. The
      # fakes answer the version question and otherwise print their own path,
      # so only the choice is tested; the wanted version is one no real ruby on
      # any machine reports.
      describe "ruby (.ruby-version decides which one a hook runs)" do
        let(:wanted) { "9.8.7" }
        let(:other) { "1.2.3" }
        let(:terminal_bin) { File.join(@tmp, "terminal-bin") }
        let(:terminal_path) { "#{terminal_bin}:#{bare_path}" }
        let(:terminal_ruby) { File.join(terminal_bin, "ruby") }
        let(:first_bin) { File.join(@tmp, "first-bin") }
        let(:rvm_default) { File.join(home, ".rvm/wrappers/default") }
        let(:local_bin) { File.join(home, ".local/bin") }
        # Where a hook keeps its one-file directory: in the git directory of
        # the work tree it runs in (git reports the resolved path).
        let(:launcher_dir) { File.join(File.realpath(repo), ".git/sparc-hook-ruby") }
        let(:launcher) { File.join(launcher_dir, "ruby") }

        # rm_f first: install_fakes leaves a symlink to the real ruby in
        # rvm_default, and writing through it would overwrite that ruby.
        def fake_ruby(dir, version, extra = "")
          FileUtils.rm_f(File.join(dir, "ruby"))
          write(File.join(dir, "ruby"), <<~SH, mode: 0o755)
            #!/bin/sh
            #{extra}case "$1" in --disable=all) printf '%s' '#{version}' ;; *) printf '%s\\n' "$0" ;; esac
          SH
        end

        def fake_gitleaks(dir)
          write(File.join(dir, "gitleaks"), "#!/bin/sh\nexit 0\n", mode: 0o755)
        end

        # What a script prints once it has sourced env.sh, as a hook does.
        # `login` is the PATH the login shell reports, when not the default
        # fake's (which puts /usr/bin, and any system ruby in it, first).
        def sourced(script, path: terminal_path, login: nil, dir: repo)
          vars = { "PATH" => path }
          vars["SHELL"] = login_shell(login, name: "terminal-login-shell") if login
          out, err, status = sh(hook_interpreter || "sh", "-c", ". .githooks/lib/env.sh && #{script}", dir: dir, vars: vars)
          expect([ status.success?, err ]).to eq([ true, "" ])
          out.lines.map(&:chomp)
        end

        # The ruby a hook starts (the fake says which file it is), and what
        # `gitleaks` resolves to.
        def resolved(**) = sourced("ruby && command -v gitleaks", **)

        def path_in_hook(**) = sourced('printf "%s\n" "$PATH"', **).first

        # The usual case: a version manager's default is another version, and
        # the terminal's own PATH holds the project's.
        before do
          write(File.join(repo, ".ruby-version"), "ruby-#{wanted}\n")
          fake_ruby(rvm_default, other)
          fake_ruby(terminal_bin, wanted)
        end

        it "runs the terminal's matching Ruby, not a version manager's default of another version" do
          expect(resolved.first).to eq(terminal_ruby)
        end

        it "finds the matching Ruby under HOME from a bare PATH, past an earlier one of another version" do
          fake_ruby(File.join(home, ".rbenv/shims"), wanted)
          expect(resolved(path: bare_path).first).to eq(File.join(home, ".rbenv/shims/ruby"))
        end

        it "reads a .ruby-version that has no ruby- prefix" do
          write(File.join(repo, ".ruby-version"), "#{wanted}\n")
          expect(resolved.first).to eq(terminal_ruby)
        end

        it "reads only the first line of .ruby-version, without the carriage return a Windows editor leaves" do
          write(File.join(repo, ".ruby-version"), "ruby-#{wanted}\r\n#{other}\n")
          expect(resolved.first).to eq(terminal_ruby)
        end

        it "puts the matching Ruby ahead of one of another version in ~/.local/bin" do
          fake_ruby(local_bin, other)
          expect(resolved.first).to eq(terminal_ruby)
        end

        # Only the ruby is promoted, never its directory: a tool that sits
        # beside the chosen Ruby does not move ahead of anything.
        it "does not let a gitleaks beside the Ruby shadow the pinned one in ~/.local/bin" do
          fake_gitleaks(terminal_bin)
          expect(resolved).to eq([ terminal_ruby, File.join(local_bin, "gitleaks") ])
        end

        # Where a contributor without sudo keeps tools: their own Ruby of
        # another version, and the pinned gitleaks, both in ~/.local/bin.
        it "does not let it shadow the pinned one when ~/.local/bin holds a ruby of another version too" do
          fake_ruby(local_bin, other)
          fake_gitleaks(terminal_bin)
          expect(resolved).to eq([ terminal_ruby, File.join(local_bin, "gitleaks") ])
        end

        it "does not let it shadow one in any other directory ahead of every ruby either" do
          File.delete(File.join(rvm_default, "ruby"))
          File.delete(File.join(home, ".local/bin/gitleaks"))
          fake_gitleaks(first_bin)
          fake_ruby(File.join(@tmp, "other-bin"), other)
          fake_gitleaks(terminal_bin)
          path = "#{first_bin}:#{File.join(@tmp, 'other-bin')}:#{terminal_path}"
          expect(resolved(path: path, login: path)).to eq([ terminal_ruby, File.join(first_bin, "gitleaks") ])
        end

        it "leaves PATH alone when the first ruby on it already matches" do
          File.delete(File.join(rvm_default, "ruby"))
          File.delete(File.join(home, ".local/bin/gitleaks"))
          fake_gitleaks(first_bin)
          fake_gitleaks(terminal_bin)
          path = "#{first_bin}:#{terminal_path}"
          expect(resolved(path: path, login: path)).to eq([ terminal_ruby, File.join(first_bin, "gitleaks") ])
          with_version = path_in_hook(path: path, login: path)
          File.delete(File.join(repo, ".ruby-version"))
          expect(with_version).to eq(path_in_hook(path: path, login: path))
        end

        it "changes PATH only by putting one directory, holding nothing but ruby, at the front" do
          fake_ruby(local_bin, other)
          path = path_in_hook
          File.delete(File.join(repo, ".ruby-version"))
          expect(path).to eq("#{launcher_dir}:#{path_in_hook}")
          expect(Dir.children(launcher_dir)).to eq([ "ruby" ])
          # No empty entry: that would be the current directory.
          expect(path).not_to match(/::|:\z/)
        end

        it "runs a matching Ruby whose path holds a space and a quote" do
          odd = File.join(@tmp, "it's here")
          fake_ruby(terminal_bin, other)
          fake_ruby(odd, wanted)
          expect(resolved(path: "#{terminal_path}:#{odd}").first).to eq(File.join(odd, "ruby"))
        end

        it "hands the Ruby every argument as it was given" do
          write(File.join(repo, ".ruby-version"), "ruby-#{RUBY_VERSION}\n")
          path = "#{File.dirname(RbConfig.ruby)}:#{bare_path}"
          out = sourced(%q(ruby -e 'p ARGV' 'a b' "c'd" '' '*'), path: path)
          expect([ File.exist?(launcher), out ]).to eq([ true, [ %q(["a b", "c'd", "", "*"]) ] ])
        end

        it "writes the launcher once, and again only when the project's Ruby is another file" do
          expect(resolved.first).to eq(terminal_ruby)
          written = File.stat(launcher).ino
          expect(resolved.first).to eq(terminal_ruby)
          expect(File.stat(launcher).ino).to eq(written)

          fake_ruby(terminal_bin, other)
          fake_ruby(File.join(home, ".rbenv/shims"), wanted)
          expect(resolved.first).to eq(File.join(home, ".rbenv/shims/ruby"))
        end

        # A hook that starts another one hands it a PATH with the launcher on
        # it. Chosen as the project's Ruby, it would be written to start itself.
        it "never takes a launcher for the project's Ruby" do
          sourced("true")
          sourced("true", path: "#{launcher_dir}:#{terminal_path}")
          expect(File.read(launcher)).to include(terminal_ruby)
          expect(resolved(path: "#{launcher_dir}:#{terminal_path}").first).to eq(terminal_ruby)
        end

        it "never takes one written with a trailing slash either" do
          %w[/ // /.].each do |tail|
            sourced("true")
            sourced("true", path: "#{launcher_dir}#{tail}:#{terminal_path}")
            # Read, not run: one that starts itself never returns.
            expect(File.read(launcher)).to include("'#{terminal_ruby}'")
          end
        end

        # The other work tree's project may want another Ruby. Its launcher is
        # ahead of every ruby the hook would find for itself, also where the
        # first of those is the right one, or no version is asked for.
        it "does not run the launcher of another work tree whose hook started this one" do
          theirs = File.join(@tmp, "theirs/.git/sparc-hook-ruby")
          fake_ruby(theirs, other)
          File.delete(File.join(rvm_default, "ruby"))
          handed = { path: "#{theirs}:#{terminal_path}", login: login_bin }
          expect(resolved(**handed).first).to eq(terminal_ruby)

          File.delete(File.join(repo, ".ruby-version"))
          expect(resolved(**handed).first).to eq(terminal_ruby)
        end

        it "takes nothing else off the PATH it was handed with a launcher on it" do
          expect(path_in_hook(path: "#{terminal_path}:#{launcher_dir}:#{first_bin}"))
            .to eq(path_in_hook(path: "#{terminal_path}:#{first_bin}"))
        end

        # mise's shim installs a version it is asked for and does not have:
        # asking a ruby for its version would build one in mid-commit.
        it "tells mise not to install a Ruby, when it asks for the version and for the rest of the hook" do
          asked = File.join(@tmp, "mise-setting")
          fake_ruby(File.join(home, ".local/share/mise/shims"), other, "echo \"${MISE_AUTO_INSTALL-unset}\" >> '#{asked}'\n")
          expect(sourced('echo "${MISE_AUTO_INSTALL-unset}"')).to eq([ "false" ])
          expect(File.read(asked)).to eq("false\n")
        end

        it "keeps a launcher for each work tree, in that work tree's own git directory" do
          tree = File.join(@tmp, "tree")
          git!("worktree", "add", "-q", tree, "-b", "tree")
          write(File.join(tree, ".ruby-version"), "#{wanted}\n")
          File.delete(File.join(repo, ".ruby-version"))
          expect(resolved(dir: tree).first).to eq(terminal_ruby)
          expect(Dir[File.join(repo, ".git/**/sparc-hook-ruby/ruby")]).to eq([ File.join(repo, ".git/worktrees/tree/sparc-hook-ruby/ruby") ])
        end

        it "keeps the order it had when no Ruby matches" do
          fake_ruby(terminal_bin, "4.5.6")
          expect(resolved.first).to eq(File.join(rvm_default, "ruby"))
        end

        it "keeps the order it had when there is no .ruby-version, whatever a ruby answers" do
          File.delete(File.join(repo, ".ruby-version"))
          fake_ruby(terminal_bin, "") # one that cannot say: no version is not a match for no .ruby-version
          expect(resolved.first).to eq(File.join(rvm_default, "ruby"))
        end

        # No RubyGems and no RUBYOPT in the question: quick, and the
        # interpreter's own answer.
        it "starts each ruby once, however many times its directory is on PATH, and bare" do
          starts = File.join(@tmp, "ruby-starts")
          fake_ruby(terminal_bin, "4.5.6", "echo \"$1\" >> '#{starts}'\n")
          resolved(path: "#{terminal_path}:#{terminal_bin}", login: terminal_path)
          expect(File.read(starts)).to eq("--disable=all\n")
        end

        it "checks a commit with the matching Ruby when the version manager's default cannot run the checker" do
          write(File.join(repo, ".ruby-version"), "ruby-#{RUBY_VERSION}\n")
          git!("add", ".ruby-version")
          real = { "PATH" => "#{File.dirname(RbConfig.ruby)}:#{bare_path}" }

          _out, err, status = commit("clean", vars: real)
          expect([ status.success?, err ]).to eq([ true, "" ])

          stage("b.txt", "b\n")
          _out, err, status = commit("x\n\n#{trailer}", vars: real)
          expect(status.success?).to be(false)
          expect(err).to include(trailer)
        end
      end
    end
  end

  describe "bin/install-git-hooks" do
    it "points core.hooksPath at .githooks and is idempotent" do
      2.times { sh(RbConfig.ruby, "bin/install-git-hooks") }
      expect(git!("config", "--get-all", "core.hooksPath").lines).to eq([ ".githooks\n" ])
    end

    it "is run by bin/setup" do
      expect(root.join("bin/setup").read).to match(%r{^\s*system!\(?\s*"bin/install-git-hooks"\)?$})
    end

    # sparc-27a — bin/setup runs this before db:prepare, and it used to raise
    # wherever `git config` fails, so set-up stopped there in a source archive
    # or an image built without .git.
    def plain_copy(*bins) = copy_bins(File.join(@tmp, "plain"), *bins)

    # No repository above the copy is consulted, wherever the temp dir lives.
    def outside_git = { "GIT_CEILING_DIRECTORIES" => @tmp }

    it "says the hooks were not enabled, and exits 0, outside a git work tree" do
      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", dir: plain_copy("install-git-hooks"), vars: outside_git)
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out.lines.size).to eq(1)
      expect(out).to match(/\AGit hooks not enabled: .* is not the top of a git work tree/)
    end

    def expect_clone_refused(dir)
      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", dir: dir, vars: outside_git)
      expect(status.exitstatus).not_to eq(0)
      # git's wording differs from one version to the next: compare with what
      # this git says here, not with a quoted message.
      _out, git_says, git_status = sh("git", "rev-parse", "--show-prefix", dir: dir, vars: outside_git)
      expect([ git_status.success?, git_says.empty? ]).to eq([ false, false ])
      expect(err).to eq("bin/install-git-hooks: git cannot open this clone, so the hooks were not enabled.\n#{git_says}")
      expect(out).to eq("")
    end

    it "fails, with git's own error, in a clone git cannot open (never 'not enabled' and carry on)" do
      dir = plain_copy("install-git-hooks")
      write(File.join(dir, ".git"), "gitdir: #{File.join(@tmp, 'gone')}\n")
      expect_clone_refused(dir)
    end

    it "says the hooks were not enabled, and exits 0, when git is not on PATH" do
      no_git = File.join(@tmp, "no-git").tap { |d| FileUtils.mkdir_p(d) }
      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", vars: { "PATH" => no_git })
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out.lines.size).to eq(1)
      expect(out).to match(/\AGit hooks not enabled: git is not on PATH/)
    end

    it "leaves the enclosing repository's hooks alone when the copy sits inside another work tree" do
      git!("config", "core.hooksPath", "their-hooks")
      nested = copy_bins(File.join(repo, "vendor/sparc"), "install-git-hooks")

      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", dir: nested)
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out).to match(/\AGit hooks not enabled: .* is not the top of a git work tree/)
      expect(git!("config", "--get-all", "core.hooksPath").lines).to eq([ "their-hooks\n" ])
    end

    # A real clone is never told "not enabled" for a reason that is not true of
    # it, with set-up then going on with the hooks off.
    def own_clone(name)
      copy_bins(File.join(@tmp, name), "install-git-hooks").tap { |dir| git!("init", "-q", dir: dir) }
    end

    def expect_hooks_enabled(dir, vars: {})
      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", dir: dir, vars: vars)
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out).to start_with("Git hooks enabled: ")
      expect(git!("config", "--get-all", "core.hooksPath", dir: dir)).to eq(".githooks\n")
    end

    it "enables the hooks in a clone whose core.worktree names a directory that has gone" do
      dir = own_clone("moved")
      git!("config", "core.worktree", File.join(@tmp, "gone"), dir: dir)
      expect_hooks_enabled(dir)
    end

    it "enables the hooks in a clone whose core.worktree names another directory" do
      dir = own_clone("elsewhere")
      git!("config", "core.worktree", FileUtils.mkdir_p(File.join(@tmp, "other-tree")).first, dir: dir)
      expect_hooks_enabled(dir)
    end

    # A bare repository has no work tree to commit from, and its own hooks
    # run on a push to it: core.hooksPath would switch those off.
    it "leaves a bare repository alone, with the copy at its top or below it" do
      bare = File.join(@tmp, "bare.git")
      git!("init", "-q", "--bare", bare)
      [ bare, File.join(bare, "sub") ].each do |dir|
        copy_bins(dir, "install-git-hooks")
        out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", dir: dir)
        expect([ status.exitstatus, err ]).to eq([ 0, "" ])
        expect(out).to match(/\AGit hooks not enabled: .* is not the top of a git work tree/)
        expect(sh("git", "config", "--get", "core.hooksPath", dir: bare).first).to eq("")
      end
    end

    # Git answers "not bare" and "at the top" inside a .git directory too.
    it "leaves a clone's hooks alone when the copy sits inside its .git directory" do
      git!("config", "core.hooksPath", "their-hooks")
      nested = copy_bins(File.join(repo, ".git/app"), "install-git-hooks")

      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", dir: nested)
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out).to match(/\AGit hooks not enabled: .* is not the top of a git work tree/)
      expect(git!("config", "--get-all", "core.hooksPath").lines).to eq([ "their-hooks\n" ])
    end

    # Beside a .git that is a bare repository, git's other two answers are the
    # ones it gives at the top of a work tree.
    it "leaves a bare repository alone when it is the .git of the directory the copy sits in" do
      dir = copy_bins(File.join(@tmp, "container"), "install-git-hooks")
      git!("init", "-q", "--bare", File.join(dir, ".git"))
      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks", dir: dir)
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out).to match(/\AGit hooks not enabled: .* is not the top of a git work tree/)
      expect(sh("git", "config", "--get", "core.hooksPath", dir: dir).first).to eq("")
    end

    it "enables the hooks in a clone under a non-ASCII path, in a C locale too" do
      expect_hooks_enabled(own_clone("Café"), vars: { "LANG" => "C", "LC_ALL" => "C" })
    end

    it "fails, with git's own error, where .git is a link to nothing" do
      dir = plain_copy("install-git-hooks")
      File.symlink(File.join(@tmp, "gone"), File.join(dir, ".git"))
      expect_clone_refused(dir)
    end

    it "prints what it always printed when it enables the hooks" do
      out, err, status = sh(RbConfig.ruby, "bin/install-git-hooks")
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out).to eq(%(Git hooks enabled: core.hooksPath = .githooks (see CONTRIBUTING.md, "Git hooks")\n))
    end

    it "lets bin/setup reach db:prepare in a copy that is not a git work tree" do
      dir = plain_copy("setup", "install-git-hooks")
      fake_bin = File.join(@tmp, "setup-bin")
      write(File.join(fake_bin, "bundle"), "#!/bin/sh\necho \"bundle $*\" >> \"#{log}\"\n", mode: 0o755)
      write(File.join(dir, "bin/rails"), "#!/bin/sh\necho \"rails $*\" >> \"#{log}\"\n", mode: 0o755)
      path = { "PATH" => "#{fake_bin}:#{File.dirname(RbConfig.ruby)}:#{bare_path}" }
      # A fresh bin/setup runs outside Bundler. Under rspec, Bundler hands its
      # environment to children (RUBYOPT=-rbundler/setup), and the child then
      # puts the gem home's bin first on PATH; where that holds a real
      # `bundle` (rvm, a user gem home) it shadows the fake one above and the
      # example fails on that machine alone. Unset it, as a new shell would.
      unbundled = %w[RUBYOPT BUNDLE_BIN_PATH BUNDLE_GEMFILE BUNDLER_SETUP BUNDLER_VERSION].index_with(nil)

      out, err, status = sh(RbConfig.ruby, "bin/setup", "--skip-server", dir: dir,
                                                                          vars: outside_git.merge(path, unbundled))
      expect([ status.exitstatus, err ]).to eq([ 0, "" ])
      expect(out).to include("Git hooks not enabled: ")
      expect(tool_log.lines.map(&:chomp)).to eq([ "bundle check", "rails db:prepare", "rails log:clear tmp:clear" ])
    end
  end
end
