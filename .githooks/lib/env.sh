# Sourced by every hook in .githooks/ (sparc-o19). POSIX sh.
#
# Git GUIs, IDEs and agent shells often run hooks without a login shell, so
# the tool PATH a terminal has is missing. Put the usual per-user tool
# locations first; ~/.local/bin is where the pinned gitleaks release and uv's
# own installer put their binaries (CONTRIBUTING.md, "Git hooks").
PATH="$HOME/.local/bin:$HOME/.rvm/wrappers/default:$HOME/.rbenv/shims:$HOME/.local/share/mise/shims:$HOME/.asdf/shims:$PATH"
export PATH

# The working tree the commit is made in: the clone, or a `git worktree`.
SPARC_ROOT=$(git rev-parse --show-toplevel) || exit 1
cd "$SPARC_ROOT" || exit 1

# The tool versions CI pins, read from the workflow lines that pin them, so
# the hooks and CI cannot run different versions (there is no second copy).
gitleaks_pin() {
  sed -n 's/^[[:space:]]*GITLEAKS_VERSION="\([0-9][0-9.]*\)".*/\1/p' .github/workflows/security.yml | head -n 1
}
ruff_pin() {
  sed -n 's/^[[:space:]]*run: pipx install ruff==\([0-9][0-9.]*\)[[:space:]]*$/\1/p' .github/workflows/ci.yml | head -n 1
}

# Staged paths that still exist (added, copied, modified, renamed), one per
# line, unquoted: the repo has a fixture whose name holds spaces and an em dash,
# which git would otherwise print quoted and escaped.
staged_files() {
  git -c core.quotePath=false diff --cached --name-only --diff-filter=ACMR
}

# Hooks split path lists on newlines only, never on spaces.
NL='
'
IFS=$NL

# True when the file has unstaged edits on top of what is staged, so the
# working-tree copy is not what will be committed.
partly_staged() {
  ! git diff --quiet -- "$1"
}
