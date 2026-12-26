# SPARC Issue Process Rules

Standard workflow for every issue in the SPARC phased roadmap.
These rules are **mandatory** — no exceptions without explicit owner approval.

---

## Hard Guardrails

- **Never push directly to `main`** — all changes go through feature/bug branches
- **Never merge PRs** — only the repository owner merges
- **Always plan before implementing** — step 5 is not optional
- **Always update compliance artifacts** when touching security-critical code
- **New navigation requires a Playwright check** — any new page, route, or
  clickable control (button / link / `data-action` / form submit) MUST be
  exercised by the `tests/ui-smoke` Playwright suite: add the page to
  `pages.py` (page-load coverage) and an interaction test that clicks the
  control and asserts the behavior **and zero CSP violations on interaction**
  (`helpers.assert_no_csp_violations` / `click_and_assert_clean`). Render-time
  checks are insufficient — inline-handler/CSP breakage only manifests on click.
- **New CRUD function requires an API endpoint** — every create/read/update/
  delete a user can perform MUST have a corresponding `Api::V1::` endpoint, and
  the UI is a thin client over it (shared service where practical). Add a
  request spec for the endpoint (happy path + auth/authorization). The UI is
  never the only way to perform a mutation.
  **Enforced by `spec/requests/web_api_parity_spec.rb`** (2026-09-29, after #1181
  showed a web-only function could go undetected for six months). Every non-API
  route appears in `spec/fixtures/web_api_parity.yml` in one of three ways: mapped
  to the `Api::V1` route that performs the same function, classified `ui_only` with
  a reason, or recorded as a `gap` with a reason and the API route it would need. A
  new web action with no entry fails the suite, and so does a gap whose API route
  now exists (promote it). The gap list is the backlog of this rule and is
  REVIEWED — it is not a waiver, and adding a gap entry does not satisfy the rule
  for new CRUD work.
- **NEVER recreate a database to get tests to pass. Keep a PRESERVED database.**
  Recreating is not a neutral reset — it destroys the only state that can detect
  an **upgrade** defect. A gate that always starts from a fresh install proves a
  *new* deployment works and says nothing about an existing one. That is exactly
  how the squash defect shipped: **v1.16.2 was unupgradable** — seven columns
  missing, boundary pages 500 — while a *fresh install of v1.16.2 was fine*, so
  every gate was green because every gate built a new database. Postgres runs on
  the workstation for exactly this reason: keep a database that carries forward
  across branches, so a migration is exercised against data that predates it.
  Use `stop`/`start`, never `down -v`; volumes and ActiveStorage blobs must
  survive. When a check fails against existing data **that is a result** —
  root-cause it. Recreating the database to get green is the same class of error
  as weakening a test. And a migration whose job is to repair EXISTING
  deployments is **not** verified by a gate run on a fresh database — say so
  explicitly rather than letting "gate green" imply it. The supported upgrade
  hop is **v1.16.3 → current** (owner-decided 2026-09-20), which is the hop a
  preserved database should represent.
- **Local smoke + API check concludes any application-code change — against the
  PROD (UBI9) image** — before pushing work that touches application code
  (`app/`, `lib/`, `config/`, `db/`, views, assets, migrations), run BOTH the
  full `tests/api` endpoint suite and the `tests/ui-smoke` Playwright suite
  against a freshly-running local container (Chrome, zero CSP violations),
  authenticated with a locally-minted `ApiToken`. **The container MUST be the
  production UBI9 image — bring the stack up with
  `docker compose -f docker-compose.ubi9.yaml up --build -d` (builds
  `./Dockerfile`, self-seeds `SPARC_SEED_DEMO=true`), NOT the default
  `docker compose up` (which builds the Debian `Dockerfile_debian` dev image).**
  Prod ships UBI9 (`.github/workflows/build-sign-publish.yml`); the Debian
  default is a dev convenience only. Base-image drift hides prod-only bugs — this
  burned us in #750 (UBI9's missing UTF-8 locale 500'd every page; Debian's
  implicit `LANG=C.UTF-8` masked it in dev). Debian `docker compose up` is fine
  for fast inner-loop checks, never for the release/pre-push gate. Green `rspec`
  alone is **not** sufficient — it never exercises the running image, routing, or
  CSP. **CI-only or docs-only changes are exempt.**
- **Reach the local prod stack over HTTPS (`:3443`), never plain HTTP (`:3000`).**
  `RAILS_ENV=production` sets `force_ssl`, so Rails builds `request.base_url` as
  `https://…` while a browser on `http://localhost:3000` sends
  `Origin: http://…`. They disagree, forgery protection rejects the request, and
  **read-only pages keep working** — the instance looks healthy right up to the
  first POST. Since #978 the rejection says so on screen instead of re-rendering
  the login form blank-faced; before that it was indistinguishable from a wrong
  password, and cost a round of diagnosis chasing credentials.
  **`curl` does not reproduce it** — curl sends no `Origin` header, so the check
  never runs and the login succeeds. Verifying credentials with curl proves
  nothing about whether a browser can sign in.
- **A `remediated` finding is RETIRED, not reviewed** (owner-decided 2026-08-20).
  A review cadence asks "is this accepted risk still acceptable?", which is a
  question about a LIVE disposition and the wrong question for something already
  fixed. So `remediated` entries do not live in `docs/compliance/sparc-findings.yml`
  at all — they move to `docs/compliance/sparc-findings.retired.yml`.

  **Retirement requires PROOF, and is deliberately harder than review.** Every
  retired entry carries `verified_absent_on` (the date a real scan of the shipping
  image reported nothing) and `verified_by` (what scanned it). Without that,
  retiring is just deleting.

  **This is currently a convention, NOT an enforced gate.** A CI check for it was
  written and pulled back out — changing a CI gate needs its own approval, and it
  did not have one. Until that lands, nothing fails a build when a `remediated`
  entry is left in the active file or a retired entry carries no evidence. Treat
  the convention as binding on the author, and do not describe it as enforced.

  **Verify against the IMAGE, not an SBOM** (#862 — grype's SBOM path missed 55%
  of what the image scan found, including a CRITICAL):
  `grype <image> -o json`, then check each `cve_id` against the reported set.

  **Do not exempt `remediated` from review instead.** That was the alternative and
  it was rejected on evidence: verifying the file this way found **20 of 89**
  entries claiming a remediation the Debian→UBI9 migration had invalidated (#1001),
  on top of the eleven #770 found. Exempting the disposition would have made every
  one of them permanent.

- **Refresh the scanner-findings audit on every release** — cutting a release
  (VERSION bump + tag) MUST update `docs/security/SCANNER_FINDINGS_AUDIT.md` in
  the same release PR: re-run `bundle-audit` + Trivy + Grype, refresh the
  **Last reviewed** date/version line, reconcile the finding counts and the
  `sparc-findings.yml` / `.trivyignore` suppression inventory, and confirm every
  suppression's review date is within 90 days (bump or clear stale ones). This
  keeps the audit in cadence with the shipped image instead of drifting.

- **No AI-assistant attribution anywhere in the repository or its artifacts.**
  PR titles and bodies, commit messages, issue and PR comments, code comments and
  documentation are written in the project's own voice. Do not name Claude,
  Claude Code, Anthropic or any assistant, and do not emit `Generated with …` or
  `Co-Authored-By: <assistant>` trailers. **Tooling that appends these by default
  must be overridden — a tool default is not an exception to this rule.** The
  repository is public and its history is read as the change-control record, so a
  commit or PR should describe *what changed and why*, not what produced it. If
  an assistant trailer reaches a PR body, edit it out; GitHub allows editing the
  body of a merged PR. (Removing the references that already exist in tracked
  files and history is a separate, larger piece of work — do not attempt it
  inside an unrelated PR.)
  **Enforced:** `bin/attribution_check` is the single definition of what counts.
  The `commit-msg` hook runs it on every commit (enable with
  `bin/install-git-hooks`; see CONTRIBUTING.md, "Git hooks"), and the required
  **No AI attribution** check runs it on the PR body and every commit on the PR:
  each commit's message, and the author and committer it records.

- **If the current branch is not `main`, ASK before switching branches or cutting
  a new one.** Run `git rev-parse --abbrev-ref HEAD` before any `git checkout` /
  `git switch` / `git checkout -b`. Not on `main` → stop and ask. There is no
  exception for "this new work is unrelated and deserves its own branch": that
  reasoning is wrong twice over. Supporting changes ride the open bundle's own PR,
  and a second branch cut from `main` gets a **stale copy of every shared file** —
  the roadmap, `issue_rules.md`, `CLAUDE.md` — because the current bundle's edits
  live on the unmerged branch. An edit made against that stale copy cannot be
  cherry-picked back; it has to be re-done. When new work arrives mid-bundle the
  default is to do it **on the current branch**; if it genuinely warrants
  separation, say so and ask.

- **Never run more than one container stack at a time.** Bring up the least
  needed for the test being performed, and stop it the moment that test is done.
  Check `docker ps` before starting anything. Two SPARC compose projects idling
  (`sparc` = Postgres + Redis, `sparc-ubi9` = Caddy + Postgres + Redis + Rails)
  is two Postgres instances, two Redis and an idle Rails app competing for host
  memory — and on this box `rspec` runs against the **local** Postgres, so the
  `sparc` project serves nothing at all. Use `stop`, never `down -v`: volumes
  and ActiveStorage blobs must survive. After any `--force-recreate`, purge
  dangling attachments before running the smoke suite.

- **A spec must declare the posture it asserts, never inherit it from `.env`.**
  `SparcConfig.any_auth_enabled?` is read from the environment and several
  guards short-circuit when it is false (`BoundaryScopedDocument`,
  `authorize_permission!`, `Attestation`'s attester check). A developer with
  local login enabled sees them fire; CI configures no auth, so the same specs
  run with the guard short-circuited — they assert nothing and still report
  green. Stub it in the file's own `before`, the way
  `spec/requests/controller_authorization_919_spec.rb` does, and assert **both**
  postures where the behaviour genuinely forks. This shipped twelve vacuous
  specs to CI in #947.

- **Never commit real secrets; keep test credentials scanner-clean.** Real
  secrets live only in gitignored `.env` files or the CI/deploy secret store —
  never in tracked code, compose files, or workflows. Test/local/CI credentials
  MUST be obvious throwaways (e.g. `postgres:password@`, `Initial-Pwd-1234`) and,
  when a secret scanner flags one, cleared by **either** an inline
  `# gitleaks:allow` comment on the line **or** an allowlist entry in
  `.gitleaks.toml` — both are honored by the GitHub scan and GitLab Secret
  Detection, so forks/clones stay green. `.gitleaks.toml` extends the full
  gitleaks default ruleset; do not narrow it, and never allowlist a value that
  isn't a verified throwaway.

---

## Triage

Every card gets a category, a priority and a matching label. The order is the same on every Risk
Sentinel board, so work that crosses repositories lines up the same way everywhere.

| Order | Category | Priority | Label |
| --- | --- | --- | --- |
| 1 | Security hygiene | P0 | `triage:1-security` |
| 2 | Bug fixes | P1 | `triage:2-bug` |
| 3 | Dependencies blocking other Risk Sentinel work | P2 | `triage:3-blocking` |
| 4a | Features that promote automation and machine-readable enablement | P3 | `triage:4a-automation` |
| 4b | All other features | P3 | `triage:4b-feature` |
| 5 | Tech debt and refactoring | P4 | `triage:5-debt` |
| 6 | Everything else | P4 | `triage:6-other` |

beads has five priority levels, so 4a and 4b share P3, and 5 and 6 share P4. The label keeps
the order within a level: 4a before 4b, and 5 before 6. A card's category says what kind of work it
is, not whether it can start; a blocked card keeps its category and carries the dependency.

## Workflow Steps

1. **Pull from Main** unless otherwise noted
2. **Claim the issue's card** on the beads board (`bd dolt pull`,
   `bd update <id> --claim`, `bd dolt push`)
3. **Review the issue** and updated notes/comments
4. **Start a fresh branch** — `feature/` or `bug/` prefix with the issue
   number in the branch name (e.g., `feature/217_nist_rev5_mapping_docs`)
5. **Create a plan** in the card's design field — get approval before writing
   code (the card's approval gate records it)
6. **Implement the approved plan**
7. **Troubleshoot any issues**
8. **Update project documentation:**
   - The card: status, and the branch and files it holds (the board replaces the
     plan's tracking tables; `docs/dev/roadmap.md` changes only when a release line,
     the cycle order or an open decision changes)
   - **Public-facing changes → update the GitHub wiki** (source under `wiki/`):
   if a user, operator, or integrator would read it (new/changed feature, screen,
   route, env var, role/permission, config), update the relevant wiki page in the
   same PR. The wiki is the canonical public documentation and must stay current.
     - **Editing `wiki/` now publishes on merge (#1061).** The wiki a user reads
       is a **separate git repo**, and mirroring it used to be a manual
       `./wiki/PUSH_TO_WIKI.sh` run at release time — so a merged PR left the
       published page stale by design and the debt cleared only at a release. It
       went **three releases and 15 days behind** exactly that way: every PR
       looked correct, because every PR *was* correct, and nothing distinguished
       "source updated" from "readers can see it."
       `.github/workflows/publish-wiki.yml` now publishes on every push to
       `main` that touches `wiki/`, so a merged wiki change reaches readers
       without a human step.
       - **The sync is authoritative.** A page removed from `wiki/` is removed
         from the published wiki, and a page edited directly in the wiki web UI
         is **overwritten** on the next publish. Edit `wiki/`, never the wiki.
       - `spec/docs/wiki_currency_spec.rb` still guards a different failure —
         it pins the SOURCE's advertised version against `SparcConfig::VERSION`.
         Publishing being automatic does not make the source correct.
   - **Functional or screen changes → update the relevant User Guide.** Any new
     or changed screen, route, workflow, field, or permission that an end user
     interacts with **must** update the matching `wiki/User-Guide-*.md` page (and
     its cross-links / the `wiki/User-Guides.md` index **and** `wiki/_Sidebar.md`)
     in the same PR. A brand-new feature area gets its own `wiki/User-Guide-*.md`.
     The User Guides are the task-oriented end-user documentation; `wiki/Screens.md`
     remains the element-level reference. See the authoring template at
     `docs/dev/user_guide_template.md`.
     - **Screenshots are necessary, not sufficient.** Refreshing `wiki/images/`
       is **not** updating a guide. If the way a user does something changed —
       a new control, a new default, a different place to search — the **prose**
       must change too. A guide whose images show a redesigned screen while its
       text describes the old one is worse than one that is uniformly stale,
       because the two now disagree. (v1.15.4 shipped 69 refreshed screenshots
       of collection screens whose guides never mentioned the card/list toggle.)
     - **Screenshots (required, captured from Chrome).** Every new or materially
       changed screen a guide describes **must** include a current screenshot
       under `wiki/images/`, referenced as `images/<name>.png`. Purge smoke-test
       fixtures from the instance before capturing — these images publish to a
       public wiki. Screenshots are
       captured from **Google Chrome** (not headless Chromium — it is not rich
       enough; see #781), driven against a seeded local instance. Refresh them
       when the screen changes so the guide never drifts from the running UI.
     - **In-app rendering is automatic — verify it.** The in-app Help Center
       (#784, `UserGuideLibrary` + `HelpController`) discovers every
       `wiki/User-Guide-*.md` and serves `wiki/images/` at `/help/images/*`, so
       a new guide and its screenshots surface in the app with no extra wiring.
       Confirm the guide renders at `/help/<slug>` (slug = filename minus the
       `User-Guide-` prefix, kebab-cased) and its images load, in the same PR.
   - **Release notes → the GitHub Release** for the shipping version (canonical);
     the wiki Changelog gets a concise linked entry. Do **not** maintain a stacked
     in-repo release-notes file. **Verify the Changelog entry exists** — v1.15.3
     shipped to GitHub Releases and was never added to the wiki Changelog, and
     nothing caught it for a week. Check against `gh release list`.
   - **Cutting a release?** Work `docs/dev/release_checklist.md` end to end
     before tagging. Guide prose, Changelog, VERSION and a real scanner rescan
     all live there; none of them fail CI, so nothing else catches them.
   - Regression testing — add/update specs as appropriate
9. **Compliance artifact review** — if the issue touches security-critical
   code (authentication, authorization, audit, session management, crypto,
   input validation, or configuration), update the following:
   - `docs/compliance/nist-sp800-53-rev5-mapping.md` — update control
     status, implementation summary, and code locations for affected controls
   - `docs/compliance/oscal/cdefs/*.json` — update or add OSCAL component
     definitions for new/changed control implementations. Document conditional
     coverage where applicable (see [Conditional Coverage](#conditional-coverage)
     below)
   - Inline NIST control comments in modified source files (see
     `docs/compliance/README.md` for the comment block format)
   - `.github/oscal-metadata.json` — update if system metadata changes
   - **Goal:** maximize documented application-layer control coverage
10. **Run full test suite before commit** — `bundle exec rspec` (full suite,
    not targeted specs). Targeted specs during development are fine, but the
    full suite **must pass** before pushing. Also run `bundle exec rubocop`
    on modified files, and `bundle-audit` (below).

    **`bundle-audit` runs on every PR that touches `Gemfile` / `Gemfile.lock`,
    not only at release time.** It was previously listed only under the
    release-time scanner-findings refresh, and that cadence is what let
    GHSA-mvxr-6m87-mv2q (`mail` 2.9.0) sit on `main` for five days:

    ```bash
    # host, ruby 3.4.13 — `rvm use` silently leaves you on system ruby 2.6,
    # and bundle-audit on 2.6 prints NOTHING, which reads exactly like success
    export PATH="$HOME/.rvm/rubies/ruby-3.4.13/bin:$HOME/.rvm/gems/ruby-3.4.13/bin:$PATH"
    export GEM_HOME="$HOME/.rvm/gems/ruby-3.4.13"
    export GEM_PATH="$HOME/.rvm/gems/ruby-3.4.13:$HOME/.rvm/gems/ruby-3.4.13@global"
    ruby -v                                   # MUST print 3.4.13 before continuing
    (cd ~/.local/share/ruby-advisory-db && git pull)
    bundle-audit check --database ~/.local/share/ruby-advisory-db
    ```

    Pass `--database` on every run; without it bundler-audit looks in the
    default path and tries to `git clone`. Record the advisory-DB commit in the
    PR body so the result is reproducible, and where a bump fixes an advisory,
    record **both legs** — the pre-bump lockfile reporting it and the post-bump
    lockfile clean. A green audit means nothing unless the same invocation has
    been shown reporting the known-bad lockfile.

    **Do not treat a green CI run as this check.** `security.yml` runs
    bundler-audit and uploads `bundler-audit-results.json`, but that artifact is
    the one scan output never converted to HDF, so it reaches no threshold gate
    and the workflow passes regardless of what it found — 85 green runs carried
    the `mail` advisory, 8 of them merges to `main`. Tracked as **#1048**; until
    that lands, **the local run is the only gate.**

    **Transitive advisories get no Dependabot PR.** `mail` is required by
    `actionmailer`/`actionmailbox`/`omniauth_openid_connect` and has no Gemfile
    line, so Dependabot had no manifest entry to open a PR against. An empty or
    routine-looking dependency queue is not evidence of a clean lock.
11. **Local smoke + API check** (application-code changes only — skip for
    CI-only or docs-only work) — boot the **production UBI9 image**
    (`docker compose -f docker-compose.ubi9.yaml up --build -d`, which builds
    `./Dockerfile` and self-seeds `SPARC_SEED_DEMO=true`), mint an `ApiToken`,
    then run **both** the full `tests/api` endpoint suite **and** the
    `tests/ui-smoke` Playwright suite against `localhost` (Chrome, zero CSP
    violations). **OIDC sign-in is part of every run:** start the stack with
    `-f dev/ubi9/compose.oidc-okta.yaml` and run ui-smoke with
    `SPARC_SMOKE_OIDC_ISSUER` set to the container's issuer and
    `SPARC_SMOKE_REQUIRE_POSTURES` including `oidc_idp_redirect`, so a stack
    without OIDC fails instead of skipping. v1.17.0 shipped with every OIDC
    sign-in broken (#1217) because no gate enabled OIDC and the #593 login test
    aborts the IdP request before it can fail. **Do NOT use the default `docker compose up`** — that builds the
    Debian dev image (`Dockerfile_debian`), which is not what ships and hides
    OS-layer / locale / native-lib regressions (see #750). This catches
    boot/zeitwerk, routing, CSP, and prod-base regressions the rspec suite
    cannot. CVE-disposition reviews (`sparc-findings.yml` / `.trivyignore`) and
    Trivy/Grype scans must likewise target the UBI9 image.
12. **Commit / push changes**
    - Reference the issue in all commit messages
    - No assistant attribution in the message — see the guardrail above
13. **Wait for user testing**
    - Functional testing
    - Review regression report(s)
14. **Create a PR**
    - Reference the issue so it will auto-close on merge
    - **Check the body for assistant attribution before opening it** — see the
      guardrail above. This is the surface it slips through on, because the
      trailer is appended after the body is written
    - Wait for the PR to be merged by the owner before moving forward

---

## Migration Safety Rules

All database migrations **must** be deployment-safe. A migration that fails
on a production database with existing data is a deployment blocker.

### Required Patterns

1. **All migrations must be idempotent** — use `if_not_exists: true`,
   `column_exists?`, `table_exists?`, and `index_exists?` guards so
   migrations can be safely re-run after partial failures.

2. **Never add a NOT NULL column without a default** on a table with
   existing rows. PostgreSQL will reject the migration because existing
   rows cannot satisfy the constraint. Use this 3-step pattern instead:

   ```ruby
   # Step 1: Add column as nullable
   add_column :users, :department, :string

   # Step 2: Backfill existing rows
   User.where(department: nil).update_all(department: "Unassigned")

   # Step 3: Enforce NOT NULL after backfill
   change_column_null :users, :department, false
   ```

   Or, if a default value is acceptable for all existing rows:

   ```ruby
   add_column :users, :active, :boolean, default: true, null: false
   ```

3. **All `create_table` calls must use `if_not_exists: true`** to handle
   partial migration recovery.

4. **All `add_index` calls must check `index_exists?`** first or use
   `if_not_exists: true` (Rails 8.1+).

5. **All `add_column` calls must check `column_exists?`** first to
   prevent "column already exists" errors on re-run.

6. **Foreign keys on existing tables** must use `null: true` unless
   a backfill strategy is included in the same migration.

7. **Squash migrations** — a squash stamps a version and runs no DDL, which
   is correct for a FRESH database and wrong for any deployment that had not
   yet run what the squash archived (#1147, #1151). This rule used to ask for
   column-level checks inside the squash; that cannot work, because an
   archived squash is dead code that the database needing it never executes.
   What protects an upgrade now lives **outside any squash**:
   - the container boot gate runs `db:reconcile_schema` then `db:verify_schema`
     after `db:prepare` and refuses to start the web server on structural drift;
   - `/up/ready` reports schema drift to the load balancer (counts only);
   - the `upgrade_path` CI job builds a database with the **published image of
     the last release** and upgrades it with the branch, failing on STRICT drift.

8. **Never archive a migration that a supported deployment may not have run.**
   "The squashed schema captures it" is true only for `db:schema:load`;
   `db:migrate` never reads `schema.rb`. Qualification for archiving is that
   **every supported deployment has already run it** — for the current floor,
   that means it shipped in **v1.16.3** or earlier (owner-decided 2026-09-20).
   And **"no pending migrations" is not evidence the schema is current**: run
   `STRICT=1 bin/rails db:verify_schema`, or `bin/upgrade_path_check`, which
   answer the question that matters.

### What NOT to Do

```ruby
# BAD — will fail on tables with existing rows
add_column :users, :role, :string, null: false

# BAD — will fail if column already exists from partial run
add_column :users, :status, :string

# BAD — will fail if table exists from partial run
create_table :ksi_validations do |t|
  ...
end
```

---

## Conditional Coverage

SPARC's control coverage varies based on deployment configuration.
When documenting controls in CDEFs and the mapping document, always
note which configuration is required for full coverage.

### Authentication Mode Deltas

| Control | Local-Only Login | OIDC/SAML Enabled | OIDC + JWT API Auth | Hybrid (OIDC + Service Tokens) | LDAP Enabled |
| --------- | ----------------- | ------------------- | --------------------- | ------------------------------- | -------------- |
| **IA-2** Identification & Auth | **Partial** — password only, no MFA | **Full** — when the IdP's sign-on policy requires MFA and `SPARC_REQUIRE_AUTH_METHODS` refuses password-only sessions (#805); SPARC does not inspect the token for MFA | **Full** — Okta JWT validated via RS256; IdP MFA applies | **Full** — Okta JWT for humans (MFA via IdP); service accounts use SPARC tokens (no MFA, API-only) | **Partial** — depends on LDAP server MFA config |
| **IA-2(1)** MFA to Privileged | **Not Met** — no MFA mechanism | **Full** — delegated to OIDC IdP | **Full** — JWT issued by IdP with MFA | **Full** — JWT issued by IdP with MFA; service accounts exempt (non-interactive) | **Partial** — depends on LDAP server |
| **IA-2(2)** MFA to Non-Privileged | **Not Met** — no MFA mechanism | **Full** — delegated to OIDC IdP | **Full** — JWT issued by IdP with MFA | **Full** — JWT issued by IdP with MFA; service accounts exempt (non-interactive) | **Partial** — depends on LDAP server |
| **IA-5(1)** Password-Based Auth | **Full** — bcrypt, 12-char min, expiry | **Full** — bcrypt for local + IdP for federated | **Full** — SHA-256 token digest + RS256 JWT sig | **Full** — RS256 JWT sig for humans + SHA-256 token digest for service accounts | **Partial** — LDAP manages passwords |
| **IA-8** Non-Org User ID | **Not Met** — local accounts only | **Full** — Okta/Entra/GitHub/GitLab federation | **Full** — JWT federation for API access | **Full** — JWT federation for humans; service accounts are internal-only | **Partial** — directory scope |
| **IA-12** Identity Proofing | **Not Met** — self-registration | **Full** — delegated to OIDC IdP | **Full** — delegated to OIDC IdP | **Full** — delegated to OIDC IdP for humans; service accounts provisioned by admin | **Partial** — delegated to directory |

### Recommended Production Configuration

For maximum FedRAMP control coverage:

```bash
# Enable OIDC; the IdP's sign-on policy must require MFA (covers IA-2, IA-2(1),
# IA-2(2), IA-8, IA-12). SPARC_OIDC_FORCE_MFA was never checked and is retired (#1120).
SPARC_ENABLE_OIDC=true
# Refuse a session from any method outside this list (#805)
SPARC_REQUIRE_AUTH_METHODS=oidc

# Enable JWT API authentication for SSO-based API access
# Audience defaults to SPARC_OIDC_CLIENT_ID if not set
SPARC_API_OIDC_AUDIENCE=your-api-audience

# Enable hybrid API auth for OIDC JWT (humans) + service tokens (automation)
SPARC_API_AUTH=hybrid

# Disable local login to eliminate non-MFA authentication path
SPARC_ENABLE_LOCAL_LOGIN=false

# Or keep local login as fallback but document the coverage gap
SPARC_ENABLE_LOCAL_LOGIN=true  # Partial IA-2 coverage when used
```

### How to Document Conditional Coverage in CDEFs

In OSCAL CDEFs, use the `remarks` field to note configuration dependencies:

```json
{
  "control-id": "ia-2",
  "description": "SPARC supports MFA via OIDC IdP delegation...",
  "remarks": "Full IA-2 coverage requires SPARC_ENABLE_OIDC=true with an IdP that requires MFA, and SPARC_REQUIRE_AUTH_METHODS refusing password-only sessions. Local-only login (SPARC_ENABLE_LOCAL_LOGIN=true without OIDC) provides password authentication but does not satisfy MFA requirements. See docs/dev/issue_rules.md for the full auth mode coverage matrix."
}
```

---

## References

- `docs/dev/roadmap.md` — release lines, cycle order and open decisions (work items are on the beads board)
- `docs/dev/tls_verification_testing.md` — **required** standard for any TLS/MITM
surface: prove BOTH directions (untrusted rejected, trusted accepted) with a real
handshake, negative test first
- `docs/dev/Developer_Collision_Avoidance_Plan.md` — domain ownership and hot files
- [GitHub Releases](https://github.com/risk-sentinel/sparc/releases) — canonical
release notes (the wiki Changelog is a concise index)
- `docs/compliance/README.md` — compliance documentation guide
- `docs/compliance/nist-sp800-53-rev5-mapping.md` — central NIST control mapping
