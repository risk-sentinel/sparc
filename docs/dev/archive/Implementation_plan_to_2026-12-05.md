> **Frozen 2026-12-05 (#1437).** This hand-maintained plan stopped here. The release lines,
> cycle order and open decisions continue in [`../roadmap.md`](../roadmap.md); the work items
> (cycles, bundles, issue lists) are tracked on the beads board (`bd prime`, `bd epic status`).

# SPARC Implementation Plan

The live plan: what is in flight, in what order, and why. History is not
kept here.

**Last updated:** 2026-12-02. Rebuilt from a measured backlog after v1.17.11
and v2.0.0 shipped. The plan this replaces, unedited, is
[`archive/Implementation_plan_to_2026-12-02.md`](archive/Implementation_plan_to_2026-12-02.md);
Phases 1–18 are in [`implemented.md`](implemented.md).

Process, guardrails and gates: [`issue_rules.md`](issue_rules.md). Who
touches which files, and how a change reaches both release lines:
[`Developer_Collision_Avoidance_Plan.md`](Developer_Collision_Avoidance_Plan.md).

---

## Where things stand

<!-- markdownlint-disable MD013 -->

| Line | Branch | Current release | Docker Hub | GitHub "Latest" | Support |
|---|---|---|---|---|---|
| **v1** | `main` | **v1.17.11** (2026-11-24) | `latest`, `v1.17.11` | yes | **fixes through 2027-02-01**, then none |
| **v2** | `release-1.18.0-rf` | **v2.0.0** (2026-11-24, the navigation refactor carrying all of v1.17.11) | `v2`, `v2.0`, `v2.0.0` | no (`--latest=false`) | current line |

<!-- markdownlint-enable MD013 -->

- **v1 end of support: 2027-02-01** (owner, 2026-12-02). Until then every fix
  lands on `main` first and is carried to `release-1.18.0-rf`. After it, `main`
  takes no further v1 fixes. Announced in the wiki and in the v1.17.12 and
  v2.0.1 release notes.
- **Docker `latest` belongs to v1** until v1 support ends (#1359,
  `SPARC_LATEST_MAJOR=1`). v2.0.0's publish moved `latest` despite the guard:
  metadata-action's default `latest=auto` added it. It was pointed back at
  v1.17.11 by hand on 2026-12-02, and #1410 / #1411 (merged 2026-12-02) make
  the guard the only source of `latest`.
- **On 2027-02-01** (owner, 2026-12-02): `main` becomes the v2 line and
  `latest` moves to v2, by setting `SPARC_LATEST_MAJOR=2`. **The guards stay**:
  a future v3 line then publishes under its own tags without moving `latest`
  until the variable says 3.
- v1.17.11 and v2.0.0 share one schema (`2026_11_23_120000`) and seed versions,
  so moving between them is an image swap. Keep it that way: a migration lands on
  both lines or on neither (see the collision plan).

## Backlog, measured

```bash
gh issue list --state open --limit 300 --json number,milestone \
  --jq 'group_by(.milestone.title // "(none)") | map({m: .[0].milestone.title // "(none)", n: length})'
```

**2026-12-02: 679 issues, 631 closed, 48 open.** The open issues: **10** on
`v1.17.12 / v2.0.1`, **2** on `ci.v0.0.1`, **36** with no milestone. 10 + 2 + 36 = 48.

That day, after the issues were checked one by one against the tree at the
v2.0.0 tag, 29 issues were closed: 27 delivered by v2.0.0 (#1286 epic and its
children, #1337–#1349) plus #1380 (shipped in v1.17.10), and #1290 as
superseded. The `1.18.0-rf` and `v1.18.0` milestones were closed. Their open
remainder is placed below.

Count from one query, never by adding up milestone pages (they count PRs too).

---

## Cycle order

1. **Bugs + security: `v1.17.12` / `v2.0.1`** (owner, 2026-12-02). Current.
2. **Release integrity**: CI, gates and verification speed.
3. **Features.**
4. **Decisions and designs** that gate later features, taken up as the owner
   schedules them.

Security work too large for cycle 1 is listed under it as the next security
items. It is not dropped.

---

## Cycle 1 — Bugs + security: `v1.17.12` / `v2.0.1`

Milestone **`v1.17.12 / v2.0.1`**. Each bundle is one branch and one PR to
`main`. After the last one merges, one port PR carries the whole cycle to
`release-1.18.0-rf`, and both lines are tagged. Release items (Changelog date,
scanner rescan, release notes, the v1 support-end notice) ride the last PR of
each line, never a separate prep PR.

<!-- markdownlint-disable MD013 -->

| Order | Bundle | Issues | What | Lines |
|---|---|---|---|---|
| 1 | **A — boundary/SSP data in sync** ✅ merged (#1417) | #1412 | Facts stored on both the boundary and its SSP drift, so the adoption guide and the boundary's categorization ignore what users enter on the SSP (C/I/A, information types, baseline, and eight more rows measured in the issue). One owner per fact, read-through instead of dual writes, a reconciling migration that never overwrites silently, both-direction tests. **Customer-reported.** | both |
| 2 | **B — open by default** ✅ merged (#1419) | #1327 | With no sign-in method configured, every page and the API answered anonymous callers. Owner chose option 1 (fail closed while running, 2026-12-03): every `any_auth_enabled?` grant removed (54 in 22 files), the API's `User.first` path gone, `/login` says sign-in is not set up, boot warning. A route-walk spec proves every route refuses with no method configured; the AC-14 public list is recorded in the authentication CDEF. On v2 the carry also covers the shell header/nav helpers, `_shell_header` and the boundary `_more_menu`. | both |
| 3 | **C — small fixes** ✅ merged (#1424) | #1325, #1370, #1332 | #1325: carry v2.0.0's "nothing to export" fix to `main`. #1370: the demo SAP gets its assessment objectives through `ControlObjectiveExtractorService` (seed section 1.3.0), so the #1312 smoke check runs on a fresh instance. #1332: remove the SSP editor that never had a route and the docs that point to it, plus every other route with nothing behind it (owner, 2026-12-03): 14 in all, held at zero by the #1327 route walk. | #1325 v1 only; others both |
| 4 | **F — exports Horizon can trust** ✅ merged (#1425) | #1421, #1422, #1423 | Owner pulled these into the cycle 2026-12-03, ahead of D and E, so Horizon can continue. #1421: an SSP exports its sensitivity level (high water mark of its own C/I/A when none is recorded) and its responsible parties from the personnel roster; a SAR's import-ap names its plan (linked SAP, else imported href, else the boundary's SAP) and is refused with none. #1422: each person party carries its OIDC identity as `external-ids`, and its uuid is the user's. #1423: exports are signed (Ed25519 over the RFC 8785 form, `…/export/signature`, key `SPARC_EXPORT_SIGNING_KEY` published in `/api/v1/federation/identity`). | both |
| 5 | **D — Sonar ratings and supply chain** ✅ merged (#1426) | #1401, #1382 | #1401 buckets 1 and 2 first: the BLOCKER in `build-sign-publish.yml` and the reliability CRITICAL lift Security E→A and Reliability D→A; accepts recorded in SonarCloud with reasons. **Workflow edits need owner approval** (bucket 1). Contrast items: colours stay main's. #1382: Gemfile.lock checksums verified at install. | both |
| 6 | **E — CSP inline styles** (PR open) | #1109 | The #1047 sweep tail (measured 2026-12-02: 194 `style="` in 69 views on `main`, 178 in 68 on v2.0.0), so `style-src 'unsafe-inline'` can go. Large and mechanical: one bundle, nothing else touching the views it edits. **Done:** 239 → 12 (mailers, exempt), 5 JS controllers, `style-src` with the nonce and no `'unsafe-inline'`; Mermaid pages (overview, help guides) and the help 404 keep a `style-src`-only exception through `InlineStyleException` (owner 2026-12-04); nonce'd Mermaid is #1428. Visual gate: 110 screens, 272/275 images identical (3 self-varying, unchecked), 0 CSP violations on all 110. | both, separately (the views differ) |
| 7 | **Release** | #1308, #1309 | #1308: the one v2 wiki sentence still naming the left sidebar. #1309: before/after screenshots in the v2 release notes. Both, plus the v1 support-end notice in the wiki (Home, Upgrading, Changelog) and both release notes, ride the last PR on each line. **v2 carry (PR open):** the whole cycle (#1413, A, #1408, B, C, F, D, E) carried onto `release-1.18.0-rf` in one PR, E's views re-converted on v2's own views; #1429 (Docker Hub cleanup token, owner 2026-12-04) rides it on v2 and the v1.17.12 release PR on `main`. Both lines' VERSION bump rides the release PR. | as noted |

<!-- markdownlint-enable MD013 -->

Every bundle runs the full gate before its PR: rspec, rubocop, a UBI9 image
built from the branch, and API + Chrome ui-smoke on a fresh and the preserved
database (`issue_rules.md`, step 11).

**Next security items** (not in this milestone; sized for a later cycle):
#1227 service accounts as their own model (design first) · #864 CISA KEV in
triage · #1367 image hardening (`dnf --installroot`) · #531 GuardDuty tag check
on blob serving · #953 authenticated DAST.

---

## Cycle 2 — Release integrity

What makes a release slow or lets a defect through it.

<!-- markdownlint-disable MD013 -->

| Issue | What |
|---|---|
| #1404 | Verification takes too long: parallel ui-smoke, sharding, slowest checks. The release verify job was raised 30→50 min (#1402/#1403) only to unblock v2.0.0 |
| #1224 | Publish requires OIDC sign-in in Chrome (only the local-gate half shipped) |
| #1256 | RSpec in 4 parallel processes in CI |
| #1396 | The remaining release-gate skips (test-owned fixtures, posture legs, skip budget) |
| #1362 | The unfinished half: retire `sonarqube-hdf*.yml` (still on hdf 3.4.1 with a SAF fallback) and move the Sonar fetch into `ci.yml` with a no-new-issues threshold |
| #1279 | Retire the SAF CLI for the Go hdf CLI. **Owner direction (2026-11-23): all HDF generation in CI through the hdf CLI**, since the v2→v3 conversion loses components and labels |
| #752, #1264, #1389 | Pre-release smoke report; test-layer consolidation; the stopped CI metrics chart |
| #1087, #1207 | ui-smoke timeouts waiting on `cdn.jsdelivr.net` |
| #1198 | Build the OSCAL schema bundle offline |

<!-- markdownlint-enable MD013 -->

## Cycle 3 — Features

<!-- markdownlint-disable MD013 -->

| Issue | What |
|---|---|
| #1394 | Exchange: send review responses to the provider automatically |
| #1373 | ODPs a baseline defers to the System Owner answered in the boundary's SSP |
| #1376 | Configurable disposition-kind → POA&M response / risk-log mapping |
| #1361 | VEX rationale and product in the amendments |
| #1377, #1294, #1305, #1324 | v2 follow-ups: sign-in pages on the shell (v2 only), boundary-nested URLs, global search, a VoiceOver pass |
| #1240, #1260, #1261 | NIST oscal-cli: export validation, CI cross-check, runtime validator |
| #1063, #1121 | Both-directions coverage matrix; sample data through the API |

<!-- markdownlint-enable MD013 -->

## Decisions and designs (owner-scheduled)

#1203 one current SSP, many SAPs, SARs with lifecycle · #1100 per-part
responses · #1099 findings ↔ risks · #1091 user-defined risk naming · #1196
mapping confidence · #422 federated POA&M visibility · #815 XML fingerprinting ·
#838 hdf-cli findings to consuming repos.

---

## Open decisions

- **2027-02-01, the mechanics:** how `release-1.18.0-rf` becomes `main` (merge,
  or rename the branches), and moving the GitHub "Latest" badge to the newest v2
  release.
- **Rule hooks:** which `issue_rules.md` guardrails get a blocking PreToolUse
  hook (proposed 2026-11-24; one exists: unchecked PR test-plan boxes).
