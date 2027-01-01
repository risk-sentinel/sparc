# Scanner Findings Audit

**Last reviewed:** 2027-01-01 (sqlite-libs removed from the image; see below)
**Cadence:** every major SPARC release (enforced by `docs/dev/issue_rules.md`),
or whenever a new suppression is added.

> **`sqlite-libs` removed from the image; two deferrals retired (2027-01-01,
> sparc-9iwm).** Only the package manager links libsqlite3 (rpm, rpm-libs,
> microdnf, libdnf, libsolv), and the runtime strip already removes that, so
> the strip now removes sqlite-libs too. CVE-2026-159452 (HIGH) and
> CVE-2025-70873 (LOW) move to sparc-findings.retired.yml as remediated.
>
> Image scans with grype 0.115.0 (DB built 2027-01-01 06:21 UTC) of two arm64
> builds of main `897a1db8`: 20 sqlite-libs findings without the change
> (`9d1e5c91d6cb`: 1 High, 18 Medium, 1 Low), 0 with it (`d1421167d23e`).
> Every other rpm finding is the same on both. The rpm database stays
> readable: on the pinned base, the same strip leaves 86 packages without the
> change and 85 with it, and sqlite-libs is the only difference. Trivy lists
> no finding for sqlite-libs either way, so its evidence is the package list
> in CI's `trivy-container-sbom.cdx.json`.

> **Ruby's `debug` gem removed; one new sqlite deferral (2026-12-31,
> sparc-tamg).** The security gate failed on PRs #1507, #1508, #1509 and #1511:
> trivy-container and grype-container breached. No code change introduced a
> finding; main's scan of 2026-12-30 had passed.
>
> - **Removed:** debug 1.11.0, which Ruby 3.4.13 ships, GHSA-7r39-x8rp-x2hf
>   (CVE-2026-162279) and GHSA-wg5r-4h8f-3w25 (CVE-2026-162280), both
>   CRITICAL. Nothing in the image loads it, so
>   `bin/prune-shadowed-gems.rb` now deletes it, code and gemspec together.
> - **Deferred, requested for the owner's `/approve-deviation`:** sqlite-libs
>   3.46.1-8.el10_3 CVE-2026-159452 (HIGH, FTS5 heap overflow). Red Hat rates
>   it Important and has no RHEL 10 package to take. It is a risk_adjustment
>   deviation, adjusted to LOW, next review 2027-01-30. No file in the image
>   links libsqlite3, and there is no sqlite3 CLI. Not in CISA KEV (catalog
>   2026.12.31).
>
> Read from CI's container scan of PR #1507 (security run 52981631045, grype
> 0.115.0, DB built 2026-12-31 06:20 UTC), which is without the removal: 2
> Critical, 1 High, 73 Medium, 41 Low. The library check was made on the files
> of the published `risksentinel/sparc:v2.0.1` (amd64, `38e8448e6bfc`).

> **UBI 10 base 1797938795; one new krb5 deferral (2026-12-23, sparc-85b).**
> The security gate on #1479 (the rubyzip 3.9.0 fix) failed: grype-container
> reported two HIGHs above the threshold. Neither came from a code change;
> grype first reported both on that run (2026-12-23 02:22 UTC), after #1476
> passed.
>
> - **Fixed (base image):** the UBI 10 ubi-minimal base moves to release
>   1797938795 (built 2026-12-22). glibc, glibc-common and
>   glibc-minimal-langpack 2.39-147.el10_3.2 -> .el10_3.3 is Red Hat's fix
>   (RHSA-2026:116484) for CVE-2026-146838 (wcrtomb buffer overflow).
>   sqlite-libs 3.46.1-7.el10_3 -> -8.el10_3 is Red Hat's fix
>   (RHSA-2026:120622) for CVE-2026-154739 and CVE-2026-154740, so both
>   sparc-42u deferrals move to sparc-findings.retired.yml as remediated,
>   with `verified_absent_on` 2026-12-23. libxml2 moves 2.12.5-15.el10_3.2
>   -> .3; nothing else in the base changed (amd64 and arm64 rpm lists
>   compared).
> - **Deferred, requested for the owner's `/approve-deviation`:** krb5-libs
>   1.21.3-11.el10_3.2 CVE-2026-144713 (a foreign realm's principals match
>   auth_to_local rules meant for other realms; CWE-289, CVSS 8.2). Red Hat
>   rates it Important, with no RHEL 10 package to take. It is a
>   risk_adjustment deviation, adjusted to LOW, next review 2027-01-22. The
>   image configures no realm and no auth_to_local rule, has no kinit, KDC,
>   kadmin or sshd, and SPARC uses no Kerberos or GSSAPI. Not in CISA KEV
>   (catalog 2026.12.22).
>
> Image scans, not SBOMs, with grype 0.115.0 (DB built 2026-12-23 06:20 UTC)
> and Trivy 0.74.0, arm64:
>
> | Image | grype High | grype Medium | grype Low | Trivy High |
> |---|---|---|---|---|
> | `sparc:v2.0.2` before this change (`735e433f6cd4`, base 1797228972) | 9 | 67 | 41 | 0 |
> | `sparc:v2.0.2` with this change (`cde57a5e3d05`, base 1797938795) | **4** | 60 | 41 | 0 |
>
> The four Highs left are CVE-2026-144713 above, krb5-libs CVE-2026-137717
> and CVE-2026-144715, and libpq CVE-2026-116328; each is deferred under its
> own entry. Every finding on the new image was already on the old one.

> **Gem fixes and four new OS deferrals (2026-12-19, sparc-42u).** The
> security gate failed on main (run 50544152180, push of 9f663764):
> bundler-audit, trivy-fs, trivy-container and grype-container breached. No
> code change introduced a finding; each one was published after the
> 2026-12-16 scans.
>
> - **Fixed (gems):** bundle-audit reported five advisories:
>   action_text-trix 2.1.18 GHSA-9r93-g3mq-3hqw (stored XSS) and
>   GHSA-gvfx-pgvh-w672 (sanitizer bypass);
>   crass 1.0.8 GHSA-cpc4-vxpc-8mf7 and GHSA-r354-rvfx-wqvc (CSS sanitizer
>   bypass);
>   and omniauth 2.4.2 GHSA-hrv3-7rwv-g99h (AuthHash DoS). The Gemfile now requires
>   action_text-trix >= 2.1.20, crass >= 1.0.10 and omniauth >= 2.4.3; the
>   lock takes 2.1.21, 1.0.10 and 2.4.3 and changes nothing else.
>   bundle-audit then reports no vulnerabilities, and Trivy fs none.
> - **Deferred, requested for the owner's `/approve-deviation`:** four
>   HIGH findings that Red Hat rates Important with no RHEL 10 package to
>   take: krb5-libs 1.21.3-11.el10_3.2 CVE-2026-137717 (KDC AS-REQ stack
>   exhaustion) and CVE-2026-144715 (kadmind set-key overflow), and
>   sqlite-libs 3.46.1-7.el10_3 CVE-2026-154739 and CVE-2026-154740 (FTS5
>   heap overflows). Each is a risk_adjustment deviation, adjusted to LOW,
>   next review 2027-01-18. The image has no krb5kdc, kadmind, kadmin,
>   kdb5_util, kinit or sqlite3, and no binary or library links libsqlite3.
>   None is in CISA KEV (catalog 2026.12.18).
>
> Measured on `sparc:v2.0.2` `2d6f05e0d6e3` (arm64, UBI 10 base 1797228972,
> built `--no-cache` from 9ff1a173; a cached build had kept a stale
> shadow-utils layer). It carries shadow-utils 4.15.0-13.el10_3.1 and the
> three gem versions above. Image scans, not SBOMs, with grype 0.115.0 (DB
> built 2026-12-19 06:18 UTC) and Trivy 0.74.0:
>
> | Image | grype High | grype Medium | grype Low | Trivy High |
> |---|---|---|---|---|
> | `sparc:v2.0.2` with this change (`2d6f05e0d6e3`) | **5** | 61 | 40 | 0 |
>
> The five Highs are the four deferrals above and libpq CVE-2026-116328,
> deferred under its own entry. The Medium count is not comparable with
> 2026-12-16's 42: a scan of the same code with the old cached layer, on the
> same database, reports the same 61. No Medium or Low is gated. Trivy
> reports one Low (Ruby json 2.9.1 CVE-2026-54696).

> **Go 1.26.11 → 1.26.12 for `hdf` (2026-12-16).** The security gate failed
> on PR #1467 with eight HIGH findings in the Go standard library of
> `/usr/local/bin/hdf`, built with go1.26.11: grype GO-2026-7037, -7051 and
> -7052, and Trivy CVE-2026-97044, -97047, -97048, -97049 and -97053. On the
> 2026-12-15 scan the same advisories were present but unrated ("Unknown").
> Both scanners give go1.26.12 or go1.27.5 as the fix. The `hdf-builder`
> stage moves to `golang:1.26.12-bookworm` by digest (sha256:3b99e9aa, on
> which the registry and Docker Hub's API agreed on 2026-12-16), and
> `security.yml`'s `HDF_GO_VERSION` to 1.26.12. hdf-libs stays at 3.8.0.
> Measured on `sparc:v2.0.2` `b5539855f11d` (arm64, built from 3d701997):
> `hdf` reports go1.26.12, and image scans (not SBOMs) with grype 0.115.0
> (DB built 2026-12-16 06:19 UTC) and Trivy 0.74.0 report none of the eight.
> grype: 1 High (libpq CVE-2026-116328, registered), 42 Medium, 38 Low;
> Trivy: 1 Low. No other finding is new.

> **Register review and base image update (2026-12-15).** The security gate
> failed on PR #1467 with `hdf amend verify`: `2 expired`, the libpq
> deferral CVE-2026-116328 (one finding, reported under two identifiers),
> whose review date was 2026-12-15; six more came due by 2026-12-21. The
> UBI 10 base moves to release 1797228972 (built 2026-12-14). Against the
> previous base its arm64 package list changes in three packages of 98:
> openssl-libs 1:3.5.9-1.el10_3 -> 1:3.5.10-1.el10_3 (RHSA-2026:111468), and
> rpm and rpm-libs -29 -> -31.el10_3, which the runtime strips. Real rescans,
> not SBOMs, with grype 0.115.0 (CI's pin; DB v6.1.10 built 2026-12-15 06:25
> UTC) and Trivy 0.74.0 (DB 2026-12-15):
>
> | Image | grype High | grype Medium | grype Low | Trivy High |
> |---|---|---|---|---|
> | `sparc:v2.0.2` with this update (`3cc117e5d2fe`, base 1797228972, arm64) | **1** | 42 | 38 | 0 |
>
> The 2026-12-12 row below was measured with grype 0.114.0 on an older
> database, so its Medium and Low counts are not comparable; no Medium or Low
> is gated (`thresholds/grype-container.yml` gates critical and high). The one
> High is libpq CVE-2026-116328, deferred under its own entry.
>
> - **Retired** to `sparc-findings.retired.yml` with `verified_absent_on:
>   2026-12-15`: openssl-libs CVE-2026-107494 and CVE-2026-124709 (fixed in
>   1:3.5.10-1.el10_3), and cyrus-sasl-lib CVE-2026-129483 (package
>   unchanged; Red Hat now marks RHEL 10 not affected and neither scanner
>   reports it).
> - **Narrowed:** CVE-2026-116328 covers libpq alone; the postgresql and
>   postgresql-private-libs packages left the image in #1368.
> - **Re-reviewed and requested again** for the owner's `/approve-deviation`:
>   libpq CVE-2026-116328 (HIGH, risk_adjustment), systemd-libs
>   CVE-2026-4105 and openldap CVE-2026-22185 (MEDIUM,
>   operational_requirement), and sqlite-libs CVE-2025-70873 (LOW, a new
>   operational_requirement deviation: its 120-day window from discovery
>   ends 2026-12-18). All four are present and not-fixed; none is in CISA
>   KEV (catalog of 2026-12-11).

> **Base image update (2026-12-12).** The security gate failed on PR #1449 (v1)
> with `grype-container failed.high.max: received 1, allowed 0`: glibc
> CVE-2026-136270 (HIGH; `OUTPUT_CHARSET` reaches set-user-ID programs
> unsanitised), which the scanner began reporting when Red Hat published the
> fix on 2026-12-10. The UBI 10 base moves to release 1796911023 (built
> 2026-12-10). Against the previous base its arm64 package list changes in
> four packages of 98: glibc, glibc-common and glibc-minimal-langpack
> 2.39-147.el10_3 -> 2.39-147.el10_3.2, glib2 2.80.4-22.el10_3.23 -> .24, and
> libzstd 1.5.5-9.el10 -> 1.5.5-9.el10_3.1, Red Hat's fix for CVE-2026-124851
> (RHSA-2026:109203), so that deferral is retired as remediated. Real rescans,
> not SBOMs, with grype 0.114.0 (DB v6.1.10 built 2026-12-12 06:22 UTC) and
> Trivy 0.74.0 (DB 2026-12-12):
>
> | Image | grype High | grype Medium | grype Low | Trivy High |
> |---|---|---|---|---|
> | before: `sparc:v2.0.2` at `release-1.18.0-rf` 0ca6fcd5 (`ceb3cb5b5907`, previous base) | 7 | 46 | 42 | 0 |
> | after: `sparc:v2.0.2` with this update (`f341f9b52a05`, base 1796911023) | **1** | 36 | 38 | 0 |
>
> Before, on today's database: glibc CVE-2026-136270 (three packages),
> libzstd CVE-2026-124851, libpq CVE-2026-116328, and openssl-libs
> CVE-2026-124709 and CVE-2026-107494 in 1:3.5.9-1.el10_3. The new image
> installs openssl-libs 1:3.5.10-1.el10_3 from Red Hat's repo, so neither
> openssl-libs finding applies. After: only libpq CVE-2026-116328, which stays
> deferred under its own entry. v1 took the same update in #1449.

> **v2.0.1 release rescan (2026-12-05).** Real rescan of the release image,
> not an SBOM: `sparc:v2.0.1` (arm64, `f7109013e675`, built from
> `chore/release_v2_0_1`), grype 0.114.0 (DB v6.1.10 built 2026-12-05
> 06:20 UTC) and Trivy 0.74.0. bundle-audit, advisory-db `254155b`: no
> vulnerabilities.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype, v2.0.1 image | **0** | **4** | 50 | 38 |
> | Trivy 0.74.0, v2.0.1 image | 0 | 0 | 0 | 1 |
>
> - The v1.17.12 release scan the same day first found two NEW Highs on
>   websocket-driver 0.9.1 (GHSA-xr87-hm5c-qpwp, GHSA-q3c8-h5pg-2836,
>   fixed in 0.9.2 that day). Both lines move to 0.9.2; this scan is of the
>   image with the fix, where both are gone.
> - The four Highs are the approved deviations already on record, all
>   `not-fixed` upstream: openssl-libs CVE-2026-107494 and -124709, libpq
>   CVE-2026-116328, libzstd CVE-2026-124851. The same four as on v1.17.12.
> - Trivy's one Low is the recorded on-disk `json` residual.
> - No disposition is overdue; the earliest review date is 2026-12-15.
> - amd64 is built and scanned by the release workflow on the tag (native
>   amd64 runners); it was not built locally.

> **Base image update (2026-12-02).** The security gate failed on every PR
> with `hdf amend verify: 4 expired`: the four sqlite-libs HIGH deferrals
> (CVE-2026-119373, -119374, -119379, -119586) reached their review dates.
> Red Hat had shipped the fix, so the UBI 10 base moves to release 1796161733
> (sqlite-libs 3.46.1-7.el10_3), and the Dependabot gem PRs #1406, #1407 and
> #1409 ride along (websocket-driver 0.9.1 fixes GHSA-7c6x-34q5-4g2j). Real
> rescans, not SBOMs, with grype 0.114.0 (DB built 2026-12-02 06:27 UTC) and
> Trivy 0.74.0:
>
> | Image | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | before: `sparc:1412-4ac5d0c8` (the v1.17.11 base) | **0** | **9** | 53 | 38 |
> | after: `sparc:1413-cf6ea06d` (base 1796161733 + the gem bumps) | **0** | **4** | 47 | 37 |
> | Trivy, after | 0 | 0 | 0 | 1 |
>
> - **Retired** (`sparc-findings.retired.yml`, verified absent on 2026-12-02):
>   the four sqlite-libs HIGHs. Seven Medium/Low sqlite advisories went with them.
> - **New, not fixed upstream:** libzstd CVE-2026-124851 (Red Hat 7.5, CNA 3.7),
>   first reported by the 2026-12-02 database against the old base as well.
>   Deferred with a `risk_adjustment` deviation **requested**: nothing SPARC runs
>   loads libzstd. Awaiting the owner's approval.
> - The other three HIGHs are the approved deviations already on record
>   (openssl-libs CVE-2026-107494 and -124709, libpq CVE-2026-116328).
> - cyrus-sasl-lib CVE-2026-129483 (approved deviation) is no longer reported:
>   the package is unchanged (2.1.28-30.el10_2), but the 2026-12-02 database no
>   longer carries a Red Hat RHEL 10 record for it. Not retired: a missing
>   record is not a fix. It stays on record until its review.
> - Trivy's one Low is the on-disk `json` residual recorded at v1.17.11.

> **v2.0.0 rescan (2026-11-24).** Real rescan of the v2.0.0 image (arm64,
> `sparc:v2.0.0` `d7e6c1d04fec`, built from `chore/rf_carry_11711`), not an
> SBOM, with grype 0.114.0 (DB built 2026-11-23 06:28 UTC) and Trivy 0.74.0.
> v2.0.0 carries all of v1.17.11 and the same `Gemfile.lock`.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype, v2.0.0 image | **0** | **8** | 50 | 37 |
> | Trivy 0.74.0, v2.0.0 image | 0 | 0 | 0 | 1 |
>
> - Identical to the v1.17.11 release rescan on the same database: the same 8
>   Highs (all approved deviations) and Trivy's one Low (the recorded on-disk
>   `json` residual).
> - **bundle-audit:** no vulnerabilities.

> **v1.17.11 release rescan (2026-11-23).** Real rescan of the image built from
> the tagged code (arm64, `sparc:v1.17.11` `1e66b856e942`, the tree of
> `ec8ea958` apart from docs), not an SBOM, with grype 0.114.0 (DB built
> 2026-11-23 06:28 UTC) and Trivy 0.74.0. It adds the dependency updates that
> landed after the 11-21 rescan: `rack-protection` 4.2.2, `puma` 8.1.2,
> `net-ssh` 7.3.10, `rack` 3.2.9, `omniauth` 2.4.2 and the AWS SDK gems.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype, v1.17.11 release image | **0** | **8** | 50 | 37 |
> | Trivy 0.74.0, v1.17.11 release image | 0 | 0 | 0 | 1 |
>
> - **The same 8 Highs as 11-21**, all OS packages Red Hat has not fixed:
>   `libpq` CVE-2026-116328, four `sqlite-libs`, two `openssl-libs` (QUIC) and
>   `cyrus-sasl-lib`. All 8 are now **approved** deviations; the three requested
>   on 11-21 were approved.
> - **Medium 44 → 50**, on a database two days newer. The 11-21 image was not
>   rescanned on this database, so the change is not attributed here.
> - **Trivy's one Low** is the on-disk `json` 2.9.1 (CVE-2026-54696), the residual
>   already recorded in `docs/compliance/sparc-findings.yml`; the loaded copy is
>   patched.
> - **bundle-audit** (ruby-advisory-db as of 2026-11-23): no vulnerabilities.
>   Against v1.17.10's lockfile it reports 7, all fixed here (`rack-protection`
>   3, `puma` 2, `net-ssh` 2).
> - **Register:** 13 active entries, none awaiting approval.

> **v1.17.11 rescan (2026-11-21).** Real rescan of the v1.17.11 release code's
> image (arm64, `a4aa8a47fb2e`, built from `854e2aad`), not an SBOM, with grype
> 0.114.0 (DB built 2026-11-21 06:20 UTC) and Trivy 0.74.0. The image #1387
> merged with (`55d6dffa342d`) was rescanned on the same database for
> comparison.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype, #1387 image (`55d6dffa342d`) | 0 | **8** | 44 | 37 |
> | Grype, v1.17.11 image | **0** | **8** | 44 | 37 |
> | Trivy 0.74.0, v1.17.11 image | 0 | 0 | 0 | 1 |
>
> - **Three new Highs, from the database, not the code.** The 2026-11-21
>   database added CVE-2026-107494 and CVE-2026-124709 (`openssl-libs`
>   1:3.5.9-1.el10_3, both in OpenSSL's QUIC stack) and CVE-2026-129483
>   (`cyrus-sasl-lib` 2.1.28-30.el10_2, the SRP server mechanism). The #1387
>   image, scanned on the same database, reports the same eight. All three are
>   not-fixed by Red Hat and not on CISA's KEV list (catalog of 2026-11-20).
>   They are registered as **deviation-requested** risk adjustments to LOW: the
>   image speaks no QUIC, and carries neither a SASL server nor the SRP plugin.
>   They need the owner's `/approve-deviation`; until then the grype gate is red.
> - **The other 5 Highs** are unchanged: `libpq` CVE-2026-116328 and four
>   `sqlite-libs`, all approved deviations.
> - **bundle-audit** (Ruby 3.4.13, ruby-advisory-db `74723cd`): no
>   vulnerabilities.
> - **Register:** 13 active entries (10 approved, 3 requested).

> **v1.17.10 rescan (2026-11-19).** Real rescan of the built `sparc:v1.17.10`
> image (arm64, `a19828d74a3c`, Ruby 3.4.13), not an SBOM, with grype 0.114.0
> (DB built 2026-11-19 18:41 UTC) and Trivy 0.74.0. v1.17.9's image was
> rescanned on the same database for comparison.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype, v1.17.9 image (`984b1e6acd6a`) | **3** | **8** | 38 | 31 |
> | Grype, v1.17.10 image | **0** | **5** | 37 | 31 |
> | Trivy 0.74.0, v1.17.10 image | 0 | 0 | 0 | 1 |
>
> - **Ruby 3.4.12 → 3.4.13 (#1380).** The 18:41 database added seven `ruby/ruby`
>   advisories against the interpreter (`/usr/local/bin/ruby`,
>   `libruby.so.3.4.12`), published that day after v1.17.9 shipped: three
>   Critical (GHSA-34m4-m9fh-gqp5, GHSA-3p8q-wmhx-vm2w, GHSA-7x2q-68qv-6p8x),
>   three High (GHSA-7whj-cfh7-xgm4, GHSA-87fm-7w84-j2px, GHSA-wpqw-5qxg-m68r)
>   and one Medium (GHSA-pvgc-g7gj-pv6h). All are fixed in 3.4.13, whose image
>   reports none. 3.4.13 ships the same default gems as 3.4.12.
> - **The 5 Highs** are unchanged from v1.17.9: `libpq` CVE-2026-116328 and four
>   `sqlite-libs`, all approved deviations.
> - **bundle-audit** (Ruby 3.4.13): no vulnerabilities.
> - **Register:** unchanged, 10 active entries. The Ruby advisories were never
>   registered: they are fixed in the release that first meets them.

> **v1.17.9 release rescan (2026-11-19).** Real rescan of the v1.17.9 release
> code's image (arm64, `984b1e6acd6a`, on the UBI 10.3 base
> `ubi10/ubi-minimal@sha256:45b15b88`), not an SBOM, with grype 0.114.0 (DB
> built 2026-11-19 06:23 UTC) and Trivy 0.74.0. The published image is
> `risksentinel/sparc:v1.17.9`
> (`sha256:faa1cca80a9da1f0505a9b1ae308fc16c01fdda78ec5c03102183405f1f2efca`,
> amd64 and arm64); amd64's scan is the release PR's grype-container job.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (arm64 image, DB built 2026-11-19) | **0** | **5** | 36 | 31 |
> | Trivy 0.74.0 (arm64 image) | 0 | 0 | 0 | 1 |
>
> 72 grype matches, 62 distinct ids. One is fixable: the Ruby-shipped on-disk
> `json` 2.9.1 (GHSA-x2f5-4prf-w687, Low), which Bundler shadows.
>
> - **krb5-libs 1.21.3-11.el10_3.2 on both architectures.** The UBI 10.3 base
>   of 2026-11-18 carries Red Hat's fix (RHSA-2026:99624), so the runtime
>   stage no longer updates krb5-libs from the repo; the build asserts that
>   version as a floor. The 14 krb5 Highs are retired from the register
>   (`verified_absent_on` 2026-11-19), and CI's amd64 scan reports none of them.
> - **No PostgreSQL client tools.** `postgresql` and `postgresql-private-libs`
>   are gone (the entrypoint checks readiness through libpq), and with them
>   37 PostgreSQL advisories with no upstream fix that grype reported on
>   2026-11-18. CVE-2026-116328 is still reported on `libpq`.
> - **The 5 Highs**, all not-fixed by Red Hat and all approved deviations:
>   - `sqlite-libs` 3.46.1-6.el10_2: CVE-2026-119373, -119374, -119379 and
>     -119586. Nothing in the image loads libsqlite3.
>   - CVE-2026-116328, a PostgreSQL server advisory reported on `libpq`. The
>     image holds no server.
> - **bundle-audit:** no vulnerabilities.
> - **Trivy:** its one Low is still Ruby's on-disk `json` 2.9.1.
> - **Register:** 10 active entries, 138 retired.

> **v1.17.9 rescan (2026-11-17).** Real rescan of the built `sparc:v1.17.9`
> image (arm64, `5e53edc6035a`, the consolidated release branch on the UBI 10.3
> base `ubi10/ubi-minimal@sha256:fb2f7f85`), not an SBOM, with grype 0.114.0
> (DB v6.1.10 built 2026-11-17 06:20 UTC) and Trivy 0.74.0 (DB updated
> 2026-11-17). amd64 was not built locally; its image scan is the release PR's
> grype-container job.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (arm64 image, DB built 2026-11-17) | **0** | **7** | 45 | 36 |
> | Trivy 0.74.0 (arm64 image, DB 2026-11-17) | 0 | 0 | 0 | 1 |
>
> 88 grype matches, 70 distinct ids. One is fixable: the Ruby-shipped on-disk
> `json` 2.9.1 (GHSA-x2f5-4prf-w687, Low), which Bundler shadows.
>
> - **Base: UBI 10.2 → 10.3** (published 2026-11-12, the newest `ubi-minimal`
>   on both architectures on 2026-11-17). `openssl-libs` 1:3.5.9-1.el10_3 is
>   Red Hat's fix for CVE-2026-75804 (RHSA-2026:98588), now retired.
>   `systemd-libs` (257-33.el10) and `openldap` (2.6.13-1.el10) move to newer
>   builds that grype still reports.
> - **krb5-libs differs by architecture.** Red Hat fixed the 14 krb5 Highs in
>   1.21.3-11.el10_3.2 (RHSA-2026:99624, 2026-11-12). The 10.3 base carries
>   1.21.3-11.el10 on both architectures. The runtime stage takes the newest
>   build each architecture's repo serves, with no version floor. The aarch64
>   repo serves the fix (since 2026-11-13), so arm64 ships it, and its scan
>   reports no krb5 High (one not-fixed Medium, CVE-2026-11850, remains).
>   The x86_64 repo still served 1.21.3-11.el10 on 2026-11-17 (revision
>   2026-11-12 13:20 UTC), so amd64 carries the 14 Highs. They are
>   registered with requested deviations and a 2026-11-24 review. The image
>   runs no KDC or kadmind, and has no Kerberos realm or credentials, so libpq
>   never starts a GSSAPI exchange. The next amd64 build after Red Hat syncs
>   the x86_64 repo takes the fix with no change.
> - **Go 1.26.10 → 1.26.11** for `hdf` clears GO-2026-6859 (stdlib).
> - **Gems:** `msgpack` 1.8.5 → 1.8.7 (GHSA-73v3-wf97-vpgj), `puma` 8.0.2 →
>   8.0.3 (seven advisories bundle-audit gained on 2026-11-13), and the November
>   patch-level updates (cbor, cose, et-orbi, fugit, io-console, irb, minitest,
>   pagy, prettyprint, rack-test, rbs, rdoc, solid_queue, webauthn).
>   bundle-audit (advisory-db `6c4efcd`): `main`'s lockfile reports 8
>   advisories (msgpack and 7 puma); this branch's reports none.
> - **The 7 arm64 Highs**, all not-fixed by Red Hat:
>   - `sqlite-libs` 3.46.1-6.el10_2: four, CVE-2026-119373 and -119586
>     (approved), -119374 and -119379 (requested). Nothing in the image loads
>     libsqlite3.
>   - CVE-2026-116328 in the PostgreSQL server, reported on `libpq`,
>     `postgresql` and `postgresql-private-libs`: requested. The image holds no
>     server.
> - **Trivy:** its one Low is still Ruby's on-disk `json` 2.9.1.
> - **Register:** 24 active entries. 17 deviations await `/approve-deviation`
>   on the release PR: 14 krb5, 2 sqlite and 1 libpq.


> **v1.17.8 rescan (2026-11-05).** Real rescan of the built `sparc:v1.17.8`
> image (arm64, `df41343ea694`, the release code with the November dependency
> updates), not an SBOM, with grype 0.114.0 (DB v6.1.10 built 2026-11-05 06:21
> UTC) and Trivy 0.74.0 (DB built 2026-11-05 07:00 UTC, downloaded fresh). The
> v1.17.7 image was rescanned with the same databases for the comparison.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB built 2026-11-05) | **0** | **2** | 50 | 34 |
> | Trivy 0.74.0 (image, DB built 2026-11-05) | 0 | 0 | 0 | 1 |
>
> Distinct CVEs (110 grype matches, 86 ids).
>
> - **Compared id by id:** v1.17.8 and v1.17.7 differ by no CVE id. The
>   dependency updates removed no finding and added none.
> - **One fewer Medium than the v1.17.7 block's 51:** today's database
>   rescores one advisory, and v1.17.7 shows the same 50 on it.
> - **The two Highs:** still the base image's `sqlite-libs` approved
>   deviations.
> - **Trivy:** its one Low is still Ruby's on-disk `json` 2.9.1.
>
> - **Gems taken:**
>   - the patch group: csv, resolv, zlib, uri, net-imap, faraday,
>     tzinfo-data, bootsnap;
>   - the minor group: the AWS SDK gems, oauth2 2.1.0 with its helpers, and
>     selenium-webdriver;
>   - activerecord-import 3.0.1 and roo 4.0.0.
>
>   bundle-audit (advisory db of 2026-11-04) reports no vulnerabilities.
> - **Register:** unchanged, 9 entries, none `RELEASE-BLOCKING`. The earliest
>   review dates, 2026-11-15 and 2026-11-16, fall within the next 11 days.

> **v1.17.7 rescan (2026-11-04).** Real rescan of the built `sparc:v1.17.7`
> image (arm64, `8771a4ae1fd6`, the release code with Rails 8.1.4.1), not an
> SBOM, with grype 0.114.0 (DB v6.1.10 built 2026-11-04) and Trivy 0.74.0 (DB
> built 2026-11-04 13:16 UTC, downloaded fresh for this scan). This
> is the first refresh since v1.17.4: v1.17.5 and v1.17.6 shipped without one.
> Their images (`95b0fcd49bdd`, `833116c7e8aa`) were rescanned with the same
> database for the comparison below.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB v6.1.10 built 2026-11-04) | **0** | **2** | 51 | 34 |
> | Trivy 0.74.0 (image, DB built 2026-11-04 13:16 UTC) | 0 | 0 | 0 | 1 |
>
> Distinct CVEs (111 grype matches, 87 ids).
>
> - **Compared id by id:** v1.17.7 and v1.17.6 differ by no CVE id.
> - **v1.17.5 → v1.17.6:** the one difference is the Critical CVE-2026-97229 in
>   Ruby's regular-expression engine, removed by Ruby 3.4.12 (#1333).
> - **Against v1.17.4's 78:** the earlier audit used the 2026-10-26 database
>   and its image is not at hand, so the rise to 87 cannot be split between
>   image changes and newer advisory data. It is not attributed here.
> - **Trivy:** its one Low is still Ruby's on-disk `json` 2.9.1 (CVE-2026-54696;
>   the app loads 3.1.0).
>
> - **The two Highs:** CVE-2026-119373 and CVE-2026-119586 in the base image's
>   `sqlite-libs` 3.46.1, no upstream fix. Nothing in the image loads SQLite
>   and the sqlite3 shell is not installed. Both are recorded as approved
>   deviations (v1.17.6, #1309) and listed in the register.
> - **Gems taken: Rails 8.1.4 → 8.1.4.1 (#1344).** bundle-audit
>   (ruby-advisory-db of 2026-11-04) reported 21 advisories against the Rails
>   8.1.4 gems:
>   - activestorage: 1 Critical (GHSA-f3w6-w445-fwh9), 1 High (GHSA-v924-7rp8-4mxh)
>     and 5 Medium/Low;
>   - actionpack: 2 High (GHSA-2gff-2mmg-m73p, GHSA-wm3x-v3qw-4jh3) and 5
>     Medium/Low;
>   - activesupport: 1 High (GHSA-8474-xrp6-wh69) and 1 Medium;
>   - actionview: 4 Medium;
>   - actionmailbox: 1 Low.
>
>   8.1.4.1 fixes all 21, and bundle-audit is clean. Neither image scanner's
>   data carries them yet: grype and Trivy, each on its newest database, report
>   nothing for the Rails gems on the v1.17.6 image either. So the image scans
>   neither found them there nor prove them gone here. bundle-audit is the
>   evidence.
> - **v1.17.6's gem fixes,** recorded here because that release had no audit:
>   rack 3.2.8 (a High), loofah 2.25.3, nokogiri 1.19.7 and
>   rails-html-sanitizer 1.7.2.
> - **Register:** 9 entries (7 deferred, 2 false_positive), none
>   `RELEASE-BLOCKING`. Every `next_review_date` is in the future; the
>   earliest are 2026-11-15 and 2026-11-16. The false_positive entries carry
>   the 365-day window. `.trivyignore` holds no active entry.

> **1.18.0-rf rescan (2026-11-02).** Real rescan of the built `sparc:v1.18.0-rf`
> image (arm64, `6f08801a580e`, built from `0af76ff8`, the release code with
> the gem fixes below), not an SBOM, with grype 0.114.0 (DB v6.1.10 built
> 2026-11-02, the newest published) and Trivy 0.74.0. Same UBI 10 base as
> v1.17.4.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB v6.1.10 built 2026-11-02) | **0** | **2** | 51 | 34 |
> | Trivy 0.74.0 (image, vuln scanner) | 0 | 0 | 0 | 1 |
>
> Distinct CVEs (111 grype matches). 87 ids, against v1.17.4's 78: the nine
> new ones are all in the base image's RPMs. The same scan of the published
> `sparc:v1.17.5` image (arm64, `95b0fcd49bdd`) on the same database finds the
> same 87 ids, so they are newly published against packages already shipping,
> not brought in by this release. Trivy's one Low is still Ruby's on-disk
> `json` 2.9.1 (the app loads 3.1.0).
>
> - **Gems taken (bundle update --conservative, nothing else moved):**
>   rack 3.2.7 → 3.2.8, loofah 2.25.2 → 2.25.3, nokogiri 1.19.4 → 1.19.7,
>   rails-html-sanitizer 1.7.1 → 1.7.2, and addressable 2.9.0 → 2.9.2
>   (test-only, through capybara; not in the image). Before them, Trivy
>   reported 1 High, 8 Medium and 3 Low against those four gems in the image,
>   and bundle-audit (ruby-advisory-db of 2026-11-02) reported them plus
>   addressable's seven. After: bundle-audit reports no vulnerabilities and
>   Trivy only the `json` Low. grype's advisory data carried none of them, so
>   its image scan neither found them before nor proves them gone.
> - **New Highs, not fixed upstream:** `sqlite-libs` 3.46.1-6.el10_2,
>   CVE-2026-119373 and CVE-2026-119586 (grype, Red Hat el10 data, fix state
>   not-fixed). Also present in v1.17.5. Nothing in the image loads
>   libsqlite3 (none of 352 ELF files links it) and the sqlite3 shell is not
>   installed. Added to the register as `risk_adjustment` deviations in
>   `deviation-requested`, which keeps the gate red until the owner approves
>   them (`/approve-deviation`).
> - **Register:** 9 entries (the two above added); no `RELEASE-BLOCKING`
>   finding.

> **v1.17.4 rescan (2026-10-27).** Real rescan of the built `sparc:v1.17.4`
> image (arm64, `5807623677f0`, the release code with net-ssh 7.3.8), not an
> SBOM, with grype 0.114.0 (DB v6.1.10 built 2026-10-26, the newest published)
> and Trivy 0.74.0. Same UBI 10 base as v1.17.3. An earlier version of this
> block described the image before the net-ssh bump and said no gem changed;
> the counts below are from the image that shipped.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB v6.1.10 built 2026-10-26) | **0** | **0** | 45 | 33 |
> | Trivy 0.74.0 (image, vuln scanner) | 0 | 0 | 0 | 1 |
>
> Distinct CVEs (96 grype matches). The same 78 CVE ids as v1.17.3, compared
> id by id: none new, none gone. Trivy's one Low is still Ruby's on-disk
> `json` 2.9.1 (the app loads 3.1.0).
>
> - **Gem taken: net-ssh 7.3.2 → 7.3.8.** bundle-audit (ruby-advisory-db of
>   2026-10-27) reported seven advisories against 7.3.2, which kamal brings in
>   and the image installs (SPARC never loads it): GHSA-vxj5-fg65-x765 and
>   GHSA-qpg5-fx6p-8cq3 (High), GHSA-3x7f-q7wf-fp73, GHSA-ggxh-cfwq-5xqc,
>   GHSA-pfqh-p9vh-wx4p, GHSA-r75w-7fhp-84w8, GHSA-rpq3-v334-f5pm. 7.3.8 fixes
>   all seven; bundle-audit is clean. grype's advisory data does not carry them
>   yet: it reports nothing for net-ssh on the v1.17.3 image either, so the
>   image scan neither found them there nor proves them gone here.
> - **Register:** unchanged. 7 entries; no `RELEASE-BLOCKING` finding.

> **v1.17.3 rescan (2026-10-26).** Real rescan of the built `sparc:v1.17.3`
> image (arm64, `86d52fdf5702`), not an SBOM, with grype 0.114.0 (DB v6.1.10
> built 2026-10-26) and Trivy 0.74.0. Same UBI 10 base as v1.17.2.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB v6.1.10 built 2026-10-26) | **0** | **0** | 45 | 33 |
> | Trivy 0.74.0 (image, vuln scanner) | 0 | 0 | 0 | 1 |
>
> Distinct CVEs (96 grype matches). Identical to v1.17.2 at every severity,
> on a database a day newer: none new, none gone. Trivy's one Low is still
> Ruby's on-disk `json` 2.9.1 (the app loads 3.1.0).
>
> - **Gems taken:** omniauth 2.1.4 → 2.3.1, webauthn 3.4.3 → 3.5.0,
>   aws-sdk-s3 1.235.0, aws-sdk-rds 1.327.0, aws-sdk-secretsmanager 1.139.0,
>   with hashie 5.2.0 and tpm-key_attestation 0.14.2. bundle-audit: no
>   vulnerabilities (ruby-advisory-db 2026-10-23).
> - **omniauth GHSA-m27g-v28p-f9fx** (forged host in OAuth callback URLs,
>   CVE-2026-63183) is fixed in 2.2.0, but only for an app that names its own
>   host. SPARC now builds GitHub and GitLab callbacks from `SPARC_APP_URL`
>   (`SparcConfig.oauth_full_host`). The advisory is in neither GitHub's
>   global database nor ruby-advisory-db yet, so no scanner reported 2.1.4.
> - **Register:** unchanged. 7 entries; no `RELEASE-BLOCKING` finding; the
>   freshness gate is green.

> **v1.17.2 rescan (2026-10-25).** Real rescan of the built `sparc:v1.17.2`
> image (arm64, `3933ac3b626f`), not an SBOM, with grype 0.114.0 (DB v6.1.10
> built 2026-10-25) and Trivy 0.74.0. The image is built from the release
> code; the commits after it change only CI workflows.
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB v6.1.10 built 2026-10-25) | **0** | **0** | 45 | 33 |
> | Trivy 0.74.0 (image, vuln scanner) | 0 | 0 | 0 | 1 |
>
> Distinct CVEs (96 grype matches across 24 packages). Against v1.17.1: the
> one High is gone, 7 fewer Medium, 1 more Low.
>
> - **Taken in this release:** UBI 10 digest 552f8cc1 → ab67cd02, carrying
>   `ca-certificates` 2026.2.92 (Red Hat's fix for the distrusted eMudhra
>   roots, CVE-2026-114406, now retired with `verified_absent_on`) and glibc
>   -145.
> - **No longer High:** Red Hat's el10 data, the authoritative source for the
>   base (`docs/compliance/severity-source-policy.md`), now rates gnutls
>   CVE-2026-88647 and openssl-libs CVE-2026-75804 **Medium**. Both are still
>   reported and still `not-fixed`; their register entries, deviations and
>   review dates are unchanged.
> - **Every grype finding is `not-fixed` upstream except one:** the
>   Ruby-shipped on-disk `json` 2.9.1 (CVE-2026-54696 / GHSA-x2f5-4prf-w687,
>   Low), which is also Trivy's one finding. The app loads json 3.1.0, measured
>   in the image.
> - **Register:** 7 entries, all re-verified. The five image findings are
>   still reported, at the versions recorded. The two CodeQL dispositions are
>   not image findings. No `RELEASE-BLOCKING` finding. The freshness gate is
>   green, and the 122 retired entries all carry `verified_absent_on` and
>   `verified_by`.
> - **bundle-audit:** no vulnerabilities (ruby-advisory-db 2026-10-23), with
>   or without the ignore list. The five `mcp` suppressions are retired:
>   `mcp` left `Gemfile.lock` in v1.17.0 (#1210), so they suppressed nothing.
> - **License dispositions:** 72 reviews, due 2026-08-16, were overdue. The
>   freshness gate does not read `license-dispositions.yml`. The owner
>   extended them to 2026-11-24.

> **v1.17.1 rescan (2026-10-16).** Real rescan of the built `sparc:v1.17.1`
> image (arm64), not an SBOM, with grype 0.114.0 (DB v6.1.10 built 2026-10-16)
> and Trivy 0.74.0.
>
> **Before the fixes**, the same database reported **3 Critical and 25 High**
> on both v1.17.0 and the first v1.17.1 build (identical apart from one openssl
> CVE). None came from the release's code; the advisory data had moved:
>
> - **Go stdlib in `/usr/local/bin/hdf`** (built with go1.26.6): 3 Critical,
>   21 High (e.g. CVE-2026-78663, GO-2026-6604, GO-2026-6612), fixed in
>   go1.26.9; plus **golang.org/x/text** GO-2026-6629 (High), fixed in v0.41.0.
> - **pcre2** CVE-2026-86145, -89161, -103111: now fixed by Red Hat in
>   10.44-1.5.el10_2.
> - **gnutls** CVE-2026-88647 (High): `not-fixed`.
>
> **Taken in this release:** UBI 10 digest a9f9316e → 552f8cc1 (pcre2
> 10.44-1.5.el10_2, gnutls -5, glibc -142, openssl-libs -2); the hdf build
> stage on golang 1.26.9; hdf-libs 3.7.0 → 3.7.2, whose Go workspace resolves
> x/text to v0.42.0 (the binary is asserted at or above a v0.41.0 floor).
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB v6.1.10 built 2026-10-16) | **0** | **1** | 52 | 32 |
> | Trivy 0.74.0 (image, vuln scanner) | 0 | 0 | 0 | 1 |
>
> Distinct CVEs. 42 findings cleared; none new. The one High is the gnutls CVE,
> `deferred` with a `risk_adjustment` deviation awaiting the owner's approval:
> measured on the image, no installed package requires gnutls (the runtime
> strip removed its consumers), no executable or shared library links
> libgnutls, and every TLS connection the app makes uses OpenSSL. Not in CISA
> KEV (catalog 2026.10.16). Register effect: the three pcre2 entries and
> openssl-libs CVE-2026-84782 (cleared by openssl-libs -2) retired to
> `sparc-findings.retired.yml` with `verified_absent_on: 2026-10-16`;
> CVE-2026-75804 (openssl-libs, QUIC) is still reported and stays.

> **UBI 10 rebase (#1200, 2026-09-29):** the production image moved to Red Hat
> **UBI 10 minimal** (RHEL 10.2), with a runtime strip that removes the package
> manager, rpm itself, glib2 and the util-linux libraries (nothing at runtime
> loads them; the rpm DATABASE stays, and both scanners enumerate every package
> recorded in it — 85 packages, 85 from grype, 85 from Trivy, none missing; the
> database's other 3 rows are `gpg-pubkey` entries). Real rescan of the built
> image, not an SBOM:
>
> | Scanner | Critical | High | Medium | Low |
> |---|---|---|---|---|
> | Grype 0.114.0 (image, DB v6.1.9 built 2026-09-29) | **0** | **2** | 44 | 32 |
> | Trivy 0.74.0 (image, `--severity CRITICAL,HIGH,MEDIUM`) | 0 | 0 | 0 | — |
>
> Distinct CVEs, not package matches. **The two scanners disagree completely
> on el10, and Trivy is the one that is wrong.** Grype reads Red Hat's own el10
> advisory data (`redhat:distro:redhat:10`); Trivy reports zero at every
> severity on RHEL 10.2, in CI (0.69.3) and locally (0.74.0), including on an
> unstripped image carrying HIGHs grype attributes to Red Hat's data. So the
> grype-container gate is now LIVE at HIGH (`thresholds/grype-container.yml`)
> and register dispositions reach it as `Grype/<id>`; Trivy stays gated but
> cannot see this base.
>
> The two HIGHs are **pcre2** CVE-2026-86145 and CVE-2026-89161 (10.44-1.el10.3,
> `not-fixed` upstream), both `deferred` with an approved `risk_adjustment`
> deviation whose mitigating factors re-measure true on el10 (Ruby uses Onigmo,
> not pcre2; libselinux is the only package requiring it). Every Medium and Low
> is `not-fixed` upstream except one: the Ruby-shipped on-disk `json` copy
> (GHSA-x2f5-4prf-w687, LOW), which Bundler shadows with a patched version.
>
> **Added 2026-09-30, after the grype gate went live in CI:** two more HIGH,
> both **openssl-libs 3.5.8, not-fixed** in Red Hat's el10 **and** el9 data
> (so v1.16.3 carries them too): CVE-2026-75804 (QUIC flow control) and
> CVE-2026-84782 (DTLS retransmission). They arrived in grype's DB built
> 2026-09-30, a day after the rescan above. Both are `deferred` with a
> `risk_adjustment` deviation awaiting the owner's approval. Measured: Ruby's
> OpenSSL exposes no QUIC or DTLS API, Puma never calls its DTLS client engine,
> and every TLS connection the app makes is TLS over TCP. Neither is in CISA KEV
> (catalog 2026.09.29).
>
> **Added 2026-10-01, rescan of the final image** (`sparc:v1.17.0`, grype
> 0.114.0, DB v6.1.9 built 2026-10-01): 0 Critical, **5 High**, 54 Medium,
> 35 Low distinct CVEs. One High is new: **pcre2 CVE-2026-103111** (JIT
> out-of-bounds write on an attacker-controlled pattern; 10.44-1.el10.3,
> `not-fixed` in Red Hat's el10 data), on the same packages as the two pcre2
> entries above. It is `deferred` with a `risk_adjustment` deviation awaiting
> the owner's approval. Measured on the image: Ruby and libruby do not link
> pcre2; the only direct users of `libpcre2-8` are libselinux and grep; the
> image ships no SELinux file-context policy for libselinux to compile; and no
> application code runs grep. Not in CISA KEV (catalog 2026.09.30). The other
> four High are the two pcre2 and two openssl-libs entries already recorded.
>
> **Removed (#1204):** the precompiled `pg` gem bundled its own libpq with
> **OpenSSL 3.6.0** built in, and that is what the app's database connections
> loaded, invisible to every scanner (by CPE: 5 critical / 26 high, all fixed
> upstream). `pg` is now built from source: measured in the image,
> `require "pg"` maps `/usr/lib64/libpq.so.5.16`, `libssl.so.3.5.8` and
> `libcrypto.so.3.5.8` (Red Hat's), and no `libpq-ruby-pg` exists. The build
> fails if one returns (proven with the precompiled gem).
>
> **Still bundled, recorded for an owner decision:** `nokogiri` 1.19.4 vendors
> libxml2 2.13.9 and libxslt 1.1.43 (`source=packaged`, statically linked, 6
> libxml2 patches). By CPE, libxml2 matches 17 (10 high) and libxslt 3 (2 high),
> though nokogiri's patches may cover some. Scanners see only the gem. Every
> other native gem (`openssl`, `puma`, `zlib`) links the system libraries.
>
> Register effect: of the 33 entries carried against the UBI9 base, **28
> retired** to `sparc-findings.retired.yml` with the package evidence from the
> image's rpm database (gnupg2 absent; PostgreSQL client 13 → 16; libxml2
> 2.9 → 2.12; util-linux libraries stripped; …) and **5 remain** (systemd-libs,
> openldap, sqlite-libs, pcre2 ×2), re-verified present and still not-fixed.
> `sparc-findings.yml` now holds 7 entries (those 5 plus the two CodeQL rule
> dispositions). Full measurement: #1189 (spike) and #1200.

> **v1.12.0 base-image migration (#742):** the production image moved from
> Debian `ruby:3.4.4-slim` to Red Hat **UBI9 minimal**. This retired the entire
> Debian perl/glibc/libgnutls CVE-disposition treadmill: the full UBI9 app image
> scans **0 Critical** (Debian base was 15). The 26 Debian OS entries were pruned
> from `docs/compliance/sparc-findings.yml` (91 findings remain), with the prior
> Debian set preserved for rollback as `sparc-findings.debian.yml`. Residual UBI9
> Highs (gnutls/curl/libpq/glib2/libacl — Red Hat-backported; erb/net-imap
> default-gem shadows) are non-gating (`--fail-on critical`). See
> `docs/dev/ubi9_migration_findings.md` for the scan comparison + A/B evidence.

> **v1.15.4 rescan (2026-08-04):** re-scanned the **actual v1.15.4 production
> image** with Grype and Trivy — a real rescan, not a date bump. Results:
>
> | Scanner | Critical | High | Medium |
> |---|---|---|---|
> | Grype (image) | **0** | 21 | 118 |
> | Trivy (image) | 8 | 70 | 169 |
>
> **Those numbers were the *before*.** The six Highs with fixes available
> upstream turned out to be already carried by the current UBI9 base, so the
> digest pin was bumped 9.7 → 9.8 in this same release rather than deferred:
>
> | | Critical | High | Medium | Low | Total |
> |---|---|---|---|---|---|
> | UBI 9.7 (as found) | 0 | 21 | 118 | 68 | 207 |
> | **UBI 9.8 (shipped)** | **0** | **15** | **82** | **58** | **155** |
>
> All six resolved — CVE-2026-33845, -33846, -42009, -42010 (gnutls
> 3.8.3-10.el9_7 → 3.8.10-4.el9_8), CVE-2026-54369 (libacl 2.3.1-4.el9 →
> 2.4.0-1.el9_8), CVE-2026-58016 (glib2 2.68.4-18.el9_7.2 → 2.68.4-19.el9_8.2)
> — with **zero new findings introduced**, and 52 fewer findings overall.
> curl/libcurl also moved 7.76.1-35.el9_7.3 → 7.76.1-40.el9, which does not
> clear its six CVEs (still `not-fixed`) but is the current build.
>
> **The 8 Trivy CRITICALs are all Ruby gemspecs that are not present in the
> shipped image.** Verified by running the image rather than trusting either
> scanner: `activestorage-8.1.2`, `concurrent-ruby-1.3.6`, `net-imap-0.6.3` and
> `rack-session-2.1.1` have neither a gemspec nor a gem directory in the merged
> filesystem (`spec=NO lib=NO`), and `bundle list` activates the **patched**
> versions — activestorage 8.1.3.1, concurrent-ruby 1.3.8, net-imap 0.6.6,
> rack-session 2.1.2, zlib 3.2.3, every one at or above its fix floor. Trivy is
> reporting specifications that existed in an intermediate build layer and were
> removed later in the build. Grype's image scan reports none of them, which is
> the correct answer. **Do not disposition these as accepted risk — they are not
> in the artifact.** If they persist across releases, the fix is build-layer
> hygiene, not a suppression.
>
> **The Highs at the time of the scan (21)**, by fix availability — this is what
> makes them actionable or not, and what drove the base bump above:
>
> - **8 curl / libcurl-minimal** (CVE-2026-11352, -11586, -8286, -8925, -8927,
>   -9547) — `fix=not-fixed`, awaiting a Red Hat backport. Nothing to do.
> - **2 postgresql / postgresql-private-libs** (CVE-2026-6479) — `not-fixed`.
> - **6 with fixes available upstream** — gnutls (CVE-2026-33845, -33846,
>   -42009, -42010), libacl (CVE-2026-54369), glib2 (CVE-2026-58016).
>   **Taken in this release** via the 9.7 → 9.8 digest bump. The base already
>   shipped every fixed package, so a deliberate digest bump was sufficient — no
>   `microdnf update`, which would have traded reproducibility for the same
>   result.
> - **1 erb 4.0.4** (GHSA-q339-8rmv-2mhv) — a Ruby **default-gem shadow** at
>   `specifications/default/erb-4.0.4.gemspec`. The bundle resolves erb **6.0.6**
>   at runtime. Retained deliberately: `bin/prune-shadowed-gems.rb` removes
>   *bundled* gems but never *default* ones, because deleting the gemspec while
>   the stdlib code remains would hide the package from scanners rather than
>   harden the image. Same basis for zlib 3.2.1.
>
> **Gate status:** Grype `--fail-on critical` passes on 0 Critical. The
> Critical→High ramp remains a calibration decision, not a suppression: on the
> shipped 9.8 image, raising it to HIGH would gate on **14 CVEs with no
> available fix** (curl/libcurl ×12, postgresql ×2) plus the erb default-gem
> shadow. Every remaining High is now either unfixable upstream or structurally
> a shadow — there is no longer a fixable High being carried.

> **v1.12.2 reconciliation (2026-07-20, #770):** re-scanned the **UBI9** image
> (Trivy + Grype) and reconciled every overdue disposition against the live
> results — the first review to actually verify against the prod image rather
> than bump dates. Findings: **11 `sparc-findings.yml` entries labeled
> `remediated` were still present in the scan.** Re-triaged: 5 → **accepted**
> (curl-minimal/gnupg2, no upstream fix, mitigating controls); 4 Go-stdlib +
> 1 libtasn1 → **deferred** (fixes exist upstream — the 4 Go CVEs are in the
> hdf-cli binary and are hdf-libs-owned, tracked in **#776**; libtasn1 lands on
> the next UBI9 base refresh); 1 → **false positive** (oauth2 — runtime gem is
> 2.0.25/patched, an orphaned `oauth2-2.0.18.gemspec` from a cached build layer
> trips the scanner; add `bundle clean --force` to the image build). The other
> 20 overdue entries were confirmed accurate (remediated-gone / structural FP)
> and re-dated. **9 Debian-era `.trivyignore` entries removed** as obsolete on
> UBI9 (see Trivy container section). Grype gate remains `--fail-on critical`.

This document consolidates the state of every static-analysis and dependency-scanner suppression across SPARC's CI matrix. Goal: a pen-tester or operator asking "what's hiding behind the green CI badge?" gets a single readable answer.

For each scanner: what it covers, what threshold it gates on, what's suppressed (with rationale), and the source-of-truth file. `.trivyignore` remains the canonical source of truth for Trivy CVE suppressions — this document is the human-readable summary; do not duplicate detailed CVE rationale here.

## Summary

| Scanner | App-code suppressions | Configured threshold | Source of truth |
|---|---|---|---|
| Brakeman | 5 (documented false positives) | any un-ignored finding fails | `config/brakeman.ignore` |
| CodeQL | 0 | default rule set | (no `.github/codeql/codeql-config.yml`) |
| Rubocop | 0 (style-only via `rubocop-rails-omakase`) | `cops_to_omit` from omakase | `.rubocop.yml` |
| Bundler-audit / dependency-audit | 0 (5 `mcp` entries retired 2026-10-25) | any vulnerable gem fails | `Gemfile.lock` + `.bundler-audit.yml` |
| Secrets scan | 0 | any secret fails | (no ignore file present) |
| Trivy filesystem | 0 (DS-0002 retired 2026-10-20) | CRITICAL + HIGH + MEDIUM | `.trivyignore` |
| Trivy container | 0 CVEs in `.trivyignore` (9 Debian-era entries removed as obsolete on UBI9, v1.12.2); container CVE dispositions tracked in `sparc-findings.yml` | CRITICAL + HIGH | `.trivyignore` + `docs/compliance/sparc-findings.yml` |
| Grype SBOM | 0 explicit per-CVE suppressions; **threshold ramp** = CRITICAL only | CRITICAL (ramp; intent is HIGH after baseline triage) | `.github/workflows/security.yml` (`GRYPE_FAIL_ON`) |

**Net state:** SPARC's app code carries 5 Brakeman suppressions, each recorded in `config/brakeman.ignore` with a written rationale. Every other scanner has zero app-code suppressions; the rest live at the container / OS / dependency layer, are documented with rationale, and have a stated review cadence. The Grype threshold is a deliberate calibration choice (ramp from CRITICAL → HIGH) flagged for follow-up, not a suppression.

> **Corrected 2026-08-08 (v1.15.5).** This section previously claimed "zero scanner suppressions" and that no Brakeman ignore file existed. Both were wrong: 4 entries were already present in `config/brakeman.ignore`. The document understated the app-code suppression count for as long as those entries have existed, which is precisely the question this audit is supposed to answer honestly.

## Per-scanner detail

### Brakeman (Rails security static analysis)

- **Covers:** XSS, SQLi, command injection, mass assignment, unsafe deserialization, weak crypto in Rails app code (`app/`, `lib/`, `config/`).
- **Suppressions:** 5, all in `config/brakeman.ignore`, each with a `note` giving its
  rationale. No inline `# brakeman:ignore` directives in `app/` or `lib/`. (This read 7 until
  2026-10-25; the API copies of the attestation and boundary-membership entries were removed in
  #1066.)
  - **1 × Mass Assignment (attestations)** — `:attester_user_id` and `:role` cannot escalate the
    caller: the model validates the named attester against the boundary roster (#947).
  - **2 × Mass Assignment (service accounts)** — `:admin` is permitted BY DESIGN on the admin-only
    service-account screens.
  - **1 × Mass Assignment (boundary memberships, added v1.15.5)** — `:role` is permitted so the
    model validates it in one place against the configured vocabulary (#875), and escalation is
    prevented by AUTHORIZATION rather than by the permit list. Note that the web path had NO such
    authorization until v1.15.5; see the boundary-roster fix in that release.
  - **1 × File Access (help images, added v1.15.5)** — `UserGuideLibrary.image_path` is a whitelist
    lookup against the images that ship, each realpath-checked; user input is compared, never used
    to build a path. Brakeman cannot see through the service call.
- **Threshold:** every Brakeman warning fails the `brakeman_scan` CI job. The job currently passes on all recent PRs (#509, #510, #511, #513, #514, #515) without any suppressions added.
- **If a finding surfaces in the future:** prefer fixing the code over adding `# brakeman:ignore`. If suppression is unavoidable, document the rationale inline AND append an entry to this doc.

### CodeQL (semantic code analysis)

- **Covers:** Ruby-language-aware taint analysis, control-flow vulnerabilities (path traversal, deserialization sinks, regex DoS, etc.).
- **Suppressions:** none. No `.github/codeql/codeql-config.yml` file; uses the default CodeQL Ruby rule set.
- **Threshold:** every CodeQL alert above the default severity fails the `codeql_scan` CI job. Passes on all recent PRs.
- **If a finding surfaces in the future:** same posture as Brakeman — fix first, suppress with rationale + doc entry if truly unavoidable.

### Rubocop (style + lint)

- **Covers:** Ruby style, layout, lint (security-relevant rules are part of the rule set: `Security/Open`, `Security/Eval`, `Security/JSONLoad`, etc.).
- **Configuration:** `.rubocop.yml` inherits `rubocop-rails-omakase` (the Rails-team-sanctioned omakase rule set) with no project-specific overrides or Excludes.
- **Suppressions:** none custom. Whatever rubocop-rails-omakase disables by default is the only "suppression" — that's intentional Rails-team curation, not a SPARC-specific exception.
- **If a Security/* cop is intentionally violated:** add inline `# rubocop:disable Security/X — reason` with a sentence of rationale. Update this doc.

### Bundler-audit / dependency-audit

- **Covers:** known CVEs in declared gem dependencies (queries `ruby-advisory-db`).
- **Suppressions: none.** `.bundler-audit.yml` (auto-loaded by bundler-audit, so CI's `bundle-audit check` honors it) has an empty ignore list.
- **Current state (2026-10-25, v1.17.2):** `bundle-audit check` against ruby-advisory-db of 2026-10-23 returns "No vulnerabilities found", with and without the ignore config.
- **`mcp` — RETIRED 2026-10-25.** `mcp` left `Gemfile.lock` in v1.17.0 (#1210), so the five entries below suppressed nothing and were removed rather than re-dated. History, as accepted from 2026-07-20: `mcp` is a **transitive, development/CI-only** dependency (`rubocop 1.85+ → mcp ~> 0.6`, pulled via `gem "rubocop-rails-omakase", require: false`). It is never loaded in the production image or at runtime. All 5 advisories (`GHSA-52jp-gj8w-j6xh`, `GHSA-5p9g-j988-pcwv`, `GHSA-7683-3w9x-ch42`, `GHSA-h669-8m4g-r2hc`, `GHSA-rjr6-rcgv-9m7m`) are in the MCP **server** StreamableHTTPTransport / SSE path — SPARC runs no MCP server and never instantiates that transport, so the vulnerable code is unreachable. All are fixed in `>= 0.23.0`, but rubocop constrains `~> 0.6`; the finding clears when rubocop's own dependency advances (tracked, not forced). Re-review each release.
- **Resolved since last audit:** `rails-html-sanitizer` 1.7.0 → **1.7.1** (GHSA-cj75-f6xr-r4g7, XSS) via the #767 dependency bump — a real advisory on a gem SPARC uses for HTML sanitization, now cleared.
- **If a CVE shows up later:** preferred response is `bundle update <gem>` to clear it (as done for rails-html-sanitizer). If the upstream patch isn't reachable, document it here with classification (DISPUTED / MITIGATED / FALSE POSITIVE / ACCEPTED RISK) and add a rationale'd `.bundler-audit.yml` entry with a review date.

### Secrets scan

- **Covers:** committed secrets (API keys, passwords, tokens, PEM blocks) in the repo.
- **Suppressions:** none. No ignore file.
- **Threshold:** any finding fails CI. Passes on all recent PRs.

### Trivy filesystem (`trivy fs`)

- **Covers:** vulnerabilities in any package or config detectable from the source tree (gems, npm if present, Dockerfile lints, etc.) plus secrets and misconfigurations.
- **Threshold:** scans CRITICAL + HIGH + **MEDIUM** — strictest tier of the Trivy jobs.
- **Suppressions: none.** DS-0002 ("image runs as root", raised against `tests/api/Dockerfile`) was suppressed as a false positive for production from 2026-05-06. It was retired on 2026-10-20: that image now runs as `USER 1000:1000`, and trivy 0.74.0 finds DS-0002 in no tracked Dockerfile.

### Trivy container (`trivy image`)

- **Covers:** vulnerabilities in OS packages baked into the production container image (**Red Hat UBI9 minimal** base since #742 / v1.12.0).
- **Threshold:** CRITICAL + HIGH.
- **`.trivyignore` container-CVE suppressions: 0** as of v1.12.2. The 9 prior entries (`CVE-2019-1010022`, `CVE-2011-3389`, `CVE-2005-2541`, `CVE-2025-24294`, `CVE-2025-61594`, `CVE-2025-7458`, `CVE-2023-45853`, `CVE-2026-0861`, `CVE-2023-2953`) were **Debian-era** suppressions carried over from the `ruby:3.4.4-slim` base. Re-scanning the UBI9 image (v1.12.2 review, 2026-07-20) confirmed **none of them appear** — the packages/CVEs don't exist on UBI9 — so they were removed as obsolete (recoverable from git history if a Debian rollback via `Dockerfile_debian` is ever needed, in parity with `sparc-findings.debian.yml`).
- **Container CVE dispositions now live in `docs/compliance/sparc-findings.yml`** (the Grype/Trivy disposition source of truth), reconciled against the UBI9 image in the same v1.12.2 review.

### Grype SBOM scan

- **Covers:** vulnerabilities found by Anchore Grype against the production image's SBOM (Trivy and Grype use different vuln DBs; running both catches different findings).
- **Threshold:** `GRYPE_FAIL_ON=critical` — currently only CRITICAL findings fail the build.
- **Per-CVE suppressions:** none (no `.grype/config.yaml`).
- **Calibration note:** the workflow comment explicitly flags the threshold as a "ramp — start at critical only so the first PR's findings don't block merge. Bump to high once baseline is triaged." This is documented but not yet acted on. **Follow-up item**: triage the Grype HIGH-severity baseline and tighten `GRYPE_FAIL_ON=high` once cleared. Track separately if it warrants its own issue.

## Re-evaluation cadence

- **Every major SPARC release** (e.g., v1.7.0, v1.8.0): re-run this audit. Verify each `.trivyignore` entry's `# Reviewed:` date is within 90 days; if older, re-check upstream advisory state and either bump the review date or clear the entry.
- **Every new suppression**: must include classification + rationale + reference + review date inline in the suppression file AND a row appended to this doc in the same PR.
- **Pen-test prep**: this doc is the canonical handoff. The pen-tester gets a copy; their report can reference specific entries to ask "is this still accepted?" rather than re-deriving the rationale.

## Ownership

- Adding / clearing suppressions: any maintainer; PR must touch both the suppression file and this doc, and request review from at least one other maintainer.
- Re-evaluation cadence (every major release): release champion includes "review SCANNER_FINDINGS_AUDIT.md dates" as a release-checklist item.

## Cross-references

- `.trivyignore` — canonical source for Trivy CVE suppressions
- `.github/workflows/security.yml` — scanner job definitions + thresholds (`GRYPE_FAIL_ON`, Trivy `--severity` flags, etc.)
- `docs/PRODUCTION_SECURITY.md` (#524, in progress) — operator-facing hardening guide; will cross-reference this audit
- `docs/compliance/nist-sp800-53-rev5-mapping.md` — NIST 800-53 control coverage (RA-5 Vulnerability Monitoring & Scanning satisfied here)
- `risk-sentinel/container-build-sign` issue #13 — base-image CVE clearance + hardened-runtime variants (the OS-layer side; this doc handles app-layer + dep-layer)
