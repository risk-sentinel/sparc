# SPARC roadmap

The release lines, how a cycle ships, and the decisions still open. Work items
(which issue is next, what is in each bundle) are tracked on this repository's
beads board (`bd prime`, `bd ready`, `bd epic status`), not here.

Process, guardrails and gates: [`issue_rules.md`](issue_rules.md). Which files a
change touches and how it reaches both release lines:
[`Developer_Collision_Avoidance_Plan.md`](Developer_Collision_Avoidance_Plan.md).
The hand-maintained plan this replaces is frozen at
[`archive/Implementation_plan_to_2026-12-05.md`](archive/Implementation_plan_to_2026-12-05.md).

## Release lines

<!-- markdownlint-disable MD013 -->

| Line | Branch | Current release | Docker Hub | GitHub "Latest" | Support |
|---|---|---|---|---|---|
| **v1** | `release-v1` | **v1.17.12** (2026-12-05) | `latest`, `v1.17.12` | yes | **fixes through 2027-02-01**, then none |
| **v2** | `main` | **v2.0.1** (2026-12-05, carrying all of v1.17.12) | `v2`, `v2.0`, `v2.0.1` | no (`--latest=false`) | current line |

<!-- markdownlint-enable MD013 -->

- **v1 end of support: 2027-02-01** (owner, 2026-12-02). Until then every fix
  lands on `main` (v2) first and is backported to `release-v1`; every FedRAMP
  and OSCAL schema conformance fix lands on both lines, so v1 users are whole
  when support ends (owner, 2026-12-12). After it, `release-v1` takes no
  further fixes. Announced in the wiki and in the v1.17.12 and v2.0.1 release
  notes.
- **`main` is the v2 line** (owner, 2026-12-12). The branches were renamed
  that day: `main` became `release-v1`, and `release-1.18.0-rf` became `main`.
  The wiki publishes from `main`, so it describes v2.
- **Docker `latest` belongs to v1** until v1 support ends (#1359,
  `SPARC_LATEST_MAJOR=1`). v2.0.0's publish moved `latest` despite the guard:
  metadata-action's default `latest=auto` added it. It was pointed back at
  v1.17.11 by hand on 2026-12-02, and #1410 / #1411 (merged 2026-12-02) make
  the guard the only source of `latest`.
- **On 2027-02-01** (owner, 2026-12-02): `latest` moves to v2, by setting
  `SPARC_LATEST_MAJOR=2`. **The guards stay**: a future v3 line then publishes
  under its own tags without moving `latest` until the variable says 3.
- **Features ship on v2 only** (owner, 2026-12-06): from cycle 3, a feature is
  built and released on `main` (v2), not on `release-v1`. v1 takes fixes only
  until its support ends. First: #1435, #1434, #1436 (sparc-horizon).
- v1.17.11 and v2.0.0 share one schema (`2026_11_23_120000`) and seed versions,
  so moving between them is an image swap. Keep it that way: a migration lands on
  both lines or on neither (see the collision plan).

## Cycle order

1. **Bugs + security: `v1.17.12` / `v2.0.1`** (owner, 2026-12-02). Shipped 2026-12-05. The responsive ratio layout (#1427), first planned for this cycle, moved to the next release on both lines (owner, 2026-12-05): it needs more testing than the release could wait for.
2. **Release integrity**: CI, gates and verification speed. Current.
3. **Features.**
4. **Decisions and designs** that gate later features, taken up as the owner
   schedules them.

Security work too large for cycle 1 is listed under it as the next security
items. It is not dropped.

## How a cycle ships

Each bundle is one branch and one PR to `main` (v2). After the last one
merges, one backport PR carries the cycle's fixes to `release-v1`, and both
lines are tagged. Release items (Changelog date, scanner rescan, release
notes, the v1 support-end notice) ride the last PR of each line, never a
separate prep PR.

Every bundle runs the full gate before its PR: rspec, rubocop, a UBI9 image
built from the branch, and API + Chrome ui-smoke on a fresh and the preserved
database (`issue_rules.md`, step 11).

## Open decisions

- **2027-02-01:** moving the GitHub "Latest" badge to the newest v2 release.
  (How v2 became `main` was decided on 2026-12-12: the branches were renamed.)
- **Rule hooks:** which `issue_rules.md` guardrails get a blocking PreToolUse
  hook (proposed 2026-11-24; one exists: unchecked PR test-plan boxes).
