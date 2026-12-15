## What

SPARC pinned the bundled NIST SP 800-53 Rev 5 catalog to usnistgov/oscal-content commit `f0de6d8d` on 2026-10-22, for NIST's then-unreleased fixes to SA-15(13), SA-24 and SI-02(07), and flagged it pre-release. NIST published **release v1.6.0** the same day (22:59Z), and it is that exact commit. The release data had been recorded earlier that day, so the catalog list, the catalog page and the API (`nist_pre_release`) kept calling NIST's released catalog pre-release.

Verified against the oscal-content clone:
- `git rev-list -n1 v1.6.0` = `f0de6d8d`.
- All four fix commits are in v1.6.0.
- The release's XML has the sha256 the sidecar records. NIST's released JSON has the sha256 recorded under `nist_published_json`.

**The catalog files are unchanged.** No migration is needed: the flag is read from the sidecar each time, so an existing install drops the badge on upgrade.

## Changes

- **Release data and sidecar:**
  - `bin/rails catalog:check_nist_release` re-recorded the release data: v1.6.0, `contains_fix_commit: true`.
  - The sidecar names `source_release_tag: v1.6.0`, sets `pre_release: false` and keeps every file's sha256.
- **No bundled catalog is ever pre-release.** This is a latent bug found in review. `PRE_RELEASE_UUIDS` still listed the uuid of the catalog that is now v1.6.0, plus the develop file's uuid, and the data migration's stamp counted as pre-release. All three stand for corrections v1.6.0 contains.
  - Nothing showed with the flag off, but a later pin that turned it back on would have marked every install's released catalog pre-release.
  - The list is now empty, and the flag is read from a catalog's uuid alone. A future pin adds its own file's uuid.
- **The release check reports from the flag.** This is from Sonar's review. It said "replace the pre-release catalog and set pre_release to false" even with the flag already off. Its four states (pre-release or released, carried or not) each have a spec, and a released sidecar that no release backs is an error.
- **One Pre-release badge and one note.** The badge had four copies: both page layouts, the list table and the card view. It is now one helper and one label. The note had two copies, both naming the 2026 corrections as unreleased; it is now one partial, worded for any pin. The list table's hover title, which still had the old wording, is gone.
- **Docs:** the wiki catalog guide, `docs/api/endpoints/control-catalogs.md` and the CM-3 compliance entry say the catalog is NIST's release.
- **Riding this PR for another card** (sparc-30c.1's independent check, the owner's rule for small leftovers):
  - a spec that a malformed source uuid is replaced on import;
  - the one-UUID-pattern guard now scans Ruby, ERB and JavaScript and every hex spelling;
  - a corrected `BackMatterPromotable` comment.

## Tests

- **Release check:** the spec holds both ways. The catalog is pre-release exactly while no recorded NIST release carries the pinned commit.
- **Page layouts:** the badge and the note are tested in **both** page layouts.
  - The signed-out, catalogs-shared case is the one that reaches the classic layout. `sign_in_as` stubs the layout's inputs, so that case overrides the stubs.
  - Breaking only the classic layout's note fails it.
- **List:** checked in card **and** table view, on the badge element. An unreleased catalog is badged; the develop and bundled catalogs are not.
- **Red runs:** saved for the review fixes (30 examples, 3 failures before the uuid fix; the rake task's two new states red without the fix). The very first commit's red was seen but not saved at the time.

## Independent check

Run on the branch before this push, four times:
- The first three failed, on the latent uuid bug, the stale note wording, a list check that could not fail, and a "classic layout" check that never reached the classic layout. Each was fixed here.
- The fourth passed: all acceptance criteria except "both lines", which needs the post-merge `release-v1` backport and its own check.
- One correction to history: the message of `2606c6a9` says its classic-layout check failed against the old view. That check never reached the classic layout; `afb59172` explains and fixes it.

## Gate

The image is `sparc:v2.0.2` `96110d5dd012`, built once from `afb59172`, the head of this push.

| Stage | Result |
|---|---|
| rspec (host) | 10564 examples, 0 failures, 10 pending |
| rubocop | 1885 files, no offenses |
| Fresh database: API | 3683 passed, 2 skipped |
| Fresh database: Chrome | 840 passed, 4 failed, 35 skipped. Every failure was a page-load timeout with a jsdelivr request pending; all 4 passed alone, the catalog list among them. |
| Preserved database: API | 3683 passed, 2 skipped |
| Preserved database: Chrome | 841 passed, 5 failed, 33 skipped. The same jsdelivr stall; all 5 passed alone. |
| Live (preserved database) | `GET /api/v1/control_catalogs/1` returns 200 with `nist_pre_release: false`. That catalog has the v5.2.0 uuid and was patched by the migration: the upgraded-install case the latent bug would have flagged. |
| Screenshots | Catalog list (card view) and catalog page, light and dark: 200, the right theme, no badge. |
| gitleaks (branch history) | No leaks |

The page-load timeouts come from the CDN-loaded front-end libraries (mermaid on every page), tracked on sparc-1iq.

A backport into `release-v1` follows, cherry-picked from the commit that lands on `main`, with its own check before its PR.

