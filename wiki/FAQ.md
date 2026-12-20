# FAQ & Troubleshooting

For deeper operational guidance see
[`docs/troubleshooting.md`](https://github.com/risk-sentinel/sparc/blob/main/docs/troubleshooting.md).

## General

**What is SPARC?**
A Rails 8.1 application for managing NIST SP 800-53 compliance documentation —
SSPs, SARs, SAPs, POA&Ms, CDEFs, and control catalogs — with a REST API and
OSCAL import/export. SPARC is a **translation engine + UI** for OSCAL /
policy-as-code, not a system of record: tenant systems own the source of truth.

**Which OSCAL version does SPARC target?**
NIST OSCAL **v1.2.3** as of v1.17.0 — that is the version written into
`metadata.oscal-version` and the one JSON exports are validated against.
SPARC can validate against **1.1.1, 1.1.2, 1.1.3, 1.2.0, 1.2.1, 1.2.2 and 1.2.3**, and a
document that carries its own `oscal-version` is validated against that instead
of the default.

Every schema is baked into the container, so validation works air-gapped with no
dependency on NIST GitHub at runtime.

One caveat worth knowing:

- **1.2.0 is skipped on purpose.** That release omits the `associated-risk`
  definition, so `related-risks[].risk-uuid` is rejected by a schema defect
  rather than by anything wrong with the document. 1.2.1 restores it.
- **An export always declares the version it was checked against.** A record
  imported from a document of a version SPARC has no schema for — NIST's Rev 4
  catalog declares OSCAL 1.0.0 — exports declaring, and validated against,
  1.2.3.
- **SPARC requires a few fields NIST's 1.2.x JSON Schemas forgot.** Those
  schemas no longer require a parameter `id`, a party `uuid` or `type`, a
  profile import `href`, a set-parameter `param-id` or an assessment subject
  `type` ([usnistgov/OSCAL#2312](https://github.com/usnistgov/OSCAL/issues/2312)),
  although the XML schemas of the same releases do. SPARC rejects a 1.2.x JSON
  document missing any of them, naming the element.

## Authentication

**I can't log in — there's no login form.**
All auth modes default to **disabled**. Enable at least one, e.g.
`SPARC_ENABLE_LOCAL_LOGIN=true`, then bootstrap an admin with
`bin/rails sparc:bootstrap_admin`. See [Configuration](Configuration#authentication).

**The OIDC/Okta or LDAP tab does nothing when clicked.**
This was a CSP regression fixed in **v1.8.1**. Ensure you're on ≥ v1.8.1.

**SSO buttons do nothing in Chrome/Edge but work in Firefox.**
Fixed in **v1.8.5** — Chromium enforces CSP `form-action` on every redirect hop.
Upgrade to ≥ v1.8.5.

**Sign-in does nothing — the form just comes back, and the password is right.**
You are almost certainly reaching a production-mode instance over plain **HTTP**.
Production sets `force_ssl`, so SPARC considers itself an `https://` site; your
browser sends an `http://` origin; the two disagree and the browser's CSRF check
rejects the form before your credentials are read. Browse to the **`https://`**
address instead. Since **v1.16.1** SPARC says this on screen rather than
re-rendering the form silently, so if you see no message at all you are on an
older build. Two things that make this one hard to spot: **read-only pages work
perfectly** — the instance looks healthy until the first form submission — and
**`curl` cannot reproduce it**, because curl sends no `Origin` header, so a
successful `curl` login proves nothing about whether a browser can sign in.

**Deploy fails on a "Email has already been taken" / case-variant email.**
v1.8.5 added a DB-enforced `LOWER(email)` unique index. Resolve pre-existing
case-variant duplicate emails before deploying.

## Deployment & data

**Pages return `500` with `PG::UndefinedColumn` after an upgrade, but `db:migrate` says nothing is pending.**
The database is missing structure the code expects. `db:migrate` never reads
`schema.rb`, so a migration archived after it shipped leaves an upgraded database
without its columns while the version table looks current. Run
`docker compose exec web bin/rails db:verify_schema` to list exactly what is
missing. **If you upgraded from v1.15.x or older directly, that is the cause** —
you must pass through v1.16.0. See [Upgrading](Upgrading).

**Which release can I upgrade to directly?**
Anything from v1.16.0 onward goes straight to the latest. Below that, stop at
v1.16.0 first. Never upgrade an existing deployment *into* v1.16.2. Full matrix in
[Upgrading](Upgrading).

**A deploy "hangs" or the container restarts during a long migration.**
Long data migrations now use the deferred pattern (v1.8.3): the container binds
its port immediately and the migration body runs post-boot via Solid Queue.
Check **Admin → Data Migrations** for status.

**I edited `db/seeds/*.rb` but production didn't pick up the change.**
Bump the section version in `SeedRunner::CURRENT_VERSIONS` — `SeedRunner.run_section`
skips a section whose version already matches (the v1.6.6 converters incident).

**A new AWS converter / CDEF didn't appear after deploy.**
Same cause as above — confirm the relevant `SeedRunner` version was bumped, and
for AWS Labs CDEFs that `SPARC_AWS_LABS_CDEF_ENABLED=true`. The Component
Definitions screen shows what the last AWS Labs refresh did, beside **Refresh
from AWS Labs** ([what each state means](Configuration#what-the-last-refresh-did)).

## OSCAL & validation

**My OSCAL export was rejected.**
Exports are validated against the NIST schemas before download (1.2.3 by default). CDEF
mutations are validated **pre-commit** (v1.8.0) — an invalid result is rejected
rather than persisted. Check the error detail for the failing JSON pointer.

## Still stuck?

- [docs/troubleshooting.md](https://github.com/risk-sentinel/sparc/blob/main/docs/troubleshooting.md)
- [Open an issue](https://github.com/risk-sentinel/sparc/issues)
- [Configuration reference](Configuration)
