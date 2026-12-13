# Integrations

## Authentication Providers

### Local Email/Password (`SPARC_ENABLE_LOCAL_LOGIN=true`)

- Uses bcrypt with `has_secure_password`
- 12-character minimum password length (NIST SP 800-63B compliant)
- Auto-creates admin account on first `db:seed` with a random password and `must_reset_password` flag
- Session fixation prevention via `reset_session` before storing `user_id`
- Email normalization: downcased and stripped of whitespace
- Related: [PR #73](https://github.com/risk-sentinel/sparc/pull/73) ([Issue #70](https://github.com/risk-sentinel/sparc/issues/70)), [PR #105](https://github.com/risk-sentinel/sparc/pull/105) ([Issue #91](https://github.com/risk-sentinel/sparc/issues/91))

### GitHub OAuth (`SPARC_GITHUB_CLIENT_ID` set)

- Auto-enabled when the GitHub client ID environment variable is present
- OAuth scope: `user:email`
- Creates an `Identity` record with `provider="github"`
- Related: [PR #73](https://github.com/risk-sentinel/sparc/pull/73)

### GitLab OAuth (`SPARC_GITLAB_CLIENT_ID` set)

- Supports self-hosted GitLab instances via `SPARC_GITLAB_SITE`
- Creates an `Identity` record with `provider="gitlab"`

### OIDC / SSO (`SPARC_ENABLE_OIDC=true`)

- OpenID Connect auto-discovery via `.well-known/openid-configuration`
- Compatible with: Okta, Keycloak, Entra ID, Auth0, and other OIDC-compliant providers
- Custom scopes via `SPARC_OIDC_SCOPES` (default: `"openid profile email"`)
- Button text via `SPARC_OIDC_PROVIDER_TITLE` (default: `"SSO"`)
- MFA enforcement: `SPARC_REQUIRE_AUTH_METHODS` (#805), or `SPARC_REQUIRE_FIDO2`
  for hardware keys. `SPARC_OIDC_FORCE_MFA` never did anything and is retired
  in v1.17.2; SPARC warns at boot if it is still set (#1120)
- Related: [Issue #33](https://github.com/risk-sentinel/sparc/issues/33) (Okta), [Issue #35](https://github.com/risk-sentinel/sparc/issues/35) (generic OIDC)

#### Asking the IdP for more than the default scopes

`SPARC_OIDC_SCOPES` defaults to `"openid profile email"` — enough to sign a
person in and know who they are, and nothing more. Anything else you want in the
token has to be requested here **and** released by the IdP; the two halves are
configured in different places and both are required, which is the usual reason
a claim "isn't arriving".

```bash
SPARC_OIDC_SCOPES="openid profile email groups"
```

**Setting the scope alone is not enough.** A scope is a request; the IdP decides
what it actually puts in the token. In Okta, for example, group membership is
not released by default — an administrator adds a claim on the application
(**Applications → your app → Sign On → OpenID Connect ID Token**) or on the
authorization server (**Security → API → Authorization Servers → Claims**),
choosing a value type of *Groups* and a filter.

**Use a filter.** Without one the IdP sends every group the person belongs to,
which on a real directory is hundreds of unrelated names. A regex filter such as
`^sparc:` keeps the token to the groups that concern SPARC. The same reasoning
applies to any provider: release the narrowest claim that answers the question.

**Verifying what actually arrived.** Sign in and check the identity record for
the user under **Administration → Users → *the user***; SPARC stores the
provider response on `Identity#auth_data`. That is the authoritative answer to
"did the claim arrive", and it is faster than reading an IdP log.

Order of operations, so a mistake is cheap:

1. Confirm plain sign-in works **before** adding scopes. If it breaks after,
   you know which change did it.
2. Add the claim at the IdP, with a filter.
3. Add the scope to `SPARC_OIDC_SCOPES` and restart.
4. Sign in and confirm the claim arrived.

> **Adding a scope the IdP does not recognise can break sign-in outright** —
> some providers reject the whole authorization request rather than ignoring the
> unknown scope. Change this in a test environment first. This is also why SPARC
> does not add scopes to the default on your behalf when new features need them:
> your login page is not a safe place for us to make assumptions.

#### Group-based entitlements: letting the IdP decide who holds which role

SPARC can read role grants from a claim, so membership is managed where your
people already are. Roles keep their meaning in SPARC — the IdP never learns
what a role can *do*, only who holds it and where.

**Off by default.** Set `SPARC_OIDC_SYNC_MODE` to enable it.

##### The grant format

A grant is a group name:

```
sparc:instance:{role}
sparc:org:{org_slug}:{role}
sparc:boundary:{org_slug}:{boundary_slug}:{role}
```

> **Use the SLUG, not the display name.** This is the single most common
> mistake. A boundary named `Café & Co — Prod` has the slug `cafe-co-prod`:
> SPARC lowercases, strips accents and punctuation, and joins words with
> hyphens. The slug is what appears in the boundary's own URL
> (`/authorization_boundaries/cafe-co-prod`), so read it there if in doubt.
> Grants are matched case-insensitively, but the slug itself must be exact.

##### The modes

| Mode | What a login does |
| --- | --- |
| `off` *(default)* | Nothing. Roles are managed entirely in SPARC |
| `bootstrap` | **Adds** grants. Never removes anything |
| `authoritative` | Adds grants, and removes ones the claim no longer carries |

Adopt in that order. `off` → `bootstrap` → `authoritative` is a ladder;
`off` → `authoritative` is a cliff.

##### What SPARC will not do

- **It never creates an organization, boundary or role.** A grant naming
  something that does not exist is recorded and surfaced, never provisioned —
  otherwise your directory could define your estate. The user still signs in,
  holding whatever access *did* resolve.
- **It never removes a role an administrator granted.** Revocation is limited to
  memberships the sync itself created, so an in-app grant survives any claim,
  any misconfiguration, and any empty group.
- **It never grants the break-glass account.** That is the `admin` COLUMN, not a
  role, so no claim can reach it — which keeps a recovery path open no matter
  what your directory says. Since v1.16.1 a claim *can* confer instance-
  administrator **authority** via the `instance_admin` role, if you allowlist it
  (see below); that authority is time-boxed by your IdP and cannot create a
  permanent administrator.
- **A MISSING claim is an error, not "revoke everything."** If the claim name is
  wrong or the scope was not released, SPARC changes nothing and records why.
  Only an *empty* claim means "this person has no grants."

##### Instance-wide roles

Off unless you name them explicitly:

```bash
SPARC_OIDC_INSTANCE_ROLES="global_viewer,policy_manager"
```

An allowlist per role, not a switch — opting in to `global_viewer` does not
confer `head_of_agency`.

###### Time-boxed instance administrators (#1044)

`instance_admin` is a seeded role carrying `admin.administer`, which confers
full instance-wide authority. Allowlist it and grant the matching IdP group with
an **expiry**, and an operator holds administrative power for a window instead of
permanently:

```bash
SPARC_OIDC_INSTANCE_ROLES="instance_admin"
```

Okta can expire a group membership after a set duration, so nobody has to
remember to take it away. Three things bound the grant, and the third is the one
operators miss:

1. The IdP decides when it ends.
2. SPARC applies that at the user's **next sign-in**.
3. `SPARC_SESSION_MAX_HOURS` bounds the session **already open** — without it an
   administrator who never goes idle keeps a revoked grant alive.

So the real duration is *the IdP's expiry plus the remainder of any open
session, up to the cap*. Set a one-hour Okta duration and expect that, not
exactly one hour.

> **This never confers the break-glass account.** `users.admin` is a column, not
> a role, and no claim can reach it — which is what makes granting instance
> roles from a directory safe. A time-boxed administrator also cannot set that
> column on someone else, so a grant lasting an afternoon cannot leave a
> permanent administrator behind. Audit events record which authority acted
> (`admin_authority`: `break_glass` or `instance_admin`).

##### When a grant names something that does not exist

Look under **Administration → IdP Grants**. Administrators also get a daily
digest by email when SMTP is configured.

**Nothing there needs clearing.** Create the missing organization or boundary and
the grant resolves by itself at that user's next sign-in.

##### Configuration reference

| Variable | Default | Purpose |
| --- | --- | --- |
| `SPARC_OIDC_SYNC_MODE` | `off` | `off` / `bootstrap` / `authoritative` |
| `SPARC_OIDC_GRANTS_CLAIM` | `groups` | Which claim carries grants |
| `SPARC_OIDC_GRANTS_PREFIX` | `sparc:` | Only values with this prefix are read |
| `SPARC_OIDC_INSTANCE_ROLES` | *(empty)* | Instance roles the IdP may grant — including `instance_admin` for time-boxed instance-administrator authority |
| `SPARC_SESSION_MAX_HOURS` | `8` | Absolute session lifetime, so a long-lived session cannot outlive its entitlements |
| `SPARC_USER_INACTIVITY_DAYS` | `0` | Deactivate accounts idle this long. **This is offboarding** — a disabled IdP account cannot sign in |

##### What keeps a misconfigured claim from stripping everyone

Worth stating plainly, because the reflex is to reach for the percentage
ceiling and it is not the thing protecting you:

- **A missing grants claim is an error, not an empty grant list.** An IdP that
  stops sending the claim fails the sync rather than revoking everything.
- **Revocation is scoped to grants whose source is the IdP.** Anything granted
  inside SPARC — by an admin, or by the bootstrap account — is never touched by
  a sync, whatever the claim says.
There is no third protection and no ceiling to tune. **The user gets what the
IdP sends**: a grant that has appeared is gained, a grant that is gone is lost,
every sign-in. That is deliberate — a threshold that silently declines to apply
part of a sync leaves SPARC and the IdP disagreeing about who holds what, which
is the state this feature exists to prevent.

Start at `bootstrap`, which performs the ADD leg only, and move to
`authoritative` once the claim looks right. `off → bootstrap → authoritative` is
an adoption ladder; `off → authoritative` is a cliff.

##### Offboarding

SPARC is not told when your IdP disables someone. It does not need to be: a
disabled account cannot authenticate, so `SPARC_USER_INACTIVITY_DAYS` covers a
leaver, a revoked IdP account and a dormant local login with one rule. Removing
someone from a group takes effect at their next sign-in, and
`SPARC_SESSION_MAX_HOURS` bounds how long their current session can outlive that.

Tracked as [#860](https://github.com/risk-sentinel/sparc/issues/860).

### LDAP (`SPARC_ENABLE_LDAP=true`)

- `LdapAuthService` implements bind-and-search pattern:
  1. Service account bind
  2. User lookup by attribute (default: `uid`)
  3. User bind with supplied password
- Auto-creates a SPARC user from LDAP attributes on first login
- Supports `simple_tls`, `start_tls`, or plain (unencrypted) connections
- Related: [PR #73](https://github.com/risk-sentinel/sparc/pull/73)

### Session Management

| Setting | Default | Description |
|---------|---------|-------------|
| `SPARC_SESSION_TIMEOUT_MINUTES` | 60 | Idle timeout before session expiry |

- Session fixation prevention on every login
- Sign-in tracking: count, last IP address, last timestamp

---

## Deployment Patterns

### Docker Compose (Development)

- **PostgreSQL 15** on port 5433 (offset to avoid conflicts with local Postgres)
- **Redis 7** on port 6380 (offset to avoid conflicts with local Redis)
- **Web service** on port 3000 with auto `db:prepare` + `db:seed`
- **Sidekiq worker** for async document processing
- Volumes: project root (bind mount), `bundle_cache`, `storage_data`

### Docker Compose (Production)

- Stripped-down configuration: no build context, minimal volumes
- Web served via Thrust reverse proxy (maps port 3000 to 80)
- All configuration via environment variables
- Active Storage: local disk or Amazon S3

### Dockerfile

- Multi-stage build: `base` (ruby:3.4.4-slim) -> `build` -> `final`
- Non-root `rails` user (uid 1000) for security
- System dependencies: jemalloc (memory allocator), libvips (image processing), pg-client
- Precompiled assets in the build stage, copied to final image

### AWS (Production) — managed by `sparc-iac`

Production deployment is **not** defined in this repository. It lives in the
separate **[`sparc-iac`](https://github.com/risk-sentinel/sparc-iac)** repo,
which provisions the AWS infrastructure as Terraform and deploys the
container image published by this repo's CI:

- **AWS ECS** behind an Application Load Balancer, running the signed SPARC container image.
- Database credentials and the `SPARC_HASH` master secret sourced from **AWS Secrets Manager** (on when `SPARC_APP_CONFIG_SECRET_ARN` is set, #1120), with optional **IAM database authentication** (`SPARC_AWS_IAM_DB_AUTH`).
- Active Storage backed by **Amazon S3** (`ACTIVE_STORAGE_SERVICE=amazon`).
- The application consumes the compliance evidence bundle (`sparc-compliance-latest`) published by this repo's `security.yml` workflow.

> The SPARC application image is built and signed by the **`container-build-sign`**
> repo; `sparc-iac` consumes that signed image. See the
> [repo layout](#repository-layout) note below.

### Repository layout

| Repo | Responsibility |
|------|----------------|
| `sparc` | The Rails application (this repo) |
| `sparc-iac` | AWS deployment infrastructure (Terraform, ECS) |
| `container-build-sign` | Base image build + image signing |
| `sparc-validate` | External validation harness |

---

## OSCAL Ecosystem

### Standards Support

- NIST OSCAL schema compliance — **1.2.3** as of v1.17.0
- 8 OSCAL model types supported: catalog, profile, component-definition, SSP, assessment-plan, assessment-results, POA&M, mapping

### Import Formats

| Format | Source | Notes |
|--------|--------|-------|
| OSCAL JSON | Any OSCAL-compliant tool | Native format |
| SCAP XML | NIST feed v2.0 | Automated vulnerability data |
| XCCDF | DISA STIG | Security Technical Implementation Guides |

### Export Formats

| Format | Validation | Notes |
|--------|------------|-------|
| OSCAL JSON | Validated against official NIST schemas (1.2.3 by default) | Primary export; also over the API (`GET /api/v1/<documents>/:id/export?format=oscal`) for SSP, SAP, SAR, POA&M and CDEF |
| OSCAL YAML / XML | JSON schema; XML against the XSDs of the release the document declares | `format=oscal-yaml` / `format=oscal-xml` |
| OSCAL mapping collection | Validated against the mapping schema | `GET /api/v1/control_mappings/:id/export` — with provenance; no confidence score |
| HDF `hdf-system` (v3.8.0) | Vendored hdf-libs schema, in process | `GET /api/v1/authorization_boundaries/:id/hdf_system` — the boundary as an HDF system document |
| JSON | N/A | Simplified internal format |

### Document validation (v1.17.11)

Every document SPARC exchanges with another system can be checked against the
schema SPARC pins for its format, and for completeness: every field the schema
requires must be filled in, not just present.

| Format | Checked against |
|--------|-----------------|
| FedRAMP package JSON (Consolidated Rules for 2026) | FedRAMP's 11 package schemas from [FedRAMP/schemas](https://github.com/FedRAMP/schemas), vendored and pinned by SHA-256 |
| OSCAL JSON / XML | NIST's OSCAL schemas, as above |
| HDF v2 / v3 | `hdf validate`, the pinned hdf-libs CLI |
| XCCDF 1.2 | NIST's XCCDF 1.2 schema, vendored and pinned |

No schema is fetched at validation time. Over the API:
`POST /api/v1/document_validations` ([API Reference](API-Reference)).

### Connections to other systems (v1.17.11)

SPARC connects, for automation, to any system that publishes FedRAMP, OSCAL, HDF or XCCDF documents ([User Guide: Connections and Received Documents](User-Guide-Connections-and-Received-Documents)).

- **In:** an administrator registers a **connection** in Settings. It records the provider's FedRAMP ID and certification class, its root trust-center address, each document to pull, and the boundary those documents land in.
  - SPARC can crawl the root address and list the documents it finds, but it pulls only the documents set on the connection.
  - Pulls run hourly, each on its document's own interval, or on **Pull now**.
  - A person can also upload a document into a boundary by drag and drop.
  - **Push:** the provider can push a changed document, signed with an Ed25519 key pinned on the connection. SPARC accepts it only within 5 minutes of its timestamp, once per signature and from the connection's IP ranges, then pulls the document fresh from its registered address. The same bytes confirm the push; anything else is received as an unconfirmed push, flagged and never accepted without a person.
  - **Class A:** a Class A connection records the framework its certification rests on and its date, and is flagged expired 12 months later. Its assessment materials are added on the connection and reviewed on the boundary.
- **Trust:** SPARC reaches only the hosts of the addresses registered on the connection. It refuses private and internal addresses, checks the TLS certificate and, when pinned, its public key, and follows no redirects. The credential SPARC presents is encrypted and never shown again.
- **Review:** every document received is validated (see Document validation above) and kept by SHA-256, never overwritten.
  - A document that fails validation is stored with its errors shown, and can't take effect.
  - A valid one takes effect for the boundary only when a reviewer accepts it. The reviewer sees what changed since the version in effect, sorted into regressions, improvements and other changes.
  - Only a byte-identical re-delivery needs no review; it's recorded as unchanged.
  - The person who uploaded a document can't decide it.
  - An accepted HDF document also goes into the boundary's findings.
- **Out:** `GET /api/v1/authorization_boundaries/:id/exchange_index` lists the boundary's documents for another system to pull: its OSCAL SSP, SAP, SAR, POA&M and CDEFs, its HDF system document, its FedRAMP vulnerability reports (once it has a package overview address, see FedRAMP reports below), and the documents it has accepted (except Class A materials, which are the provider's), each with its download address. Accepted documents carry their SHA-256. SPARC's own exports are built on request, so the index gives no SHA-256 for them. Each read of the index is recorded in the audit log.

The API is in [API Reference](API-Reference). Permissions: `connections.manage`, `exchange.upload` and `exchange.review` ([RBAC](RBAC)).

### FedRAMP reports (v1.17.11)

SPARC writes a boundary's FedRAMP **Vulnerability Detail Report** (rule VER-RPT-VDT), **Accepted Vulnerability Info** (VER-RPT-AVI) and **Historical Vulnerability Activity** (VER-TFR-MRH), from its scanner findings, its finding dispositions and the provider's FedRAMP evaluation of each vulnerability. Download them from the boundary's triage page or over the API ([API Reference](API-Reference)). All three are listed in the boundary's exchange index.

All of this is available only on a boundary that has FedRAMP turned on (#1390).

SPARC also writes the boundary's **Security Decision Record** (SDR-CSO-FRR, #1390) from its answers on the FedRAMP page (each FedRAMP rule that applies to its certification profile, and each KSI) and from its SSP: controls with their status, prose and parameters, and the components' ports and protocols. It is written from whatever is recorded, validated before it is returned, and listed in the exchange index; what FedRAMP still requires of it is listed on the FedRAMP page.

SPARC also writes the boundary's **Certification Package Overview** (FRC-CSO-PKG, #1390) from the FedRAMP fields and contacts on the boundary's **Edit** page: service identification (including the certification type, path and class), service properties, the trust center and the contacts. The assessor, advisors, certified services and third-party information resources are not included yet. It is listed in the exchange index once every required field and a Security and a Sales contact are recorded.

- **Before you start:** every vulnerability report names the boundary's FedRAMP Certification Package Overview address. A boundary without one gets no report, and the triage page says so. The address is the one set on the boundary (normally the trust center), or SPARC's own overview endpoint if the boundary chooses it. That endpoint needs `SPARC_APP_URL` to be `https://`, and its readers need a SPARC token.
- **Period:** the two reports cover a period you choose, by default the 30 days ending now. Each lists every vulnerability active at any time in the period, or resolved within it, in its state at the end of the period.
- **Historical activity:** one snapshot of both lists, the Vulnerability Detail Report's entries as active and the Accepted Vulnerability Info's as accepted, for the 12 months ending now. It's the document FedRAMP asks providers to make available for automated retrieval, and it carries when it was generated instead of a period.
- **A vulnerability** is a control whose scan results ever failed. Its tracking identifier is the control id, which stays the same across scans. It was detected at its first failing result.
- **Accepted vulnerabilities** appear only in the Accepted Vulnerability Info, never in the Vulnerability Detail Report. A vulnerability is accepted when an approved disposition accepts the risk (a waiver, an operational requirement, or a NIST risk marked `accepted`), or when it isn't remediated within 192 days of its evaluation (VER-TFR-MAV).
- **Final disposition:** an approved false positive is `False Positive`; a control whose newest result passes is `Remediated`; an approved risk adjustment that is still detected is `Partially Mitigated`. Otherwise the vulnerability is still active.
- **Overdue:** a vulnerability is marked overdue 192 days after its evaluation, or when it has gone more than 14 days without one (VER-TFR-EVU's longest time frame).
- **Validation:** SPARC checks every report against FedRAMP's pinned schema, and for completeness, before it hands it over. Any field SPARC doesn't know is left out, not sent empty. If SPARC ever built a report that failed its own check, it refuses to send it and shows the errors.
- Each download is recorded in the audit log.

### sparc-horizon and sparc-validate

- **SPARC-namespace props.** SSP, SAR and POA&M exports carry the nine props
  sparc-horizon reads, under `https://sparc.risk-sentinel.org/ns`:
  `node-type`, `parent-uuid`, `fips-199`, `next-decision-date` (SSP metadata and
  the organization party), `blocks-ato`, `condition-expires`, `trigger` (risks)
  and `evidence-kind`, `signed-by` (evidence attachments). Each is emitted only
  where SPARC holds the data, and a validated export refuses a malformed one.
  They are always emitted under that registered URI, whatever
  `SPARC_OSCAL_NS` is set to.
- **Conditional GET.** Every document export answers `If-None-Match` with
  `304 Not Modified` when nothing changed (strong ETag over the exported bytes).
- **HDF system document.** sparc-validate's results and amendments reference the
  boundary's `hdf-system` document through `systemRef`; SPARC writes it, and the
  HDF amendments export now carries that `systemRef`. Both documents label the
  boundary `system: <boundary uuid>`, HDF's well-known key and the one results
  carry, and each system component has a `targetSelector` on it, so results
  join to the system. The older `system_id` label stays, with the same value,
  through v1.18.0 (#1205).
- The full delivery contract (endpoints, auth, what can be sent back) is in
  `docs/api/DELIVERY_CONTRACT.md`.

### External Dependencies

- Source catalogs from [usnistgov/oscal-content](https://github.com/usnistgov/oscal-content)
- Schema validation via the `json_schemer` gem

---

## Active Storage

- **Development**: local disk storage
- **Production**: Amazon S3 (configured via `ACTIVE_STORAGE_SERVICE=amazon`)
- Used for: document file uploads, evidence files, user avatars

---

## Background Jobs

- **Sidekiq + Redis** for async document processing
- `DocumentConversionJob` handles all 6 document types via `DocumentTypeRegistry`
- Redis URL configurable via `REDIS_URL`

---

## Email / SMTP

Optional SMTP integration for notifications, enabled via `SPARC_ENABLE_SMTP=true`.

| Setting | Default | Description |
|---------|---------|-------------|
| `SPARC_SMTP_ADDRESS` | -- | SMTP server hostname |
| `SPARC_SMTP_PORT` | 587 | SMTP port |
| `SPARC_SMTP_AUTH` | plain | Authentication method (plain/login/cram_md5) |
| `SPARC_SMTP_STARTTLS` | -- | Enable STARTTLS |
| `SPARC_SMTP_FROM_ADDRESS` | -- | Default "From" address |
