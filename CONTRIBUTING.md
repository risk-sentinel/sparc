# Contributing to SPARC

Thanks for working on SPARC. This document covers the project conventions for
opening pull requests so the PR Checklist gate doesn't bite you.

For the broader issue/branch/CDEF/auth-mode workflow, see
[`docs/dev/issue_rules.md`](docs/dev/issue_rules.md) — it is the canonical
process and is **mandatory** for non-trivial work.

## Pull request convention

`.github/workflows/pr-checklist.yml` runs on every PR and fails if **any
unchecked checkbox (`- [ ]`) remains in the PR body**. That is intentional for
the human-verified test plan, but it bites two legitimate cases:

1. Items that can only be confirmed by CI runs on the PR itself
2. Items verified after merge (release pipeline, post-deploy smoke tests)

To keep both cases out of the gate, SPARC PRs use a **fixed five-section
shape** — checkboxes belong to exactly one section, the others use plain
bullets.

### Sections

```markdown
## Summary               — 1-3 sentences, what and why
## Changes               — bullet list of concrete diffs
## Test plan             — `- [ ]` checkboxes; ALL must be checked before merge
## Verified by CI        — plain bullets, no checkboxes
## Post-merge verification — plain bullets, no checkboxes
## Notes                 — optional context
```

The PR template at `.github/PULL_REQUEST_TEMPLATE.md` ships this shape — open
a PR and the body pre-populates.

### When to use which section

| Section | Use for | Form |
|---|---|---|
| Test plan | Things the **author** verified locally before opening the PR | `- [x]` after doing it |
| Verified by CI | Things proved by **green CI on this PR** (specs pass, security_gate green, etc.) | plain `-` bullet |
| Post-merge verification | Things confirmed after merge or on next release | plain `-` bullet |

A useful rule of thumb: if the answer to "is this checkable right now, by me,
before I click Open?" is **no**, it does **not** belong in Test plan.

### Escape hatch — `<!-- pr-checklist:skip -->`

If you genuinely need a checkbox outside Test plan (e.g. a release-pipeline
checklist that mixes pre- and post-merge items inline), wrap it in skip
markers and the workflow will ignore the contents:

```markdown
<!-- pr-checklist:skip -->
- [ ] release published to GHCR (verified post-merge)
- [ ] release notes posted to GitHub Releases page
<!-- /pr-checklist:skip -->
```

The opener line, the closer line, and everything in between are stripped from
the checkbox count. Use this sparingly — section-based separation is clearer
to reviewers.

### Trivial PRs

The checklist warns but does **not** fail when zero checkboxes are present.
Typo fixes, comment-only edits, and doc-only changes can leave Test plan
empty if there is genuinely nothing to verify.

## Branching & commits

- Branch off `main`. Never push to `main` directly — always go through a PR.
- Branch name: `feature/<issue>_short_slug` or `fix/<issue>_short_slug`.
- Stack commits on a single branch for multi-slice work on one issue
  (one PR per issue, not one PR per slice).
- Commit messages: imperative subject, body explains the *why*. Reference
  the issue (`Closes #N` in the PR body, not every commit).

## Git hooks

The repository carries its git hooks in `.githooks/`. `bin/setup` enables them;
to enable them alone, run `bin/install-git-hooks` once per clone (it sets
`core.hooksPath=.githooks`, and every `git worktree` of the clone uses the hooks
of the branch it has checked out). Where there is no clone to configure (a
source archive, an image built without `.git`, a copy unpacked inside another
repository, or no git on `PATH`) it says the hooks were not enabled and exits 0,
so `bin/setup` goes on to prepare the database.

| Hook | What it checks |
| --- | --- |
| `commit-msg` | No AI-assistant attribution in the commit message, checked with `bin/attribution_check` (see [`docs/dev/issue_rules.md`](docs/dev/issue_rules.md)): everything above git's scissors line, comment lines included (`git commit -m` records them). Text below a scissors line is not checked: with `git commit -v` git drops it (the diff), and where git keeps it (a scissors line typed without `-v`, or a `core.commentChar` other than `#`) CI's check of every commit on the PR covers it. The hook first runs the checker on a known trailer and refuses if the checker misses it. |
| `pre-commit` | **Staged content only**, in 1 to 3 seconds as measured: Gitleaks on the staged diff with `.gitleaks.toml`; RuboCop (`bin/rubocop`, the repo config) on staged files it targets; Ruff on staged `.py` under `tests/api` and `tests/ui-smoke`. A partly staged file is checked as staged, not as it sits in the working tree. |

The hooks run the versions CI pins, read from the workflow lines that install
them (Gitleaks from `.github/workflows/security.yml`, Ruff from
`.github/workflows/ci.yml`), so local and CI cannot disagree. They need:

- **Gitleaks** at that exact version on `PATH` or in `~/.local/bin` (the hooks
  look there first). Install the release, checksum-verified:

  ```bash
  V=$(sed -n 's/^[[:space:]]*GITLEAKS_VERSION="\([0-9.]*\)".*/\1/p' .github/workflows/security.yml)
  OS=darwin ARCH=arm64   # or linux / x64, darwin / x64, linux / arm64
  curl -sSfLO "https://github.com/gitleaks/gitleaks/releases/download/v$V/gitleaks_${V}_${OS}_${ARCH}.tar.gz"
  curl -sSfLO "https://github.com/gitleaks/gitleaks/releases/download/v$V/gitleaks_${V}_checksums.txt"
  grep " gitleaks_${V}_${OS}_${ARCH}.tar.gz\$" "gitleaks_${V}_checksums.txt" | shasum -a 256 -c -
  tar xzf "gitleaks_${V}_${OS}_${ARCH}.tar.gz" gitleaks && install -m 0755 gitleaks ~/.local/bin/gitleaks
  ```

- **uv** (`uvx` runs Ruff at the pinned version), only when you commit Python.
- The project's **Ruby** (`.ruby-version`). A hook runs the first `ruby` at
  that version that it finds: in `~/.rvm/wrappers/default` and the rbenv, mise
  and asdf shims, on your login shell's `PATH`, or on the `PATH` it was started
  with. So a git client without a login shell finds it, and a version manager
  whose default is another version does not hide the one your terminal runs.
  With no Ruby at that version it runs the first one it finds. Only the Ruby
  is chosen this way: every other tool is found where it was before, so
  nothing installed beside that Ruby gets ahead of the pinned Gitleaks in
  `~/.local/bin`.

A hook that cannot run a check refuses the commit and names the check; it
never skips one silently. The reason it gives can be wrong, because a tool
that fails is reported as a finding. Examples: gitleaks with a bad config,
RuboCop or Ruff exiting 2, `uvx` unable to fetch Ruff offline, or Ruby exiting
1 before `bin/attribution_check` can report (the file does not parse, or
`RUBYOPT` is bad). Read the tool's output above the message. The commit is
still refused either way. The full test suite is not run from a hook; it stays
the gate before a PR.

`--no-verify` is not a workaround. The **No AI attribution** check reads the PR
body and every commit on every PR. CI's RuboCop and Ruff jobs run only
when a PR changes a path their filters in `ci.yml` name.
`spec/scripts/ci_filter_coverage_spec.rb` fails if a filter misses a file its
check inspects, but it runs behind RuboCop's filter: run it locally when you add
a Ruby file without a `.rb` extension, or a gap may first fail on `main`. Only
`pre-commit` refuses a staged secret: CI's gitleaks step runs with
`continue-on-error`.

## Tests, lint, security

Before pushing, run locally:

```bash
bundle exec rspec
bundle exec rubocop
bundle exec brakeman
```

CI re-runs all of the above and adds `security_gate` (HDF amendments + SAF
threshold), CodeQL, Trivy, Gitleaks, importmap audit, dependency audit, and
SBOM generation. See [`docs/dev/issue_rules.md`](docs/dev/issue_rules.md) for
compliance-artifact requirements (CDEFs, NIST mapping, control comments)
when touching security-critical code.

## Reporting issues

File issues in the repository's issue tracker. Use the templates under
`.github/ISSUE_TEMPLATE/` where they apply.
