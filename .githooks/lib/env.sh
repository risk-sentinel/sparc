# Sourced by every hook in .githooks/ (sparc-o19). POSIX sh, plus `local`, which
# every /bin/sh these hooks run under supports (bash, dash, busybox ash, zsh).
#
# Git GUIs, IDEs and agent shells often run hooks without a login shell, so
# the tool PATH a terminal has is missing. Put the usual per-user tool
# locations first; ~/.local/bin is where the pinned gitleaks release and uv's
# own installer put their binaries (CONTRIBUTING.md, "Git hooks").
#
# Then ask the user's own login shell for its PATH, which finds tools wherever
# the user installed them (MacPorts' /opt/local/bin, a custom prefix) without
# this file naming each location. Only a marked line is read, so a profile
# that prints anything cannot pollute it; ~0.3 s.
login_path=""
if [ -n "${SHELL:-}" ] && [ -x "$SHELL" ]; then
  login_path=$("$SHELL" -lc 'printf "\nSPARC_LOGIN_PATH=%s\n" "$PATH"' </dev/null 2>/dev/null | sed -n 's/^SPARC_LOGIN_PATH=//p' | tail -n 1)
fi
PATH="$HOME/.local/bin:$HOME/.rvm/wrappers/default:$HOME/.rbenv/shims:$HOME/.local/share/mise/shims:$HOME/.asdf/shims${login_path:+:$login_path}:$PATH"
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

# Staged paths that still exist (added, copied, modified, renamed, or changed
# type, such as a symlink replaced by a file), one per line, unquoted: the repo has a fixture whose name holds spaces and an em dash,
# which git would otherwise print quoted and escaped.
staged_files() {
  git -c core.quotePath=false diff --cached --name-only --diff-filter=ACMRT
}

# Hooks split path lists on newlines only, never on spaces, and never expand
# them as globs: a staged `app/[ab].rb` must be checked as itself, not as
# app/a.rb and app/b.rb.
NL='
'
IFS=$NL
set -f

# True when the file has unstaged edits on top of what is staged, so the
# working-tree copy is not what will be committed.
partly_staged() {
  local file="$1"
  ! git diff --quiet -- "$file"
}
