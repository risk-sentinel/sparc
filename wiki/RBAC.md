# Role-Based Access Control (RBAC)

_Reflects SPARC **v1.16.1**. Authoritative source: `app/models/role.rb` (permission keys) and the built-in role defaults in `app/lib/built_in_roles.rb` (applied by the `roles` seed section)._

## Overview

SPARC implements a granular Role-Based Access Control system with **30 roles** aligned with [NIST SP 800-37 Rev. 2](https://csrc.nist.gov/publications/detail/sp/800-37/rev-2/final) (Risk Management Framework). The system is designed to mirror real-world security authorization workflows, ensuring that each user in the compliance lifecycle has precisely the access they need and nothing more.

The role taxonomy is grounded in the NIST RMF and aligns with **OSCAL (Open Security Controls Assessment Language) responsible-party definitions**. OSCAL does not define its own role taxonomy; instead it relies on standard RMF roles referenced in OSCAL metadata (`party` and `role` elements across Catalogs, Profiles, SSPs, Assessment Plans, SARs, and POA&Ms). The 30 roles represent the complete canonical set for OSCAL implementation, drawn from NIST SP 800-37 Rev. 2, OSCAL documentation, and FedRAMP-specific guidance (including FedRAMP Rev. 5 baselines and FedRAMP 20x automation). All roles are seeded via `db/seeds.rb` from the shipped defaults in `app/lib/built_in_roles.rb`, and manageable in the admin UI at `/admin/roles`. An instance administrator's changes to a built-in role are kept across upgrades — see [Shipped Defaults and Administrator Overrides](#shipped-defaults-and-administrator-overrides).

Authorization is enforced through **three layers**, evaluated in order:

| Layer | Mechanism | Scope |
|-------|-----------|-------|
| 1. Instance-administrator authority | `instance_administrator?` — the break-glass `admin` column **or** an instance role carrying `admin.administer` (#1044) | Global bypass -- all checks pass |
| 2. Role-based | `has_role?(role_name, authorization_boundary_id:)` | Structural access by job function |
| 3. Permission-based | `has_permission?(key, authorization_boundary_id:)` | Granular control over specific resources |

**No sign-in method configured:** SPARC fails closed. Every check above applies in every configuration; none is skipped because no sign-in method is set up. With no method configured nobody can sign in, so:

- every page except the public ones below sends the visitor to `/login`, which says sign-in is not set up;
- every API request without a valid token answers `401`;
- the library (control catalogs, baselines, component definitions, mappings, converters) is readable without signing in only when `SPARC_PUBLIC_CATALOGS=true`, as on any instance.

Until v1.17.12 this configuration skipped every check and the API treated a request with no token as the first user ([#1327](https://github.com/risk-sentinel/sparc/issues/1327)).

**Reachable without signing in (NIST AC-14):** `/login` and the consent banner; the sign-in flows themselves (OIDC/GitHub/GitLab callbacks, PIV, FIDO2, password reset, self-registration when enabled); the About pages; the health probes; the browser's CSP violation reports; a provider's signed document push; and, with `SPARC_PUBLIC_CATALOGS=true`, the library reads. Nothing else.

---

## Instance Admin

Since **v1.16.1 (#1044)** there are **two ways** to hold instance-wide
administrative power, and they are deliberately different things.

| | **Break-glass account** | **Instance Administrator role** |
|---|---|---|
| What it is | A boolean column on the User model | An instance-scoped **role** carrying the `admin.administer` permission |
| Who holds it | One dedicated account, established at boot (`SPARC_ADMIN_EMAIL`) | Any named user the identity provider grants it to |
| How it is used | A **local** sign-in with a credential checked out of a vault — EPV, AWS Secrets Manager or equivalent | The person's ordinary SSO sign-in |
| How it ends | It does not — permanent by design | The IdP drops the group; the next sign-in revokes it |
| Grantable by an IdP | **Never** | Yes, when allowlisted |

Both pass every administrative gate. What separates them is **provenance** —
and the audit trail records which one acted (see below).

### The break-glass account

- Bypasses ALL authorization checks across all authorization boundaries and resources.
- The first Instance Admin account is bootstrapped during `db:seed` with a randomly generated 16-character password.
- The bootstrapped admin **must change their password on first login**.
- **Cannot be granted or revoked by an identity provider.** `IdpGrantResolver`
  only ever produces roles and organization memberships, so no directory claim
  can reach the column. That is what makes granting instance roles from an IdP
  safe at all: recovery from a misconfigured directory is always available.
- **Only the break-glass account may confer the column on someone else.** A
  time-boxed administrator cannot — otherwise a grant lasting an afternoon
  could mint a permanent administrator before it expired.
- Retains local sign-in even when `SPARC_REQUIRE_AUTH_METHODS` mandates SSO for
  everyone else (#1082), because an IdP outage is exactly when it is needed. The
  login page demotes the password form to an **"Administrator sign-in"**
  disclosure rather than removing it.

> Because the credential is shared and vault-held, SPARC can only record that
> *the account* signed in. Attribution to a human runs through your vault's
> **checkout record**. That is the reason to prefer the role below for routine
> administration.

### Instance-administrator authority, granted for a window

An ordinary named user can be granted the seeded **`instance_admin`** role,
which carries `admin.administer` and confers the same authority for as long as
the directory says so:

```bash
SPARC_OIDC_INSTANCE_ROLES="instance_admin"   # allowlist it — empty by default
```

Then, in the IdP, grant the matching group with an expiry. Okta can expire a
group membership after a set duration, so nobody has to remember to take it
away.

**Three things bound it**, and an operator should understand all three:

1. The **IdP** decides when the grant ends.
2. SPARC learns at the **next sign-in** — `EntitlementSync` in `authoritative`
   mode revokes IdP-sourced grants that the claim no longer carries.
3. `SPARC_SESSION_MAX_HOURS` (#1043) bounds the session that is **already open**.
   Without it, an administrator who never goes idle keeps a revoked grant alive.

> The real duration is therefore *the IdP's expiry plus the remainder of any
> open session, up to the session cap*. An operator setting a one-hour Okta
> duration should expect that, not exactly one hour.

Two things it deliberately cannot do: set the `admin` column on a user, and
approve a document or finding disposition **it submitted itself** — ordinary
separation of duties, which a temporary grant does not suspend.

### Which authority acted

Every audit event written by an administrator carries `admin_authority`:

| Value | Meaning |
|---|---|
| `break_glass` | The dedicated account. Trace the human through the vault checkout record |
| `instance_admin` | A named person holding a time-boxed grant |
| *(absent)* | Not an administrative actor, or the event predates v1.16.1 |

> Day-to-day users should be assigned appropriate roles instead of either.

---

## Organization ↔ Boundary Assignment

Authorization boundaries can be associated with an organization. Who may change that association:

- **Attaching an _unassigned_ boundary** to an organization requires the **Org Admin** role (`org_admin` organization membership) on that target organization — or Instance Admin.
- **Moving a boundary between organizations** (it already belongs to a different org) is **Instance Admin only**. The admin organization screen surfaces this with a confirmation and a note; non-admin attempts are refused.

Both surfaces — the admin organization screen and the API (`PATCH /api/v1/authorization_boundaries/:id/organization`) — enforce the same rule through a single authorization service, so they cannot drift. Personnel assigned to a boundary through the admin screen and through the boundary's Personnel Roster are both shown on that roster, and since v1.16.0 both grant permissions — a roster entry provisions a boundary-scoped `user_roles` row (#707). (#770)

---

## Role Scoping

SPARC roles are divided into two categories based on their scope:

- **Instance-Scoped Roles** (11 roles) -- Apply globally across all authorization boundaries. Stored with `authorization_boundary_id = NULL` in the `user_roles` table.
- **Authorization-Boundary-Scoped Roles** (19 roles) -- Apply only to the specific authorization boundary they are assigned to. Stored with an `authorization_boundary_id` value in the `user_roles` table.

A single user can hold:
- Multiple instance-scoped roles simultaneously.
- Different authorization-boundary-scoped roles across different authorization boundaries.
- A combination of instance-scoped and authorization-boundary-scoped roles.

**A boundary-scoped role cannot be held instance-wide, and an instance-scoped role cannot be pinned to a boundary.** `UserRole` validates this in both directions, so Authorizing Official, System Owner, ISSO, CISO and the rest are *always* per-boundary — a user is AO **on a boundary**, never AO everywhere. Attempting either raises a validation error rather than being silently accepted.

---

## How a user gets a boundary-scoped role

Two paths, and both write to `user_roles`:

| Path | `source` | Who does it |
|---|---|---|
| **Added to a boundary's Personnel Roster** with a role | `membership` | Anyone holding `authorization_boundaries.manage_members` on that boundary (ISSM / ISSO / SO-ISO), or an Instance Admin |
| **Assigned directly** in Admin → Users | `manual` | Instance Admin |

### Roster membership grants permissions (#707)

Adding someone to a boundary's roster with a role **grants that role's permissions on that boundary**, scoped to it. Changing their role on the roster re-points the grant; removing them revokes it.

This was not always true. Until v1.16.0 the roster and the permission model were separate tables that never met: a roster entry recorded *who was on a boundary*, while `user_roles` recorded *what they could do*, and creating the first never created the second. A member added as ISSO held zero permissions. That went unnoticed because the boundary-scoped screens had no authorization checks at the time — the roster looked like it worked because nothing was asking. #919 added those checks, which is why the two had to be connected in the same release.

**The two `source` values do not interfere.** Removing someone from a roster revokes only the `membership` grant; an Instance Admin's deliberate `manual` assignment survives. This is why the column exists — otherwise a roster edit would silently undo an unrelated decision.

### Per-boundary granularity

Because every roster entry carries its own role, the same person can hold different authority on different boundaries:

> A user who is **ISSO on Boundary A** and **View Only on Boundary B** can write the SSP on A, can only read on B, and has no instance-wide write permission anywhere.

That is the intended model: a role is a statement about a boundary, not a title a person carries across the instance.

### Roles the roster cannot grant

The roster vocabulary and the canonical role catalog are not identical. Four names match exactly (`ciso`, `isso`, `project_member`, `view_only`); three are translated (`authorizing_official` → AO, `system_owner` → SO-ISO, `assessor` → Assessor / 3PAO).

A custom role configured through `SPARC_AUTH_BOUNDARY_ROLES` that matches no canonical role **grants nothing** and logs a warning naming the valid options. This is deliberate: inventing permissions for an unrecognised role name would be worse than granting none. Define a matching role in **Admin → Roles** if a custom name needs real authority.

---

## Permission Keys

SPARC defines **36 permission keys** across 16 resource areas (`Role::PERMISSION_KEYS` in `app/models/role.rb`). Each key is a `resource.action` string and controls a specific operation on a resource type. Permissions are stored as a JSONB `"resource.action" => boolean` hash on each `Role`.

| Key | Description |
|-----|-------------|
| `catalogs.write` | Create / edit control catalogs |
| `catalogs.approve` | Approve / publish a control catalog |
| `profiles.write` | Create / edit baselines / profiles |
| `profiles.approve` | Approve / publish a baseline / profile |
| `authorization_boundaries.read` | View an authorization boundary, its ATO wizard, and download its ATO package (on that boundary, or instance-wide) |
| `authorization_boundaries.write` | Edit a boundary, attach documents, build its ATO package (on that boundary); create a boundary (instance-level only). Deleting one is Instance-Admin-only. |
| `authorization_boundaries.manage_members` | Add / remove members and assign roles within a boundary |
| `ssp.read` | View System Security Plans |
| `ssp.write` | Create / edit System Security Plans |
| `sar.read` | View Security Assessment Results |
| `sar.write` | Create / edit Security Assessment Results |
| `sap.read` | View Security Assessment Plans |
| `sap.write` | Create / edit Security Assessment Plans |
| `poam.read` | View POA&Ms |
| `poam.write` | Create / edit POA&Ms |
| `cdef.read` | View Component Definitions |
| `cdef.write` | Create / edit Component Definitions. Held on a boundary, it writes the CDEFs scoped to that boundary (v1.17.2, #1258); held across the instance, every CDEF |
| `cdef.approve` | Approve or reject a Component Definition submitted for review, at the tier it asks to reach (#1275): held on its boundary, for that boundary or organization-wide in the boundary's organization; held across the instance, for any tier including instance-wide. Publishing is a write (`cdef.write`); only an instance-level approver may publish over the API without review |
| `evidence.read` | View evidence artifacts |
| `evidence.write` | Upload / edit / link evidence artifacts |
| `evidence.attest` | Sign an attestation — assert, as an accountable role, that evidence is accurate |
| `mappings.write` | Create / edit control mappings |
| `converters.write` | Configure / manage converter definitions |
| `back_matter.read` | View back-matter resources |
| `back_matter.write` | Create / edit back-matter resources |
| `back_matter.promote` | Promote a back-matter resource to the next version / boundary |
| `back_matter.approve_promotion` | Approve a pending back-matter promotion |
| `back_matter.archive` | Archive a back-matter resource |
| `back_matter.bulk_import` | Bulk-import back-matter resources |
| `back_matter.federate` | Federate back-matter resources across authorization boundaries / peers |
| `amendment.approve` | Approve / reject an HDF Amendment (a scanner-finding disposition) so it suppresses its finding |
| `exchange.upload` | Upload a FedRAMP, OSCAL, HDF or XCCDF document into a boundary's received documents (on that boundary). An upload never takes effect until a reviewer accepts it |
| `exchange.review` | Accept, respond to or reject a received document version (on that boundary). The person who uploaded a version cannot decide it; the break-glass administrator is exempt |
| `incident.read` | Read a boundary's FedRAMP incidents and their reports (on that boundary). Not part of any "all read" role |
| `incident.write` | Record a boundary's FedRAMP incidents and the reports sent (on that boundary) |
| `connections.manage` | Register and manage connections to other systems (their addresses, credential and trust pins), pull now, discover and test. Instance-level only: a grant on one boundary does not count |
| `admin.rotate_credentials` | Rotate instance credentials / master secrets |
| `admin.administer` | **Instance-administrator authority.** Opens every administrative screen and satisfies every other permission check. Intended to be granted by an identity provider for a **bounded window** (see below) rather than held permanently |

**Resource groups** (`Role::RESOURCE_LABELS`): Control Catalogs, Baselines / Profiles, Authorization Boundaries, System Security Plans, Security Assessment Results, Security Assessment Plans, POA&Ms, Component Definitions, Evidence, Control Mappings, Converters, Back-Matter Resources, HDF Amendments, Received Documents, FedRAMP Incidents, Connections, Instance Administration.

### `amendment.approve` (#809)

Triaging a scanner finding (`evidence.write`) and *approving* the resulting amendment are deliberately separate acts — the approval is what makes a disposition suppress its finding during aggregation and export, for the length of its validity window. `amendment.approve` is granted by default to the **Authorizing Official**, **Agency Authorizing Official**, and **ISSM** role seeds (the roles that accept residual risk), and Instance Admins bypass it. Any other role can be granted the key from **Admin → Roles**. See [User Guide: HDF Amendment Triage](User-Guide-HDF-Amendment-Triage).

### Connections and received documents (v1.17.11, #1354)

Three keys cover documents SPARC receives from other systems:

- `connections.manage` is **instance-wide**: it opens **Settings →
  Connections**, where connections, their documents and their trust pins are
  registered. Instance Admins hold it implicitly.
- `exchange.upload` (per boundary) uploads a document into the boundary's
  **Received documents**. The seeds grant it to every role that holds
  `evidence.write`.
- `exchange.review` (per boundary) accepts, responds to or rejects a received
  version. The seeds grant it to every role that holds `amendment.approve`.

Reading received documents uses `evidence.read`. **Separation of duties:** the
person who uploaded a version cannot decide it, even when they hold
`exchange.review`; Instance Admins are exempt (break-glass). See
[User Guide: Connections & Received Documents](User-Guide-Connections-and-Received-Documents).

### FedRAMP incidents (v1.17.11, #1390)

A boundary's FedRAMP incidents are sensitive, so they have permissions of their
own rather than following `evidence.*`:

- `incident.write` (per boundary) records incidents and the reports sent. The
  seeds grant it to the roles that run the system's security day to day:
  **Cloud Service Provider**, **ISSM**, **ISSO**, **System Owner / ISO** and
  **System Operator / Administrator**.
- `incident.read` (per boundary) reads them. The seeds grant it to those roles
  and to the **Authorizing Official**, **Agency Authorizing Official** and
  **CISO**.

The Ongoing Certification Report summarizes incidents, so reading it needs
`incident.read` as well as `evidence.read`.

No assessor or view-only role holds either, and the instance-wide read-only
roles (Global Viewer and the like) do not include `incident.read`. Grant it
from **Admin → Roles**. Instance Admins hold both.

### Who may attest to evidence

Uploading evidence and *vouching* for it are separate acts, and `evidence.attest`
is the second one. An attestation is evidence whose whole substance is who
asserted it — a System Owner confirming a periodic access review, say — so
holding `evidence.write` is not sufficient. SPARC checks that the attester holds
the role they are attesting under **on that system's authorization boundary**,
not merely somewhere.

By default the key is granted to the accountable boundary roles — **Authorizing
Official**, **Agency Authorizing Official**, **System Owner / ISO**, **ISSM**,
**ISSO**, **CISO** and **Common Control Provider** — and to **Policy Manager** at
the instance tier.

**Assessor / 3PAO is deliberately excluded.** An assessor must not vouch for the
evidence it will later assess independently, the same separation of duties that
keeps assessors out of back-matter authoring.

The two tiers are not interchangeable, and the difference is deliberate. A grant
made at the **instance** level satisfies a permission check on *every* boundary,
so instance-scoped attesting authority applies only to **instance-wide
evidence** — provider material inherited from a leveraged system, which belongs
to no single boundary. It does **not** let Policy sign for an individual system's
evidence; that remains the accountable boundary roles' job. For the same reason
the key is withheld from Senior Accountable Official, whose permissions are
otherwise derived from CISO's.

Instance Admins may attest, as they clear every other permission check, but only
under a role that actually carries the key — the bypass is on *who holds* the
role, never on what the vocabulary contains.

Any role can be granted or denied the key from **Admin → Roles**, so an
organization whose process differs can express it.

> **Note on seeded assignments (updated #919).** The permission *keys* above are the full set the platform can enforce, and — with one deliberate exception — every one is now granted to at least one seeded role. Before #919, eleven keys were enforced by code but granted to **no** role; because Instance Admins bypass permission checks entirely, that silently made back-matter authoring, promotion, and catalog/profile/CDEF approval **admin-only out of the box**. Nobody decided that, it fell out of the seeds. The current posture: **boundary-scoped back-matter** (`back_matter.write`, `.promote`, `.archive`, `.bulk_import`, and `converters.write`) is granted to the fourteen boundary roles that already write documents — excluding **Assessor / 3PAO** (separation of duties: an assessor must not edit the provenance it assesses), **View Only**, and the three oversight roles that write no document at all. **Instance-tier back-matter** (`back_matter.approve_promotion`, `.federate`) plus `catalogs.approve` and `profiles.approve` go to **Policy Manager**: a boundary *requests* promotion and the instance *approves* it, so granting both legs to one role would defeat the review queue. `cdef.approve` goes to ISSM / ISSO / SO-ISO **and** Policy Manager, and since v1.17.2 (#1257) Policy Manager also holds `cdef.write`. `authorization_boundaries.write` and `authorization_boundaries.manage_members` are delegated to **ISSM / ISSO / SO-ISO**, so roster management is no longer admin-only. The one exception is `admin.rotate_credentials`, which remains Instance-Admin-only by design. `converters.read` was **removed** — any authenticated user may read converters, so a key implying a restriction that does not exist is worse than no key. `catalogs.read`, `profiles.read` and `mappings.read` were removed for the same reason (v1.17.2): reading the control library is governed by sign-in, or open to everyone when `SPARC_PUBLIC_CATALOGS=true`, and through the API by any valid token. No role ever needed them to read.

---

## Shipped Defaults and Administrator Overrides

_Added in v1.17.2 (#1259)._

Every built-in role ships with a **default** for each permission key and for its
display name, description, sort order and scope. An instance administrator can
change any of them in **Admin → Roles** or through
[`/api/v1/roles`](https://github.com/risk-sentinel/sparc/blob/main/docs/api/endpoints/roles.md).
A value the administrator sets to something other than its default is an
**administrator override**, and SPARC keeps it.

When a release changes a built-in role (a new permission key, or a different
default), the `roles` seed section that runs at start-up applies the change one
value at a time:

| The value is… | What an upgrade does |
|---|---|
| a permission key new in the release | adds it, with the shipped default |
| one the administrator has not changed | moves it to the new shipped default |
| an administrator override | **leaves it exactly as set**, and reports the shipped change it skipped |
| the scope of a role that has assignments | never changes it — that would change what every holder's grant means |

Each value the seeds change is written to the audit log as `role_default_applied`,
and each shipped change skipped because of an override as `role_default_skipped`
(both under **Role Management**, with no user: the actor is the deployment). A
skipped change is reported once, not on every start-up. Roles an administrator
created are never read or written by the seeds.

**In the role editor**, a built-in role marks each value that differs from its
shipped default with **Differs from default**, and offers **Reset to default**
beside it. Reset puts the default back into the form; saving it releases the
override, so the value follows the shipped default again from then on. The
role's page lists the values that currently differ. Over the API, `GET
/api/v1/roles/:id` returns `shipped_defaults` and `admin_overrides`; sending a
value equal to its shipped default releases it.

**Upgrading an install that predates v1.17.2.** Before #1259 nothing recorded
which values an administrator had changed, and the seeds overwrote them. A past
edit cannot be told apart from the default it replaced, so the upgrade treats
**every** current difference from the defaults the previous release applied as
an administrator override, records it, and writes a `role_override_recorded`
audit event for each. Review them in the audit log or on each role's page, and
use **Reset to default** for any that are not intended. For a key whose default
changes in the release being installed, a value the role editor saved
explicitly — granted or not — also counts as the administrator's choice; the
editor saved every key whenever a role was saved, so this includes keys on a
role whose save changed something else.

---

## Permission Resolution

When a permission check is performed, the system resolves the effective permission set by combining both instance-scoped and authorization-boundary-scoped roles:

```
Effective permissions = permissions from user_roles
                        WHERE authorization_boundary_id IN (target_authorization_boundary_id, NULL)
```

This means:
1. Instance-scoped role permissions always apply, regardless of the target authorization boundary.
2. Authorization-boundary-scoped role permissions apply only when the target authorization boundary matches.
3. If a user has multiple roles (instance or authorization-boundary-scoped), their permissions are the **union** of all granted permissions.

### Example

A user with the **Global Viewer** instance role and the **ISSO** authorization-boundary-scoped role on Authorization Boundary A would have:
- Read access to all resources globally (from Global Viewer).
- Read/write access to SSP, SAR, SAP, POA&M, and Evidence on Authorization Boundary A (from ISSO).
- Only read access on Authorization Boundary B (from Global Viewer alone).

---

## Instance-Scoped Roles

These 11 roles apply across the entire SPARC instance and are not tied to any specific authorization boundary.

### Instance Administrator

Carries `admin.administer`, which confers full instance-wide authority — the
same power the break-glass account has, held by a named person for as long as
the identity provider says so. Allowlist it with `SPARC_OIDC_INSTANCE_ROLES` and
grant the matching IdP group with an expiry. See [Instance Admin](#instance-admin)
above for what bounds it, and for the two things it deliberately cannot do.

### Policy Manager

Full CRUD on catalogs and profiles. Controls enterprise baselines and organizational policy overlays.

Since v1.17.2 (#1257) also creates, edits and publishes **component definitions**
(`cdef.write`), and makes them available to its organization (organization-wide)
or to a boundary. Before #1257 only an instance administrator could author a
CDEF, because every CDEF write was checked at instance level and the other
built-in roles holding `cdef.write` are boundary-scoped. Since #1258 those
boundary roles write the CDEFs scoped to their own boundary too; only a holder
across the instance writes organization-wide, instance-wide and unscoped ones.

Because this role holds `cdef.write` across the instance, it also makes a CDEF
available **instance-wide**, to every organization on the instance, including
one a boundary or organization member wrote. That tier is curated: one vetted
CDEF serves every organization instead of each keeping its own copy. Out of the
box only this role and the instance administrator can choose it; anyone else
who wants a CDEF shared instance-wide asks a Policy Manager. An organization-wide request from someone
in no organization is refused rather than widened to instance-wide. Approving a
CDEF follows the same tiers (#1275), described under
[Approving a Component Definition](#approving-a-component-definition).
An existing install receives the grant on
upgrade unless an administrator had already set Policy Manager's `cdef.write`
either way — see
[Shipped Defaults and Administrator Overrides](#shipped-defaults-and-administrator-overrides).

### Approving a Component Definition

The instance holds organizations and each organization holds authorization
boundaries: Instance > Organization > Boundary. Nearly anyone authors a
Component Definition on their boundary (`cdef.write`, #1258). Making it
available more widely is not a write but an approval, decided at the tier it
will reach (#1275).

The author chooses the tier at **Submit for review**, on the CDEF's page or
through the API (`requested_scope`): keep the current scope, organization-wide,
or instance-wide. Approving it applies that scope; rejecting it drops the
request.

| The CDEF asks for | Who approves it |
|---|---|
| Its boundary (no wider scope) | ISSO, ISSM or System Owner / ISO assigned on that boundary; Policy Manager |
| Organization-wide, in its boundary's organization | ISSO, ISSM or System Owner / ISO assigned on that boundary; Policy Manager |
| Instance-wide | Policy Manager |

- **Nobody approves their own submission.** The instance administrator is the
  exception: global authority, and every approval is audited.
- Holding an approver role on *another* boundary, even one in the same
  organization, approves nothing here. Linking the CDEF to an environment
  grants nothing either.
- A boundary that belongs to no organization cannot ask for organization-wide.
- The review queue and the CDEF page show what approving grants ("Approving
  makes it available instance-wide") before the approver acts.
- A refused approve or reject is recorded (`cdef_document_approval_refused`).
- Changing a CDEF's scope directly, without review, still needs `cdef.write`
  across the instance for organization-wide or instance-wide.

### Global Viewer

Read-only access to all shared catalogs, profiles, and organizational resources. Intended for auditors and oversight staff who need visibility without modification rights.

### Senior Accountable Official

Risk oversight role with read access to all resources. Responsible for ensuring organizational risk posture aligns with mission objectives.

### Senior Agency Official for Privacy (SAOP)

Privacy risk management role. Read access to all resources for reviewing privacy controls and ensuring PII protections are adequate.

### Head of Agency / CEO

Ultimate accountability for the organization's security program. Read access to all resources.

### Risk Executive

Organization-wide risk tolerance and strategy. Read access to all resources for making enterprise risk decisions.

### Chief Information Officer (CIO)

Oversees the IT security program. Read access to all resources for strategic technology and security oversight.

### Chief Acquisition Officer

Supply chain security oversight. Read access to catalogs, profiles, authorization boundaries, CDEFs, evidence, and mappings. Does not have access to SSP, SAR, SAP, or POA&M resources.

### FedRAMP PMO

FedRAMP program management office oversight. Read access to all resources for monitoring FedRAMP authorization activities.

### Joint Authorization Board (JAB)

Provisional Authority to Operate (P-ATO) reviews. Read access to all resources for evaluating cloud service provider security packages.

---

### Instance-Scoped Permission Matrix

Columns cover the resources the default seeds touch. **Catalogs, Profiles, Mappings and Converters show only W**: every signed-in user reads them (and everyone does when `SPARC_PUBLIC_CATALOGS=true`), so no role grants their read. The approval / back-matter-write / promotion / `converters.write` / `admin.rotate_credentials` keys are not granted by any seed and are omitted. `Conv` = Converters, `Back` = Back-Matter Resources.

| Role | Catalogs | Profiles | Auth Boundaries | SSP | SAR | SAP | POA&M | CDEF | Evidence | Mappings | Conv | Back |
|------|----------|----------|-----------------|-----|-----|-----|-------|------|----------|----------|------|------|
| Policy Manager | W | W | R | R | R | R | R | W | R | W | - | R |
| Global Viewer | - | - | R | R | R | R | R | R | R | - | - | R |
| Senior Accountable Official | - | - | R | R | R | R | R | R | R | - | - | - |
| SAOP | - | - | R | R | R | R | R | R | R | - | - | - |
| Head of Agency / CEO | - | - | R | R | R | R | R | R | R | - | - | R |
| Risk Executive | - | - | R | R | R | R | R | R | R | - | - | R |
| CIO | - | - | R | R | R | R | R | R | R | - | - | R |
| Chief Acquisition Officer | - | - | R | - | - | - | - | R | R | - | - | - |
| FedRAMP PMO | - | - | R | R | R | R | R | R | R | - | - | R |
| JAB | - | - | R | R | R | R | R | R | R | - | - | R |

---

## Authorization-Boundary-Scoped Roles

These 19 roles are assigned per authorization boundary and only grant access within the context of that authorization boundary.

### Authorizing Official (AO)

Accepts risk and issues Authority to Operate (ATO) decisions. Has read access to authorization boundary documentation and write access to POA&M items to track risk acceptance.

### Agency Authorizing Official

Agency-specific ATO authority. Same permission set as the Authorizing Official role, scoped to agency-level authorization decisions.

### System Owner (SO/ISO)

Owns the information system. Broad read/write access to SSP, POA&M, CDEF, and evidence to maintain the system's security posture documentation.

### CISO

Chief Information Security Officer. Strategic oversight with read access across all authorization boundary resources. Does not have direct write access to authorization boundary artifacts.

### ISSM (Information System Security Manager)

Oversees the security posture of the system. Read/write access to SSP, POA&M, and evidence. Read access to SAR, SAP, CDEF, and mappings.

### ISSO (Information System Security Officer)

Day-to-day security operations. Broadest write access among authorization-boundary-scoped roles -- read/write to SSP, SAR, SAP, POA&M, and evidence.

### Cloud Service Provider (CSP)

SSP and CDEF implementation for cloud systems. Read/write access to SSP, POA&M, CDEF, and evidence. Read access to SAR, SAP, and mappings.

### Assessor / 3PAO

Independent assessment role (Third Party Assessment Organization). Read/write access to SAR and SAP. Read access to SSP, POA&M, CDEF, evidence, and mappings.

### Common Control Provider

Manages shared/inherited controls. Read/write access to SSP, CDEF, and evidence.

### System Architect / Engineer

Security design and architecture. Read/write access to SSP and CDEF. Read access to evidence.

### Component Supplier / Product Engineer

Builds reusable security components. Read/write access to CDEF and evidence.

### System Operator / Administrator

Daily system operations. Read access to SSP and POA&M. Read/write access to evidence.

### Information Owner / Steward

Data governance and classification. Read access to SSP, CDEF, and evidence.

### Vendor Dependency Manager

Tracks vendor security dependencies. Read access to SSP. Read/write access to CDEF and evidence.

### Solution Evaluator

Evaluates tools and services for security fitness. Read access to SSP, SAR, CDEF, and evidence.

### Team Member

General authorization boundary contributor. Read/write access to SSP, POA&M, CDEF, and evidence. Read access to profiles.

### SPARC SME (Subject Matter Expert)

Broad expertise across the SPARC platform. Read access to catalogs, profiles, and mappings. Read/write access to SSP, SAR, SAP, POA&M, CDEF, and evidence. Scoped to a specific authorization boundary.

### Evidence Integration Engineer

Manages the evidence lifecycle including collection, validation, and linking to controls. Read access to catalogs, profiles, SSP, SAP, POA&M, CDEF, and mappings. Read/write access to SAR and evidence.

### View Only

Read-only authorization boundary access for stakeholders who need visibility but no modification rights. Read access to authorization boundaries, SSP, SAR, POA&M, CDEF, and evidence.

---

### Authorization-Boundary-Scoped Permission Matrix

No authorization-boundary-scoped role is granted `converters.*` or `back_matter.*` in the default seeds, so those columns are omitted here; the columns otherwise match the instance-scoped matrix. **Amd** = `amendment.approve` (#809).

| Role | Catalogs | Profiles | Auth Boundaries | SSP | SAR | SAP | POA&M | CDEF | Evidence | Mappings | Amd |
|------|----------|----------|-----------------|-----|-----|-----|-------|------|----------|----------|-----|
| Authorizing Official (AO) | - | - | R | R | R | R | R/W | R | R | - | ✓ |
| Agency Authorizing Official | - | - | R | R | R | R | R/W | R | R | - | ✓ |
| System Owner (SO/ISO) | - | - | R | R/W | R | R | R/W | R/W | R/W | - | - |
| CISO | - | - | R | R | R | R | R | R | R | - | - |
| ISSM | - | - | R | R/W | R | R | R/W | R | R/W | - | ✓ |
| ISSO | - | - | R | R/W | R/W | R/W | R/W | R | R/W | - | - |
| CSP | - | - | R | R/W | R | R | R/W | R/W | R/W | - | - |
| Assessor / 3PAO | - | - | R | R | R/W | R/W | R | R | R | - | - |
| Common Control Provider | - | - | R | R/W | - | - | - | R/W | R/W | - | - |
| System Architect / Engineer | - | - | R | R/W | - | - | - | R/W | R | - | - |
| Component Supplier / Product Engineer | - | - | R | - | - | - | - | R/W | R/W | - | - |
| System Operator / Administrator | - | - | R | R | - | - | R | R | R/W | - | - |
| Information Owner / Steward | - | - | R | R | - | - | - | R | R | - | - |
| Vendor Dependency Manager | - | - | R | R | - | - | - | R/W | R/W | - | - |
| Solution Evaluator | - | - | R | R | R | - | - | R | R | - | - |
| Team Member | - | - | R | R/W | - | - | R/W | R/W | R/W | - | - |
| SPARC SME | - | - | R | R/W | R/W | R/W | R/W | R/W | R/W | - | - |
| Evidence Integration Engineer | - | - | R | R | R/W | R | R | R | R/W | - | - |
| View Only | - | - | R | R | R | - | R | R | R | - | - |

---

## OSCAL Model and Role Mapping

Because SPARC roles align with OSCAL responsible-party definitions, each OSCAL model has a set of roles primarily responsible for authoring and maintaining it. This mapping describes editorial responsibility and typical workflow ownership; it is a narrative complement to the permission matrices above, not an independent enforcement layer.

| OSCAL Model | Primary Responsible Roles | Key Activities |
|-------------|---------------------------|----------------|
| **Catalog** | Policy Manager, Common Control Provider, FedRAMP PMO | Define and maintain baseline controls |
| **Profile** | Policy Manager, Common Control Provider | Tailor baselines for specific environments |
| **System Security Plan (SSP)** | System Owner, ISSO, ISSM, CSP | Document control implementation |
| **Assessment Plan (SAP)** | Assessor / 3PAO, ISSO | Plan security assessments |
| **Assessment Results (SAR)** | Assessor / 3PAO, AO, Evidence Integration Engineer | Report assessment findings |
| **POA&M** | ISSO, System Owner, AO, CSP | Track remediation of findings |
| **Component Definition** | Component Supplier, System Architect, System Owner, Vendor Dependency Manager | Document reusable component controls |

---

## Structural Relationships

The following diagrams show how users, roles, authorization boundaries, projects, and artifacts relate. **Instance-scoped roles** operate at the global level over shared Catalogs and Profiles; **authorization-boundary-scoped roles** (the "project personnel") operate within a specific authorization boundary over that boundary's SSP, SAP, SAR, POA&Ms, CDEFs, and evidence. A single project has a single SSP, SAP, and SAR but may carry multiple POA&Ms, and its authorization boundaries contain components documented via CDEFs. Published Profiles are reusable across projects.

### Roles, Users, and Artifacts

```mermaid
graph TD
    subgraph "Instance / Global Level (App-Wide Roles)"
        IA[Instance Admin Full access - can do anything]
        PM[Policy Manager Catalogs & Profiles CRUD]
        GV[Global Viewer Read-only on Catalogs & Profiles]
        SAO_I[Senior Accountable Official Risk oversight]
        SAOP_I[SAOP Privacy oversight]
        HOA[Head of Agency / CEO Ultimate accountability]
        RE[Risk Executive Risk tolerance & strategy]
        CIO_I[CIO IT security program oversight]
        CAO[Chief Acquisition Officer Supply chain security]
        FPMO[FedRAMP PMO Program oversight]
        JAB_I[JAB P-ATO reviews]

        IA -->|full override| MC[Master Catalog]
        IA -->|full override| P[Profiles]
        IA -->|full access| ALL_PROJECTS[All Projects & Artifacts]

        PM -->|CRUD + tailor + publish| MC
        PM -->|CRUD + tailor + publish| P

        GV -->|read only| MC
        GV -->|read only| P

        SAO_I -->|read only| MC & P
        SAOP_I -->|read only| MC & P
        HOA -->|read only| MC & P
        RE -->|read only| MC & P
        CIO_I -->|read only| MC & P
        CAO -->|read only| MC & P
        FPMO -->|read only| MC & P
        JAB_I -->|read only| MC & P
    end

    subgraph Boundary_Level
        AO["Authorizing Official (AO) Accepts risk & authorizes operation"]
        AAO["Agency AO Agency-specific ATOs"]
        SO["System Owner (SO / ISO) Owns system, implements controls"]
        CISO["CISO Org-wide oversight, policy, risk advice"]
        ISSM_P["ISSM Oversees security posture"]
        ISSO["ISSO Day-to-day security operations"]
        CSP_P["Cloud Service Provider Builds auth packages"]
        ASS["Assessor / 3PAO Independent assessment"]
        CCP["Common Control Provider Inherited controls"]
        SAE["System Architect / Engineer Security design"]
        CSUP["Component Supplier Component documentation"]
        SYSOP["System Operator / Admin Operational controls"]
        IOW["Information Owner / Steward Data governance"]
        VDM["Vendor Dependency Manager Supply chain"]
        SOLEV["Solution Evaluator OSCAL compliance"]
        PMem["Team Member General contributor"]
        SME["SPARC SME Broad R/W on artifacts"]
        EIE["Evidence Integration Engineer Evidence & SAR"]
        VO["View Only Read-only access"]

        PersonnelGroup["Boundary Personnel Group All boundary-scoped roles"]

        PersonnelGroup -->|roles & responsibilities| SSP[System Security Plan]
        PersonnelGroup -->|roles & responsibilities| SAP[Assessment Plan]
        PersonnelGroup -->|roles & responsibilities| SAR[Assessment Results]
        PersonnelGroup -->|roles & responsibilities| POAM[POA&Ms]

        AO -.->|authorizes / accepts risk| SSP
        AO -.->|reviews / decides on| SAR
        AO -.->|approves remediations| POAM

        SO -.->|owns & implements| SSP
        SO -.->|coordinates with| ISSO

        CISO -.->|oversight & guidance| SSP
        ISSM_P -.->|oversees posture| SSP
        ISSM_P -.->|coordinates| ISSO

        ISSO -.->|maintains security| SSP
        ISSO -.->|coordinates assessment| SAP
        ISSO -.->|tracks findings| POAM

        CSP_P -.->|builds package| SSP
        CSP_P -.->|manages| POAM
        CSP_P -.->|provides| CDEF[Component Defs]

        ASS -->|full R/W| SAP
        ASS -->|full R/W| SAR

        CCP -.->|documents common controls| SSP & CDEF
        SAE -.->|designs & documents| SSP & CDEF
        CSUP -.->|supplies components| CDEF
        VDM -.->|tracks vendors| CDEF

        SME -->|full R/W| SSP & SAP & SAR & POAM & CDEF
        EIE -->|full R/W| E[Evidence]
        EIE -->|full R/W| SAR

        IA -.->|app-level override| SSP & SAP & SAR & POAM
    end

    MC -.->|source for| P
    P -.->|reusable across projects| ProjP[Project-specific Profile]

    classDef admin fill:#ffcccc,stroke:#990000,stroke-width:2px
    classDef policy fill:#ccffcc,stroke:#006600,stroke-width:2px
    classDef viewer fill:#e6f3ff,stroke:#0066cc,stroke-width:2px
    classDef rmf fill:#fff0f5,stroke:#c71585,stroke-width:2px
    classDef project fill:#fffacd,stroke:#8b8000,stroke-width:2px
    classDef assessor fill:#ffe4e1,stroke:#c71585,stroke-width:2px
    classDef fedramp fill:#e8f5e9,stroke:#2e7d32,stroke-width:2px

    class IA admin
    class PM policy
    class GV viewer
    class AO,AAO,SO,CISO,ISSM_P,ISSO rmf
    class PMem,VO,SME,EIE project
    class ASS assessor
    class CSP_P,FPMO,JAB_I fedramp
    class SAO_I,SAOP_I,HOA,RE,CIO_I,CAO viewer
    class CCP,SAE,CSUP,SYSOP,IOW,VDM,SOLEV project
```

### Projects, Boundaries, and Profile Reuse

```mermaid
graph TD
    subgraph "Shared / Enterprise Level"
        MC[Master Catalog e.g. NIST SP 800-53 Rev. 5 OSCAL]
        P1[Profile: FedRAMP Moderate]
        P2[Profile: DoD IL4 Baseline]
        P3[Profile: Custom Org Baseline]

        MC -->|import / select / tailor| P1
        MC -->|import / select / tailor| P2
        MC -->|import / select / tailor| P3
    end

    subgraph "Project A - e.g. Cloud Web App"
        BoundaryA1[Boundary: Production Env]
        BoundaryA2[Boundary: Dev / Test Env]

        SSP_A[System Security Plan Single per Project]
        SAP_A[Assessment Plan Single per Project]
        SAR_A[Assessment Results / SAR Single per Project]

        POAM_A1[POA&M #1 e.g. Initial Findings]
        POAM_A2[POA&M #2 e.g. Continuous Monitoring]

        PersonnelA["Boundary Personnel
        • Authorizing Official (AO)
        • Agency AO
        • System Owner (SO / ISO)
        • CISO (oversight)
        • ISSM
        • ISSO
        • Cloud Service Provider (CSP)
        • Assessors / 3PAO
        • Common Control Provider
        • System Architect / Engineer
        • Component Supplier
        • System Operator / Admin
        • Information Owner / Steward
        • Vendor Dependency Manager
        • Solution Evaluator
        • Team Members
        • SPARC SMEs
        • Evidence Engineers
        • View Only"]

        BoundaryA1 -->|contains many| C1[Component: Web Server via CDEF]
        BoundaryA1 -->|contains many| C2[Component: Database via CDEF]
        BoundaryA1 -->|contains many| C3[Component: Firewall via CDEF]

        BoundaryA2 -->|contains many| C4[Component: CI/CD Pipeline]
        BoundaryA2 -->|contains many| C5[Component: Logging Service]

        P1 -.->|satisfies baseline| SSP_A
        P2 -.->|satisfies baseline| SSP_A

        C1 -.->|implements / inherits| SSP_A
        C2 -.->|implements / inherits| SSP_A
        C3 -.->|implements / inherits| SSP_A
        C4 -.->|implements / inherits| SSP_A
        C5 -.->|implements / inherits| SSP_A

        SSP_A -->|defines scope & objectives| SAP_A
        SAP_A -->|executes assessment| SAR_A
        SAR_A -->|generates findings| POAM_A1
        SAR_A -->|generates findings| POAM_A2

        PersonnelA -.->|roles & responsibilities| SSP_A
        PersonnelA -.->|roles & responsibilities| SAP_A
        PersonnelA -.->|roles & responsibilities| SAR_A
        PersonnelA -.->|roles & responsibilities| POAM_Ax[All POA&Ms]
    end

    subgraph "Project B - e.g. Internal Tool Suite"
        BoundaryB1[Boundary: Single Prod Boundary]
        SSP_B[System Security Plan Single]
        SAP_B[Assessment Plan Single]
        SAR_B[Assessment Results Single]
        POAM_B1[POA&M #1]
        POAM_B2[POA&M #2]

        PersonnelB["Boundary Personnel
        • AO / Agency AO
        • SO / ISO
        • CISO / ISSM / ISSO
        • CSP
        • Assessors / 3PAO
        • System Architect / Component Supplier
        • System Operator / Info Owner
        • Vendor Dependency Mgr / Solution Evaluator
        • Team Members / SMEs
        • Evidence Engineers / View Only"]

        BoundaryB1 -->|contains many| C6[Component: App Server via CDEF]
        BoundaryB1 -->|contains many| C7[Component: Auth Service via CDEF]

        P3 -.->|satisfies baseline| SSP_B

        C6 -.->|implements| SSP_B
        C7 -.->|implements| SSP_B

        SSP_B --> SAP_B --> SAR_B --> POAM_B1
        SSP_B --> SAP_B --> SAR_B --> POAM_B2

        PersonnelB -.-> SSP_B & SAP_B & SAR_B & POAM_Bx[POA&Ms]
    end

    P1 -.->|reusable across projects| ProjectA
    P1 -.->|reusable across projects| ProjectB
    P2 -.->|reusable across projects| ProjectA
    P3 -.->|reusable across projects| ProjectB

    classDef shared fill:#e6f3ff,stroke:#0066cc,stroke-width:2px
    classDef project fill:#f0fff0,stroke:#228b22,stroke-width:2px
    class MC,P1,P2,P3 shared
    class ProjectA,ProjectB,BoundaryA1,BoundaryA2,BoundaryB1 project
```

---

## Authorization Enforcement

### Controller Methods

Authorization is enforced in controllers using three methods, each corresponding to one of the three authorization layers:

```ruby
# Layer 1: Require Instance Admin (boolean flag check)
authorize_admin!

# Layer 2: Require a specific role (instance or authorization-boundary-scoped)
authorize_role!("isso", authorization_boundary_id: @authorization_boundary.id)

# Layer 3: Require a specific permission (most granular)
authorize_permission!("ssp.write", authorization_boundary_id: @authorization_boundary.id)
```

### Failure Handling

All three methods raise `Authorization::NotAuthorizedError` on failure. When this exception is raised:

1. An `authorization_failure` audit event is logged with details about the user, requested resource, and missing authorization.
2. The user receives an appropriate HTTP error response (typically 403 Forbidden).

### Usage Guidelines

| Use Case | Method |
|----------|--------|
| Admin-only settings pages | `authorize_admin!` |
| Pages restricted to a job function (e.g., only assessors) | `authorize_role!` |
| Actions on specific resource types (e.g., editing an SSP) | `authorize_permission!` |

For most controller actions, `authorize_permission!` is the preferred method because it provides the most granular control and automatically accounts for both instance-scoped and authorization-boundary-scoped roles.

---

## Related Issues and Pull Requests

| Reference | Description |
|-----------|-------------|
| PR #73 | Initial authentication, users, roles, and registration |
| PR #112 | RBAC Admin Screens (Issues #92, #93, #94) |
| PR #115 | RBAC enforcement, summary tiles, full role coverage |
| Issue #96 | Added SPARC SME and Evidence Integration Engineer roles |
| Issue #99 | Restricted catalog/baseline edit to Policy Manager and Admin |
| Legacy `docs/groups_users/` | Foundation RBAC reference, since consolidated into this page |

---

## Sources and References

- NIST SP 800-37 Rev. 2 — Risk Management Framework for Information Systems and Organizations
- NIST OSCAL Documentation — https://pages.nist.gov/OSCAL/
- FedRAMP Authorization Package Template Instructions (Rev. 5) and OSCAL Roadmap
- FedRAMP OSCAL Resources — https://www.fedramp.gov/oscal/
- FedRAMP 20x — https://www.fedramp.gov/20x/
- NIST RMF Roles Crosswalk (Appendix D of SP 800-37 Rev. 2)
