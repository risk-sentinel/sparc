# Configuration Reference

SPARC is configured via environment variables — most prefixed with `SPARC_`. All authentication features default to **disabled** (whitelist approach); enable one or more to activate the login page. This page (current for **v1.13.0**) is a curated operator/consumer reference. For the exhaustive list of every variable, including advanced deployment options, see [docs/ENVIRONMENT_VARIABLES.md](https://github.com/risk-sentinel/sparc/blob/main/docs/ENVIRONMENT_VARIABLES.md).

## Application

| Variable | Default | Description |
|----------|---------|-------------|
| `SECRET_KEY_BASE` | (required in prod) | Rails secret key for session/cookie encryption (`bin/rails secret`) |
| `RAILS_ENV` | `development` | Rails environment (development, test, production) |
| `RAILS_MAX_THREADS` | `5` | Puma thread pool + DB connection pool size |
| `FORCE_SSL` | `true` (prod) | Enforce HTTPS redirects + HSTS header |
| `SPARC_APP_URL` | `http://localhost:3000` | Application base public URL (used in emails, links, redirects). Also the host GitHub and GitLab sign-in send the identity provider as their callback; set it in every deployment that offers them, or the callback follows the request's Host header (v1.17.3) |
| `SPARC_APP_NAME` | `SPARC` | Application display name. Since #936 this also sets the **browser tab title** on pages that do not set their own, and the `og:site_name` published in **link previews** — so a rebranded deployment no longer leaks "SPARC" into tabs or into links its staff share. |
| `SPARC_CONTACT_EMAIL` | (none) | Support/admin contact email shown in UI |
| `SPARC_RESOURCES` | (adds to 9 shipped links) | JSON array of external resource links **added to** the shipped set (#914). Your entries appear first; duplicate `href`s collapse |
| `SPARC_RESOURCES_REPLACE` | `false` | Set `true` to make `SPARC_RESOURCES` replace the shipped links instead of extending them |

### Adding your own resource links

`SPARC_RESOURCES` is a **JSON array of objects**, not a `name:url` list. Every
entry needs exactly two keys — `display_text` and `href`:

```bash
SPARC_RESOURCES='[
  {"display_text":"Internal Wiki","href":"https://wiki.example.gov"},
  {"display_text":"ATO Handbook","href":"https://intranet.example.gov/ato"}
]'
```

Four behaviours to know before you set it:

- **It adds to the shipped links; it does not replace them.** Before v1.16.0 it
  replaced them wholesale. If you want only your own list, set
  `SPARC_RESOURCES_REPLACE=true`.
- **Both keys are required.** An entry missing `display_text` or `href` — or
  carrying either as an empty string — is dropped, and the remaining entries
  still load. A partial list is a normal outcome, not an error.
- **Duplicate `href`s collapse, first occurrence wins.** Re-listing a shipped
  link with your own wording gives you your `display_text`.
- **Nothing raises — every rejection is logged.** Because your links are *added*
  to the shipped ones, a broken value and a working value both leave the shipped
  links on screen, so "my links are missing" looks identical to "my links were
  ignored". **Check the logs for `[Resources]`:**

| Log line | What you got wrong |
|----------|--------------------|
| `SPARC_RESOURCES is not valid JSON and is being ignored` | A syntax error — usually shell quoting. Wrap the whole value in **single** quotes so the double quotes inside survive |
| `SPARC_RESOURCES must be a JSON array of {"display_text":…,"href":…} objects, got a …` | Valid JSON of the wrong shape — a bare object or string instead of an array |
| `Ignoring N SPARC_RESOURCES entries missing a display_text or href` | The array parsed, but N entries were the wrong shape |

Links you add are plain external links. SPARC host-checks a link before it will
label it as OSCAL reference material, so a lookalike host supplied here cannot
borrow that badge.

## Database

There are three ways to configure the connection. **Set exactly one** — they are
not layered. Precedence is:

**`DB_CREDENTIALS` → `DATABASE_URL` → `SPARC_DB_*`**

The highest one present wins outright and the others are ignored. SPARC reports
which source it resolved at boot (`Database configuration source: …`) and warns
when more than one is set, so check the logs if a variable you edited seems to
have no effect.

All three configure **all four logical databases** — `primary` plus the Solid
Cache/Queue/Cable databases. Those are four database *names* on the **same
PostgreSQL server**, not four servers: the secondaries reuse the same host,
port, username and password and only append `_cache` / `_queue` / `_cable`. One
credential is all you need.

| Variable | Default | Description |
|----------|---------|-------------|
| `DB_CREDENTIALS` | (none) | AWS Secrets Manager RDS secret as JSON (`{"host","port","dbname","username","password"}`). Read at boot, so a rotation takes effect on the next task restart with **no redeploy**. Validated all-or-nothing |
| `DATABASE_URL` | (none) | Full PostgreSQL connection URL. **Being phased out** — it puts the password in the environment *and* pins it at deploy time, so rotations do not take effect until the next redeploy |
| `SPARC_DB_HOST` | `localhost` | Database host |
| `SPARC_DB_PORT` | `5432` | Database port |
| `SPARC_DB_NAME` | `sparc` | Database name |
| `SPARC_DB_USER` | (none) | Database user |
| `SPARC_DB_PASSWORD` | (none) | Database password (use a secrets manager in prod) |
| `SPARC_DB_SSLMODE` | `prefer` (`require` in production) | PostgreSQL SSL mode (disable, prefer, require, verify-full) |

### Which should you use?

`DB_CREDENTIALS` is not a different *kind* of configuration — it is the same
five values delivered as one JSON blob, because that is the shape the
AWS-managed RDS rotator writes. **Only two of the five are secret**: the
username and the password. Host, port and database name are topology, and are
already visible in your task definition.

| You want | Use |
|---|---|
| AWS-managed rotation with minimum wiring | `DB_CREDENTIALS` |
| The smallest possible secret surface | `SPARC_DB_*`, with only user and password injected as secrets |

**The second still rotates without a redeploy.** ECS can inject an individual
key out of a JSON secret, so the managed rotator keeps writing the blob while
SPARC consumes only the two fields it needs:

```jsonc
"environment": [
  { "name": "SPARC_DB_HOST", "value": "sparc-prod.abc123.us-east-1.rds.amazonaws.com" },
  { "name": "SPARC_DB_PORT", "value": "5432" },
  { "name": "SPARC_DB_NAME", "value": "sparc_prod" }
],
"secrets": [
  { "name": "SPARC_DB_USER",     "valueFrom": "arn:aws:secretsmanager:…:sparc-prod/db-credentials:username::" },
  { "name": "SPARC_DB_PASSWORD", "valueFrom": "arn:aws:secretsmanager:…:sparc-prod/db-credentials:password::" }
]
```

One caveat if you take that route: the `SPARC_DB_*` block has **no
all-or-nothing guard**. An unset member silently takes a built-in default, and a
missing `SPARC_DB_PASSWORD` connects with *no* password rather than failing, so
the error surfaces later as a permission problem. SPARC warns at boot when the
block is incomplete, but `DB_CREDENTIALS` is validated as a unit and is the
safer default if you are unsure.

Special characters are safe in any of these. Values are passed to the database
driver as discrete parameters — no connection URL is rebuilt — so nothing is
percent-encoded or parsed back out.

See [`docs/ENVIRONMENT_VARIABLES.md`](https://github.com/risk-sentinel/sparc/blob/main/docs/ENVIRONMENT_VARIABLES.md#database-configuration)
for the full reference.

## Authentication

All auth features default to **disabled**. Enable one or more to activate `/login`.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_ENABLE_LOCAL_LOGIN` | `false` | Enable email/password login |
| `SPARC_ENABLE_OIDC` | `false` | Enable OpenID Connect SSO |
| `SPARC_ENABLE_LDAP` | on when `SPARC_LDAP_HOST` is set | Enable LDAP directory login. Setting a host turns it on (#1120); set `false` to turn it off |
| `SPARC_FIDO2_ENABLED` | `false` | Enable FIDO2/WebAuthn security-key sign-in (passwordless; key + PIN = app-native MFA). Adds a **Security Keys** enrollment page + a "Sign in with a security key" option (#779) |
| `SPARC_ENABLE_PIV` | `false` | Enable PIV / CAC smart-card sign-in (cert + PIN → NIST IA-2(12)). The mTLS + DoD-PKI validation happen at the proxy/ALB; SPARC consumes the forwarded validated cert and fails closed. Only enable behind a correctly-configured mTLS gateway (#779) |
| `SPARC_ENABLE_USER_REGISTRATION` | `false` | Allow self-service registration (usually `false` in prod) |
| `SPARC_SESSION_TIMEOUT_MINUTES` | `60` | Session **inactivity** timeout (minutes). Reset by every request |
| `SPARC_SESSION_MAX_HOURS` | `8` | **Absolute** session lifetime (hours), measured from sign-in and never reset by activity. A working day, so someone who signs in at the start of one signs in again the next. `0` disables the cap |
| `SPARC_PIV_OIDC_ACR_VALUES` | *(empty)* | Accepted `acr` values proving the IdP did certificate-based auth. **Empty accepts none** |
| `SPARC_PIV_OIDC_AMR_VALUES` | *(empty)* | Accepted `amr` values, e.g. `x509,hwk`. **Empty accepts none** |
| `SPARC_USER_INACTIVITY_DAYS` | `0` | Deactivate an account that has not signed in for this many days. `0` disables it. Runs daily. The last active administrator is never deactivated |
| `SPARC_ADMIN_EMAIL` | `admin@sparc.local` | Email for the bootstrapped admin account |
| `SPARC_PUBLIC_CATALOGS` | `false` | Make the Controls layer publicly readable without signing in — control catalogs (and their families and controls), baselines, mappings, component definitions, converters, and the OSCAL downloads for each. **Read only**, and the web UI only: no write, no converter export or refresh, and `/api/v1` still requires a Bearer token. Boundary documents (SSP, SAP, SAR, POA&M, evidence) are never public. Secure-by-default off; enable only when SPARC is fronted by your own network auth (e.g. VPN) |

> **Admin password rotation** is an operational concern managed via your secrets manager (AWS Secrets Manager on ECS), not a value you set as consumer config. See the deployment/rotation docs.

> **FIDO2 & PIV/CAC** have a dedicated operator guide — see [Authentication and MFA](Authentication-and-MFA) for the WebAuthn RP-ID/origin, the PIV forwarded-cert header contract, and mTLS gateway requirements ([sparc-iac#559](https://github.com/risk-sentinel/sparc-iac/issues/559)).

## OIDC / SSO

Requires `SPARC_ENABLE_OIDC=true`. Provider-agnostic — compatible with Okta, Keycloak, Entra ID, Auth0. See [docs/OKTA_DEV_SETUP.md](https://github.com/risk-sentinel/sparc/blob/main/docs/OKTA_DEV_SETUP.md) for an Okta walkthrough.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_OIDC_ISSUER_URL` | (required) | OIDC issuer URL (auto-discovers `.well-known/openid-configuration`) |
| `SPARC_OIDC_CLIENT_ID` | (required) | OIDC client ID |
| `SPARC_OIDC_CLIENT_SECRET` | (required) | OIDC client secret |
| `SPARC_OIDC_REDIRECT_URI` | (auto) | Callback URL (auto-derived from `SPARC_APP_URL`) |
| `SPARC_OIDC_SCOPES` | `openid profile email` | Space-separated OIDC scopes |
| `SPARC_OIDC_PROVIDER_TITLE` | `SSO` | Login-button/tab display name |

### API Authentication Mode

Controls which auth method the REST API accepts (mutually exclusive).

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_API_AUTH` | `local` | API auth mode: `local`, `oidc`, or `hybrid` |
| `SPARC_API_OIDC_AUDIENCE` | `SPARC_OIDC_CLIENT_ID` | Expected `aud` claim in OIDC JWTs (oidc/hybrid only) |

`hybrid` is recommended for production: humans authenticate via OIDC JWT (MFA enforced by IdP), CI/CD pipelines use SPARC service-account tokens.

## LDAP

Setting `SPARC_LDAP_HOST` turns LDAP on (v1.17.2, #1120); `SPARC_ENABLE_LDAP=false` turns it off.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_LDAP_HOST` | (required) | LDAP server hostname |
| `SPARC_LDAP_PORT` | `636` | LDAP server port |
| `SPARC_LDAP_ENCRYPTION` | `simple_tls` | Encryption method (simple_tls, start_tls, plain) |
| `SPARC_LDAP_BIND_DN` | (required) | Service account distinguished name |
| `SPARC_LDAP_BIND_PASSWORD` | (required) | Service account password |
| `SPARC_LDAP_BASE` | (required) | Search base DN |
| `SPARC_LDAP_ATTRIBUTE` | `uid` | User lookup attribute |
| `SPARC_LDAP_CA_FILE` | (none) | PEM CA file to verify the directory server certificate; omit to trust the container/system CA store (add a private CA via `SPARC_EXTRA_CA_CERTS`) (#773) |
| `SPARC_LDAP_TLS_VERIFY` | `true` | Verify the directory server's TLS certificate. **Leave `true`** — `false` encrypts but does not authenticate the server (MITM-open) and is logged loudly on every connection (#773) |

## Outbound TLS Trust & Egress Proxy

For locked-down enterprise or DoD environments (private CAs, a mandated TLS egress proxy). Outbound TLS verification stays **on**; these only add trust or routing (#774, #775).

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_EXTRA_CA_CERTS` | (none) | Path (file, or directory of `.crt`/`.pem`/`.cer`) to custom/private CA certs to trust for **outbound** TLS — LDAPS, OIDC behind a private CA, a TLS-intercepting proxy, or DoD-PKI endpoints. Appended to the system bundle at startup so every outbound client benefits (public CAs stay trusted). Or bake CAs in at build time; see [Trusting a custom CA](#trusting-a-custom-ca) |
| `HTTPS_PROXY` / `HTTP_PROXY` | (none) | Egress proxy for outbound HTTP(S) (OIDC discovery/JWKS, federation sync, content refreshers). Honored scheme-strictly — `HTTPS_PROXY` for `https://`. Lowercase also works |
| `NO_PROXY` | (none) | Comma-separated hosts/domains that bypass the proxy (e.g. internal federation peers). Lowercase also works |

### Trusting a custom CA

Add a CA when SPARC's **outbound** TLS must trust one the public bundle doesn't
hold. Typical cases are a TLS-inspecting egress proxy, an OIDC provider or LDAPS
directory behind a private CA, and DoD-PKI endpoints. Verification stays on: a
CA you add widens trust; it never switches checking off. There are three ways
to add one (#1097).

| Way | When to use it | What it costs |
|---|---|---|
| **1. Runtime mount** (`SPARC_EXTRA_CA_CERTS`) | **Recommended.** Adding the CA is the only reason you would change the image. | Nothing per release. You keep running the image SPARC signed. |
| **2. Derived image** (`FROM` the published image) | Your platform requires trust to be baked into the image, for example air-gapped or no runtime mounts. | A rebuild, and your own signature, on **every SPARC release**. |
| **3. Source-tree build** (`certs/`) | You build SPARC from source anyway. | The same rebuild per release. See `certs/README.md`. |

**1. Runtime mount.** Mount the CA file, or a directory of `.crt`/`.pem`/`.cer`
files, and point `SPARC_EXTRA_CA_CERTS` at it (or use the conventional path
`/rails/certs`). At startup SPARC appends it to the system bundle, so the public
CAs stay trusted:

```yaml
services:
  web:
    environment:
      SPARC_EXTRA_CA_CERTS: /rails/certs
    volumes:
      - ./certs:/rails/certs:ro
```

**2. Derived image.** The published image ends as the non-root user
`1000:1000`, so a derived build can't write the system trust store. The obvious
version fails with `Permission denied` at `update-ca-trust`. Switch to root for
the trust step, then switch back:

```dockerfile
# Pin the base by digest, after verifying its signature (below).
FROM risksentinel/sparc:v1.17.2@sha256:<digest>
USER root
COPY corp-root-ca.crt /etc/pki/ca-trust/source/anchors/corp-root-ca.crt
RUN update-ca-trust
USER 1000:1000
```

> **Don't leave out the last line.** Without `USER 1000:1000` the image still
> works, but SPARC runs as **root**. No functional test notices, and the
> container has lost its non-root hardening.

`update-ca-trust` is in the runtime image (it was kept deliberately, #1001). The
step re-applies SPARC's own CA distrust list, so the new CA is added to the
store rather than replacing it.

A derived image is **your** artifact, not SPARC's, so it's outside SPARC's
signature chain. A deploy-time check against `risksentinel/sparc` fails for it,
correctly. Verify the base you derive from, pin it by digest, and sign your own
build:

```sh
cosign verify risksentinel/sparc:v1.17.2 \
  --certificate-identity-regexp="https://github.com/risk-sentinel/sparc/" \
  --certificate-oidc-issuer="https://token.actions.githubusercontent.com"
```

**Check it worked** before you rely on it. The image has no `openssl` CLI, so ask
Ruby's OpenSSL, the library SPARC's outbound clients use:

```sh
docker run --rm --entrypoint ruby sparc:corp -ropenssl -e '
  ca = OpenSSL::X509::Certificate.new(File.read(ARGV[0]))
  store = OpenSSL::X509::Store.new.tap(&:set_default_paths)
  puts store.verify(ca) ? "trusted" : "NOT trusted: #{store.error_string}"
' /etc/pki/ca-trust/source/anchors/corp-root-ca.crt     # expect: trusted

docker run --rm --entrypoint id sparc:corp -u           # expect: 1000
```

For a runtime mount, run the same Ruby check in the running container
(`docker compose exec web ruby ...`) against the mounted file. The startup log
also says `[ca-trust] trusting 1 custom CA file(s) from /rails/certs`.

**Not covered: the database.** Postgres's client library (libpq) verifies against
`sslrootcert` and ignores `SSL_CERT_FILE`, so none of these ways reaches the
database connection. Use `SPARC_DB_SSLROOTCERT`; see `docs/DATABASE_TLS.md`.

**Usually paired with a proxy.** A TLS-inspecting proxy needs both its CA (here)
and `HTTPS_PROXY` / `NO_PROXY` (above). They apply scheme-strictly (#775):
`HTTPS_PROXY` covers SPARC's `https://` calls. See also
[OIDC sign-in and network egress](Authentication-and-MFA#oidc-sign-in-and-network-egress-1098).

## OAuth Providers

Auto-enabled when the client ID is present (no separate enable flag needed).

### GitHub

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_GITHUB_CLIENT_ID` | (none) | GitHub OAuth app client ID (auto-enables when set) |
| `SPARC_GITHUB_CLIENT_SECRET` | (none) | GitHub OAuth app client secret |

### GitLab

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_GITLAB_CLIENT_ID` | (none) | GitLab application ID (auto-enables when set) |
| `SPARC_GITLAB_CLIENT_SECRET` | (none) | GitLab application secret |
| `SPARC_GITLAB_SITE` | `https://gitlab.com` | GitLab instance URL (for self-hosted) |

## Consent Banner & Environment Header

### Login Consent Banner

Shows a mandatory consent/warning modal before login options appear. The content is sanitized for XSS before rendering. Sample files live in `docs/banners/`; the DoD and demo banners ship at `public/banners/`.

**One variable, `SPARC_BANNER`.** It takes either the notice itself or a path to it:

```bash
SPARC_BANNER='<p><strong>WARNING</strong> Authorized use only.</p>'   # inline markup
SPARC_BANNER='file:public/banners/dod-banner.html'                    # a path
```

A value beginning `file:` is always a path (resolved against `Rails.root` when relative); anything else is always markup. Nothing is inferred from the shape of the value, so a typo'd path can never be rendered *as* the banner — it logs an error and shows nothing. Displaying a file path where the rules of behavior belong would look like the control was satisfied when it was not.

**The banner is shown whenever `SPARC_BANNER` has content.** To hide it, unset the content.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_BANNER` | (none) | Banner HTML inline, or `file:<path>`. Shows the banner when set |
| `SPARC_BANNER_ENABLED` | (ignored) | **Retired (#867).** Read only to log that it is ignored |
| `SPARC_BANNER_HTML` | (none) | **Deprecated (#909)** — use `SPARC_BANNER`. Still honoured |
| `SPARC_BANNER_MESSAGE` | (none) | **Deprecated (#909)** — use `SPARC_BANNER=file:<path>`. Still honoured |

The deprecated pair is honoured rather than ignored because it carries the notice text — ignoring it on upgrade would blank a legal banner. `SPARC_BANNER` wins when set.

> **Planned removal in v1.18.0.** `SPARC_BANNER_HTML`, `SPARC_BANNER_MESSAGE` and `SPARC_BANNER_ENABLED` will be deleted, leaving `SPARC_BANNER` alone. **Migrate before then:** after removal a deployment setting only the old variables shows **no banner at all**, which for an AC-8 notice is a compliance gap, not a cosmetic one.
>
> The reason is that three variables for one setting is what caused the bugs. Each added a precedence rule, and precedence is where this has failed twice — `SPARC_BANNER_ENABLED=TRUE` silently *disabling* the notice, and operators having to choose a variable based on how they were delivering the content. It also has to be legible to an assessor: AC-8, PL-4, PS-6 and PT-4 all cite this configuration, and four variables where one is authoritative, one is inert and two are deprecated cannot be read at a glance.
>
> Migration is an edit, not a swap: `SPARC_BANNER_MESSAGE=path` → `SPARC_BANNER=file:path`; `SPARC_BANNER_HTML=markup` → `SPARC_BANNER=markup`; delete `SPARC_BANNER_ENABLED`.

Only these tags survive sanitization: `p br strong em ul ol li h1`–`h6 a span div`, with `href class style` attributes. Everything else — `<script>`, event handlers — is stripped.

### Environment / Rules-of-Behavior Header (NIST AC-8)

Shows a configurable header bar on **every screen** describing the deployment environment and its rules of behavior (e.g. `PRODUCTION — Authorized use only`). Default-off: an empty/unset `SPARC_HEADER_TEXT` renders no header. Text is escaped plain text (full UTF-8 supported). Maps to NIST **AC-8 (System Use Notification)**.

> Colors are operator-defined and **contrast is not enforced** — you are responsible for readable contrast. Values are validated against a strict hex/`rgb()` grammar; a malformed value falls back to the default. Built-in defaults pass WCAG AA.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_HEADER_TEXT` | (none) | Short environment/rules text shown on all screens; empty hides the header |
| `SPARC_HEADER_TEXT_COLOR` | `#ffffff` | Header text color (hex or `rgb()`/`rgba()`); invalid falls back to default |
| `SPARC_HEADER_HIGHLIGHT_COLOR` | `#1f6fa5` | Header highlight/background color; invalid falls back to default |

## Email / SMTP

Required for registration confirmation, password resets, and notifications.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_ENABLE_SMTP` | on when `SPARC_SMTP_ADDRESS` is set | Enable SMTP email delivery. Setting an address turns it on; set `false` to turn it off |
| `SPARC_SMTP_ADDRESS` | (none) | SMTP server address |
| `SPARC_SMTP_PORT` | `587` | SMTP server port |
| `SPARC_SMTP_USERNAME` | (none) | SMTP username |
| `SPARC_SMTP_PASSWORD` | (none) | SMTP password |
| `SPARC_SMTP_AUTH` | `plain` | Auth method (plain, login, cram_md5) |
| `SPARC_SMTP_STARTTLS_AUTO` | `true` | Auto-negotiate STARTTLS |
| `SPARC_SMTP_FROM_ADDRESS` | (none) | Default sender address |

## Logging

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_LOG_TO_STDOUT` | `false` (`true` in prod) | Log to STDOUT (for container logs) |
| `SPARC_STRUCTURED_LOGGING` | `false` | Emit JSON logs (CloudWatch/ELK/Splunk friendly) |
| `SPARC_LOG_LEVEL` | `info` | Log level (debug, info, warn, error) |
| `SPARC_LOG_CREDENTIALS` | `false` | **Disables credential redaction in the logs.** By default SPARC replaces the secret in connection URIs, `password=` strings and inspected config hashes, because a driver error can otherwise write the database password to CloudWatch. Turn on only while the credential itself is what you are debugging — then unset it and treat any password logged meanwhile as **compromised** and rotate it. A warning is logged at boot whenever it is on |

## Storage & Uploads

By default SPARC stores uploads on local disk. Set `ACTIVE_STORAGE_SERVICE=amazon` to use S3.

> **Production S3 access uses the ECS task IAM role** — no static AWS keys are configured as app environment variables. Grant the task role S3 permissions on your bucket via your deployment infrastructure.

| Variable | Default | Description |
|----------|---------|-------------|
| `ACTIVE_STORAGE_SERVICE` | `local` | Storage backend (`local` or `amazon`) |
| `SPARC_PERSIST_S3_BLOB` | `true` (retain) | Keep the original upload blob after a successful parse so exported documents keep durable back-matter artifacts. Set `false` to purge-after-parse |
| `SPARC_MAX_UPLOAD_MB` | `50` | Max upload size (MB) for all document types; also caps uncompressed zip totals (zip-bomb defense) |
| `SPARC_MAX_AVATAR_MB` | `2` | Max user-avatar upload size (MB), separate from document uploads |

Align your reverse-proxy body cap to roughly `SPARC_MAX_UPLOAD_MB + 10 MB` so the proxy fails fast on oversized requests.

### Cookieless User-Data Subdomain

User-uploaded blobs are served from a separate cookieless hostname so injected scripts can never read the SPARC session cookie.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_USERDATA_HOST` | (derived) | Override hostname for serving ActiveStorage blobs; when unset, derived as `userdata.<host>` from `SPARC_APP_URL`. Most operators don't need to set this |

## Rate Limiting

Rack::Attack throttle thresholds. Defaults are conservative; tighten for high-security tenants. Throttled requests get HTTP `429` with `Retry-After`.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_RATE_LIMIT_UPLOADS_PER_5MIN_PER_IP` | `60` | Per-IP cap on upload endpoints |
| `SPARC_RATE_LIMIT_UPLOADS_PER_HOUR_PER_USER` | `250` | Per-user cap on upload endpoints |
| `SPARC_RATE_LIMIT_API_WRITES_PER_MINUTE` | `300` | Per-token cap on `/api/v1` write methods |
| `SPARC_RATE_LIMIT_LOGIN_FAILURES_PER_MIN` | `3` | Per-IP cap on login failures (credential-stuffing defense) |
| `SPARC_RATE_LIMIT_CONTROLS_DOWNLOADS_PER_5MIN_PER_IP` | `30` | Per-IP cap on Controls-layer downloads in 5 minutes. Matters most with `SPARC_PUBLIC_CATALOGS=true`, when those downloads are anonymous and a full catalog export costs ~24s and ~3 MB |
| `SPARC_RATE_LIMIT_CSP_REPORTS_PER_MIN` | `60` | Per-IP cap on Content-Security-Policy violation reports per minute |
| `SPARC_RATE_LIMIT_SAFELIST_CIDRS` | `127.0.0.1,::1` | CIDRs that bypass all throttles (health checks, NLB targets) |

## Document Lifecycle & Workflow

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_REQUIRE_DOCUMENT_APPROVAL` | `true` | Catalogs, profiles, baselines and CDEFs must be approved before they can be published. Set `false` to publish without review |
| `SPARC_INACTIVITY_DAYS` | `30` | Days of user inactivity before an account is auto-deactivated. The break-glass admin is exempt — see below |
| `SPARC_PASSWORD_EXPIRY_DAYS` | `30` | Days before a local-auth password expires (SSO users exempt; break-glass admin exempt — see below) |
| `SPARC_API_TOKEN_MAX_DAYS` | `365` | Longest a service account's API token may live. A service-account token must expire; a person's may still be set to never expire (#1176) |
| `SPARC_API_TOKEN_RENEWAL_GRACE_DAYS` | `7` | After a token is renewed, how long the token it replaces keeps working. `0` ends it at once (#1176) |
| `SPARC_PROCESSING_STUCK_MINUTES` | `5` | Minutes after which a stuck document stops auto-refreshing its show page |

### Administrator lockout protection (v1.15.4)

A deactivated account cannot sign in at all, and only *another* administrator can
restore it — so an instance that deactivates its last admin has no way back in
short of shell access. Two guards prevent that:

- The account named by **`SPARC_ADMIN_EMAIL`** (matched regardless of case) is
  exempt from inactivity deactivation and from password expiry, because that
  credential is rotated externally rather than by signing in. The exemption covers
  that **one account**, not everyone with the admin flag — named administrators
  still age out and their passwords still expire.
- Suspending or deactivating the **last active administrator** is refused on every
  path (admin screens, API, and the inactivity sweep) and written to the audit log.

`SPARC_ADMIN_EMAIL` is never empty — unset, it falls back to `admin@sparc.local`.
**Point it at your real break-glass account.** If you renamed or replaced that
account without updating this variable, the exemption still protects
`admin@sparc.local` while your actual break-glass admin is exposed to the sweep.

## Artifact Retention

Controls automatic cleanup of orphaned upload artifacts and per-version copies.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_ARTIFACT_REAPER_INTERVAL_DAYS` | `7` | How often the artifact-reaper job runs (1–90) |
| `SPARC_ARTIFACT_REAPER_PURGE` | `false` | Let the reaper delete blobs nothing references. Off, it only reports them |
| `SPARC_ARTIFACT_REAPER_MIN_AGE_HOURS` | `24` | Never reap a blob younger than this, so an upload still being saved is not taken for an orphan |
| `SPARC_ARTIFACT_COPY_PER_VERSION` | `false` | Give every artifact version its own physical copy instead of sharing the current blob by reference. For per-version immutability, at the cost of storage |

## Retired Settings

SPARC no longer reads these (v1.17.2, #1120). If one is still set, SPARC logs a
warning at boot naming what to use instead. Delete it from your configuration.

| Variable | Use instead |
|----------|-------------|
| ~~`SPARC_OIDC_FORCE_MFA`~~ | It never forced MFA. Use `SPARC_REQUIRE_AUTH_METHODS` or `SPARC_REQUIRE_FIDO2` |
| ~~`SPARC_ENABLE_EMAIL_CONFIRMATION`~~ | Nothing; it was never read |
| ~~`SPARC_WELCOME_TEXT`~~ | Nothing; the login page never showed it |
| ~~`SPARC_RATE_LIMITING_ENABLED`~~ | Rate limiting is always on; tune the `SPARC_RATE_LIMIT_*` settings |
| ~~`SPARC_ARTIFACT_REAPER_ENABLED`~~ | `SPARC_ARTIFACT_REAPER_PURGE` and `SPARC_ARTIFACT_REAPER_INTERVAL_DAYS` |
| ~~`SPARC_SA_INACTIVITY_DAYS`~~ | `SPARC_INACTIVITY_DAYS`, which covers service accounts too |

## Dynamic Roles

Comma-separated lists overriding the built-in defaults. Set these **before** inviting members — existing assignments are not migrated.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_ORGANIZATION_ROLES` | (built-in agency roles) | Role names available to organization members (plus the always-present "Org Admin") |
| `SPARC_AUTH_BOUNDARY_ROLES` | `authorizing_official, system_owner, ciso, isso, project_member, assessor, view_only` | Roles available to authorization-boundary members. Replaces the built-in list, so it can subset as well as extend. An entry may be a built-in key, a recognised label or abbreviation (`ISSO`, `AO`, `Team Member`, `Assessor / 3PAO` all resolve to their built-in role), or a new custom role; write `role:Label` to set the display label. Case and punctuation are ignored when matching, so `ISSO` and `isso` are the same role. The built-in roles stay valid on existing records even when the list narrows (#875) |
| `SPARC_ENVIRONMENTS_LIST` | DEV, TEST, STAG, UAT, QA, PROD | Selectable environments for boundaries as `Name:CODE` pairs, e.g. `Development:DEV,Production:PROD` |

## OSCAL Organization Metadata

Default values embedded in generated OSCAL exports (SSP, SAR, CDEF). Empty values are omitted from exports.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_ORG_NAME` | `Default Organization` | Organization name in OSCAL metadata |
| `SPARC_ORG_DESCRIPTION` | (none) | Organization description |
| `SPARC_ORG_ADDRESS` | (none) | Organization address |
| `SPARC_ORG_CONTACT_PERSON` | (none) | Primary contact person |
| `SPARC_ORG_CONTACT_EMAIL` | (none) | Primary contact email |

## OSCAL Export Signing

SPARC signs its OSCAL exports when a key is set, so a system that receives them
can verify a document wherever it has been stored before trusting it. This
matters most for an SSP: it names who holds which role, so an edited copy could
otherwise grant someone a role.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_EXPORT_SIGNING_KEY` | (none: unsigned) | Ed25519 private key, PEM or the base64 of its 32-byte seed. Generate one with `openssl genpkey -algorithm ed25519 -out export-signing.pem` and keep it in your secret store |
| `SPARC_EXPORT_SIGNING_KEY_NEXT` | (none) | The key that will replace it (public or private PEM), published as `next` so consumers can pin it before the change |

- The signature is at `…/export/signature` beside each OSCAL export; the public keys are at `/api/v1/federation/identity`. How to verify: [docs/api/endpoints/export-signatures.md](https://github.com/risk-sentinel/sparc/blob/main/docs/api/endpoints/export-signatures.md).
- Without a key, exports are unsigned, the signature URL answers 404, and a warning is logged at boot.
- With a key that cannot sign, OSCAL exports are refused rather than served unsigned, and the problem is logged at boot.
- To rotate: set the new key as `SPARC_EXPORT_SIGNING_KEY_NEXT` and restart, then later move it to `SPARC_EXPORT_SIGNING_KEY` and unset `_NEXT`.

## HDF Normalization

Controls how Heimdall Data Format (HDF) inputs are normalized during SAR/POAM conversion.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_HDF_ALLOWED_VERSIONS` | (accept bundled) | Comma-separated list of accepted hdf-cli versions; unset accepts whatever the image bakes |

## DISA CCI Catalog Retrieval

Source URL and revision set used when SPARC fetches the DISA CCI list for NIST 800-53 mapping. Override the URL for air-gapped or mirror environments.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_DISA_CCI_URL` | DISA cyber.mil ZIP URL | Source URL for the DISA CCI list ZIP |
| `SPARC_CCI_REVS` | `4,5` | Comma-separated NIST 800-53 revisions to extract from the CCI list |

## AWS Labs CDEF Ingestion

Runtime ingestion of OSCAL Component Definitions from [`awslabs/oscal-content-for-aws-services`](https://github.com/awslabs/oscal-content-for-aws-services). Off by default so air-gapped tenants are unaffected. Imported CDEFs are read-only; users click "Copy for editing" to amend.

| Variable | Default | Description |
|----------|---------|-------------|
| `SPARC_AWS_LABS_CDEF_ENABLED` | `false` | Master switch for AWS Labs CDEF ingestion |
| `SPARC_AWS_LABS_CDEF_REPO` | `awslabs/oscal-content-for-aws-services` | Override source repo (internal fork/mirror) |
| `SPARC_AWS_LABS_CDEF_BRANCH` | `main` | Pin to a tag or branch for reproducibility |
| `SPARC_AWS_LABS_OSCAL_VERSIONS` | (auto-detect) | OSCAL versions to ingest, e.g. `1.2.1, 1.2.2`. Commas, semicolons or spaces separate; quotes, brackets and a leading `v` are ignored. A file in any other version is skipped, and the refresh status says how many were |
| `SPARC_AWS_LABS_CDEF_REFRESH_INTERVAL_DAYS` | `7` | How often the recurring refresh job runs (clamped 1..90) |
| `SPARC_AWS_LABS_GITHUB_TOKEN` | (unset) | Optional GitHub PAT (`contents:read`) to raise the API rate limit 60→5000/hr |

### What the last refresh did

Beside **Refresh from AWS Labs**, the Component Definitions screen shows the
last refresh's state to anyone who may start one:

| Shown | Meaning | What to do |
|---|---|---|
| queued | Accepted; waiting for the job worker | Wait a minute or two |
| queued … and never started | The job worker has not picked it up in 15 minutes | Check the worker is running (`SOLID_QUEUE_IN_PUMA`, or a separate `bin/jobs` process) |
| could not be queued | The job queue refused it | Read the reason shown; check the queue database |
| running | In progress; a full refresh takes one to two minutes | Wait |
| … imported, … unchanged, … failed | Finished | For failures, see below |
| imported nothing: the version filter kept none … | Every upstream file is in an OSCAL version the setting excludes | Set `SPARC_AWS_LABS_OSCAL_VERSIONS` to the versions shown as skipped, restart, and refresh again |
| failed | The run stopped with an error | The error is shown; it is also in the audit log as `aws_labs_cdef_refresh_failed` |

Each state is an audit event (`aws_labs_cdef_refresh_requested`, `_started`,
`_completed`, `_kept_nothing`, `_failed`, `_enqueue_failed`). A refresh that
keeps nothing does not record the upstream listing as seen, so after fixing the
setting the next scheduled refresh tries again; you do not need to press
Refresh Now.

### When a refresh does not complete

A refresh imports each component definition independently, so one file failing
no longer costs you the rest of the run — including a rate-limited or timed-out
fetch, which previously abandoned the entire pass.

A file that fails leaves **nothing behind**: the import is atomic per file, so
there is no half-created component definition to find or clean up. That is what
makes the fix simple — **press "Refresh from AWS Labs" again**. Files already
imported are skipped as unchanged, and anything that failed is retried, so
repeated refreshes converge on the complete corpus.

To see whether a refresh was partial, check the audit log for
**`aws_labs_cdef_refresh_degraded`**. It records how many files failed, the
error classes with counts, and the affected paths. A run that imported
everything emits no such event. The same detail is written to the application
log, so a partial run can be diagnosed without reproducing it.

If failures persist across refreshes for the same files, the error class in that
audit event is the thing to report — it distinguishes an upstream content
problem from a transient network one.

## Redis / Background Jobs

**Solid Queue is the default background-job backend and needs no Redis.** Redis (with the optional Sidekiq adapter) is only required if you explicitly opt into Sidekiq.

| Variable | Default | Description |
|----------|---------|-------------|
| `REDIS_URL` | `redis://localhost:6379/0` | Redis connection URL — required **only** when using the optional Sidekiq adapter |
| `SOLID_QUEUE_IN_PUMA` | (unset) | Run Solid Queue in-process with Puma (single-server deploys) |
| `JOB_CONCURRENCY` | `1` | Number of Solid Queue worker processes |

## Seed Data

Neither variable is set by default, so a seeded instance carries catalogs,
roles and converters and nothing else.

| Variable | Values | What it seeds |
|---|---|---|
| `SPARC_SEED_DEMO` | `true` | Illustrative records — organizations, boundaries, a couple of SSPs and SARs, evidence, sample artifacts. Enough that screens are not empty |
| `SPARC_SEED_REFERENCE` | `lean`, `full` | The **reference leveraged authorization estate**: two organizations in a real leveraging relationship, each with a complete chain from profile to POA&M |

They are gated separately on purpose. Demo data is a scattering of records; the
reference estate is one coherent authorization and costs meaningfully more to
build, so wanting the first does not get you the second.

`lean` curates 40 controls spanning all 20 families; `full` uses the real NIST
MODERATE and LOW baselines. Loading one tier replaces the other — there is one
reference estate, not one per tier.

### Production-mode targets

| Variable | Values | Effect |
|---|---|---|
| `SPARC_ALLOW_REFERENCE_ESTATE` | `true` | Permits the estate in a production-mode instance |

**Neither tier loads in production by default**, because a reference estate is
indistinguishable from real authorization data once it is in a database.

Production *mode*, though, is not the same as a production *deployment*. Every
container image runs in production mode, including the disposable target you
point a security scan at — and a scan needs full documents to crawl. Setting
`SPARC_ALLOW_REFERENCE_ESTATE=true` allows that case.

A second gate stays in place regardless of the flag: **the estate refuses to
load if the instance already holds any authorization boundary, SSP, SAP, SAR or
POA&M that is not its own**, and names what it found. A scan target is freshly
built and empty; a live deployment never is — so setting the flag against your
real deployment by mistake still refuses.

While an estate is loaded in production mode, SPARC logs a warning at every boot
naming the tier and the removal command. Every record it owns is named
`Reference …`.

See [Getting Started §5](Getting-Started#5-optional--load-a-realistic-authorization-to-look-at)
for what it contains and how to remove it.

## Docker Compose Defaults

Development `docker-compose.yaml` uses offset host ports to avoid conflicts with local services:

| Service | Container Port | Host Port |
|---------|---------------|-----------|
| PostgreSQL | 5432 | **5433** |
| Redis (optional) | 6379 | **6380** |
| Web | 3000 | 3000 |

> The Redis container ships in the Compose file for convenience but is only exercised when you opt into the Sidekiq adapter; the default Solid Queue backend does not use it.

## Related

- [docs/ENVIRONMENT_VARIABLES.md](https://github.com/risk-sentinel/sparc/blob/main/docs/ENVIRONMENT_VARIABLES.md) — Exhaustive canonical reference (all variables, including advanced deployment options)
- [docs/AUTHENTICATION.md](https://github.com/risk-sentinel/sparc/blob/main/docs/AUTHENTICATION.md) — Auth provider setup guide
- [docs/OKTA_DEV_SETUP.md](https://github.com/risk-sentinel/sparc/blob/main/docs/OKTA_DEV_SETUP.md) — Okta OIDC configuration walkthrough
