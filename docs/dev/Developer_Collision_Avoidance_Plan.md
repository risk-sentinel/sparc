# SPARC Developer Collision Avoidance Plan

Companion to [`Implementation_plan.md`](Implementation_plan.md): which files a
change touches, which release line it goes to, and how it reaches the other
one, so parallel work does not collide.

**Last updated:** 2026-12-02. Rewritten for two release lines. The plan this
replaces, with every per-phase file list back to Phase 1, is
[`archive/Developer_Collision_Avoidance_Plan_to_2026-12-02.md`](archive/Developer_Collision_Avoidance_Plan_to_2026-12-02.md),
unedited.

---

## 1. Two release lines

<!-- markdownlint-disable MD013 -->

| Line | Branch | Tags | Merges | Ends |
|---|---|---|---|---|
| v1 | `main` | `v1.17.x` | owner only (rebase merge) | **support ends 2027-02-01** |
| v2 | `release-1.18.0-rf` | `v2.x.y` | owner only (rebase merge) | current |

<!-- markdownlint-enable MD013 -->

Owner decision 2026-11-13 (Option A): v2 joins `main` only when v1 support
ends. Until then both lines are live, and every change answers one question
first: **which line does it go to?**

<!-- markdownlint-disable MD013 -->

| Change | Goes to | Then |
|---|---|---|
| Bug or security fix in code both lines share | `main` | carried to `release-1.18.0-rf` in the cycle's port PR |
| Dependency bump (gems; Actions only with approval) | `main`, riding the current work PR | carried with the cycle |
| Migration | `main` | carried; **never on one line only** (section 3) |
| Anything in the v2 navigation (shell header, tabs, `_page_header`, sign-in on the shell) | `release-1.18.0-rf` only | — |
| Anything only v1 has (the left sidebar, `_controls_nav`, the layer dropdowns) | `main` only | — |
| CI workflow change (needs owner approval) | both, as a pair of PRs (e.g. #1402 + #1403, #1410 + #1411) | — |
| Release items (Changelog date, scanner rescan, release notes) | the last PR of the cycle on each line | — |

<!-- markdownlint-enable MD013 -->

On 2027-02-01 `main` becomes the v2 line and takes no further v1 fixes
(owner, 2026-12-02); how the branches are joined is still to decide
(`Implementation_plan.md`).

## 2. Carrying a cycle from `main` to v2

One port PR per cycle (for example #1385, #1400), not one per fix:

```bash
git fetch origin
git checkout -b chore/rf_carry_<cycle> origin/release-1.18.0-rf
# every commit on main since the last carry, oldest first
git cherry-pick -x --empty=drop <first>^..<last>
```

- **Merge commits stop the sequencer.** Check `.git/sequencer/todo` before
  calling a carry done. A merge whose remerge-diff is empty can be skipped.
- **Prove nothing was missed before opening the PR.** Every non-merge commit on
  `main` since the last release must be on the rf branch, either by its
  `(cherry picked from commit …)` trailer or by an identical
  `git patch-id --stable`. A commit that matches neither was hand-resolved:
  name it in the PR body.
- **Conflict hot spots seen on every carry so far:**

<!-- markdownlint-disable MD013 -->

| File | Resolution |
|---|---|
| `app/views/shared/_main_nav.html.erb`, `_sidebar*.html.erb` | keep v2's (the sidebar stays deleted on v2) |
| `app/views/shared/_shell_header.html.erb` | add the new admin link to v2's list |
| `app/views/authorization_boundaries/_more_menu.html.erb`, `show.html.erb` | v2's home partial; add new menu items there |
| `app/helpers/admin_settings_helper.rb` | new admin screens also need a Settings menu item on v2 |
| `app/helpers/authorization_helper.rb`, `sparc-theme.css`, `tests/ui-smoke/helpers.py` | keep both sides |
| `app/models/sparc_config.rb` `VERSION`, `docs/c4/components.yml`, `wiki/Home.md` | keep v2's during the carry; set the v2 version in its own commit |
| `wiki/Changelog.md` | v2's entry on top, the carried v1 entry beneath it |
| `docs/api/sparc-api.postman_collection.json` description | recount with `bin/api_postman_check.rb` (never sed) |
| `docs/dev/Implementation_plan.md` | keep `main`'s; the plan lives on `main` |

<!-- markdownlint-enable MD013 -->

- New screens from `main` must be fitted to the v2 page frame and button roles
  (`shared/_page_header`, `sparc-action--*`) in the port PR, with the matching
  spec and ui-smoke updates (#1400 did this for Connections).

## 3. Migrations across two lines

- A migration lands on `main` and is carried unchanged (same file name and
  timestamp) to v2 in the same cycle. **No migration exists on only one line**:
  v1.17.11 and v2.0.0 share schema version `2026_11_23_120000`, which is what
  makes v1 → v2 an image swap, and moving back possible.
- Before tagging either line, compare
  `git show <tag>:db/schema.rb | grep -m1 'version:'` and the
  `SeedRunner::CURRENT_VERSIONS` block across the two tags. A difference is a
  release blocker until it is explained in Upgrading.
- The migration safety rules in `issue_rules.md` (idempotent, guarded,
  `if_not_exists`, no NOT NULL without a default) apply unchanged.

## 4. Cycle 1 hot files (`v1.17.12 / v2.0.1`)

One bundle at a time, in the order of the plan. The files below are where the
bundles would collide if run together.

<!-- markdownlint-disable MD013 -->

| Bundle | Files it will hold | Collides with |
|---|---|---|
| A #1412 | `app/models/authorization_boundary.rb`, `ssp_information_type.rb`, `ssp_document.rb`; `ssp_documents_controller.rb` (`sync_information_types`), `ssp_wizard_service.rb`, `ssp_from_profile_service.rb`, `ssp_json_parser_service.rb`, `ato_package_service.rb`; `boundary_readiness_service.rb`; `oscal_ssp_export_service.rb`, `sparc_namespace_props.rb`; `authorization_boundaries/_readiness`, `ssp_documents/enrich`; a migration; `docs/data_mapping/` | E (views), C (#1332 touches SSP docs) |
| B #1327 | `app/controllers/concerns/authentication.rb`, `api_authentication.rb`, `sparc_config.rb`, `layouts/application` header | D (`sparc_config.rb`) |
| C #1325 #1370 #1332 | `hdf_amendment_export_service.rb`, `hdf_triage/show`; `db/seeds/` + `SeedRunner::CURRENT_VERSIONS`; SSP editor code and docs | A (SSP) |
| D #1401 #1382 | `.github/workflows/*` (approval), `Dockerfile`, `Gemfile.lock`, Ruby/JS files flagged by Sonar | everything; run alone |
| E #1109 | ~69 views with `style="`, `sparc-theme.css`, `content_security_policy.rb` | A, C; run last before release |

<!-- markdownlint-enable MD013 -->

## 5. Domain ownership map

Carried from the previous plan. A change has one primary domain;
cross-cutting files need two reviewers.

<!-- markdownlint-disable MD013 -->

| Domain | Key Files | Primary Owner |
| ------ | --------- | ------------- |
| **Catalog** | `catalog_import_service`, `catalog_builder_service`, `control_catalog.rb`, `catalog_control.rb`, `control_family.rb`, `control_catalogs_controller`, `catalog_controls_controller`, views under `control_catalogs/`, `catalog_controls/` | Dev A |
| **Profile** | `profile_document.rb`, `profile_control.rb`, `profile_documents_controller`, `oscal_profile_export_service`, `oscal_resolved_profile_catalog_service`, views under `profile_documents/`, `profile_controls/` | Dev B |
| **SSP** | `ssp_document.rb`, `ssp_control.rb`, `ssp_documents_controller`, `ssp_wizard_service`, `ssp_*_parser_service`, `oscal_ssp_export_service`, views under `ssp_documents/` | Dev C |
| **SAR** | `sar_document.rb`, `sar_control.rb`, `sar_control_objective.rb`, `sar_finding.rb`, `sar_documents_controller`, `sar_wizard_service`, `sar_*_parser_service`, `oscal_sar_export_service`, `control_objective_extractor_service`, views under `sar_documents/` (incl. `_objectives_table.html.erb`) | Dev C |
| **CDEF** | `cdef_document.rb`, `cdef_control.rb`, `cdef_documents_controller`, `cdef_*_parser_service`, `oscal_component_definition_export_service`, views under `cdef_documents/` | Dev B |
| **CDEF Coverage** (#904) | `terraform_*_service.rb`, `terraform_inventory.rb`, `terraform_resource_map.rb`, `cdef_service_index.rb`, `cdef_coverage_analysis.rb`, `cdef_coverage_run.rb`, `cdef_service_alias.rb`, `cdef_coverage_controller` (web + Api::V1), views under `cdef_coverage/` | Dev B |
| **Converters** | `converter.rb`, `converter_entry.rb`, `converters_controller.rb`, `cci_refresh_service.rb`, `framework_mapping_generator_service.rb`, views under `converters/` | Dev A |
| **POAM/SAP** | `poam_document.rb`, `sap_document.rb`, `sap_control.rb`, `sap_control_objective.rb`, related controllers/services, `control_objective_extractor_service`, views under `sap_documents/` (incl. `_objectives_table.html.erb`) | Dev C |
| **Auth/Users** | `user.rb`, `role.rb`, `identity.rb`, sessions, registrations, `admin/*` controllers | Dev D |
| **Boundary/Org** | `authorization_boundary.rb`, `organization.rb`, boundary controllers, admin org views | Dev D |
| **Evidence** | `evidence.rb`, `attestation.rb`, `evidences_controller` | Dev D |
| **API (v1)** | `api/v1/*_controller.rb`, API serializers, API auth middleware | Dev D |
| **CI/Infrastructure** | `.github/workflows/`, `docker-compose.yaml`, `Dockerfile`, CI pipelines, `.github/CODEOWNERS`, `.github/required-checks.json` | Dev E |
| **Upload Security** | `lib/xml_security.rb`, `app/controllers/concerns/file_uploadable.rb`, `app/models/concerns/attachment_size_limit.rb`, magic-byte detection logic, zip-bomb checks, executable-signature deny-list. Touches every upload entry point — coordinate with parser services. | Dev D (owns auth) — share lane with Dev E (uploads cross deploy infra) |
| **Transport/Session Hardening** | `config/initializers/content_security_policy.rb`, `config/initializers/rack_attack.rb`, `config/initializers/session_store.rb` (comment-only protective file), `config/environments/production.rb` userdata host wiring, `SparcConfig` rate-limit + userdata accessors | Dev E (deploy posture) |
| **Shared/Cross-cutting** | `OscalMetadata` concern, `oscal_schema_validation_service`, `document_duplication_service`, `application.html.erb` layout, `_processing_banner.html.erb` (#548), shared partials, routes, Stimulus controllers, `db/migrate/`, `app/models/sparc_config.rb` (every new env-var lands here) | Requires PR review from 2 devs |

<!-- markdownlint-enable MD013 -->


## 6. Shared files (hot files)

Carried from the previous plan, still true of both lines. The row for the
navigation partials now differs per line: on `main` they are v1's sidebar and
dropdowns, on `release-1.18.0-rf` the shell header, tabs and page header.

<!-- markdownlint-disable MD013 -->

| File | Issues That Touch It | Mitigation |
| ---- | -------------------- | ---------- |
| `config/routes.rb` | #95, #125, #171, #167, #185 | Each adds routes in different blocks. Use section comments: `# === ATO Wizard ===`. Merge conflicts are trivial (additive lines). |
| `app/views/layouts/application.html.erb` | #171 (nav link), #167 (rename), #142 (progress bar) | Each touches different parts of the layout. Use partials to isolate: `render "shared/progress_bar"`, `render "shared/nav_links"`. |
| `Gemfile` | #100 (test gems), #171 (mermaid?), #95 (serializer gem) | Additive only. Merge conflicts are trivial. Run `bundle install` after merge. |
| `app/models/concerns/oscal_metadata.rb` | #148, #149, #177 | **HIGH RISK.** Assign one developer to this concern per sprint. Others wait for merge. |
| `app/services/oscal_schema_validation_service.rb` | #148, #125, #107 | Additive methods. Each adds a new validation method. Low conflict if methods are namespaced. #107 runs last (Phase 6), so no conflict with #148/#125. |
| `app/services/document_duplication_service.rb` | #176, #172, #173, #174 | Each document type adds its own `dup_*` method. Low conflict if well-separated. |
| `.github/workflows/` | #100 (CI test), #186 (security scanning), #543/#547/#553 (secrets rotation chain) | Different workflow files mostly. **MEDIUM** risk for `build-sign-publish.yml` + `security.yml` — they share secret references and validator rules. Always validate edits with `actionlint` before push (see #553 incident — phantom failure runs from invalid expressions). |
| `db/seeds.rb` | #108 (dual mode), #107 (FedRAMP seeds) | Both in Phase 6 (sequential: #107 then #108). Use separate seed files: `db/seeds/nist_traditional.rb`, `db/seeds/fedramp_20x.rb`. Main `seeds.rb` just dispatches. |
| `db/migrate/` | All migration issues + #183 (squash) + #283 (v1.1.0 squash) + #470 (v1.6.1 squash) | **HIGH RISK for squash PRs.** Squash migration's idempotent guard (`return if table_exists?(:ssp_documents)`) skips on existing DBs and DOES NOT add individual columns added between squashes — caused #537 prod schema drift. Squashes must capture every column added since the previous squash. |
| `app/models/sparc_config.rb` | Every new `SPARC_*` env var lands here; v1.16.0: #914 + #909 (bundle A), #822 (bundle G), #842 (bundle I) | **MEDIUM** risk. Additive method blocks. Coordinate the section a new env var belongs in (organization metadata, rate limiting, upload caps, etc.) and add to `docs/ENVIRONMENT_VARIABLES.md` in the same PR. **v1.16.0 order: bundle A lands FIRST** — it restructures the banner and resources blocks and rewrites the corresponding sections of `docs/ENVIRONMENT_VARIABLES.md` and `wiki/Configuration.md`, which G and I then extend. |
| `spec/support/system_spec_config.rb` | #909 (v1.16.0) | **MEDIUM** and easy to miss. It force-sets banner env vars for **every** system spec, and `accept_consent_banner` depends on the banner actually rendering — so a change to banner configuration that forgets this file breaks all four system specs with an error that points at the spec, not the cause. |
| `tests/ui-smoke/a11y_baseline.json` | v1.16.0: #908 (bundle D), #880/#879 (bundle E), #904 (bundle F), #842 (bundle I) | **HIGH RISK for concurrent PRs.** A baseline regeneration rewrites the whole 1615-line file, so two open PRs touching it conflict irreconcilably. **Never have two in flight.** #880 adds chrome to every page and needs a global regeneration — sequence it after the page-scoped ones so it sweeps them up in one diff. |
| `app/views/shared/_processing_banner.html.erb` | Every document show view renders it (#142, #549, #548) | **LOW** but critical UX — changes affect every document type at once. The Tier 1 stuck-bailout fix landed in v1.7.2; Tier 2/3 still tracked under #548. |
| `app/views/shared/_dropzone.html.erb` + `app/javascript/controllers/dropzone_controller.js` | #185, #355 (multi-file), #902 (required enforcement), #947 (per-type requirement) | **MEDIUM** — 9 upload screens render this one partial, so a change here lands on every import and evidence flow at once. Note the file requirement is enforced by the Stimulus controller, NOT the native `required` attribute: the input is `d-none`, and Chrome silently refuses to submit a form with a required control it cannot focus (#902). Do not "restore" the attribute. **And do not remove the local to relax the rule (#947):** the partial reads `required = true unless defined?(required) && required == false`, so OMITTING it defaults to **true** and re-arms the controller's capture-phase `preventDefault` — the submit is then cancelled with no request made and nothing shown, which is the same silent refusal in a new place. Pass `required:` explicitly; if the requirement varies per screen state, rewrite `data-dropzone-required-value` from that screen's own controller. Caught only by a browser test. |
| `ApplicationHelper::FLASH_CLASSES` + both layouts' flash blocks | #902 | **MEDIUM** — the single source of truth for which flash keys render. A key missing from the map renders nowhere, with no error and no failing spec, which is how `notice:`/`alert:` went unseen across 12 controllers. Add new keys here, never to one layout. Covered by `spec/helpers/application_helper_spec.rb` + `spec/requests/flash_rendering_spec.rb`. |
| `app/services/collection_tiering.rb` + `app/controllers/concerns/collection_tierable.rb` + `app/views/shared/_collection_tiers.html.erb` | #948, and every future collection screen | **MEDIUM** — five index screens (evidences, SSP, SAP, SAR, POA&M) render the shared tier chrome, so a change lands on all of them at once. **The invariant is that this layer never decides visibility:** it receives an already-scoped, already-filtered relation, has no access to `current_user`, and adds no `where`. Each screen carries a spec asserting the visible set is identical before and after — if you touch this, run them all. CDEF is deliberately absent (no boundary column, #980). |
| `app/models/attestation.rb` | #440, #680 (versioning), #947 (attester verification), #981 (picker refresh) | **MEDIUM** — the attester check reads the canonical `Role`/`UserRole` system, so it is coupled to RBAC changes as well as to evidence work. Note `Attestation::ROLES` is **gone** (#947): who may attest derives from the `evidence.attest` permission. Grep for hardcoded role STRINGS before changing the vocabulary — `FindingDispositionService` gated waivers on the literal `"authorizing_official"` and broke silently when the canonical name is `ao`. |
| `app/services/oscal_resolved_profile_catalog_service.rb` + the six readers of `resolved_catalog_json` | #999 (bundle U), and every future document-from-profile generator | **HIGH RISK — this is the shared-infrastructure change the owner approved for bundle U.** The column is written by three paths (the resolver service, `ProfileJsonParserService` on import of an already-resolved profile, and the seeds) and read by **six** services that walk only `group["controls"]`: `SspFromProfileService`, `SarFromProfileService`, `CdefFromProfileService`, `CdefBaselineGapService`, `CdefBulkApplyService`, and `BaselineParameterService` (which handles one level of nesting only). Nesting enhancements — which is what a conformant resolved catalog requires — silently halves what those six see unless they go through the shared walker. **The same gap already bites today** on an imported NIST resolved catalog: the profile gets all 370 controls and a generated SSP gets 188. Add a reader, never a seventh private traversal, and run all six services' specs when you touch it. |
| `app/services/catalog_import_service.rb` + `db/seeds/` + `SeedRunner::CURRENT_VERSIONS` | #999 (bundle U), #935, #911, and every catalog-shape change | **HIGH RISK.** Control-level `links` and the catalog's back-matter resources are read here or nowhere — an exporter cannot emit what import discarded, which is why #999's link half is really an import defect. A change to what import persists is only real once the seeded catalogs are re-imported, so it **must** bump `SeedRunner::CURRENT_VERSIONS` in the same PR and ship a backfill for existing installs. Validate against the **test** database, never the owner's development one. |
| The shared control-detail partial (statement / resolved parameters / priority / guidance / related) | #997 (bundle U), #881, #942, and both document show screens | **MEDIUM** — one partial renders on the Profile screen (editable, gated `profiles.write`) and the SSP screen (read-only), so a change lands on both at once, and `control_families/show.html.erb` is the third caller it exists to avoid duplicating. **The invariant is that parameter substitution always goes through `OscalParameterResolver`:** raw `{{ insert: param, … }}` reaching the screen is the defect #942 fixed in the exporters and #997 fixes in the views. The editable/read-only split is a permission decision, not a template fork — pass it in. |
| `lib/xml_security.rb` | #511, future XML-related upload work, #341 (XML fingerprinting) | **LOW** — single funnel by design. Extend with new methods rather than modifying existing call paths. |
| `app/controllers/concerns/file_uploadable.rb` | #509, #510, #511, #341 | **MEDIUM** — every upload entrypoint depends on it. Test changes through `tests/api/` + parser specs together. |
| `app/controllers/api/v1/base_controller.rb` | Every paginated index (#549, future API work) | **LOW** — additive helpers. Pagination override clamp at `MAX_PAGINATION_LIMIT = 200` (#549). |
| **`app/controllers/**` + `spec/**` — the `:unprocessable_entity` rename** | #927 (CI-3), against #968 (Bundle Y) and #1047 (Bundle Z) running concurrently | **HIGHEST RISK while two lanes run.** Measured 2026-08-25: **281 occurrences, 163 in `app/` and 118 in `spec/`** (the issue still says 218). A mechanical find-and-replace across controllers and specs, colliding with semantic edits to the same files — both sides look correct in isolation and the merge must be read line by line. **Either sequence it after Bundles Y and Z merge, or run it as a single-purpose same-day PR with both lanes rebasing immediately.** Never leave it open across days. Same reasoning that put #528 and #672 last in their sprints. |
| `app/controllers/api/v1/control_lookups_controller.rb` + `ControlLookupService` | #1022 (Bundle Y, pagination), #711 (CI-3, deployed contract runner) | **MEDIUM, ordering-sensitive.** `/api/v1/controls` returns all 4,054 rows because it ignores `?items`/`?per_page`; #1022 fixes that while #711 builds a contract runner over `tests/api/` (60 modules, ~2,744 assertions) that asserts the current shape. **Land #1022 first** — build the runner against the endpoint's final contract rather than teaching it one that is about to change. |
| hdf-cli pins: `Dockerfile` ARGs vs `.github/workflows/security.yml` `env` | #835 (CI-3), CI-2 (PR #1068), CI-1 | **MEDIUM and historically bitten.** CI-1 found the gate pinned `HDF_LIBS_VERSION` 3.4.1 while the image baked 3.5.1 — both sides built cleanly and the gate validated with a different binary than the product shipped. PR #1068 lifted the pins to workflow-level `env` and made the build **fail if they disagree with the Dockerfile ARGs**. **#835 must reuse that assertion, not add a fourth hardcoded copy.** Actions cannot read a Dockerfile ARG, so anything restating a pin must assert against it. |
| The navigation partials: `app/views/shared/_main_nav.html.erb`, the shell's `_shell_header.html.erb`, `_shell_crumbs.html.erb`, `_shell_tabs.html.erb`, `_page_header.html.erb`, `app/helpers/shell_nav_helper.rb`, `app/helpers/shell_header_helper.rb`, `app/helpers/admin_settings_helper.rb`, `app/controllers/concerns/shell_context.rb`, `app/javascript/controllers/boundary_switcher_controller.js`, the nav rules in `app/assets/stylesheets/sparc-theme.css`, and `tests/ui-smoke/nav_inventory.json` | `1.18.0-rf` navigation refactor (#1286), every phase | **HIGH for the milestone's duration.** One phase branch at a time. `nav_inventory.json` is the v1.17.5 record (fixed since #1297): `spec/requests/shell_nav_inventory_spec.rb` and `tests/ui-smoke/test_nav_regression_1307.py` hold the shell to it, and a path that stops being reachable needs the owner's approval: it is a link users lose. |
| The collection chrome and admin settings: `app/services/status_tabs.rb`, `app/views/shared/_collection_toolbar.html.erb`, `_collection_row.html.erb`, `_collection_filters.html.erb`, `_collection_filter_form.html.erb`, `_view_toggle.html.erb`, `_collection_meter.html.erb`, `_item_card.html.erb`, `app/helpers/collection_card_helper.rb`, `app/helpers/admin_settings_helper.rb`, `app/views/admin/_settings_frame.html.erb` | `1.18.0-rf` phase 4 (#1299, #1300, #1303); any new collection screen or admin screen | **HIGH for the milestone's duration.** Seventeen lists draw through these. A list's status tabs are one `StatusTabs` built from its own relation (counts with every other filter applied); a card and a row take the same locals; a new admin screen adds its entry to `AdminSettingsHelper#admin_settings_sections` and keeps `authorize_admin!`. |
| Boundary list scoping: `app/services/boundary_scoped_list.rb`, `app/controllers/concerns/boundary_list_filter.rb`, `app/views/shared/_boundary_filter_layout.html.erb`, `app/services/boundary_nav_counts.rb` | `1.18.0-rf` phases 2–4 (#1290, #1292, #1293, then the switcher #1291 and sidebar counts #1296); any new boundary-scoped list | **HIGH for the milestone's duration.** One rule decides what a boundary's lists and counts hold, for the sidebar, the web lists, the navigation counts and `Api::V1`. A new list declares `boundary_list :<type>`, calls `build_boundary_filter(scope)` with its permission-scoped relation, narrows with `BoundaryScopedList.narrow_params(type, scope, params)` and wraps its body in `shared/boundary_filter_layout`; never filter by boundary inline, and add the type's `counts` rule beside its `narrow` rule. |
| `.github/CODEOWNERS` | Phase 13/14 hardening (#545/#546) | **LOW** — meta-rule changes go through `sparc-admin` team review per the file's own rule. |

<!-- markdownlint-enable MD013 -->


## 7. Branch names and PRs

- `feature/<issue>_<short>` or `bug/<issue>_<short>` from `main`; carries are
  `chore/rf_carry_<cycle>`; v2-only work branches from `release-1.18.0-rf`.
  Cut the branch before the first edit.
- A bundle may carry several issues; each gets its own closing line in the PR
  body (`Closes #A` / `Closes #B`). PRs into `release-1.18.0-rf` do not close
  issues: close them by hand after the merge, with evidence.
- PR test plans contain only what was verified before merge, all checked. A
  hook refuses any `gh pr create` / `gh pr edit` whose body has an unchecked
  box.
- No PR edits, comments or pushes while its CI runs. The owner merges.
