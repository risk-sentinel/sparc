# Changelog

All notable changes to SPARC are documented here. Versions follow semantic versioning. Links reference the [risk-sentinel/sparc](https://github.com/risk-sentinel/sparc) repository. Full release notes (with verification evidence) live on each version's [GitHub release page](https://github.com/risk-sentinel/sparc/releases).

---

## v2.0.1 -- Bugs and security (unreleased)

**Includes v1.17.12** (below) and everything in it: a boundary and its SSP keep shared facts in step, an instance with no sign-in method fails closed, signed OSCAL exports with named responsible parties, the CSP's `style-src` without `'unsafe-inline'`, every gem verified at install, and the base-image security fixes. **If no sign-in method is configured, configure one before you upgrade.** See [Upgrading](Upgrading).

On the v2 screens:
- **The Boundaries tab** shows each boundary's categorization from its current SSP, now that the SSP holds the information types ([#1412](https://github.com/risk-sentinel/sparc/issues/1412)).
- **The boundary's readiness bar** sizes its segments without inline styles, as the rest of the CSP change requires ([#1109](https://github.com/risk-sentinel/sparc/issues/1109)).
- **SSP Enrich** edits each information type's provisional and adjusted C, I and A impact and the reason for an adjustment, and still saves in place, keeping your place and marking any refused field ([#1412](https://github.com/risk-sentinel/sparc/issues/1412)).
- **With no sign-in method configured,** the header offers no Create menu and the boundary pages send visitors to sign in, as every other page does ([#1327](https://github.com/risk-sentinel/sparc/issues/1327)).
- **Connections** are documented where v2 puts them: the account menu, and the Settings tab's Organization section ([#1308](https://github.com/risk-sentinel/sparc/issues/1308)).

---

## v2.0.0 -- A New Navigation (2026-11-24)

A new way around SPARC, the first release of the **v2** line, tested by early adopters as the v1.18.0-rf prereleases. The **v1** line (v1.17.x) keeps the earlier navigation and receives fixes until v1 support ends; Docker Hub's `latest` stays on v1 until then. Not to be confused with the pre-reset v2.0.0 of March 2026 at the end of this page.

- **One header** with where you are (organization and boundary, with a boundary switcher), and the **Create**, **Library** and **Help** menus, the review queue, the theme toggle and your account menu. The old layer menus are gone. See [Getting Oriented](User-Guide-Getting-Oriented).
- **Tabs** under the header: the organization's (Overview, Boundaries, Baselines, SSPs, CDEFs, SAPs, SARs, Evidence, POA&Ms, People, Settings), and a boundary's own when you are inside one, each list filtered to that boundary. See [Authorization Boundaries](User-Guide-Authorization-Boundaries).
- **A new Overview** (the home page): every inventory count, a card per layer with "+ New", what is waiting on you, quick actions and your boundaries' activity.
- **Settings** gathers the administration screens in one left menu (Access, Organization, Records). See [Administration](User-Guide-Administration).
- **Accessibility:** a "Jump to page content" link, labelled filters, keyboard focus shown on every control, motion stopped when the system asks for less, and dark-mode badges and text at WCAG AA contrast.
- **Overview strip in one row:** Catalogs, Baselines and Mappings in the Controls card, each number centred over its label ([#1339](https://github.com/risk-sentinel/sparc/issues/1339)).
- **API tokens listed without sideways scrolling** on the user and service account pages: one list for both ([#1338](https://github.com/risk-sentinel/sparc/issues/1338)).
- **SSP Enrich saves in place** ([#1340](https://github.com/risk-sentinel/sparc/issues/1340)).
  - A failed save keeps what you typed, outlines each refused field with its message, and names its row.
  - The section holding it stays open until it's fixed.
  - A good save leaves you where you were.
- **Bring an SSP up to its baseline:** adds the controls and items an SSP lacks of its own baseline, after showing what will be added ([#1337](https://github.com/risk-sentinel/sparc/issues/1337)).
- **OSCAL exports lead from SSP to baseline to catalog:** each `import-profile` and `imports` href resolves to a back-matter resource naming the document and linking to its OSCAL export ([#1342](https://github.com/risk-sentinel/sparc/issues/1342)).
- **One button system:** the Settings detail pages use the shared page header, the remaining Bootstrap buttons use SPARC's button roles, and a test keeps it that way ([#1346](https://github.com/risk-sentinel/sparc/issues/1346)).
- **Settings fit and colour:** every Settings list fits beside the settings menu at 1024px, and the Settings overview's sections carry the home page's group colours ([#1349](https://github.com/risk-sentinel/sparc/issues/1349)).
- **Login consent banner** behaviour covered by its own browser test ([#1341](https://github.com/risk-sentinel/sparc/issues/1341)).
- **Includes v1.17.11** and every release before it: connections for FedRAMP, OSCAL, HDF and XCCDF, the FedRAMP documents SPARC writes, the received-document viewer, the dependency security fixes, Ruby 3.4.13 and every build download pinned, control priority is optional, the UBI 10.3 base and Rails 8.1.4.1. Connections are in Settings (the account menu's Administration list and the Settings menu); a boundary's FedRAMP page is on its **More** menu; its received documents are in its Evidence section.

---

## v1.17.12 -- Bugs and security (unreleased)

v1 receives fixes through 2027-02-01; see [Upgrading](Upgrading). Every fix here is also carried to v2.0.1.

- **An instance with no sign-in method configured fails closed** ([#1327](https://github.com/risk-sentinel/sparc/issues/1327)). Until now, with every sign-in method off, SPARC skipped authorization entirely. Every page opened to anyone, and an API request with no token acted as the first user, normally an administrator.
  - **What changes for you:** if your instance has no sign-in method configured, after this upgrade **nobody can use it until you configure one**. Every page sends visitors to `/login`, which says sign-in is not set up. The API answers 401 without a valid token. A warning is logged at boot. An instance with any sign-in method configured is unaffected.
  - No authorization check is skipped in any configuration now. The control library is readable without signing in only when `SPARC_PUBLIC_CATALOGS=true`, as before.
- **A boundary and its SSP keep shared facts in step** ([#1412](https://github.com/risk-sentinel/sparc/issues/1412)). The security objectives (C, I, A), authorization boundary description, baseline, short name and date authorized are now kept in step between a boundary and its SSP. An edit on either side updates the other. A published SSP is frozen and keeps the values it was published with. Importing an SSP, creating one, or moving one to another boundary fills only blanks. A disagreement is reported on the boundary page and in the adoption guide, never silently resolved.
  - The adoption guide and readiness checks read the boundary's current SSP, so a correction shows up as soon as it is saved.
  - Information types can be edited on the SSP's Enrich page: the provisional and adjusted C, I and A impact for each type, and the reason for an adjustment. The boundary shows the information types of its current SSP.
  - Existing installs: a deferred data migration fills each side's blanks from the other and leaves disagreements on both sides for a person to settle.
- **HDF amendments: nothing to export is refused clearly** ([#1325](https://github.com/risk-sentinel/sparc/issues/1325)). A boundary with no exportable dispositions used to hand out an amendments file `hdf amend verify` rejects. The API now answers 422 "No dispositions to export", the triage page shows the download disabled with that reason, and the HDF package leaves the file out.
- **The demo SAP has its assessment objectives** ([#1370](https://github.com/risk-sentinel/sparc/issues/1370)). A freshly seeded instance's ACME assessment plan now carries its SP 800-53A objectives, so the objective-planning screen has something to show. An instance seeded earlier picks them up on its next `db:seed`.
- **Routes with nothing behind them are gone** ([#1332](https://github.com/risk-sentinel/sparc/issues/1332)). The guides pointed SSP authors to an "Editor" page that never existed; they now list where an SSP is actually edited. Fourteen URLs that answered 404 or an error, such as `/sar_documents/:id/edit` and the `import_json` endpoints, are removed. When saving an SSP control fails, you return to the SSP with the message instead of an error page.
- **OSCAL exports say who is responsible, at what level, and can be verified** ([#1421](https://github.com/risk-sentinel/sparc/issues/1421), [#1422](https://github.com/risk-sentinel/sparc/issues/1422), [#1423](https://github.com/risk-sentinel/sparc/issues/1423)).
  - **Responsible parties:** an exported SSP now names the people on its boundary's roster in their roles (system owner, authorizing official, ISSO and your own roles). View Only and Team Member are access levels, not responsibilities, and are left out. Each person with an account appears under the same identifier in every SSP, with their OIDC identity (issuer and subject) so another system can match them to a signed-in user.
  - **Sensitivity level:** an SSP with C/I/A objectives and no recorded level exports the highest of them, the FIPS-199 rule. A recorded level is kept.
  - **Assessment plan:** an assessment results export names its plan: the linked SAP, else its boundary's SAP. With no plan anywhere it is refused with the reason, instead of pointing at `#`.
  - **Signed exports:** set `SPARC_EXPORT_SIGNING_KEY` and every OSCAL export can be verified at rest with a detached Ed25519 signature at `…/export/signature`; the public keys are listed at `/api/v1/federation/identity`. Without a key, exports are unsigned and a warning is logged at boot. See [Configuration](Configuration).
- **Every gem is verified at install** ([#1382](https://github.com/risk-sentinel/sparc/issues/1382)). `Gemfile.lock` records a SHA-256 for each gem, and Bundler refuses one whose hash differs. The image installs exactly the Bundler that wrote the lockfile.
- **Code-scanning findings cleared** ([#1401](https://github.com/risk-sentinel/sparc/issues/1401)):
  - CI no longer hands a network response to an interpreter, and its Python tools install only pre-built, lock-pinned packages.
  - The image's Ruby and jemalloc downloads are checked by the build itself as well as by `sha256sum`.
  - The heat-map cells, family filters and summary chips are real buttons, so Enter and Space work the way they do everywhere else. Icons that only decorate are hidden from screen readers.
  - With "reduce motion" set in your operating system, notices and cards no longer slide or lift.
  - No colour changed.
  - webauthn 3.5.2 fixes GHSA-97v8-p42x-qfhv (a substring match on a security key's origin). SPARC was not exposed: it gives webauthn its allowed origins as a list, and the flaw needs a single string.
- **Injected styles are blocked** ([#1109](https://github.com/risk-sentinel/sparc/issues/1109)). The Content-Security-Policy no longer allows inline styles (`style-src` without `'unsafe-inline'`), as scripts already were not. Someone who managed to inject markup could restyle a page or use CSS to read values out of it; now the browser refuses the injected style. Pages should look exactly as before: every screen was compared, pixel for pixel, with how it looked before the change.
  - Pages with diagrams keep inline styles for the diagrams only: the OSCAL overview and the help guides. The help drawer shows a link to the full guide in place of each diagram, because it opens inside other pages. The help center's "page not found" keeps its own styling too.
  - Email is unaffected.
  - If a page looks unstyled after upgrading, the browser console names the blocked style; please report it.
- **Security** ([#1413](https://github.com/risk-sentinel/sparc/pull/1413)):
  - The UBI 10 base image moves to release 1796161733, which carries Red Hat's sqlite-libs fix. Four sqlite-libs HIGHs are retired.
  - websocket-driver 0.9.1 fixes GHSA-7c6x-34q5-4g2j, alongside routine gem updates (puma 8.1.3, omniauth-oauth2 1.10.1, json 3.2.0, redis 6.1, addressable 2.10.0).
  - libzstd CVE-2026-124851 has no upstream fix yet; it carries an approved risk-adjustment deviation, since nothing SPARC runs loads libzstd.
  - websocket-driver 0.9.2 fixes two High advisories published during the release scan: GHSA-xr87-hm5c-qpwp (memory exhaustion when a client keeps sending after the server's Close frame) and GHSA-q3c8-h5pg-2836 (excessive memory use buffering draft-75/76 frames).
- **Release clean-up accepts organization tokens** ([#1429](https://github.com/risk-sentinel/sparc/issues/1429)). After a release, the pipeline deletes its temporary `stage-` image tags from Docker Hub. Its login took only a personal token, so with an organization access token the tags were left behind. It now takes either kind, and says so in the run log if a tag cannot be deleted. Releases themselves were never affected.

---

## v1.17.11 -- Connections for FedRAMP, OSCAL, HDF and XCCDF (2026-11-23)

SPARC connects, for automation, to any system that publishes FedRAMP, OSCAL, HDF or XCCDF documents, and writes FedRAMP's vulnerability reports ([#1354](https://github.com/risk-sentinel/sparc/issues/1354), [#1384](https://github.com/risk-sentinel/sparc/issues/1384)).

- **Document validation:** every FedRAMP, OSCAL, HDF and XCCDF document SPARC exchanges is checked against the schema SPARC pins, and for completeness: a required field left blank is an error, which FedRAMP's own schemas accept. Available over the API (`POST /api/v1/document_validations`). FedRAMP's 11 package schemas and the XCCDF 1.2 schema are now vendored and pinned, and FedRAMP's consolidated rules are re-vendored at release 2026.11.02.01: 40 KSIs gain or lose NIST control links, refreshed on existing installs at first boot.
- **Connections** (Settings → Connections, in the admin menu):
  - Register another system: its FedRAMP ID and certification class, its trust center, each document to pull, and the boundary documents land in.
  - SPARC can list the documents a trust center links to, and pulls only the ones you set, hourly or on **Pull now**.
  - It reaches only the registered hosts, refuses internal addresses, checks the TLS key pin when one is set, and never follows a redirect. The credential is encrypted and never shown again.
- **Received documents** (a boundary's Evidence section):
  - Documents arrive by pull or by drag-and-drop upload, optionally naming their provider.
  - Each version is validated and kept by SHA-256; one that fails is kept with its errors shown.
  - A document takes effect only when a reviewer of the receiving boundary accepts it, seeing what changed since the version in effect. Only a byte-identical re-delivery skips review. The uploader cannot decide their own upload.
  - An accepted HDF document goes into the boundary's findings.
  - **A document viewer** shows what the provider sent, laid out for each FedRAMP document type, HDF results by control, XCCDF results by rule and anything else in a general view. It opens on the **change list**, with **side by side**, this version and the compared version as the other tabs. **Compare with** any other version of the same document; that comparison is calculated on request and not stored.
  - **Ask about this** on any place in the document adds it, with its location and values, to the reviewer's questions for the provider, which go with Respond or Reject. **Download review** writes the review as Markdown or JSON to send to the provider out of band ([#1394](https://github.com/risk-sentinel/sparc/issues/1394) will send it automatically).
  - A version that failed validation says what is wrong and what is needed, from FedRAMP's schema, and can be responded to or rejected so the provider is told. It still can never be accepted.
  - New permissions: `exchange.upload`, `exchange.review`, `connections.manage`.
- **Push:** a provider can push a changed document, signed with an Ed25519 key pinned on the connection (two allowed, for rotation). SPARC accepts it only within 5 minutes of its timestamp, once per signature, from the connection's IP ranges, and rate-limited. It then pulls the document fresh from its registered address: the same bytes confirm the push; anything else is received as an **unconfirmed push**, flagged and never accepted without a person.
- **Class A:** a Class A connection records the framework its certification rests on (FedRAMP Rev5 or Ready, SOC 2 Type II, GovRAMP) and its date, and is flagged expired 12 months later. Its assessment materials, such as a SOC 2 report or a Readiness Assessment Report, are added on the connection and reviewed on the boundary, kept by SHA-256 and not schema-checked.
- **The exchange index:** `GET /api/v1/authorization_boundaries/:id/exchange_index` lists what a boundary serves to other systems.
- **HDF ingest reads v2 and v3.** Every upload is checked with `hdf validate`, and v2 is converted to v3. A hand-built HDF v2 file missing fields that Heimdall's v2 schema requires is now refused. Real InSpec and SAF output is unaffected.
- **FedRAMP evaluation and reports:**
  - The triage page records the provider's FedRAMP evaluation of each failing finding: internet-reachable, likely exploitable, the Potential Agency Impact N-rating (N0–N5) and its history, and the planned next reduction.
  - From these, the findings and their dispositions, SPARC writes the boundary's FedRAMP **Vulnerability Detail Report** and **Accepted Vulnerability Info** (FedRAMP VER-RPT-VDT and VER-RPT-AVI, effective 2026-12-07), validated before they are returned.
  - SPARC also writes the boundary's **Historical Vulnerability Activity** (VER-TFR-MRH): active and accepted vulnerabilities in one snapshot, by default for the 12 months ending now, from the triage page, the API and the exchange index.
  - A boundary records its Certification Package Overview address, which the reports name: its trust center's address, or SPARC's own overview endpoint.
  - **FedRAMP is turned on per boundary**, with its certification profile (type, path, class). Until it is on, the boundary shows no FedRAMP features. A boundary already using FedRAMP is turned on by the upgrade.
  - A boundary's **FedRAMP page** records its answer to each FedRAMP rule that applies to its profile and to each Key Security Indicator. It's on the boundary's More menu and the API.
  - SPARC writes the boundary's **Security Decision Record** from those answers and its SSP's controls, parameters, ports and protocols, validated before it is returned, and lists what FedRAMP still requires of it.
  - The FedRAMP page's **Significant changes** tab records every change evaluated (Routine, Adaptive, Transformative), shows when each notice is due in federal business days (weekends and US federal holidays excluded), writes the **Significant Change Notification**, and keeps each notice as sent. The exchange index lists 12 months of them.
  - Its **Incidents** tab records each incident with its N-rating history, shows when each Initial, Ongoing and Final report is due by class and N-rating, and writes each **Incident Report**. New permissions: `incident.read` and `incident.write`.
  - Its **Ongoing reports** tab writes the quarterly **Ongoing Certification Report** from the boundary's FedRAMP answers, significant changes, accepted vulnerabilities, incidents and its list of agencies using the service, with the recommendations you type, and keeps each report as issued.
  - SPARC writes the boundary's **Certification Package Overview** (FRC-CSO-PKG) from new FedRAMP fields and contacts on the boundary's Edit page, validated before it is returned, from the triage page, the API and the exchange index.
- **A FedRAMP sample package** in `samples/fedramp-package-demo/`: one valid document of each type and invalid variants. A demo instance loads it into a boundary.
- **Security:** the triage page's OSCAL POA&M download now requires `evidence.read` on the boundary. From v1.17.9 to v1.17.10, any signed-in user could download any boundary's POA&M.
- **Dependencies (security):** seven advisories against v1.17.10's gems are fixed.
  - `rack-protection` 4.2.2: GHSA-pf75-2v58-7mxg (High: one request could make cookie-tossing protection reject or drop every later session), GHSA-r29j-38x9-qr26 (Medium: host authorization allowed unrelated hosts) and GHSA-vvhm-j6m8-64cw (Low: a missing Referer was treated as same-origin).
  - `puma` 8.1.2: GHSA-4v6q-hvv7-49h9 (memory exhaustion with SSL connections) and GHSA-rhww-p99c-hgj9 (JRuby's HTTP parser only; SPARC runs CRuby).
  - `net-ssh` 7.3.10: GHSA-hjwv-j52r-xcg7 (High: a revoked known-hosts key was accepted) and GHSA-qcf4-j55x-72hv (Medium: its HTTPS proxy skipped certificate verification).
  - Also `rack` 3.2.9, `omniauth` 2.4.2, the AWS SDK gems, `kramdown` 2.6.1, `pagy` 43.8.5, `bootsnap` 1.26.2 and `websocket-driver` 0.9.0.

**Upgrading:** an image swap from v1.17.10. Eight migrations run at startup, and seed sections refresh the KSI crosswalk and the built-in roles' new permissions. See [Upgrading](Upgrading).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.11).

---

## v1.17.10 -- Ruby 3.4.13 (2026-11-19)

A security release ([#1380](https://github.com/risk-sentinel/sparc/issues/1380)).

- **Ruby 3.4.13**, up from 3.4.12. It fixes six advisories in the Ruby interpreter itself, published on 2026-11-19: three Critical (heap buffer overflows in string case conversion and regular expression compilation, and a double free in regular expression compilation) and three High (`Regexp#to_s`, integer overflow in case conversion, an out-of-bounds read in case-insensitive matching). v1.17.9 ships 3.4.12.
- Ruby 3.4.13 ships the same default gems as 3.4.12, so the gem pins are unchanged.
- **Every file the image build downloads is now verified** against a pinned value, and a changed download fails the build: the Ruby and jemalloc source tarballs by SHA-256, the AWS RDS CA bundle by checksum, the Go build image and the Dockerfile frontend by digest, the hdf-libs source by commit, and NIST's 81 OSCAL schema files by SHA-256. Each value was checked against two publisher sources where they exist.

**Upgrading:** an image swap from v1.17.9, with no migrations.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.10).

---

## v1.17.9 -- Control Priority Is Optional (2026-11-19)

Priority codes (P1/P2/P3) are not part of NIST SP 800-53 Rev 5 or SP 800-53B, so a baseline no longer needs them ([#1357](https://github.com/risk-sentinel/sparc/issues/1357)).

- **Publishing a baseline no longer requires a priority** on every control. The Publish dialog no longer asks for one.
- **No more invented priorities.** A new baseline built from a catalog carries a control's priority only when the catalog does. SPARC used to derive P1/P2/P3 from how many baselines include a control.
- **Existing baselines:** after the upgrade, SPARC clears the priorities it derived, on drafts and published baselines. It keeps every priority a person set, a catalog carried or an imported file brought. Each baseline it changes gets an audit event listing the controls and their old values. A published baseline's stored resolved catalog keeps its priorities until it is next published.
- **Priority stays available:** set, clear or bulk-edit it as before. A control without one shows a plain dash.
- **Export > JSON (Resolved) shows the values saved on a draft** ([#1371](https://github.com/risk-sentinel/sparc/issues/1371)). On a draft, including one made with Create Editable Copy, it used to show the values from the last publish or import. A published baseline still exports the file stored when it was published.
- **Every baseline is resolved again when it is published**, a baseline imported from a resolved-profile file included. Publishing a baseline with no linked source catalog is refused.
- **hdf-cli 3.8.0** ([#1368](https://github.com/risk-sentinel/sparc/issues/1368)) in the image, the security gate and the HDF and OSCAL translation endpoints:
  - **A `riskAdjustment` disposition records an adjusted impact** (0.0–1.0), required for that kind, in the triage form and the API. The HDF amendments export sends it as the override's impact, with no status, as hdf 3.8.0 requires. An `operationalRequirement` is exported with neither.
  - **HDF ingest:** an impact of 0 no longer marks a finding not applicable on its own; the results decide. A control scored 0 whose results are all skipped is still not applicable.
  - **`hdf-system` documents** now target schema v3.8.0.
- **Dispositions speak NIST's POA&M vocabulary** ([#1368](https://github.com/risk-sentinel/sparc/issues/1368)):
  - Every disposition records its POA&M risk in NIST OSCAL v1.2.3 terms, all required: the risk prop (`false-positive`, `accepted`, `risk-adjusted`), the risk status, the response lifecycle, the rating state, and likelihood and impact on NIST SP 800-30's five levels. The risk level is derived from likelihood and impact (SP 800-30 Table I-2).
  - **Download OSCAL POA&M** on the triage page, and `GET /api/v1/authorization_boundaries/:id/disposition_poam`: the dispositions as a validated OSCAL POA&M, each risk carrying those fields, the kind's NIST response type and a typed risk-log entry. A disposition decided before this release is refused there, by name, until its NIST fields are chosen.
  - `vendorDependency` now exports: HDF calls vendor dependency a kind of POA&M, so it goes out as a `poam` override, and in NIST terms as a `transfer` response with a `vendor-check-in` log entry. It could not be exported before.
  - New kind `attestation`, HDF's: an assessor verified the requirement by hand.
- **SAF CLI 1.8.0** ([#1362](https://github.com/risk-sentinel/sparc/issues/1362)) in the security pipeline, from MITRE's release image pinned by digest.
- **Security updates:**
  - The image no longer ships the PostgreSQL client tools (`psql`, `pg_dump` and the rest); the entrypoint checks database readiness through libpq. On 2026-11-18 those packages carried 37 PostgreSQL advisories with no upstream fix, nearly all for the database server.
  - The image moves to the Red Hat UBI 10.3 base, with Red Hat's `openssl` fix.
  - `krb5-libs` 1.21.3-11.el10_3.2, Red Hat's fix for 14 HIGH advisories, on both architectures: the image moves to the UBI 10.3 base of 2026-11-18, which carries it.
  - Go 1.26.11 for the bundled `hdf` tool.
  - `msgpack` 1.8.7, `puma` 8.0.3 and the November patch-level gem updates.

**Upgrading:** an image swap from v1.17.8. Two schema migrations run at startup (`finding_dispositions.adjusted_impact`, and the disposition's NIST POA&M fields), and one data migration runs after the web server starts; the admin Data migrations screen (`/admin/data_migrations`) shows its result.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.9).

## v1.17.8 -- Dependency Updates (2026-11-04)

A maintenance release: the November dependency updates, together.

- **Gems, patch:** csv, resolv, zlib, uri, net-imap, faraday, tzinfo-data and bootsnap.
- **Gems, minor:** the AWS SDK gems (S3, Secrets Manager, RDS), oauth2 2.1.0 and selenium-webdriver.
- **activerecord-import 3.0.1** (was 2.3.0) and **roo 4.0.0** (was 3.0.0): major versions whose breaking changes drop old Ruby and Rails versions SPARC no longer uses.
- **CI:** 13 GitHub Actions, minor and patch.

**Upgrading:** an image swap from v1.17.7. No migrations.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.8).

## v1.17.7 -- Rails 8.1.4.1 Security Release (2026-11-04)

A security patch release.

- **Rails 8.1.4.1** (was 8.1.4, [#1344](https://github.com/risk-sentinel/sparc/issues/1344)), Rails' security release of 2026-11-04, for 21 advisories against Rails 8.1.4: 1 critical (Active Storage), 4 high, and the rest medium and low, across Active Storage, Action Pack, Active Support, Action View and Action Mailbox.

**Upgrading:** an image swap from v1.17.6. No migrations.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.7).

## v1.17.6 -- Every SSP Item Answerable, One Copy of Each Item, Change an SSP's Baseline (2026-11-03)

A patch release from a customer's SSP, where Edit offered only Notes.

- **Every item can be answered, on existing SSPs too** ([#1328](https://github.com/risk-sentinel/sparc/issues/1328)). An SSP created before v1.17.4, imported, or built from a baseline whose stored catalog predates statement parts held one row per control, so its control badges counted the items ("0/6 answered") while **Edit** offered only Notes. Every item the baseline requires now has a row, ready to answer: at creation, at import, when the SSP is opened, and once for every existing SSP on upgrade. Nothing already written is changed. See [System Security Plans](User-Guide-System-Security-Plans).
- **Each baseline item is listed once** ([#1329](https://github.com/risk-sentinel/sparc/issues/1329)). An SSP whose baseline has no confirmed catalog listed each item under **What this baseline requires** once per catalog loaded (ac-1a four times, in each catalog's wording). Items now come from the one catalog the control's own text comes from. Confirming the baseline's catalog on its page also fixes this on v1.17.5.
- **Change an SSP's baseline** ([#1330](https://github.com/risk-sentinel/sparc/issues/1330)). **Change baseline** on an SSP that is not published, or `GET`/`POST /api/v1/ssp_documents/:id/change_baseline`, shows what the change does before it is made: controls added (ready to answer), controls in both (unchanged), controls the new baseline drops that hold answers (kept, marked **Not in baseline**, left out of the OSCAL export), and controls it drops with no answers (removed). The change is audited. A published SSP's baseline is fixed: change a copy. See [System Security Plans](User-Guide-System-Security-Plans).
- **Ruby 3.4.12** (was 3.4.10, [#1333](https://github.com/risk-sentinel/sparc/issues/1333)), for CVE-2026-97229 in Ruby's regular-expression engine, reported as Critical against the image, and its three sibling CVEs.
- **Gem fixes:** rack 3.2.8 (a High), loofah 2.25.3, nokogiri 1.19.7 and rails-html-sanitizer 1.7.2, for advisories published this week.
- **sqlite-libs:** two Highs in the base image (CVE-2026-119373, CVE-2026-119586) have no upstream fix. Nothing in the image loads SQLite and the sqlite3 shell is not installed; both are recorded as approved deviations.

**Upgrading:** an image swap from v1.17.5, with migrations. Every existing SSP gains a row for each item its baseline requires, as a deferred data migration after the container starts; a row that exists, and anything written in it, is left alone. `ssp_controls` gains `kept_outside_baseline` (default false).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.6).

## v1.17.5 -- SSP Items Answered in Full, ATO Wizard Starts From the Boundary, CDEFs Serve Many Baselines (2026-10-27)

A patch release from an SSP review: every statement item now records everything about itself, in OSCAL's terms, and that carries through the assessment.

- **Every SSP item is answered in full** ([#1312](https://github.com/risk-sentinel/sparc/issues/1312)). Each item that takes a response (no item below it, at any depth: AC-2 d.1, not the lead-in d.) sets its own answer, implementation status, control origination, responsible roles, expected completion and remarks, in one place: the control's **Edit** form. Status is OSCAL's five (Implemented, Partial, Planned, Alternative, Not applicable); origination is OSCAL's five, and an item can be fully or partly inherited. The rows' own Edit buttons, the control-level status, control type, responsible entities and expected completion, and the retired control application and coverage level are gone. Under each item are the SP 800-53A objectives that test it, with the assessor's latest determination read-only. The export puts each item's status and origination where OSCAL does. See [System Security Plans](User-Guide-System-Security-Plans).
- **The assessment reads the items** ([#1312](https://github.com/risk-sentinel/sparc/issues/1312)). A SAR generated from an SSP records a known finding for each Planned or Partial item, on the control's one risk; an Alternative item is assessed, not assumed failed. The SAP shows the SSP item and its status under each objective, the SAR shows each item's status, origination and roles beside its answer, and the HDF system export designates controls from their items. See [Assessment Results](User-Guide-Assessment-Results).
- **The ATO wizard starts from what the boundary has** ([#1101](https://github.com/risk-sentinel/sparc/issues/1101)). A settled baseline is shown as context, and a baseline chosen for a boundary without one becomes its baseline; linked CDEFs are listed as linked; each document step starts on the boundary's current SSP, SAP, SAR or POA&M when it has one. The wizard's new SSP and SAR could not be created at all, and a new SSP, SAP or SAR lost the status, sensitivity, type and dates entered for it; both are fixed. See [Authorization Boundaries](User-Guide-Authorization-Boundaries).
- **A component definition serves many baselines** ([#1089](https://github.com/risk-sentinel/sparc/issues/1089)). Its page lists every baseline it is used under, with Add and Remove (and `POST`/`DELETE /api/v1/cdef_documents/:id/profiles`). Each control built from a baseline names it as its source, so the export does not change. See [Component Definitions](User-Guide-Component-Definitions).
- **C4 component model for sparc-iac** ([#1206](https://github.com/risk-sentinel/sparc/issues/1206)). `docs/c4/components.yml` describes SPARC's components at each release tag, for sparc-iac's architecture diagrams.

**Upgrading:** an image swap from v1.17.4, with migrations. Each SSP's control-level status, control type, responsible entities and expected completion are copied onto every item that takes a response (Deferred → Planned, Will Not Implement → Alternative, Not Applicable → Not applicable; System Specific → System-specific, Inherited from provider → Inherited); whatever does not map is added to the control's notes, and an item's own answer is never overwritten. The control-level rows are kept, unused, until v1.18.0, so a rollback to v1.17.4 finds them. Each CDEF's baseline becomes its first link, and its controls name that baseline as their source. Both run as deferred data migrations after the container starts.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.5).

## v1.17.4 -- Baselines Confirm Their Catalog, SSPs Answer Every Part (2026-10-27)

A patch release from testing NIST's Rev 5 catalog, a tailored baseline and an SSP end to end.

- **A baseline's catalog is confirmed, not guessed.** An imported baseline matched to a loaded catalog now asks you to **Confirm catalog** (or change it); with no match, it asks you to **Select Catalog** and offers to import it. Either re-checks the baseline against the catalog chosen, which clears a stale "names controls its catalog does not have" warning. An agency overlay named "… SP 800-53 Rev 5" no longer captures a NIST baseline. A baseline whose catalog is unconfirmed cannot be published. See [Control Catalogs and Baselines](User-Guide-Control-Catalogs-and-Baselines).
- **Baselines and catalogs can be reviewed from their pages.** With document approval required (the default), Publish refused an unapproved baseline or catalog, and no page offered **Submit for review**. Both pages now have a review row: Submit for review, Approve, Reject. With `SPARC_REQUIRE_DOCUMENT_APPROVAL=false` there is no review step.
- **Rev 5 aggregate parameters.** NIST's `ac-1_prm_1` and 141 others combine other parameters and have no value of their own. The parameter table showed each as an empty field; it now shows the combined value and the parameters that set it. Field hints that named another parameter showed `{{ insert: param, … }}`; they are filled in.
- **SSPs answer every part.** The SSP wizard built one row per control and no statement parts, even from a published baseline; it now builds them as **Create from profile** does, and lists published baselines only. A control's **Edit** opens a box for every part that needs a response, saved with one **Save Changes**. See [System Security Plans](User-Guide-System-Security-Plans).
- **net-ssh 7.3.8** (was 7.3.2), for seven advisories published this week, two of them High (GHSA-vxj5-fg65-x765, GHSA-qpg5-fx6p-8cq3). kamal brings it in and the image installs it; SPARC never loads it.

**Upgrading:** an image swap from v1.17.3. No migrations. Baselines imported before this release are not asked to confirm their catalog.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.4).

## v1.17.3 -- Homepage Inventory Restored, One Way In for New CDEFs, OAuth Host Pinned (2026-10-26)

A patch release: the homepage's inventory is back, the new-CDEF page asks which way in first, and OAuth sign-in callbacks are pinned to SPARC's own URL.

- **Inventory tiles restored.** v1.17.2 removed the count tiles above the homepage cards by mistake. They are back as one row of thin tiles grouped by OSCAL layer (Controls, Implementation, Assessment, Enterprise), and each tile is now a link to its list. Every tile shows the same count as its card's badge, so it counts what the signed-in user may see; an instance administrator sees full totals. See [Screens](Screens).
- **Adding a component definition: one way at a time.** The Create New page offered three independent ways in (upload, author, generate from a profile) as stacked forms that read as one. It now asks which one first: three choice cards, and only the chosen form shows. Each choice has its own link (`/cdef_documents/new#author`). On the list, **Create New** opens that page and **Upload File** opens the upload on its own. See [Component Definitions](User-Guide-Component-Definitions).
- **Gem updates; OAuth callbacks pinned to SPARC_APP_URL.** omniauth 2.3.1 (was 2.1.4), webauthn 3.5.0, and the aws-sdk S3, RDS and Secrets Manager gems. omniauth 2.2 fixes a forged-host flaw in OAuth callback URLs (GHSA-m27g-v28p-f9fx), but only for an app that names its own host: GitHub and GitLab sign-in now send the identity provider a callback built from `SPARC_APP_URL`, never from the request's Host header. OIDC already did. See [Configuration](Configuration).

**Upgrading:** an image swap from v1.17.2. No migrations. If you offer GitHub or GitLab sign-in, make sure `SPARC_APP_URL` is your public URL; without it the callback follows the request's host, as before, and every sign-in logs a warning.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.3).

## v1.17.2 -- Boundary Access, OSCAL Tailoring End to End, Supply-Chain Fixes (2026-10-26)

A patch release in three threads: every boundary action checks that boundary, NIST profiles and their parameters survive from import to SSP and SAR, and the image and CI respond to this month's compromised certificate authorities and package-registry attacks.

- **Boundary access** ([#1244](https://github.com/risk-sentinel/sparc/issues/1244), [#1245](https://github.com/risk-sentinel/sparc/issues/1245), [#1247](https://github.com/risk-sentinel/sparc/issues/1247), [#1250](https://github.com/risk-sentinel/sparc/issues/1250)). Every boundary action checks the boundary it acts on, and users see only the boundaries they may. A `cdef.write` or `cdef.approve` grant held on a boundary covers that boundary's component definitions ([#1258](https://github.com/risk-sentinel/sparc/issues/1258), [#1275](https://github.com/risk-sentinel/sparc/issues/1275)); a CDEF is approved at the tier it asks to reach, from its own page. Policy Manager authors and curates instance-wide CDEFs ([#1257](https://github.com/risk-sentinel/sparc/issues/1257)), and role amendments survive upgrades ([#1259](https://github.com/risk-sentinel/sparc/issues/1259)). See [RBAC](RBAC).
- **Tailoring, end to end** ([#1236](https://github.com/risk-sentinel/sparc/issues/1236), [#1252](https://github.com/risk-sentinel/sparc/issues/1252), [#1228](https://github.com/risk-sentinel/sparc/issues/1228), [#1241](https://github.com/risk-sentinel/sparc/issues/1241)). Imported profiles select and tailor controls as OSCAL defines, tailored baselines keep their organization-defined parameters, and SSPs and SARs are answered per part and enhancement through to export. Catalogs record their control tree at any depth, XML imports like JSON, and the catalog editor sets parameter values. An SSP counts the responses its baseline requires, by NIST state ([#1242](https://github.com/risk-sentinel/sparc/issues/1242)).
- **Documents and the API** ([#1267](https://github.com/risk-sentinel/sparc/issues/1267), [#1263](https://github.com/risk-sentinel/sparc/issues/1263), [#1233](https://github.com/risk-sentinel/sparc/issues/1233), [#1176](https://github.com/risk-sentinel/sparc/issues/1176)). Documents can be renamed and re-versioned, a deleted document's name can be reused, and the OSCAL metadata form saves. Discovery lists the whole API, publishing through the API needs the same approval as the UI, and service-account tokens expire, renew and carry Read/Write limits per resource. See [API Reference](API-Reference).
- **Operations** ([#1208](https://github.com/risk-sentinel/sparc/issues/1208), [#1223](https://github.com/risk-sentinel/sparc/issues/1223), [#1120](https://github.com/risk-sentinel/sparc/issues/1120), [#1098](https://github.com/risk-sentinel/sparc/issues/1098), [#1097](https://github.com/risk-sentinel/sparc/issues/1097), [#1205](https://github.com/risk-sentinel/sparc/issues/1205)). Overdue POA&M risks convert, rolling deploys keep their data migrations, and dead settings are retired. An OIDC sign-in that cannot reach the identity provider says so. Trusting a custom CA is documented, including for an image derived from the published one. HDF results join the boundary's `hdf-system` document.
- **Supply chain.** The image moves to the UBI 10 base carrying Red Hat's fix for the distrusted eMudhra roots (CVE-2026-114406), and the build fails if one returns. The cropperjs module carries a subresource integrity hash. CI installs npm tools only from week-old, signature-verified packages, and trusts the Trivy repository key only at its announced fingerprint.

**Upgrading:** migrations run at boot as usual; upgrading from v1.17.1 is an image swap. `SPARC_OIDC_FORCE_MFA` and the other retired settings are no longer read, and SPARC logs a warning if one is still set ([Configuration](Configuration)).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.2).

## v1.17.1 -- OIDC Sign-In, Rev 5 Parameter Worksheets, Image Fixes (2026-10-16)

A patch release: OIDC sign-in works again, and tailoring a NIST Rev 5 baseline over the API gets ready-to-fill worksheets and accepts the parameter ids teams actually have.

- **OIDC sign-in works again** ([#1217](https://github.com/risk-sentinel/sparc/issues/1217)). On v1.17.0, signing in through an OIDC provider (Okta, Keycloak, Entra ID, or any other `SPARC_ENABLE_OIDC` provider) failed before the browser reached the IdP, with "Authentication failed: Unknown error". v1.17.0 moved to json 3.0.2, which no longer accepts the way faraday 2.14.3 passed it parsing options, and the OIDC libraries read every IdP response through faraday, so the provider's discovery document failed to parse, and so did the token response. faraday is now 2.14.4, which supports json 3. GitHub and GitLab sign-in, and API authentication with OIDC JWTs, were not affected.
- **Rev 5 parameter worksheets** ([#1218](https://github.com/risk-sentinel/sparc/issues/1218)). [`docs/api/samples/`](https://github.com/risk-sentinel/sparc/tree/main/docs/api/samples) now holds organization-defined parameter worksheets for the full NIST SP 800-53 Rev 5 catalog and for the LOW, MODERATE and HIGH baselines: every parameter and selection, with NIST's guidance and the allowed choices. Each is a request body for `PUT /api/v1/profile_documents/:id/parameters` and the parameter file import: fill in what you have decided and send it as it is.
- **Rev 4-style parameter ids are accepted** ([#1218](https://github.com/risk-sentinel/sparc/issues/1218)). Rev 5 names a parameter `ac-01_odp.03` and keeps the id it replaced, `ac-1_prm_2`, as an `alt-identifier`. The API refused that alias as "Unknown parameter ID"; it now stores the value against the parameter that declares it and reports the mapping under `resolved_aliases`. `GET .../parameters` shows each parameter's `alt_identifier`. The API documentation's examples used Rev 4 ids that do not exist in Rev 5; they are corrected.
- **Container image: 3 Critical and 25 High cleared** (against v1.17.0, same advisory data). Advisories published since v1.17.0 hit the image's `hdf` binary (Go standard library and `golang.org/x/text`) and its pcre2 and openssl-libs packages. The image now builds `hdf` with Go 1.26.9, carries x/text 0.42.0 (from hdf-libs 3.7.2) and sits on a newer UBI 10 base. One High remains: a GnuTLS flaw with no Red Hat fix yet, in a library that nothing in the image loads. Details are in the [scanner findings audit](https://github.com/risk-sentinel/sparc/blob/main/docs/security/SCANNER_FINDINGS_AUDIT.md).
- **hdf-libs 3.7.2** (was 3.7.0), for its upstream fixes. The embedded HDF schemas are unchanged.

**Behaviour changes:** In a parameter update or ODP file import, a `null` value (or a `null` / absent `selected`) now means **not provided**: the entry is skipped and listed under `skipped`, and the stored value is kept. It used to **clear** the stored value. Send `""` or `[]` to clear. No migrations and no configuration changes; upgrading from v1.17.0 is an image swap.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.1).

## v1.17.0 -- Hardened Image, Delivery API, Upgrade Safety (2026-10-02)

A minor release with three threads: the container image is rebuilt on a hardened base, the API now delivers what an evidence pipeline needs to consume SPARC's output, and a deployment can no longer start on a database its code does not match.

- **The production image is Red Hat UBI 10 minimal, stripped** ([#1200](https://github.com/risk-sentinel/sparc/issues/1200)). The runtime image carries no package manager and no `rpm` binary; the rpm database stays, so scanners still enumerate every installed package. Every version bump re-resolves the package install, so a release cannot ship a package layer older than itself. The image's PostgreSQL client tools move from 13 to 16. The container vulnerability gate now reads Red Hat's own RHEL 10 advisory data and fails at HIGH.
- **`pg` uses the system libpq and OpenSSL** ([#1204](https://github.com/risk-sentinel/sparc/issues/1204)). The precompiled gem bundled its own libpq with its own OpenSSL, invisible to image scanners. It is now built from source against the packages the image ships.
- **A container checks its schema before it serves** ([#1151](https://github.com/risk-sentinel/sparc/issues/1151)). After `db:prepare`, the boot gate reconciles and verifies the database against `schema.rb` and refuses to start the web server on structural drift. `/up` and `/up/ready` are health probes; `/up/ready` returns `503` on an unreachable database, a pending migration or drift. The drift check now reports missing tables as well as missing columns. See [Upgrading](Upgrading).
- **OSCAL export over the API for every document type** ([#1181](https://github.com/risk-sentinel/sparc/issues/1181)) — SSP, SAP, SAR and POA&M join CDEF at `GET /api/v1/<documents>/:id/export`, at OSCAL 1.2.3. An authorization boundary exposes its durable UUID ([#1178](https://github.com/risk-sentinel/sparc/issues/1178)) and exports as an HDF `hdf-system` document ([#1179](https://github.com/risk-sentinel/sparc/issues/1179)). The delivery contract is written down ([#1154](https://github.com/risk-sentinel/sparc/issues/1154)).
- **One identity grammar, shared with consumers** ([#1155](https://github.com/risk-sentinel/sparc/issues/1155), [#1161](https://github.com/risk-sentinel/sparc/issues/1161)) — the SPARC namespace and the UUIDv5 key grammar are registered, with reference implementations and shared test vectors. Federation de-duplicates on the originating party as well as the object UUID ([#1159](https://github.com/risk-sentinel/sparc/issues/1159)). The catalog form of a control identifier (`ac-2.1`) is canonical: the API accepts the other spellings on input and normalises them ([#1162](https://github.com/risk-sentinel/sparc/issues/1162)).
- **The FedRAMP 20x KSI catalog is built from FedRAMP's published rules** ([#1115](https://github.com/risk-sentinel/sparc/issues/1115), [#1172](https://github.com/risk-sentinel/sparc/issues/1172)). Indicators are re-keyed to FedRAMP's current names automatically after the first boot; see [Upgrading](Upgrading).
- **The boundary filter means the same thing on every list** ([#1202](https://github.com/risk-sentinel/sparc/issues/1202)). The SSP, SAP and SAR lists ignored the boundary the sidebar sent; the sidebar, the web lists and the API now read one definition.
- **Every object's UUID is on screen, copyable** ([#1180](https://github.com/risk-sentinel/sparc/issues/1180)).
- **CDEF uploads resolve their NIST mappings** ([#1103](https://github.com/risk-sentinel/sparc/issues/1103)) — the upload path skipped the enrichment the import path applied.
- **Demo data opens on a fresh install.** The review-queue demo profile was seeded at `pending`, so its page showed only a "processing" banner, and the demo SSPs were seeded with one implementation statement per control, so the per-statement editor had nothing to edit. Both are fixed for new installs and healed in place on existing ones; nothing outside the demo documents is touched.
- **Dependencies:** Rails 8.1.4, json 3.0.2 (which needs that Rails release), and the pending Bundler patch and minor updates.

**Behaviour changes:** A container whose database does not structurally match its code **does not start serving**; before, it started and failed on the first affected page. The image is built on RHEL 10.2 and contains **no package manager or `rpm`**: nothing changes for a deployment (same ports, environment variables, custom-CA mounts and database), but if you build your own image on top of SPARC's, install packages in your own build stage. Control identifiers sent to the API are **normalised to the catalog form on receipt**: `AC-1`, `ac-1` and `AC-01` are the same control. OSCAL **1.2.3** is the default version SPARC writes.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.17.0).

## v1.16.3 -- Upgradable (2026-09-18)

**v1.16.2 could not be upgraded into.** A deployment moving from v1.16.0 ended with no pending migrations and a database missing seven columns, and every boundary page returned 500:

```
PG::UndefinedColumn: column ssp_information_types.authorization_boundary_id does not exist
```

The v1.16.1 migration squash replaced 42 schema migrations with a version stamp. That is correct for a **fresh** install, where `db:schema:load` builds the database from `schema.rb`. It is wrong for an **upgrade**, where `db:migrate` applies migrations and never reads `schema.rb` at all — so the stamp recorded 42 migrations as applied and performed no DDL. Two of them post-dated v1.16.0 and had therefore never run anywhere:

| Table | Columns that went missing |
|---|---|
| `authorization_boundaries` | `security_objective_confidentiality`, `_integrity`, `_availability` |
| `ssp_information_types` | `authorization_boundary_id` |
| `cdef_controls` | `component_uuid`, `implementation_source`, `implementation_description` |

Only the boundary columns had surfaced, because they sit on the boundary page; the `cdef_controls` columns would have failed the first time anyone opened a CDEF.

**This release restores them**, with the data lift the original migration carried — each boundary's FIPS-199 categorization is recovered from its newest SSP, and information types are pointed back at their boundary. The repair is guarded per column, so it is a no-op on installs that already have them, and safe to run more than once.

**It also makes the failure detectable.** `bin/rails db:verify_schema` compares the live database against `schema.rb` and exits non-zero listing every missing table, column and index. Run it after `db:migrate` in a deploy: "no pending migrations" only states that the version table is current, which was exactly the true and useless claim v1.16.2 shipped with. `bin/schema_drift_sql | psql "$DATABASE_URL"` prints the same check as plain SQL — no Rails, no gems — for a database you cannot yet run this release against.

No application behaviour changes. Upgrading from v1.16.2 or v1.16.0 applies the repair automatically.

> **Upgrading from v1.15.x or older? The repair does not cover you.** A database that never ran the migrations the v1.16.1 squash archived cannot reach them, and this release repairs a different, smaller gap. Such a deployment must upgrade to **v1.16.0 first**, then to this release. See [Upgrading](Upgrading).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.16.3).

## v1.16.2 -- Publishable (2026-09-18)

> **Do not upgrade an existing deployment to this release — use [v1.16.3](https://github.com/risk-sentinel/sparc/releases/tag/v1.16.3).** Upgrading a database from v1.16.0 to v1.16.2 leaves it with no pending migrations and seven missing columns, and every boundary page returns `500`. A **fresh install** of v1.16.2 is unaffected, because `db:schema:load` creates every column. v1.16.3 repairs an affected database in place. See v1.16.3 above, and [#1147](https://github.com/risk-sentinel/sparc/issues/1147).

**v1.16.1's container image was never published, and this release exists to ship it.** The code is v1.16.1's, unchanged.

The release pipeline builds each architecture on its own native runner (#711) and promotes the resulting single-architecture OCI archives with `skopeo`. That promote job runs on an amd64 runner, and a bare `skopeo copy` selects the image matching the **host** — so the amd64 archive copied and the arm64 archive failed outright:

```
no image found in image index for architecture amd64, variant "", OS linux
```

Nothing reached a registry. The step's own comment already promised `--all` ("copies the whole OCI index: both architectures AND the provenance/SBOM attestation manifests"); the loop never passed it. It does now.

Fixing that exposed two more defects in the same release-only path, each hidden behind the one before it: the `anchore/scan-action/download-grype` pin resolved to **no commit that exists**, and because GitHub resolves every `uses:` in a job before running any step, the entire signing job died at startup — cosign signing included. With the pin corrected, the scan step then failed on `grype: command not found`, because that action does not put grype on `PATH`; it returns the path to execute. All three are fixed.

The whole chain is now proven end to end on a prerelease build: both architectures in one index, `cosign verify` passing under the release identity, and both the CycloneDX SBOM and the OpenVEX vulnerability attestations verifying against the published digest.

Dual-architecture publishing is not new — v1.16.0 and every release before it shipped amd64 and arm64. The *mechanism* was replaced two days after v1.16.0 was tagged, and **v1.16.1 was the first tag to reach it**. No pull request exercises the promote step, so nothing caught it earlier.

**v1.16.1 keeps its tag and its release notes, and has no image.** It is not republished: a tag-triggered run reads the workflow file from the tag's own commit, so re-running it would use the unfixed file, and building it from `main` instead would stamp an `org.opencontainers.image.revision` that points at a different commit than the tag. A version whose image cannot honestly name its own source is worse than a version with no image, so v1.16.1 is skipped and this release carries the fix in the tagged commit itself.

For everything this release contains, see [v1.16.1](https://github.com/risk-sentinel/sparc/releases/tag/v1.16.1).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.16.2).

## v1.16.1 -- OSCAL Conformance, Auth Posture, Boundary Onboarding (2026-09-17)

A patch release of **22 issues**, and its theme is the same as v1.16.0's: **schema-valid is not the same as correct.** An OSCAL document can pass every schema check and still name a namespace it has no right to, use a vocabulary value NIST never defined, or reference a role it never declares. An auth configuration can boot cleanly and still lock out every user on the first request. This release found those gaps and closed them.

- **OSCAL exports are checked for what JSON Schema cannot see** ([#1106](https://github.com/risk-sentinel/sparc/issues/1106)) — all seven export models were audited for namespaces, vocabularies and constraints, not just schema version. A version-keyed conformance dataset now drives `OscalConformanceService`, and a namespace registry (`SPARC_OSCAL_NS`, `SPARC_OSCAL_ORG_NAME`) stops SPARC-defined props from claiming NIST's namespace. Before this, "SPARC Export" was the responsible organization party in 8 places, so a tenant's SSP named SPARC as accountable for it.
- **OSCAL roles are declared, never typed** ([#1116](https://github.com/risk-sentinel/sparc/issues/1116), [#1134](https://github.com/risk-sentinel/sparc/issues/1134)). Statement responsible roles were free text, so `isso` produced a reference to a role the document never declared. Importing boundary members wrote raw membership roles into system users' `role-ids`, and the conformance check never looked at `role-ids` at all. Roles are now picked from declared roles, and declared by choosing from the boundary's membership vocabulary, on the SSP enrich page or through `POST /api/v1/ssp_documents/:id/roles`. A role NIST defines is declared with NIST's id; any other role is declared organization-defined under the deployment namespace. Two data migrations resolve values already stored and drop none of them.
- **Exports that were invalid, now aren't.** 163 of 232 CDEFs exported schema-invalid OSCAL because an empty `control-implementations` scaffold was emitted on control-less documents ([#1051](https://github.com/risk-sentinel/sparc/issues/1051)). XML exports declared 1.2.2 but were validated against the 1.2.1 XSDs ([#1058](https://github.com/risk-sentinel/sparc/issues/1058)); the XSD set is now generated rather than hand-maintained.
- **An auth policy that cannot be satisfied fails at boot, not at sign-in** ([#1082](https://github.com/risk-sentinel/sparc/issues/1082)). Requiring a method through `SPARC_REQUIRE_AUTH_METHODS` now enables it. Signing in over plain HTTP on a prod-mode container failed silently, indistinguishable from a wrong password; the CSRF rejection now says what happened ([#978](https://github.com/risk-sentinel/sparc/issues/978)).
- **Instance administrator authority can come from the IdP, time-boxed** ([#1044](https://github.com/risk-sentinel/sparc/issues/1044)), separate from the break-glass account, which stays reachable during an IdP outage. The IdP revoke ceiling is removed: a user gets exactly what the IdP sends ([#1059](https://github.com/risk-sentinel/sparc/issues/1059)).
- **A boundary cannot be authorized without the people accountable for it** ([#1040](https://github.com/risk-sentinel/sparc/issues/1040)). A boundary with no members could reach `authorized` and export an SSP. It now gets guided onboarding for greenfield and brownfield OSCAL adoption, and a completeness report of what SPARC knows about it, on screen and over the API ([#940](https://github.com/risk-sentinel/sparc/issues/940)). ATO package assembly is tested across all three serializations with round-trip equivalence ([#836](https://github.com/risk-sentinel/sparc/issues/836)).
- **Content Security Policy: 1,262 of 1,516 inline styles removed** ([#1047](https://github.com/risk-sentinel/sparc/issues/1047)) — every file that held ten or more is now at zero. `style-src 'unsafe-inline'` stays in the policy until the remaining 254 are gone, because removing it early breaks every one silently. One real WCAG AA contrast failure fixed ([#728](https://github.com/risk-sentinel/sparc/issues/728)).
- **Failures that were only counts now leave a trace** ([#968](https://github.com/risk-sentinel/sparc/issues/968)) — the ingest paths' swallow-and-continue rescue patterns were audited, and the two that hid real failures now propagate them.
- **SPARC's own compliance evidence has a route to a reader** ([#1117](https://github.com/risk-sentinel/sparc/issues/1117)) — a new [Compliance Posture](Compliance-Posture) page. SPARC's five CDEFs claimed OSCAL 1.1.2 while it shipped 1.2.2, and the control mapping's own statistics were off by 66 controls; both are corrected and guarded by specs.
- Also: `/api/v1/controls` honours `?items`/`?per_page` instead of returning all 4,054 rows ([#1022](https://github.com/risk-sentinel/sparc/issues/1022)); CIS and SCAP/OVAL mappings are accepted from upstream rather than owned ([#1033](https://github.com/risk-sentinel/sparc/issues/1033)); a wiki page on integrating a team and a pipeline ([#930](https://github.com/risk-sentinel/sparc/issues/930)); SonarCloud triage with supply-chain hardening ([#966](https://github.com/risk-sentinel/sparc/issues/966)); 64 migrations squashed to the current schema, with every data migration kept ([#1124](https://github.com/risk-sentinel/sparc/issues/1124)); and the required-checks gate no longer times out on healthy runs ([#1123](https://github.com/risk-sentinel/sparc/issues/1123)).

**Behaviour changes:** A `SPARC_REQUIRE_AUTH_METHODS` value that no configured method can satisfy now **fails at boot** in production. It used to start cleanly and end every session on the first request. Naming a method in `SPARC_REQUIRE_AUTH_METHODS` also **enables** it; `SPARC_ENABLE_*=false` still wins. `SPARC_OIDC_SYNC_MAX_REVOKE_PCT` is **removed**, along with the `max_revoke_pct` and `blocked_reason` fields in the entitlement-sync API response. A boundary cannot move into `authorized` without its accountable roles staffed; an already-authorized boundary is unaffected. `GET /api/v1/controls` is now **paginated**. In no-auth mode, admin-only guards no longer depend on whether the first user row is an admin. `Dockerfile_debian` is **removed**: `docker compose up` now runs the UBI9 production image with `app/`, `lib/` and `db/` mounted. Migrations are squashed, and a deployment already on v1.16.0 upgrades with no pending migrations.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.16.1).

## v1.16.0 -- API Parity, IdP Entitlements, OSCAL Fidelity (2026-08-24)

The largest release on the v1.x line: **86 issues**. The through-line: **a green result is not evidence.** Endpoints answered `200` to payloads they never parsed. Tests asserted against constants they had already overwritten. A scan ran, found a live advisory, and reported success. This release went looking for the gap between what SPARC reported and what it did, and closed it.

- **Every `/api/v1` endpoint was checked against its published contract** ([#995](https://github.com/risk-sentinel/sparc/issues/995)) — all 223, on three axes: the endpoint exists, it is documented, and something exercises it. The sweep found endpoints returning `200` for work they had not done: bulk delete answering `{"deleted": 0}` to a body it never read ([#1018](https://github.com/risk-sentinel/sparc/issues/1018)), baseline parameters reporting success with zero updates ([#994](https://github.com/risk-sentinel/sparc/issues/994)), and `poam_from_amendments` returning schema-**invalid** OSCAL with a `200` ([#1017](https://github.com/risk-sentinel/sparc/issues/1017)).
- **The API reaches what only the browser could.** New surfaces for POA&M items and their remediations, milestones, observations and findings ([#1010](https://github.com/risk-sentinel/sparc/issues/1010)), the converter registry ([#1011](https://github.com/risk-sentinel/sparc/issues/1011)), organizations and membership ([#1012](https://github.com/risk-sentinel/sparc/issues/1012)), service accounts including token regeneration ([#1013](https://github.com/risk-sentinel/sparc/issues/1013)), RBAC roles ([#1014](https://github.com/risk-sentinel/sparc/issues/1014)), leveraged authorizations ([#1015](https://github.com/risk-sentinel/sparc/issues/1015)), API tokens ([#1016](https://github.com/risk-sentinel/sparc/issues/1016)) and file ingestion for CDEF, POA&M, SAP and Profile ([#1031](https://github.com/risk-sentinel/sparc/issues/1031)).
- **The IdP is the system of record for entitlements** ([#860](https://github.com/risk-sentinel/sparc/issues/860), [#842](https://github.com/risk-sentinel/sparc/issues/842), [#707](https://github.com/risk-sentinel/sparc/issues/707)) — OIDC claims map to organization, boundary and role, so an SSO user arrives provisioned rather than waiting on a manual grant, and two divergent role vocabularies are reconciled to one. PIV is accepted as asserted by the IdP via `acr`/`amr` ([#822](https://github.com/risk-sentinel/sparc/issues/822)), so phishing-resistant authentication no longer requires SPARC to terminate the certificate itself. Sessions gained an absolute lifetime ([#1043](https://github.com/risk-sentinel/sparc/issues/1043)) — without one, an active user's entitlements never expired.
- **Authorization gaps now fail a test** ([#919](https://github.com/risk-sentinel/sparc/issues/919)) — every controller was swept for missing checks. CDEF and control-family screens were public regardless of `SPARC_PUBLIC_CATALOGS` ([#974](https://github.com/risk-sentinel/sparc/issues/974)); five CDEF actions had no permission check at all ([#1032](https://github.com/risk-sentinel/sparc/issues/1032)); any valid token could record a KSI validation ([#1024](https://github.com/risk-sentinel/sparc/issues/1024)); and a finding disposition could be approved by the person who set it ([#1034](https://github.com/risk-sentinel/sparc/issues/1034)).
- **OSCAL exports are schema-true.** Regenerating a document minted fresh random UUIDs, churning every identifier downstream ([#957](https://github.com/risk-sentinel/sparc/issues/957)). An SSP carrying provided/responsibility statements could not be exported at all ([#958](https://github.com/risk-sentinel/sparc/issues/958)). Every export embedded every authoritative back-matter resource in the instance ([#959](https://github.com/risk-sentinel/sparc/issues/959)) — now scoped: catalog plus global for a profile, boundary-level for an SSP. The resolved-catalog download is shaped like a conformant resolver's output ([#999](https://github.com/risk-sentinel/sparc/issues/999)), and SPARC now validates against OSCAL **1.2.2** ([#1020](https://github.com/risk-sentinel/sparc/issues/1020)) — 1.2.x tightens constraints, and finding that out from an assessor would be finding out too late. What SPARC *emits* by default deliberately stays 1.1.2.
- **Documents that could not actually be produced, now can.** A CDEF could not be authored from scratch or edited at all ([#944](https://github.com/risk-sentinel/sparc/issues/944)). An SSP generated from a profile had no control statements, so nothing could be leveraged from it ([#955](https://github.com/risk-sentinel/sparc/issues/955)). A SAR generated from an SSP produced an empty POA&M because findings were never converted ([#954](https://github.com/risk-sentinel/sparc/issues/954)). A SAP did not derive its baseline from the selected SSP ([#946](https://github.com/risk-sentinel/sparc/issues/946)). An imported profile could not be linked to a catalog and was then permanently unpublishable ([#928](https://github.com/risk-sentinel/sparc/issues/928)), and re-importing an existing SSP rolled back the whole import ([#963](https://github.com/risk-sentinel/sparc/issues/963)).
- **Parameters and statement prose survive import.** Catalog import truncated statement prose at 200 characters, severing parameter references mid-sentence ([#1003](https://github.com/risk-sentinel/sparc/issues/1003)). Selection choices referencing other ODPs exported as opaque text ([#942](https://github.com/risk-sentinel/sparc/issues/942)), raw `{{ insert: param }}` markup reached the Profile and SSP screens ([#1002](https://github.com/risk-sentinel/sparc/issues/1002)), and a profile's tailored ODP values were invisible wherever a control and its sub-part shared an identifier ([#1007](https://github.com/risk-sentinel/sparc/issues/1007)).
- **Evidence carries its provenance.** Auto-fetched evidence recorded no collector and had no link back to the run that produced it ([#934](https://github.com/risk-sentinel/sparc/issues/934)); an attestation could not be recorded without a file and its attester was unverifiable ([#947](https://github.com/risk-sentinel/sparc/issues/947)); the attester role list went stale when the boundary changed ([#981](https://github.com/risk-sentinel/sparc/issues/981)). The evidence index is tiered Instance → Organization → Boundary ([#948](https://github.com/risk-sentinel/sparc/issues/948)).
- **CDEF coverage from infrastructure you already have** ([#904](https://github.com/risk-sentinel/sparc/issues/904)) — upload a Terraform state or plan and get a needed / have / to-do report. Alongside it, 57% of CCI→NIST resolutions produced a `control_id` matching no catalog control ([#1030](https://github.com/risk-sentinel/sparc/issues/1030)), no STIG-sourced CDEF was ingested end to end by any test ([#1029](https://github.com/risk-sentinel/sparc/issues/1029)), and the AWS Labs refresh reported 39–51 errors on a cold pass while still reporting success ([#939](https://github.com/risk-sentinel/sparc/issues/939)).
- **Boundaries hold their documents.** SSP/SAP/SAR/POA&M could exist with no boundary and were then visible to every signed-in user ([#952](https://github.com/risk-sentinel/sparc/issues/952)); a document could not be attached to a boundary after upload ([#929](https://github.com/risk-sentinel/sparc/issues/929)); a boundary could leverage a system that was never authorized ([#988](https://github.com/risk-sentinel/sparc/issues/988)); and a customer responsibility was auto-marked addressed, so responsibility gaps could not be found ([#956](https://github.com/risk-sentinel/sparc/issues/956)).
- **Tests that could not fail were replaced.** Five credential-redaction tests shared a top-level constant that a later spec overwrote, so they asserted against the wrong value and passed regardless ([#1035](https://github.com/risk-sentinel/sparc/issues/1035)). Twelve collection-view checks skipped silently on screens with no records ([#984](https://github.com/risk-sentinel/sparc/issues/984)), four export services never asserted their validated path ([#989](https://github.com/risk-sentinel/sparc/issues/989)), and the API suite emptied the review queue by editing a seeded fixture ([#1041](https://github.com/risk-sentinel/sparc/issues/1041)).
- **Twenty compliance findings claimed remediation the Debian→UBI9 migration had invalidated** ([#1001](https://github.com/risk-sentinel/sparc/issues/1001)) — still presented as current. Rewritten against what the scanner actually finds in the container, severity included. The hdf-cli pin moves to 3.5.1 ([#993](https://github.com/risk-sentinel/sparc/issues/993)).
- **Stored values render as text, everywhere** ([#897](https://github.com/risk-sentinel/sparc/issues/897)) — every render site was audited for the pattern, not just the two known cases, and user-content downloads are pinned to `disposition: attachment` with a regression test ([#894](https://github.com/risk-sentinel/sparc/issues/894)).
- **The interface stops fighting the window.** The main navbar overflowed the viewport from 992px to ~1400px on every page ([#1042](https://github.com/risk-sentinel/sparc/issues/1042)); 489 buttons carried bespoke colour classes with no light/dark parity, now one role per button across 13 semantic roles ([#950](https://github.com/risk-sentinel/sparc/issues/950)); the sidebar scrolls independently ([#951](https://github.com/risk-sentinel/sparc/issues/951)); nine views set a page title the layout never yielded, so every tab read "SPARC" ([#991](https://github.com/risk-sentinel/sparc/issues/991)); and saved URLs show a real favicon and link preview ([#936](https://github.com/risk-sentinel/sparc/issues/936)).
- **Authoritative sources are editable** ([#1039](https://github.com/risk-sentinel/sparc/issues/1039)) — the library was create-only, so a typo in an href was permanent. Sources now carry provenance and control references, and `DELETE` archives rather than destroys. A reference resolves against a chosen catalog, because with Rev 4 and Rev 5 both loaded a bare "AC-2" names a control in each.
- Also: field-level help on the remaining edit screens ([#879](https://github.com/risk-sentinel/sparc/issues/879)) and an in-page guide drawer ([#880](https://github.com/risk-sentinel/sparc/issues/880)); filter buttons on index screens ([#908](https://github.com/risk-sentinel/sparc/issues/908)); a profile's controls, parameters and guidance are visible and editable ([#997](https://github.com/risk-sentinel/sparc/issues/997)); `framework` derived at import ([#935](https://github.com/risk-sentinel/sparc/issues/935)); statement sub-parts sort under their parent ([#941](https://github.com/risk-sentinel/sparc/issues/941)); mapping entries are picked rather than typed ([#945](https://github.com/risk-sentinel/sparc/issues/945)); a published profile's parameters are lifecycle-guarded ([#1008](https://github.com/risk-sentinel/sparc/issues/1008)); a single `SPARC_BANNER` variable ([#909](https://github.com/risk-sentinel/sparc/issues/909)); `SPARC_RESOURCES` no longer replaces the shipped list wholesale ([#914](https://github.com/risk-sentinel/sparc/issues/914)); and a reusable two-boundary leveraged reference authorization for E2E and DAST ([#845](https://github.com/risk-sentinel/sparc/issues/845)).

**Behaviour changes:** `DELETE /api/v1/authoritative_sources/:id` **archives** and returns the archived record rather than a bare `204` — a client treating it as destructive will be wrong. OSCAL exports no longer embed every authoritative back-matter resource: a profile export carries catalog plus global resources, an SSP export carries boundary-level ones. Sessions now have an **absolute lifetime**, so a long-lived session is ended rather than carrying stale entitlements indefinitely. Documents can no longer be created without a boundary. `SPARC_BANNER` replaces `SPARC_BANNER_HTML` / `SPARC_BANNER_MESSAGE`, which are deprecated but still read — set `SPARC_BANNER` and the old pair is ignored with a warning. `SPARC_RESOURCES` now augments the shipped list rather than replacing it. OSCAL **1.2.2** is added to the schemas SPARC can validate against; `DEFAULT_VERSION` stays **1.1.2**, so the OSCAL you export is unchanged.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.16.0).

## v1.15.5 -- Catalog Lineage, Boundary Roster Authorization (2026-08-08)

An integrity release. The through-line: **catalogs are the source of truth, and a document that has drifted from its catalog should say so before you publish it, not after.**

- **Catalog lineage, and control membership** ([#911](https://github.com/risk-sentinel/sparc/issues/911)) — a document whose catalog has moved on is reconciled before it can be edited and refused before it can be published, instead of drifting silently from the catalog it claims to follow. A control now answers directly whether it is actually in your baseline, rather than leaving you to infer it. Control identifiers are canonicalised on **every** write path, so the same control cannot enter the system under two spellings. The NIST OSCAL reference set ships inside the image, so lineage and reconciliation work without reaching an external host at runtime.
- **Authorization-boundary rosters require write permission to modify** — a caller without write access on a boundary could change its membership. Roster mutations are now permission-checked, with a request spec asserting that an unauthorized caller is refused.
- **Deferred data migrations actually run, and fail loudly** — they could previously be skipped without surfacing an error, leaving a migration silently unapplied and no one any the wiser.
- **The control source identifier is separate from the NIST reference** ([#912](https://github.com/risk-sentinel/sparc/issues/912)) — a control's originating identifier and its NIST 800-53 reference are distinct fields rather than one overloaded value.
- **A blank control identifier no longer raises an error when deriving a control family** ([#913](https://github.com/risk-sentinel/sparc/issues/913)) — eight call sites guarded this inconsistently; they are now consistent.
- **Evidence upload feedback is unmistakable** ([#902](https://github.com/risk-sentinel/sparc/issues/902), [#903](https://github.com/risk-sentinel/sparc/issues/903)) — and the UI no longer solicits collection provenance it does not use.
- **The admin data-migrations table is reachable by keyboard** — the scrollable region is focusable, satisfying WCAG 2.1 `scrollable-region-focusable`.
- Also: [#915](https://github.com/risk-sentinel/sparc/issues/915) was reviewed and closed with the current behaviour intentionally retained.

**Behaviour changes:** publishing is now **blocked** on a document whose catalog lineage is unreconciled — previously it proceeded. Control identifiers are rewritten to canonical form on every write path, so an identifier stored in a non-canonical spelling will read back canonicalised.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.15.5).

## v1.15.4 -- Consistent Collections, Catalog API, Provisioning Credentials (2026-08-04)

A usability and consistency release. The through-line: **the same task looked different on every screen**, and several things the UI offered could not actually be completed. Sixteen list screens now behave identically, and the gaps found while proving that are fixed rather than filed.

- **One way to browse everything** ([#887](https://github.com/risk-sentinel/sparc/issues/887), [#888](https://github.com/risk-sentinel/sparc/issues/888)) — every collection screen opens as cards with a list toggle, remembers the choice per screen, and offers search, removable filter chips and paging in the same places. Search reached five screens that previously could only be scrolled: control mappings, converters, evidence, federation peers and authoritative sources. A component definition is now findable by its regions, control IDs, capabilities and check IDs, so `us-east` or `AC-2` finds what a title search never would — and the API answers that query identically, which it did not before.
- **Six defects found by testing that work, all fixed in the same release.** The card view first shipped with none of the row's actions, so View, Copy, OSCAL export and Delete vanished from the screen users land on. Searching silently discarded any active filter. `download_oscal_validated` — the route every OSCAL export dropdown's JSON option points at — returned **500** on a schema-invalid document in all seven document types, where its three sibling routes degraded to an explanation. Bulk delete was lost on the boundary card view.
- **Catalog families and controls over the API** ([#895](https://github.com/risk-sentinel/sparc/issues/895)) — CRUD for both, with guidance parameters enumerated to their leaves rather than accepted wholesale, and PATCH that merges rather than replaces.
- **Readable, stable URLs for catalogs, families and controls** ([#881](https://github.com/risk-sentinel/sparc/issues/881)) — addresses you can read, share and keep.
- **SPARC-issued provisioning credentials, a break-glass exemption and a last-admin guard** ([#877](https://github.com/risk-sentinel/sparc/issues/877), [#878](https://github.com/risk-sentinel/sparc/issues/878)) — an admin creating a user now hands over a temporary password that SPARC generates and the user must replace at first sign-in, so no one types a colleague's password into a form. The last remaining Instance Admin can no longer be demoted or disabled.
- **An invalid avatar could lock an account out** ([#857](https://github.com/risk-sentinel/sparc/issues/857), [#892](https://github.com/risk-sentinel/sparc/issues/892)) — the stored image was re-validated on every save, so a bad avatar blocked sign-in *and* blocked an admin from deactivating, disabling or re-credentialing the account. Validation now applies to the image being attached.
- **`SPARC_AUTH_BOUNDARY_ROLES` was not actually configurable** ([#875](https://github.com/risk-sentinel/sparc/issues/875), [#890](https://github.com/risk-sentinel/sparc/issues/890)) — a database enum overrode the setting. The roster also gained an API.
- **Evidence uploads enforce their type server-side** ([#868](https://github.com/risk-sentinel/sparc/issues/868)) — the UI had been able to bypass the executable guard.
- **Container advisories are visible again** ([#873](https://github.com/risk-sentinel/sparc/issues/873)) — the image build gates on a Syft SBOM so RHEL advisories surface rather than being silently missed.
- **UBI9 base refreshed 9.7 → 9.8** — the release scan found six HIGH CVEs whose fixes were already sitting in the current base, so they were taken rather than deferred: gnutls (4), libacl and glib2. Total image findings fall from 207 to 155 with nothing new introduced. Every High that remains is either unfixable upstream (curl, postgresql) or a Ruby default-gem shadow the bundle already overrides.
- Also: inline consent-banner content ([#867](https://github.com/risk-sentinel/sparc/issues/867)), guides that open without discarding work plus field-level help ([#870](https://github.com/risk-sentinel/sparc/issues/870)), and personnel management that stays on the roster screen while you build it ([#869](https://github.com/risk-sentinel/sparc/issues/869)).

**Behaviour changes:** `POST /api/v1/users` **no longer accepts `password` / `password_confirmation`** — and does so silently, since unpermitted parameters do not raise. An existing client still receives `201` while the password it chose is ignored; the account is created with a SPARC-issued temporary password instead. Collection screens now default to **cards** rather than a table, and are paged at 24 items. `SPARC_BANNER_ENABLED` is retired in favour of `SPARC_BANNER_HTML`.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.15.4).

## v1.15.3 -- Control Identifier Consistency, Fail-Closed Database Password, POA&M Generator (2026-07-28)

An integrity and consistency release. The through-line: **the same control could be identified two different ways depending on which document you exported, and nothing would ever tell you.**

- **One canonical control identifier** ([#852](https://github.com/risk-sentinel/sparc/issues/852)) — SPARC carried a dozen ad-hoc control-id transformers, none of which reconciled zero-padding, so `AC-02` and `ac-2` were different strings for one control. A mapping wrote `ac-2-(1)` while every other document wrote `ac-2.1`, and **no validator would ever flag it** because `id-ref` is a plain string in the mapping schema — so mapping entries silently linked to nothing. A control selection of `ac-2` matched nothing against a stored `AC-02`, producing an **empty SAP reported as success**. Normalisation covers form, not vocabulary: `CCI-000213` is normalised in shape and never translated into a NIST control.
- **A missing database password no longer connects anyway** ([#849](https://github.com/risk-sentinel/sparc/issues/849)) — a `SPARC_DB_*` block without a password connected with none at all, so against a server on `trust` auth the app booted, passed health checks and served traffic on an unauthenticated database. Production now refuses to start unless `SPARC_DB_ALLOW_EMPTY_PASSWORD=true` makes it a decision.
- **PIV sign-in behind an ALB** ([#850](https://github.com/risk-sentinel/sparc/issues/850)) — `CGI.unescape` decodes `+` as a space, and base64 uses `+` as data, so every `+` in a gateway-verified certificate was deleted. The corruption passed every internal check; only OpenSSL rejected it.
- **POA&M generator** ([#843](https://github.com/risk-sentinel/sparc/issues/843)) — the terminal artifact of an ATO was the one document with no in-app generator. A SAR's open risks become POA&M items, and anything that cannot form a valid entry is **skipped with a reason** rather than completed on the author's behalf.
- **Standalone SAP generation** ([#844](https://github.com/risk-sentinel/sparc/issues/844)), **structured object-storage keys** ([#830](https://github.com/risk-sentinel/sparc/issues/830)) so prefix-scoped IAM and per-tenant retention are possible, and a **cross-boundary evidence disclosure** ([#851](https://github.com/risk-sentinel/sparc/issues/851)) closed.

**Behaviour changes:** production refuses to start without a database password; exports emit unpadded control ids (`ac-2`, not `ac-02` — both legal, unpadded is what makes cross-document linkage work); new blobs use structured keys while existing ones keep theirs.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.15.3).

## v1.15.2 -- OSCAL Export Conformance, POA&M Integrity, Credential Recovery (2026-07-28)

A correctness and integrity release. The through-line: SPARC could produce documents that were not valid OSCAL, and only find out much later — or never. Each fix moves the failure to the point of entry, and none of them fills a gap by inventing content.

- **Every OSCAL XML export was schema-invalid** ([#827](https://github.com/risk-sentinel/sparc/issues/827)) — the converter emitted children in JSON key order while each OSCAL assembly is an `xs:sequence` with a mandated order, so all seven document types failed their XSD. Ordering was the first of five defects, all the same mistake of treating a *per-type* schema fact as global: attributes (`name` is an attribute of `<prop>` but an element of `<party>`), markup-line vs markup-multiline prose, `xs:simpleContent` text values, and array naming. The ordering table is now generated from the same XSDs the validator uses, with a drift spec so it cannot rot.
- **The ATO package** ([#828](https://github.com/risk-sentinel/sparc/issues/828), [#829](https://github.com/risk-sentinel/sparc/issues/829)) — the manifest was built from the boundary's associations while the archive was built from exports that could fail, so a failed export was skipped silently while the manifest went on naming the missing file. Both now derive from the same results and cannot disagree; omissions are stated with their reason. The package also ships **JSON, YAML and XML** instead of JSON only, each validated against the schema matching its serialization.
- **POA&M integrity** ([#832](https://github.com/risk-sentinel/sparc/issues/832), [#840](https://github.com/risk-sentinel/sparc/issues/840)) — `PoamRisk` validated only `uuid`, and HDF aggregation wrote findings with no OSCAL `target`, so a single aggregation run made the whole POA&M non-exportable. Both are now validated at the point of entry. A `deadline` is required as a SPARC rule: a POA&M with no time commitment is not a plan. Nothing is defaulted or synthesised — pre-existing rows are found with `bin/rails sparc:poam:audit_risks` / `audit_findings`, which deliberately offer no auto-fix.
- **`sar_from_hdf` returned schema-invalid OSCAL unchecked** ([#831](https://github.com/risk-sentinel/sparc/issues/831)) — a consumer got a `200` and a document no OSCAL tool would accept. It now validates first and answers **502** when the upstream converter output does not conform.
- **A forgotten password was unrecoverable** ([#841](https://github.com/risk-sentinel/sparc/issues/841)) — no admin reset, no self-service flow, and the change screen requires the *current* password. Admins can now issue a **temporary password** (works with no outbound mail; the user must replace it at first sign-in) or an **emailed one-time link**. The same release stops the break-glass admin credential drifting out of sync with Secrets Manager.
- **RDS connection from `DB_CREDENTIALS`** ([#834](https://github.com/risk-sentinel/sparc/issues/834)) — `DATABASE_URL` is rendered at deploy time and pins the password, so rotations did nothing until the next redeploy. SPARC now reads the structured secret at boot, so a rotated password takes effect on the next task restart with no IaC change. Database credentials are also redacted from logs by default. See [Configuration](Configuration#database).

**Behaviour changes:** `sar_from_hdf` answers 502 until a fixed hdf-libs is pinned ([mitre/hdf-libs#184](https://github.com/mitre/hdf-libs/issues/184)); POA&M imports reject incomplete risks and findings; incomplete pre-existing POA&M rows are unsaveable until completed; the ATO package contains 3x the files.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.15.2).

## v1.15.1 -- PIV/CAC Login Fix (2026-07-27)

Restores smart-card sign-in, which failed on every browser despite a working card, and supersedes the v1.15.0 image (published unsigned when its build stopped before the signing step).

- **PIV/CAC login** ([#824](https://github.com/risk-sentinel/sparc/issues/824)) — the client certificate forwarded by the TLS proxy was rejected as unreadable, so users who selected their certificate and entered their PIN were told "No smart card certificate was presented". The certificate is now reassembled from the forwarded header regardless of how the proxy encodes it (URL-escaped, header-folded, or with the PEM markers stripped), and diagnostics record the certificate's *shape* only — never the certificate itself.
- **Consent banner persistence** — acceptance is remembered for the browser session. Re-firing on every page load was interposing between the certificate-bearing request and `/auth/piv`, which is what made PIV login impossible; session scope keeps the AC-8 notice without breaking authentication.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.15.1).

## v1.15.0 -- HDF Aggregation: Re-occurrence Lifecycle + Amendment Approval + Document Aggregation (2026-07-26)

Extends HDF triage from a per-scan worklist into an audit-ready, ATO-integrated flow. Scans are tied to the component they assessed, kept as history with a re-occurrence lifecycle, gated by an approval + ODP-validity flow, and folded into the boundary's assessment documents.

- **Audit-ready scan history + re-occurrence lifecycle** ([#811](https://github.com/risk-sentinel/sparc/issues/811)) — each ingest records its **Target / CDEF** and **Scope** (target-specific vs boundary-wide), and findings are kept per-scan-run as history (`current` flag) rather than overwritten. Every finding carries a lifecycle status — new / carried_forward / **re_failed** (failing again at worse severity) / expired / superseded — computed against the prior current scan. The triage board defaults to the current scan with an *Include history* toggle, a Component column, lifecycle badges, and a re-failed banner.
- **Amendment approval + ODP validity** ([#809](https://github.com/risk-sentinel/sparc/issues/809)) — a disposition is a proposed amendment that only suppresses a finding once **approved** (by an admin or a role granted the new `amendment.approve` permission) *and* within its **validity window**. The window comes from the boundary profile's ODP, else a new admin **Remediation Timelines** SLA table (baseline × NIST criticality → days); an active POA&M for the control means no expiry. Amendments record both decider and approver.
- **Aggregate into SSP / SAP / SAR / POA&M** ([#809](https://github.com/risk-sentinel/sparc/issues/809)) — an **Aggregate** action (sync or async job) maps findings to controls via their HDF `tags.nist`, writes a non-destructive `hdf_scan_result` annotation on SSP/SAP/SAR controls, and opens POA&M items for un-suppressed failures.
- **Signed HDF package export** ([#809](https://github.com/risk-sentinel/sparc/issues/809)) — a single HMAC-SHA256 signed bundle (amendments + findings + dispositions), keyed from `SPARC_HASH`, that a consumer can archive or feed downstream. Full `Api::V1` surface for every new action. See [User Guide: HDF Amendment Triage](User-Guide-HDF-Amendment-Triage).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.15.0).

## v1.14.0 -- HDF Amendment Triage (Scanner Finding Disposition) (2026-07-25)

Turn raw scanner output into auditable disposition decisions. SPARC becomes the translation engine + human-in-the-loop UI between a tenant's scanners and their CI security gate.

- **HDF ingest + triage + amendments export** ([#447](https://github.com/risk-sentinel/sparc/issues/447)) — upload scanner findings in Heimdall Data Format (single scan or a `saf convert` bundle), triage each failed control into one of the seven HDF v3.4.0 override kinds (falsePositive / waiver / poam / vendorDependency / inherited / riskAdjustment / operationalRequirement) with an evidence / POA&M / attestation / risk-assessment linkage and provenance hash, then export a deterministic per-boundary **HDF Amendments** document your CI applies with `hdf amend apply` before its `saf validate threshold` gate. Ingest is idempotent by `(boundary, control_id)` so dispositions survive re-scans; the export validates itself via `hdf amend verify`. The #244 severity policy is enforced (no waiver/downgrade on CRITICAL). New models `ScanRun` / `ScannerFinding` / `FindingDisposition` / `RiskAssessment`; full `Api::V1` surface + a boundary-scoped triage UI. See [User Guide: HDF Amendment Triage](User-Guide-HDF-Amendment-Triage).
- **Follow-on** — aggregating consumer HDF evidence + amendments into SSP / SAP / SAR / POA&M is tracked in [#809](https://github.com/risk-sentinel/sparc/issues/809).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.14.0).

## v1.13.2 -- Phishing-Resistant Authentication Enforcement (2026-07-25)

The **enforcement layer** over the MFA foundation from v1.13.0 and v1.13.1 — the controls an operator uses to *require* strong authentication org-wide. All new controls are **off by default**: existing deployments upgrade with no behaviour change and no configuration required.

- **Mandatory FIDO2 enrolment gate** ([#802](https://github.com/risk-sentinel/sparc/issues/802)) — `SPARC_REQUIRE_FIDO2` both enables FIDO2 and sets who must enrol a key before using the app (`off` / `local` / `all`). Users without a key are redirected to security-key management until they enrol; the break-glass admin and service accounts are exempt.
- **Require phishing-resistant sign-in** ([#805](https://github.com/risk-sentinel/sparc/issues/805)) — `SPARC_REQUIRE_AUTH_METHODS` is an allowlist of accepted login methods (e.g. `oidc,piv`). Anyone authenticating by a method not on the list is signed out with a clear message.
- Certificate-policy filtering for accepted smart cards, and the last raw-XML upload path closed.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.13.2).

## v1.13.1 -- Configuration Simplification, TLS/Storage Posture, Help Center (2026-07-24)

A configuration-simplification and documentation release: **reduce what operators must set** by inferring and deriving configuration rather than requiring it. Nothing that worked before stops working — legacy variables remain honoured as fallbacks except where called out as breaking.

- **Configuration simplification** ([#785](https://github.com/risk-sentinel/sparc/issues/785), [#789](https://github.com/risk-sentinel/sparc/issues/789), [#791](https://github.com/risk-sentinel/sparc/issues/791), [#793](https://github.com/risk-sentinel/sparc/issues/793)) — prompted by a real deployment setting ~97 env vars, about half redundant. Enable-flags are inferred from credential presence, `DATABASE_URL` becomes the single preferred database source, and `SPARC_STORAGE_URL` the single object-storage variable.
- **Breaking posture changes to review before upgrading** — database `sslmode` floored at `require` in production (SC-8); object storage defaults to local disk and **production refuses to boot on it**, because an ECS/EKS container filesystem is ephemeral and uploads are silently lost on redeploy (CP-9, SI-12); the rate-limiting kill switch was **removed** in favour of a CIDR safelist; document approval now defaults on.
- **PIV/CAC identity mapping is configurable** ([#790](https://github.com/risk-sentinel/sparc/issues/790)) — `SPARC_PIV_IDENTITY_SOURCE` selects how identity is extracted rather than assuming one DoD certificate shape. Proven end to end against both DoD and non-DoD shapes.
- **In-app Help Center and User Guides** ([#781](https://github.com/risk-sentinel/sparc/issues/781), [#784](https://github.com/risk-sentinel/sparc/issues/784)) — the guides ship both as wiki pages with screenshots and in-app at `/help`.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.13.1).

## v1.13.0 -- FIDO2 + PIV Authentication (App-Native MFA) (2026-07-21)

SPARC's first **app-native multi-factor authentication** — phishing-resistant and DoD-ready. A FIDO2 security key or a CAC/PIV smart card + PIN is now a complete, single-step login.

- **FIDO2 / WebAuthn passwordless sign-in** ([#779](https://github.com/risk-sentinel/sparc/issues/779)) — register a security key (YubiKey, Feitian, Token2, platform authenticators) with a PIN and sign in with no password; possession + knowledge in one ceremony satisfies MFA on its own. Authenticator-agnostic, usernameless with an email-first fallback; lockout recovery is an admin key-reset (no self-service codes by design). Enable with `SPARC_FIDO2_ENABLED`. See [Authentication and MFA](Authentication-and-MFA) and [User Guide: Security Keys](User-Guide-Security-Keys).
- **PIV / CAC smart-card sign-in** ([#779](https://github.com/risk-sentinel/sparc/issues/779)) — accepts a DoD PIV/CAC certificate, delivering **NIST IA-2(12) "Acceptance of PIV Credentials"**. The mTLS handshake + DoD PKI validation happen at the gateway (ALB/nginx, [sparc-iac#559](https://github.com/risk-sentinel/sparc-iac/issues/559)); SPARC consumes the validated cert, maps the EDIPI/email to a user, and fails closed unless the gateway attests verification. Enable with `SPARC_ENABLE_PIV`.
- **FIDO U2F** — covered for free via WebAuthn back-compat (non-resident second factor).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.13.0).

## v1.12.3 -- Outbound-TLS Trust: LDAP Verify, Custom-CA, Proxy Egress (2026-07-20)

Hardening release. SPARC can now run in a locked-down enterprise or DoD environment (private CAs, a mandated TLS egress proxy, a verified LDAPS directory) **without weakening any verification** — closing the three gaps found by the v1.12.2 outbound-TLS audit.

- **LDAP verifies the directory server certificate** ([#773](https://github.com/risk-sentinel/sparc/issues/773)) — `simple_tls`/`start_tls` now verify with `VERIFY_PEER` by default (previously `VERIFY_NONE`, leaving bind credentials MITM-open). Supply the directory CA via `SPARC_LDAP_CA_FILE` or the container trust store; `SPARC_LDAP_TLS_VERIFY=false` is an env-gated, loudly-logged opt-out for legacy internal directories.
- **Custom / private-CA container trust** ([#774](https://github.com/risk-sentinel/sparc/issues/774)) — trust a private, corporate-proxy, or DoD-PKI CA via a runtime mount (`SPARC_EXTRA_CA_CERTS`, default `/rails/certs`) or a build-time bake (`certs/` → `update-ca-trust`). Folds into the OpenSSL trust store so **every** outbound client benefits (Net::HTTP, AWS SDK, and the LDAP default store); public CAs stay trusted.
- **Proxy-aware outbound HTTP** ([#775](https://github.com/risk-sentinel/sparc/issues/775)) — all outbound calls honor `HTTPS_PROXY`/`HTTP_PROXY`/`NO_PROXY` scheme-strictly via a shared `SparcHttp` client.

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.12.3).

## v1.12.2 -- Evidence API, hdf-cli 3.4.1, Boundary/Organization Management (2026-07-20)

A feature + fix patch release bundling eight PRs. Highlights:

- **Evidence API** ([#756](https://github.com/risk-sentinel/sparc/issues/756)) — evidence is fully manageable over REST (create, update, file-upload, associate with controls); document-scoped control links drive **OSCAL back-matter** via the durable `/artifacts/:uuid` resolver. Uploads guarded by an executable-signature deny-list + size cap (SI-10); `collected_at`/`collected_by` server-recorded (AU-10). See [API Reference §Evidence](API-Reference#evidence-v1122).
- **hdf-cli 3.2.0 → 3.4.1** ([#764](https://github.com/risk-sentinel/sparc/issues/764)) — moves the HDF↔OSCAL bridge off two silent data-corruption defects (fabricated POA&M expiry dates; conversion-time-stamped SARs) and drops the obsolete `baselines` injection. POA&M inputs to the amendments path now require `risks[].deadline`.
- **Boundary & organization management** ([#770](https://github.com/risk-sentinel/sparc/issues/770)) — configurable environments (`SPARC_ENVIRONMENTS_LIST`, six RMF defaults); a unified boundary Personnel Roster (admin-assigned + legacy memberships, AC-3); organization↔boundary association with an org-admin/instance-admin authorization matrix (AC-3/AC-6); and three UI fixes (CDEF filter on the environment form, uniform clickable Artifact Summary tiles, boundary-scoped artifact management). See [RBAC](RBAC#organization--boundary-assignment) and [Configuration](Configuration).
- **SonarCloud reliability** ([#762](https://github.com/risk-sentinel/sparc/issues/762)) — 9 fixes (keyboard-operable summary chips, no page-scroll on Space, table row headers, bounded STIG-parser regex); remaining findings triaged FP/won't-fix.
- **Admin: Create User** ([#755](https://github.com/risk-sentinel/sparc/issues/755)) over the shared provisioning service.
- **Security & deps** — `rails-html-sanitizer` 1.7.1 remediates an XSS advisory (GHSA-cj75-f6xr-r4g7, [#767](https://github.com/risk-sentinel/sparc/pull/767)); the scanner-findings audit was reconciled against the UBI9 prod image ([#777](https://github.com/risk-sentinel/sparc/pull/777)); GH Actions + AWS SDK bumps ([#768](https://github.com/risk-sentinel/sparc/pull/768)/[#769](https://github.com/risk-sentinel/sparc/pull/769)).

[Full release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.12.2).

## v1.12.1 -- UBI9 UTF-8 Locale Hotfix (2026-07-18)

Production hotfix for the v1.12.0 UBI9 image. Fixes **HTTP 500 on all full-layout pages** (including `/login`) whenever `SPARC_HEADER_TEXT` (the rules-of-behavior header) — or any operator env var rendered into a page, including the consent banner — contained **non-ASCII characters**. Root cause: UBI9 minimal ships no UTF-8 locale, so Ruby tags `ENV[]` values as BINARY (ASCII-8BIT) and rendering them into the UTF-8 layout raised `Encoding::CompatibilityError`; the prior Debian base set `LANG=C.UTF-8` implicitly, masking it. Adds `LANG`/`LC_ALL=C.UTF-8` to both build stages plus a **build-time guard** asserting `Encoding.default_external == UTF-8` so it can't silently regress ([#750](https://github.com/risk-sentinel/sparc/issues/750)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.12.1).

## v1.12.0 -- UBI9 Production Base-Image Cutover (2026-07-17)

Migrates the production image from Debian `ruby:slim` to **Red Hat UBI9** (Iron Bank / DISA-aligned), compiling Ruby + jemalloc from source and retiring the recurring Debian `perl`/`glibc` CVE-disposition treadmill ([#742](https://github.com/risk-sentinel/sparc/issues/742)). Multi-arch (amd64 + arm64), signed and SBOM-attested. **Known issue** (fixed in v1.12.1): non-ASCII header/banner text returns HTTP 500 on this image. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.12.0).

## v1.11.1 -- Boundary-Scoped Document Access + Scan Tooling Hardening (2026-07-16)

Security release. Enforces **boundary-scoped access** across SSP, SAR, SAP, POA&M, Evidence, and CDEF — authenticated users only see and act on documents in the authorization boundaries they can access; global (nil-boundary) documents remain open. The web UI now enforces the same rules as the API via `BoundaryScopedDocument` (NIST AC-3) ([#738](https://github.com/risk-sentinel/sparc/issues/738), [#739](https://github.com/risk-sentinel/sparc/issues/739)). Adds evidence validity guards (system-recorded UTC provenance), SSP metadata enrichment sourced from canonical SPARC locations ([#737](https://github.com/risk-sentinel/sparc/issues/737)), and supply-chain/scan tooling hardening ([#743](https://github.com/risk-sentinel/sparc/issues/743)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.11.1).

## v1.11.0 -- Public-Surface Hardening + SonarCloud Remediation + Accessibility (2026-07-13)

Public-surface hardening plus the SonarCloud code-quality remediation and a large accessibility pass; no database migrations. **One behavior change** (opt-out via config): the **Controls layer is now gated behind authentication, secure-by-default** — Control Catalogs, Baselines, and Mappings are no longer public. A new `SPARC_PUBLIC_CATALOGS` flag (default `false`) lets deployments that front SPARC with their own network auth opt back into public sharing (#726, NIST AC-3). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.11.0).

## v1.10.2 -- ODP Tooling, Artifact Lifecycle & CSP Hardening (2026-07-11)

Feature + hardening release. Adds **bulk ODP (Organization-Defined Parameter) import** for baselines/profiles — upload values as JSON / YAML / XML and preview a non-destructive diff (changed / unchanged / unknown / invalid) before applying, via `POST /api/v1/profile_documents/:id/parameters/import/{preview,confirm}`. Includes artifact-lifecycle and CSP hardening. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.10.2).

## v1.10.1 -- OSCAL-Aligned Control-Field Naming (2026-07-02)

Maintenance release. Standardizes internal control-field naming to neutral, OSCAL-aligned identifiers for closer alignment with the OSCAL standard. A transparent data migration updates existing records automatically on deploy — **no operator action required**. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.10.1).

## v1.10.0 -- Environment Header, Durable Artifact References & Index Search (2026-06-30)

Minor release. Adds a configurable **site-wide environment header bar** to label a deployment and its rules-of-use, via `SPARC_HEADER_TEXT` / `SPARC_HEADER_TEXT_COLOR` / `SPARC_HEADER_HIGHLIGHT_COLOR` (WCAG-passing defaults; operator colors honored as-is) ([#682](https://github.com/risk-sentinel/sparc/issues/682)). Also adds durable artifact references and document index search. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.10.0).

## v1.9.1 -- POA&M-from-Amendments + Security Remediations (2026-06-28)

Cleanup on v1.9.0. Restores OSCAL POA&M generation under hdf-cli 3.2.0 via the new `POST /api/v1/oscal/poam_from_amendments` endpoint (`hdf convert --from hdf-amendments --to oscal-poam`) — the supported replacement for the removed direct `hdf → oscal-poam` converter ([#663](https://github.com/risk-sentinel/sparc/issues/663)). Ships as a full API-first surface (shared service + audit event + request/contract specs + INVENTORY/Postman entries), plus security remediations and an accessibility fix. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.9.1).

## v1.9.0 -- Document Review & Approval Workflow (2026-06-26)

Minor release. Adds a **document review & approval workflow** — a new `Approvable` model, review queue, and `BaselineReviewService` / `DocumentApprovalService`, gated by `SPARC_REQUIRE_DOCUMENT_APPROVAL` (default off, so existing publish flows are unchanged until an org opts in) ([#640](https://github.com/risk-sentinel/sparc/issues/640), #630–634). Also adds **authoritative sources & federation** — add/import an authoritative source, plus a release-validation gate (API-coverage + nav CSP sweep) ([#657](https://github.com/risk-sentinel/sparc/issues/657), [#646](https://github.com/risk-sentinel/sparc/issues/646)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.9.0).

## v1.8.10 -- Container CVE Baseline, SCA SBOM Producer & API Pending Fix (2026-06-11)

First release since v1.8.6. Bundles a **container CVE-baseline remediation** (openssl patch, Ruby default-gem CVE pins, oauth2 bump; #621), an **org-wide SCA SBOM producer** that emits CycloneDX to S3 on push-to-main + daily via the shared container-build-sign workflows (#619), and a fix for **API-created documents stuck in `pending`** — metadata-only API creates now resolve to `completed`, with a new `StuckDocumentReaperJob` failing genuinely-stalled parses (#618). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.10).

## v1.8.6 -- UI Accessibility (WCAG 2.1 AA) + UI Test Net (2026-06-03)

Accessibility + test-infrastructure release. Ships the **Section 508 / WCAG 2.1 AA** burndown ([#599](https://github.com/risk-sentinel/sparc/issues/599), [#602](https://github.com/risk-sentinel/sparc/issues/602)): a WORM (Write-Once, Read-Many) color architecture where semantic helper keys and single-source `.sparc-status` / `.sparc-heading` components own all contrast — views carry no badge/heading hex. **0 axe color-contrast / select-name / label / meta-refresh violations** across the 20 core pages in both light and dark themes. Adds the **UI Test Net** ([#572](https://github.com/risk-sentinel/sparc/issues/572)): Layer 2 Playwright post-deploy smoke and Layer 3 axe-core accessibility ratchet. Dependency patches incl. **puma 8.0.1 → 8.0.2** (PROXY-protocol-v1 injection hardening, [#601](https://github.com/risk-sentinel/sparc/issues/601)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.6).

## v1.8.5 -- Chromium OAuth Login Fix + DB-Enforced Email Uniqueness (2026-05-29)

Patch release. Restores SSO login in Chromium browsers — the global CSP `form-action 'self'` was blocking the OmniAuth → IdP redirect (Chromium enforces `form-action` on every redirect hop; Firefox does not), so login now relaxes `form-action` to the **configured IdP origins only** ([#593](https://github.com/risk-sentinel/sparc/issues/593)). Adds **database-enforced case-insensitive email uniqueness** via a functional `UNIQUE` index on `LOWER(email)`, plus two base-image `perl` CVE dispositions. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.5).

## v1.8.4 -- API Session-from-Token Cookie Bridge (2026-05-27)

Closes [#573](https://github.com/risk-sentinel/sparc/issues/573) (Layer 2 prerequisite of the UI-testing umbrella [#572](https://github.com/risk-sentinel/sparc/issues/572)). Adds `POST /api/v1/sessions/from_token`, which exchanges a SPARC API Bearer token (or OIDC JWT) for a Rails session cookie so headless test runners (Playwright, Cypress, Chromium) can drive the UI as an authenticated user without scraping the login form. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.4).

## v1.8.3 -- Deferred Data Migrations (2026-05-27)

Architectural fix removing the deploy kill-loop class of bug. Any `ActiveRecord::Migration` marked `include DeferredDataMigration` registers at `db:migrate` time (fast — no data work) and runs its body post-boot via an in-Puma Solid Queue job. The container binds its port and passes ECS health checks within seconds even on multi-minute data migrations. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.3).

## v1.8.2 -- Critical: Back-Matter Promotion UUID Collision Fix (2026-05-27)

Production hotfix. `back_matter_resources.uuid` carries a **global** unique index, but v1.8.0's promotion stored the source OSCAL uuid directly as `BMR.uuid` — two documents legitimately referencing the same source uuid (common across SSP/SAR/SAP/CDEF for shared NIST 800-53 references) crashed the second INSERT mid-migration. Resolves the `Uuid has already been taken` deploy failure. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.2).

## v1.8.1 -- Login OIDC Tab CSP Regression Hotfix (2026-05-27)

Production hotfix. The v1.7.0 CSP ([#514](https://github.com/risk-sentinel/sparc/issues/514)) enforced `script-src` with no `'unsafe-inline'`; the login page's tab switching used inline `onclick=` handlers (not nonce-exempt), so users with both local + OIDC/LDAP enabled could not click the Okta/LDAP tabs. Tab handlers moved to nonce'd scripts. Also captures `login_failure` reason codes. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.1).

## v1.8.0 -- CdefMutationService + Back-Matter Promotion (2026-05-27)

Minor release. Every CDEF mutation now funnels through **`CdefMutationService`**, which validates the post-mutation OSCAL against the NIST component-definition v1.1.2 schema **before** the transaction commits — an invalid result is rejected pre-commit instead of silently persisting. OSCAL back-matter is **promoted** out of the legacy `import_metadata["back_matter"]` stash to first-class `BackMatterResource` rows across SSP / SAR / SAP / Profile / POA&M, with `BackMatterResourceChange` audit rows on mutation. Bundles [#498](https://github.com/risk-sentinel/sparc/issues/498), [#581](https://github.com/risk-sentinel/sparc/issues/581), [#582](https://github.com/risk-sentinel/sparc/issues/582), [#583](https://github.com/risk-sentinel/sparc/issues/583), [#584](https://github.com/risk-sentinel/sparc/issues/584). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.8.0).

## v1.7.4 -- Nested-Route id-or-slug + RBAC Permission Gating (2026-05-26)

Patch release closing the last two API contract-drift bugs from the [#433](https://github.com/risk-sentinel/sparc/issues/433) test suite. The `authorization_boundaries` controller and every nested controller under it now accept **either an id or a slug** in the URL ([#574](https://github.com/risk-sentinel/sparc/issues/574)), plus RBAC permission-gating fixes. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.7.4).

## v1.7.3 -- API Contract + Compliance Drift Bundle (2026-05-26)

Patch release fixing five prod drift bugs surfaced by the [#433](https://github.com/risk-sentinel/sparc/issues/433) content-style tests. Notably, five `#update` endpoints (cdef_documents, control_catalogs, control_mappings, profile_documents, and the SSP/SAR/SAP/POA&M document base) now return the **detailed** serialization so callers can read-after-write to confirm a change ([#555](https://github.com/risk-sentinel/sparc/issues/555)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.7.3).

## v1.7.2 -- Pagination + Processing-Banner Trap + CI Fix (2026-05-24)

Patch release. `Api::V1::BaseController#paginate` now reads `params[:items]` / `params[:per_page]` (previously ignored, so every index returned the default) with a clamp at `MAX_PAGINATION_LIMIT = 200` to block `?items=999999` DoS attempts ([#549](https://github.com/risk-sentinel/sparc/issues/549)). Includes a processing-banner fix and a critical CI workflow fix that unblocks image publication. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.7.2).

## v1.7.1 -- Prod Bug Fixes Unblocking API Test Suite (2026-05-24)

Patch release covering three prod issues surfaced during [#433](https://github.com/risk-sentinel/sparc/issues/433) API testing against `sparc.risk-sentinel.org`. Headline: recovers the `cloned_from_id` column on `cdef_documents` (lost on databases that crossed the [#470](https://github.com/risk-sentinel/sparc/issues/470) squash boundary), fixing a 500 on every `/api/v1/cdef_documents` verb ([#537](https://github.com/risk-sentinel/sparc/issues/537)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.7.1).

## v1.6.6 -- Hotfix: SeedRunner Converters Version Bump (2026-05-19)

Two-line deploy hotfix ([#495](https://github.com/risk-sentinel/sparc/pull/495)). v1.6.5 added new `converters` seed sections but did not bump `SeedRunner::CURRENT_VERSIONS["converters"]`, so production deploys skipped the section and the new `aws_config_to_nist` Converter never appeared. Bumps `converters` `1.2.0 → 1.3.0`. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.6.6).

## v1.6.5 -- Decoupled AWS Converters with Refresh UI (2026-05-19)

Cleans up the v1.6.4 AWS Labs bootstrap initializer (`ApplicationRecord` autoload `NameError` + 3×-per-boot firing, [#492](https://github.com/risk-sentinel/sparc/issues/492)) and splits the v1.6.4 composite AWS converter into two first-class converters (`aws_config_to_nist`, `aws_security_hub_to_nist`) that operators can **refresh independently** from the converter management page ([#494](https://github.com/risk-sentinel/sparc/issues/494)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.6.5).

## v1.6.4 -- AWS Labs CDEF Bootstrap + Admin Refresh Button (2026-05-18)

Patch release delivering the operator-facing half of AWS Labs CDEF runtime ingestion ([#466](https://github.com/risk-sentinel/sparc/issues/466)). A new initializer enqueues `AwsLabsCdefRefreshJob` on the first boot where `SPARC_AWS_LABS_CDEF_ENABLED=true` and no AWS-Labs rows exist, so tenants don't wait for the weekly tick ([#487](https://github.com/risk-sentinel/sparc/issues/487)). Bundles a `faraday` security bump and a `thruster` patch. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.6.4).

## v1.6.3 -- Apache-2.0 License Harmonization (2026-05-18)

Legal-terms harmonization. The top-level `LICENSE` is now **Apache License 2.0**, matching what `NOTICE`, `THIRD_PARTY_NOTICES.md`, the component dispositions, and the `LICENSES/` texts had assumed since v1.6.0 — chosen for its express patent grant and NOTICE provision ([#483](https://github.com/risk-sentinel/sparc/issues/483)). Ships alongside the [#481](https://github.com/risk-sentinel/sparc/issues/481) unmapped-component triage. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.6.3).

## v1.6.2 -- Open-Source Readiness: License Inventory + Policy (2026-05-18)

No new app features — the infrastructure of supply-chain transparency. Consolidates three CycloneDX SBOMs into a canonical license inventory (`license-inventory.json` / `.md`), adds declarative `license-policy.yml` + per-component `license-dispositions.yml` (policy-as-code), enables Trivy `--scanners license`, and removes the only GPL-3.0 runtime dependency ([#472](https://github.com/risk-sentinel/sparc/issues/472)). [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.6.2).

## v1.6.1 -- SBOM-Driven SCA, AWS Labs CDEFs, SAF CLI Hardening (2026-05-17)

Maintenance + capability release. Adds **Grype** SBOM vulnerability scanning consuming the CycloneDX SBOMs (SARIF + HDF, [#461](https://github.com/risk-sentinel/sparc/issues/461)), hardens HDF normalization (Node 22 pin + cdxgen JSON SBOM, [#463](https://github.com/risk-sentinel/sparc/issues/463)), and clears the dependency-bump backlog with the second migration squash. [Release notes](https://github.com/risk-sentinel/sparc/releases/tag/v1.6.1).

## v1.6.0 -- HDF ↔ OSCAL Translation Bridge, CMS Attestation Export & OSCAL Export Hardening (2026-05-08)

Minor release. Ships the [#449](https://github.com/risk-sentinel/sparc/issues/449) **HDF ↔ OSCAL translation bridge** — three stateless API endpoints that let tenant compliance pipelines move scan data between the HDF and OSCAL ecosystems without managing the `hdf` CLI on their side. Bundled with [#440](https://github.com/risk-sentinel/sparc/issues/440) **CMS attestation export**, [#451](https://github.com/risk-sentinel/sparc/issues/451) **OSCAL export schema-validation hardening + uniform error UX**, and [#453](https://github.com/risk-sentinel/sparc/issues/453) **OSCAL schemas baked into the container** (decouples runtime validation from NIST GitHub availability — multi-version validation now works air-gapped). **No breaking changes**; existing deployments upgrade in place.

Full release notes (with verification evidence) live on the [v1.6.0 GitHub release page](https://github.com/risk-sentinel/sparc/releases/tag/v1.6.0).

### Highlights

- **HDF ↔ OSCAL translation bridge ([#449](https://github.com/risk-sentinel/sparc/issues/449))** — three new authenticated endpoints under `/api/v1/`:
  - `POST oscal/sar_from_hdf` — HDF results → OSCAL Assessment Results
  - `POST oscal/poam_from_hdf` — HDF results → OSCAL Plan of Action and Milestones
  - `POST hdf/amendments_from_oscal_poam` — OSCAL POA&M → HDF Amendments JSON (round-tripped through `hdf amend verify` before serving)
- **Optional Evidence back-matter enrichment** — pass `?authorization_boundary_id=N` to either OSCAL emission endpoint and SPARC merges the boundary's Evidence + Attestation records into the OSCAL output as `back-matter.resources[]` (with control-id, attestation provenance, and rlinks). Requires `evidence.read` on the boundary.
- **`hdf` binary baked into the SPARC container** — `bin/install-hdf.sh` provisions MITRE hdf-libs v3.1.0 from GitHub releases, SHA-256 verified against `checksums.txt`. Same script used by the security_gate CI job; bumping `HDF_LIBS_VERSION` updates both surfaces.
- **CMS attestation JSON export ([#440](https://github.com/risk-sentinel/sparc/issues/440))** — `Api::V1::AttestationsController#export` emits SPARC attestations in the canonical CMS / SAF CLI 6-field schema, denormalized one record per linked control_id. New `frequency` + `status` columns on `attestations` align SPARC with the upstream pattern without forking the internal model.

### Added

- `app/services/hdf_runner.rb` — Ruby subprocess wrapper centralizing all `hdf` CLI invocations (convert / validate / info / stats / amend_verify / amend_apply / version) with structured error class
- `app/services/hdf_oscal_translation_service.rb` — three translation flows + back-matter enrichment helpers
- `app/controllers/api/v1/translations_controller.rb` — public REST surface for the translation bridge
- `app/services/cms_attestation_export_service.rb` — emits CMS attestation JSON (one record per linked control)
- `app/controllers/api/v1/attestations_controller.rb` — fills the existing UI-only API gap; CRUD + `:export`
- `bin/install-hdf.sh` — single source of truth for hdf-cli install (Dockerfile + CI + local dev)
- `docs/compliance/hdf-oscal-bridge-demo.md` — pipeline-only curl demo for the translation surface

### Changed

- `Dockerfile` bakes the verified `hdf` binary into `/usr/local/bin/` via the bootstrap stage (no curl/gnupg in the production image)
- `.github/workflows/security.yml` security_gate now uses `bin/install-hdf.sh` instead of an inline curl-tar block
- `app/models/attestation.rb` gains `frequency` + `status` columns and inclusion validators
- `attestations` UI form gains frequency + status selects
- NIST mapping (CA-2, CA-7, RA-3, SI-2) updated for the new translation surface and CMS export

### Fixed (#451)

- **OSCAL export schema-validation leak** — `OscalMetadata#build_oscal_metadata` was merging the entire `metadata_extra` blob into OSCAL output. ProgressTrackable's `processing_stage` / `processing_message` / `processing_*_at` keys leaked into metadata and tripped schema validation. Switched to `slice(*METADATA_EXTRA_KEYS)` allowlist — covers every document type that includes the concern. Version-agnostic.
- **YAML/XML download 500s** — `download_yaml` / `download_xml` across CDEF, SSP, SAR, POAM, Profile, SAP, and Catalog now rescue `OscalValidationError` and redirect with a flash message that includes the `?skip_validation=1` escape hatch, matching the existing `download_oscal` UX.
- **Inconsistent error UX across views** — six index views (CDEF, SSP, SAR, POAM, Profile, SAP) replaced their inline plain-link export dropdowns with the shared `_oscal_export_dropdown` partial. The Stimulus controller's new `connect()` hook reads `?oscal_validation_failed=1&oscal_format=…` from the redirected show page and auto-opens the validation modal so direct-URL hits land in the same modal as dropdown clicks. Every human-facing path → same modal, same specific errors.

### Schema infrastructure (#453)

- **OSCAL schemas baked into the container** — new `oscal:bundle_schemas` rake task downloads all 5 supported versions (1.1.1 / 1.1.2 / 1.1.3 / 1.2.0 / 1.2.1) × 8 document types from NIST GitHub release assets at Docker build time and writes them to `lib/oscal_schemas_bundle/v<version>/<file>` plus a `manifest.json` with SHA-256 checksums. `oscal:seed_schemas` extended with three-tier fallback: bundle (offline, checksum-verified) → NIST GitHub fetch → legacy disk fallback. Air-gapped deployments validate against all 5 versions without runtime network dependency.
- **Two pre-existing bugs fixed in passing**: `OscalSchema::NIST_SCHEMA_URL_TEMPLATE` was pointing at a `raw.githubusercontent.com/.../json/schema/...` path that NIST never published — every fetch was 404'ing and silently falling back to disk; only v1.1.2 was ever loaded into the DB. URL corrected to the GitHub release-asset path. `DOCUMENT_TYPE_MAP` had `oscal_component-definition_schema.json` for component-definition; NIST publishes it as `oscal_component_schema.json` — corrected to match the validator's `SCHEMA_MAP`.

### Migrations

- `add_frequency_and_status_to_attestations` — adds `frequency` (string, nullable) + `status` (string, default `"passed"`, NOT NULL) + index on `status`. Backwards-compatible; existing rows default to `passed`.

### Verified

- `bundle exec rspec` — 2150+ examples, 0 failures, 2 pending (real-binary integration specs gated on `hdf` being on PATH)
- `bundle exec rubocop` — clean on changed files
- `bundle exec brakeman` — clean (2 ignored, 0 active)
- HDF binary install script verified against MITRE release SHA-256
- OSCAL schema bundle verified end-to-end: 37 schemas downloaded, 37 SHA-256 verified at seed time, 37 loaded into the DB

---

## v1.5.0 -- API Test Suite, Org Migration & Dependency Hardening (2026-05-04)

Minor release. Ships the comprehensive Python pytest API test suite ([#413](https://github.com/risk-sentinel/sparc/issues/413), [PR #432](https://github.com/risk-sentinel/sparc/pull/432) — 247 tests across 18 modules covering every documented endpoint), completes the GitHub org migration to `risk-sentinel` ([#430](https://github.com/risk-sentinel/sparc/issues/430)), and absorbs a wave of dependency security patches and bumps. **No breaking changes** to SPARC user-visible behavior — existing deployments upgrade in place.

Full release notes (with verification evidence and audit context) on the [v1.5.0 GitHub release page](https://github.com/risk-sentinel/sparc/releases/tag/v1.5.0).

### Highlights

- **Python pytest API test suite** — 247 tests, 18 modules, all 95 endpoints covered. Lives at `tests/api/`. ([#413](https://github.com/risk-sentinel/sparc/issues/413), [PR #432](https://github.com/risk-sentinel/sparc/pull/432))
- **GitHub org migration** — `Rebel-Raiders/sparc` → `risk-sentinel/sparc`. Workflows, cosign identity regex, cross-repo dispatch, docs, wiki, compliance CDEFs all retargeted. ([#430](https://github.com/risk-sentinel/sparc/issues/430), [PR #434](https://github.com/risk-sentinel/sparc/pull/434))
- **Security patches** — `net-imap` STARTTLS-stripping (GHSA-vcgp-9326-pqcp) + CRLF injection (GHSA-75xq-5h9v-w6px, GHSA-hm49-wcqc-g2xg) ([PR #438](https://github.com/risk-sentinel/sparc/pull/438)); `erb` defense-in-depth against `Marshal.load` of attacker-controlled ERB instances ([PR #410](https://github.com/risk-sentinel/sparc/pull/410)).
- **`jwt` major bump** — 2.10.2 → 3.1.2. SPARC's JWT consumer surface verified compatible (only one file uses the gem); new regression spec covers happy + rejection paths. ([PR #289](https://github.com/risk-sentinel/sparc/pull/289))

### Added

- Python pytest suite at `tests/api/` — request-level contract coverage for every documented endpoint, parametrized for the three auth modes ([#413](https://github.com/risk-sentinel/sparc/issues/413))
- API documentation review — Phase 1 closed: 100% endpoint doc coverage, Postman collection now covers all 95 endpoints ([#413](https://github.com/risk-sentinel/sparc/issues/413), [PR #427](https://github.com/risk-sentinel/sparc/pull/427), [PR #428](https://github.com/risk-sentinel/sparc/pull/428), [PR #429](https://github.com/risk-sentinel/sparc/pull/429), [PR #431](https://github.com/risk-sentinel/sparc/pull/431))
- API procedure document — review-and-automated-testing workflow at `docs/api/SPARC-API-Review-and-Automated-Testing-Procedure.md`
- OIDC JWT decode regression spec — closes the test-coverage gap for the live JWT happy path ([PR #289](https://github.com/risk-sentinel/sparc/pull/289))
- `.github/CODEOWNERS` — admin review required for non-admin PRs ([#435](https://github.com/risk-sentinel/sparc/issues/435))

### Changed

- Repository now lives at `https://github.com/risk-sentinel/sparc`. All cross-repo references in workflows (cosign identity regex, `repository_dispatch` target), app code, docs, wiki, and OSCAL CDEF `remarks` retargeted ([#430](https://github.com/risk-sentinel/sparc/issues/430))
- Implementation plan reorganized — Phase 12 (post-migration test/CI hardening + federation follow-ups) added with priority-ordered backlog ([PR #439](https://github.com/risk-sentinel/sparc/pull/439))

### Security

- **`net-imap` 0.6.3 → 0.6.4** ([PR #438](https://github.com/risk-sentinel/sparc/pull/438))
  - GHSA-vcgp-9326-pqcp — STARTTLS stripping (MITM could silently prevent TLS upgrade)
  - GHSA-75xq-5h9v-w6px, GHSA-hm49-wcqc-g2xg — CRLF / command / argument injection
- **`erb` 6.0.2 → 6.0.4** ([PR #410](https://github.com/risk-sentinel/sparc/pull/410)) — defense-in-depth: prohibit `def_method` on marshal-loaded ERB instances; release-tooling and packaging fixes
- **`jwt` 2.10.2 → 3.1.2** ([PR #289](https://github.com/risk-sentinel/sparc/pull/289)) — major version bump; the v3 line requires explicit algorithm on JWK verify (SPARC already passes `algorithms: ["RS256"]`), enforces RSA ≥2048 bits (Okta JWKS already meets this), and stricter base64 (RFC 4648). Audit found one consumer (`app/controllers/concerns/api_authentication.rb`); new spec covers a real RS256 token through the full decode path

### Dependencies

- `aws-sdk-s3` 1.219.0 → 1.220.0
- `aws-sdk-rds` 1.310.0 → 1.311.0
- `bootsnap` 1.23.0 → 1.24.1
- `faker` 3.6.1 → 3.8.0
- `rubyzip` 3.2.2 → 3.3.0 (in-major; only behavioral change in 3.3.0 is `Zip::InputStream` IO-compat refactor — SPARC consumers unaffected)
- `aws-sdk-core` 3.244.0 → 3.246.0, `aws-sdk-kms` 1.123.0 → 1.124.0, `aws-partitions` 1.1237.0 → 1.1244.0 (transitive)

([PR #437](https://github.com/risk-sentinel/sparc/pull/437) bundled the application-direct deps in this group.)

### Verification

Full RSpec on the merged dependency state: **2076 examples, 0 failures**. `bundle exec rubocop` clean.

---

# Legacy history (pre-v1.x reset)

> The entries below predate SPARC's adoption of the public **v1.x** release
> line. The `(unreleased)` items (2026-03) and the `v2.x`–`v3.x` versions
> were the project's earlier internal numbering. They are retained verbatim
> for traceability; their functionality is present in the current v1.x
> releases above.

## (unreleased) -- OSCAL XML Catalog Parameters & Baseline Adjustments (2026-03-11)

### Added
- **OSCAL XML catalog import** — full support for OSCAL 1.x XML serialization format alongside existing JSON and legacy SCAP XML imports; correctly parses `<param>`, `<select>`, `<choice>`, `<label>`, and `<guideline>` elements into the same `params_data` structure as JSON imports ([Issue #162](https://github.com/risk-sentinel/sparc/issues/162))
- **Parameter suggestion badges** — profile control edit form now shows clickable catalog-defined choices as quick-pick badges above the text input for selection-type parameters; users can click to fill or type custom values ([Issue #162](https://github.com/risk-sentinel/sparc/issues/162))
- **Selection info in profile show view** — read-only parameter display now shows available catalog options for selection-type parameters
- **CatalogImportService specs** — 29 new tests covering OSCAL XML format detection, parameter extraction (label, select/choice, guideline, props), enhancement recursion, and JSON regression

---

## (unreleased) -- Home Screen OSCAL Layer Alignment (2026-03-11)

### Changed
- **Home screen cards grouped by OSCAL layers** — Controls (blue), Implementation (green), Assessment (orange), and Environments (purple) with section headers and colored accent bars ([Issue #164](https://github.com/risk-sentinel/sparc/issues/164))
- **Control Mapping card added** to home screen under Controls Layer
- **Stat tiles redesigned with horizontal OSCAL layer labels** — replaced vertical truncated text badges with full horizontal labels (CONTROLS, IMPLEMENTATION, ASSESSMENT, ENVIRONMENTS) above each metric group; each group wrapped in a color-coded container with accent border and tinted background ([Issue #164](https://github.com/risk-sentinel/sparc/issues/164))
- **Unique family & control counts** — Families and Controls tiles now show distinct counts across all catalogs instead of total rows
- **Login page OSCAL diagram** updated to include Mapping Model in the Controls Layer
- **Login page branding upsized** — SPARC logo enlarged from 72px/88px to 96px/120px (mobile/desktop), Welcome heading upgraded from h4 to h3, and description text set to standard body size

### Fixed
- **Heatmap card click filtering** — clicking anywhere on a heatmap family card body now filters by that family, not just badges/links ([Issue #159](https://github.com/risk-sentinel/sparc/issues/159))
- **Family group visibility** — empty family groups are hidden when heatmap filter is active
- **Profile show page** — controls grouped by collapsible NIST families with Expand/Collapse All buttons; catalog sub-parts shown as nested implementation statements

### Added
- **NIST catalog fixture files** — Rev 4 (XML, YAML) and Rev 5 (JSON, YAML) catalog fixtures for test coverage

---

## (unreleased) -- Control Family Selection/Deselection (2026-03-10)

### Added
- **Family-level control selection** — "Create Profile from Catalog" page now groups controls by family in collapsible accordions with family-level select/deselect checkboxes, tri-state indicators, and expand/collapse all ([Issue #151](https://github.com/risk-sentinel/sparc/issues/151))
- **Baseline auto-select** — choosing a baseline level (LOW, MODERATE, HIGH) auto-checks all controls matching that impact level via a dedicated server endpoint, keeping baseline logic server-side
- **Manage Controls page** — existing catalog-linked profiles now have a "Manage Controls" button to bulk add/remove controls with parameter inheritance from the source catalog
- **Stimulus controller** — `family_selector_controller.js` replaces inline vanilla JS with proper Hotwire architecture; supports both dynamic (create) and server-rendered (manage) modes
- `profile_controls_bulk_updated` audit event action for tracking bulk control changes

---

## (unreleased) -- OSCAL Document UUID & Back Matter (2026-03-10)

### Added
- **Stable document UUID** — dedicated `uuid` column on all six OSCAL document tables (SSP, SAR, CDEF, SAP, POAM, Profile), auto-generated by Postgres `gen_random_uuid()`. OSCAL imports preserve the source document UUID. Exports use the stable column value instead of generating a random UUID each time. ([Issue #147](https://github.com/risk-sentinel/sparc/issues/147))
- **OSCAL back-matter support** — every exported OSCAL document now includes a `back-matter` section with a SPARC-identifying resource (title, description, rlink to app URL) for auditor traceability
- **Centralized back-matter logic** — `OscalMetadata` concern provides `build_oscal_back_matter` and `sparc_back_matter_resource` methods, eliminating duplicate implementations across export services
- **Round-trip back-matter fidelity** — imported back-matter resources are fully preserved and merged with the SPARC resource on export; Profile parser no longer strips resource fields
- **Parser consistency** — all six JSON parsers now store both `uuid` and `back_matter` in `import_metadata` (SAP and CDEF parsers were previously missing these)
- Missing `cdef_document_imported`, `poam_document_imported`, and `profile_document_imported` audit event actions added to `AuditEvent` whitelist

---

## (unreleased) -- User Lifecycle Enhancements (2026-03-10)

### Added
- **User UUID** — immutable UUID column for audit traceability, auto-generated by Postgres `gen_random_uuid()` ([Issue #146](https://github.com/risk-sentinel/sparc/issues/146))
- **Soft-delete (deactivate)** — admin can deactivate users instead of hard-deleting; records `deleted_at` timestamp and `inactive_reason` for audit trails
- **Reactivate with force password reset** — admin checkbox to require password change on reactivation
- **Password expiration** — local-auth users are forced to change password after configurable `SPARC_PASSWORD_EXPIRY_DAYS` (default 30); OAuth/SSO users are exempt
- **Automatic inactivity deactivation** — `InactivityCheckJob` deactivates users who haven't signed in within `SPARC_INACTIVITY_DAYS` (default 30)
- `SPARC_INACTIVITY_DAYS` and `SPARC_PASSWORD_EXPIRY_DAYS` environment variables for user lifecycle configuration
- Admin user show page displays UUID, password changed date, deactivation details, and 3-way status badge (success/warning/danger)
- Deactivated users see a specific "account has been deactivated" message at login (not generic "invalid")
- Missing `organization_*` audit event actions added to `AuditEvent` whitelist

---

## (unreleased) -- Organization Management (2026-03-10)

### Added
- **Organization entity** with UUID-based audit traceability — organizations own authorization boundaries and serve as the parent grouping unit ([Issue #145](https://github.com/risk-sentinel/sparc/issues/145), [Issue #137](https://github.com/risk-sentinel/sparc/issues/137))
- Admin CRUD interface for organizations with search, status filtering, and pagination
- Organization membership management with senior-official-pattern roles (Org Admin, Head of Agency, CIO, CISO, Risk Executive, etc.)
- Soft-delete via deactivate/reactivate — organizations are never hard-deleted, preserving UUID for audit trails
- Authorization boundaries now link to a parent organization (`organization_id` foreign key)
- `SPARC_ORG_*` environment variables for configuring the default organization name, description, address, and contact info
- Default organization seeded with admin user as org_admin

---

## v3.4.8 -- Home Screen & Navigation UX (2026-03-09)

### Fixed
- Dashboard section cards now have consistent OSCAL-layer-colored borders — Controls (blue), Implementation (green), Assessment (orange), Boundaries (purple) — with uniform hover effect ([Issue #152](https://github.com/risk-sentinel/sparc/issues/152))
- "Auth Boundaries" navbar link upgraded to dropdown showing the user's assigned boundaries with status badges and quick navigation; admins see all boundaries ([Issue #153](https://github.com/risk-sentinel/sparc/issues/153))

---

## v3.4.7 -- Control Parameters & Profile Publish (2026-03-09)

### Added
- Catalog-level OSCAL parameter definitions (`params`) extracted and stored during catalog import as `params_data` JSONB column on `catalog_controls` ([Issue #143](https://github.com/risk-sentinel/sparc/issues/143))
- Control family show view displays parameter badges and expandable parameter details (ID, label, constraint/choices)
- Catalog control edit form with editable parameter labels for organization-specific customization
- OSCAL catalog export now emits `params` array on controls when present
- Profile "Create from Catalog" inherits parameter definitions from the catalog (not empty)
- Per-parameter value editing in profile control form with save-your-work support
- **Publish** action on profiles generates a fully-resolved OSCAL catalog merging catalog data with profile modifications (priority, parameter values)
- Resolved catalog download available after publish via Export dropdown
- `OscalResolvedProfileCatalogService` for building resolved profile catalogs

### Fixed
- Delete buttons across all index views now work with Turbo (changed `link_to method: :delete` to `button_to` with `turbo_confirm`)
- Profiles index table fits viewport without horizontal scrolling (fixed-layout table with truncated names)

### Note
- Re-seed catalogs (`bin/rails db:seed`) to populate `params_data` on existing catalog controls
- Run migration for new `resolved_catalog_json` column on `profile_documents`

---

## v3.4.6 -- Fix Docker Migration Failure (2026-03-09)

### Fixed
- Removed duplicate `error_message` column addition from `AddOscalSspEntities` migration that caused `docker compose up --build` to fail on existing Postgres volumes ([Issue #140](https://github.com/risk-sentinel/sparc/issues/140))

---

## v3.4.5 -- Heatmap Removal & Environment UX Fix (2026-03-09)

### Fixed
- Removed aggregate compliance heatmap from home page -- document-level heatmaps remain on individual SSP, SAR, CDEF, SAP, and Profile pages ([Issue #136](https://github.com/risk-sentinel/sparc/issues/136))
- Renamed "Boundaries & Components" section to "Environments & Components" on authorization boundary show page for clearer terminology ([Issue #136](https://github.com/risk-sentinel/sparc/issues/136))

---

## v3.4.4 -- Authorization Boundary Rebrand (2026-03-09)

### Changed
- Rebranded "Project" to "Authorization Boundary" throughout the application -- models, controllers, views, routes, database schema, and documentation now align with NIST RMF / FedRAMP terminology ([Issue #124](https://github.com/risk-sentinel/sparc/issues/124))
- Renamed database tables `projects` to `authorization_boundaries`, `project_memberships` to `authorization_boundary_memberships`
- Renamed all `project_id` foreign key columns to `authorization_boundary_id`
- Updated role scope from `project` to `authorization_boundary`
- Updated permission keys from `projects.*` to `authorization_boundaries.*`
- Added `docs/groups_users/mindmap.md` capturing Organization to Authorization Boundary to OSCAL Artifacts hierarchy

---

## v3.4.3 -- HTTPS Enforcement & Security Headers (2026-03-09)

- Enforce HTTPS-only traffic with HSTS preload, subdomains, and 1-year max-age ([Issue #106](https://github.com/risk-sentinel/sparc/issues/106))
- Health-check endpoint `/up` excluded from SSL redirect for container probes (ALB, Kubernetes)
- Security headers middleware: `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `X-Permitted-Cross-Domain-Policies`
- Content Security Policy enabled in report-only mode (Bootstrap CDN allowlisted)
- Centralized version constant in `SparcConfig::VERSION` — no longer hardcoded in layouts
- HTTPS enforcement and security headers test coverage

## v3.4.2 -- Hide Expected Upload Fields from Upload UI (2026-03-09)

- Removed hardcoded "Expected Format" tables from SSP and SAR upload pages ([Issue #129](https://github.com/risk-sentinel/sparc/issues/129))
- Replaced with concise import notes referencing data mapping definitions (`lib/data_mappings/`)
- OSCAL files (JSON, XML, YAML) noted as auto-detected with no mapping required

## v3.4.1 -- Full Multi-Format Support (2026-03-09)

- Full OSCAL tri-format support: import and export JSON, YAML, and XML for all six document types ([Issue #120](https://github.com/risk-sentinel/sparc/issues/120))
- Six new YAML parser services (SSP, SAR, POAM, Profile, CDEF, SAP) using delegation pattern to avoid logic duplication
- New SAP XML parser service (`SapXmlParserService`) completing XML import coverage for all document types
- OSCAL export format conversion via `OscalExportFormatService` (JSON to YAML/XML)
- OSCAL JSON-to-XML converter (`OscalJsonToXmlConverter`) with Nokogiri XML::Builder and OSCAL namespace
- XSD schema validation for XML exports via `Nokogiri::XML::Schema` with 7 OSCAL XSD schemas
- Format auto-detection service (`OscalFormatDetectionService`) with extension and content sniffing
- Bootstrap 5 split-button dropdown for OSCAL export format selection across all document views
- Upload forms updated to accept `.yaml` and `.yml` extensions
- Fixed pre-existing bug in `CdefJsonParserService#parse_oscal_cdef` (wrong method call for batch insert)

## v3.4.0 -- Robust Audit Logging (2026-03-09)

- Comprehensive audit logging with approximately 80 tracked actions across 16 categories ([PR #121](https://github.com/risk-sentinel/sparc/pull/121), [Issue #101](https://github.com/risk-sentinel/sparc/issues/101))
- Polymorphic subject tracking (`subject_type`/`subject_id`) for resource-level traceability
- Admin audit log UI at `/admin/audit_logs` with filtering, detail views, and CSV export
- `Auditable` controller concern providing a DRY `audit_log` helper method
- Structured JSON logging to `Rails.logger.info` for integration with CloudWatch/Datadog ([PR #122](https://github.com/risk-sentinel/sparc/pull/122))
- Fixed silent audit failures in `ControlMappingsController`
- Authorization failure logging for security monitoring

## v3.3.0 -- Navbar Redesign (2026-03-09)

- Redesigned navbar with OSCAL layer dropdowns organized by function:
  - **Controls** (blue) -- Catalogs, Baselines, Control Mappings
  - **Implementation** (green) -- SSP, CDEF
  - **Assessment** (orange) -- SAP, SAR, POA&M
- User avatar system with upload and remove functionality
- Version badge displayed in the navbar
- [PR #118](https://github.com/risk-sentinel/sparc/pull/118) -- Control Mapping Models

## v3.2.1 -- Bug Fix (2026-03-09)

- Fixed user dropdown menu not opening after Turbo navigation ([PR #117](https://github.com/risk-sentinel/sparc/pull/117), [Issue #116](https://github.com/risk-sentinel/sparc/issues/116))

## v3.2.0 -- RBAC Enforcement & Summary Tiles (2026-03-08)

- Full OSCAL/RMF/FedRAMP role coverage with 29 roles ([PR #115](https://github.com/risk-sentinel/sparc/pull/115))
- Restricted catalog and baseline editing to Policy Manager and Instance Admin ([Issue #99](https://github.com/risk-sentinel/sparc/issues/99))
- Summary tiles across all main sections for at-a-glance status ([Issue #103](https://github.com/risk-sentinel/sparc/issues/103))
- Added SPARC SME and Evidence Integration Engineer roles ([Issue #96](https://github.com/risk-sentinel/sparc/issues/96))

## v3.1.1 -- SSP Rebrand (2026-03-08)

- Rebranded "Controls Implementation" to "System Security Plan" throughout the application ([PR #113](https://github.com/risk-sentinel/sparc/pull/113), [Issue #97](https://github.com/risk-sentinel/sparc/issues/97))

## v3.1.0 -- RBAC Admin Screens (2026-03-08)

- User administration screen with search, suspend, and reactivate capabilities ([Issue #93](https://github.com/risk-sentinel/sparc/issues/93))
- Role administration with permission matrix editing ([Issue #94](https://github.com/risk-sentinel/sparc/issues/94))
- Authorization boundary administration with member and role management ([Issue #92](https://github.com/risk-sentinel/sparc/issues/92))
- [PR #112](https://github.com/risk-sentinel/sparc/pull/112)

## v3.0.0 -- Authentication & RBAC Foundation (2026-03-08)

- Local email/password authentication conforming to NIST SP 800-63B ([Issue #70](https://github.com/risk-sentinel/sparc/issues/70))
- OAuth support for GitHub and GitLab ([Issue #34](https://github.com/risk-sentinel/sparc/issues/34))
- OIDC support for Okta, Keycloak, and generic providers ([Issue #33](https://github.com/risk-sentinel/sparc/issues/33), [Issue #35](https://github.com/risk-sentinel/sparc/issues/35))
- LDAP authentication with bind-and-search pattern
- RBAC system with 29 seeded roles and 20 permission keys
- Login page restructure with OSCAL overview ([Issue #90](https://github.com/risk-sentinel/sparc/issues/90), [Issue #102](https://github.com/risk-sentinel/sparc/issues/102))
- Fixed local login and admin password reset flow ([Issue #91](https://github.com/risk-sentinel/sparc/issues/91))
- [PR #73](https://github.com/risk-sentinel/sparc/pull/73), [PR #104](https://github.com/risk-sentinel/sparc/pull/104), [PR #105](https://github.com/risk-sentinel/sparc/pull/105)

## v2.0.1 (2026-03-06)

- Dark mode fixes for consistent theming ([Issue #47](https://github.com/risk-sentinel/sparc/issues/47))
- Bug fixes for SSP viewing and inline editing ([Issue #41](https://github.com/risk-sentinel/sparc/issues/41), [Issue #42](https://github.com/risk-sentinel/sparc/issues/42))

## v2.0.0 -- OSCAL Full Schema (2026-03-06)

### UI & Framework
- Bootstrap 5.3 adoption for modern responsive layout ([Issue #51](https://github.com/risk-sentinel/sparc/issues/51))
- Interactive heat maps for control status visualization ([Issue #81](https://github.com/risk-sentinel/sparc/issues/81))
- Dashboard aggregate heatmap across all documents ([Issue #83](https://github.com/risk-sentinel/sparc/issues/83))

### OSCAL Compliance
- Full OSCAL schema uplift for all artifact types ([Issue #58](https://github.com/risk-sentinel/sparc/issues/58))
- OSCAL schema validation against official NIST schemas ([Issue #45](https://github.com/risk-sentinel/sparc/issues/45))
- OSCAL metadata management and inheritance ([Issue #52](https://github.com/risk-sentinel/sparc/issues/52))
- Vendor-neutral data mapping schema ([Issue #54](https://github.com/risk-sentinel/sparc/issues/54))

### Document Types
- SSP wizard, enrichment, and enhanced export ([Issue #30](https://github.com/risk-sentinel/sparc/issues/30))
- SAR creation, enrichment, and wizard ([Issue #32](https://github.com/risk-sentinel/sparc/issues/32))
- SAP creation ([Issue #28](https://github.com/risk-sentinel/sparc/issues/28))
- POA&M import and management ([Issue #27](https://github.com/risk-sentinel/sparc/issues/27), [Issue #29](https://github.com/risk-sentinel/sparc/issues/29))
- Component Definition (CDEF) support

### Other
- Evidence and attestation collection ([Issue #31](https://github.com/risk-sentinel/sparc/issues/31))
- Authorization boundary orchestration with RMF roles ([Issue #46](https://github.com/risk-sentinel/sparc/issues/46))
- Document duplication ([Issue #56](https://github.com/risk-sentinel/sparc/issues/56))
- Control catalog and family CRUD ([Issue #48](https://github.com/risk-sentinel/sparc/issues/48), [Issue #49](https://github.com/risk-sentinel/sparc/issues/49))
