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
#
# A mise shim installs the version it is asked for when mise does not have it.
# No hook may build a Ruby in mid-commit, not even by asking one its version.
export MISE_AUTO_INSTALL=false
login_path=""
if [ -n "${SHELL:-}" ] && [ -x "$SHELL" ]; then
  login_path=$("$SHELL" -lc 'printf "\nSPARC_LOGIN_PATH=%s\n" "$PATH"' </dev/null 2>/dev/null | sed -n 's/^SPARC_LOGIN_PATH=//p' | tail -n 1)
fi
PATH="$HOME/.local/bin:$HOME/.rvm/wrappers/default:$HOME/.rbenv/shims:$HOME/.local/share/mise/shims:$HOME/.asdf/shims${login_path:+:$login_path}:$PATH"
export PATH

# The working tree the commit is made in: the clone, or a `git worktree`.
SPARC_ROOT=$(git rev-parse --show-toplevel) || exit 1
cd "$SPARC_ROOT" || exit 1

# sparc-27a — the order above can put a version manager's default Ruby ahead
# of the one the contributor's terminal runs, and a hook then refuses a clean
# commit under the wrong Ruby. So when the first ruby on PATH is not the
# project's (.ruby-version), take the first one that is and put a directory
# holding one file, a `ruby` that starts it, at the front of PATH. Only the
# ruby is promoted, never its directory: whatever sits beside the chosen Ruby
# (another gitleaks, say) moves ahead of nothing, wherever the pinned one is.
# The directory is kept in this work tree's git directory. When the first ruby
# already matches, or there is no .ruby-version or no ruby that matches, PATH
# is not touched, and pre-commit says what is missing.
#
# A launcher already on PATH was put there by a hook that started this one, in
# this work tree or another (whose project may want another Ruby). It comes
# off first, so the choice is made among the rubies this machine has: left on,
# another tree's could stay in front, and this tree's own could be chosen and
# written to start itself. A trailing slash still names the same directory.
drop_ruby_launchers() {
  local dir kept=
  case $PATH in *sparc-hook-ruby*) ;; *) return 0 ;; esac
  # Split PATH on colons only, and never expand an entry as a glob (-f stays
  # on: every hook wants it, see below).
  local IFS=:
  set -f
  for dir in $PATH; do
    case $dir in */sparc-hook-ruby | */sparc-hook-ruby/*) ;; *) kept="$kept:$dir" ;; esac
  done
  PATH=${kept#:}
}

prefer_project_ruby() {
  local want dir seen=: launcher
  want=$(sed -n '1{s/^ruby-//;s/[[:space:]]*$//;p;}' .ruby-version 2>/dev/null)
  [ -n "$want" ] || return 0
  # Split as above.
  local IFS=:
  set -f
  for dir in $PATH; do
    [ -n "$dir" ] && [ -x "$dir/ruby" ] || continue
    # The login PATH and the inherited one mostly repeat each other: start
    # each ruby once.
    case $seen in *":$dir:"*) continue ;; *) ;; esac
    seen="$seen$dir:"
    # --disable=all: no RubyGems and no RUBYOPT, so the answer is quick and
    # is the interpreter's own.
    [ "$("$dir/ruby" --disable=all -e 'print RUBY_VERSION' 2>/dev/null)" = "$want" ] || continue
    # The first ruby there is: PATH is right as it stands.
    [ "$seen" != ":$dir:" ] || return 0
    # cd and pwd: git may answer with a relative path, and PATH needs a whole
    # one (CDPATH emptied: with one set, cd can go elsewhere and print where).
    # A path holding a colon cannot be a PATH entry at all.
    launcher=$(CDPATH= cd -- "$(git rev-parse --git-dir 2>/dev/null)" 2>/dev/null && pwd) || return 0
    launcher=$launcher/sparc-hook-ruby
    case $launcher in *:*) return 0 ;; *) ;; esac
    write_ruby_launcher "$launcher/ruby" "$dir/ruby" || return 0
    PATH="$launcher:$PATH"
    return 0
  done
}

# FILE becomes a script that starts RUBY with the arguments it was given.
# A script and not a link: a version manager's ruby may go by the name it was
# started under, and a link is a copy where links are not to be had. Left
# alone when it already starts RUBY, and otherwise put in place whole, so a
# hook running beside this one never finds half of it.
write_ruby_launcher() {
  local file=$1 rest=$2 quoted= line have=
  # RUBY inside single quotes; each quote in it becomes '\''.
  while [ "${rest#*\'}" != "$rest" ]; do
    quoted="$quoted${rest%%\'*}'\\''"
    rest=${rest#*\'}
  done
  line="exec '$quoted$rest' \"\$@\""
  if [ -x "$file" ]; then
    { IFS= read -r have && IFS= read -r have; } < "$file" 2>/dev/null
    [ "$have" != "$line" ] || return 0
  fi
  mkdir -p "${file%/*}" 2>/dev/null || return 1
  printf '#!/bin/sh\n%s\n' "$line" > "$file.$$" 2>/dev/null && chmod +x "$file.$$" && mv -f "$file.$$" "$file" && return 0
  rm -f "$file.$$"
  return 1
}
drop_ruby_launchers
prefer_project_ruby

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
