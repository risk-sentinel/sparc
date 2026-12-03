# Screens & UI Reference

This page provides a comprehensive inventory of every screen in the SPARC application, organized by the OSCAL layer structure. Each section includes route paths, access requirements, and key UI elements.

_Navigation current as of **1.18.0-rf**. Routes are authoritative per `config/routes.rb`; the version badge in the header renders dynamically from `SparcConfig::VERSION`. Each screen's **Reached from** row says how to get there with the header, the tab bars and the Settings menu described under [Navigation Structure](#navigation-structure)._

> **Looking for how-to instructions?** This page is a reference inventory. For
> step-by-step, task-oriented walkthroughs of each area, see the
> [User Guides](User-Guides).

---

## Navigation Structure

_New in 1.18.0-rf (#1287): the old top bar with the Controls, Implementation,
Assessment and Enterprise menus, and the Home, About, Resources and OSCAL
menus, is gone. Every page now has one header, a tab bar under it, and (on
administration screens) a Settings menu on the left._

### The header

One dark row at the top of every page. Left to right:

| Element | Shown to | What it does |
|---------|----------|--------------|
| SPARC logo and version | Everyone | The version comes from `SparcConfig::VERSION`. The logo is not a link to the home page; use the organization name or the **Overview** tab |
| Where you are | Signed in (or sign-in turned off) | The organization name (links to the **Overview**), then the boundary name when the page is inside one boundary (links to that boundary's page) |
| Boundary switcher | Signed in (or sign-in turned off) | The arrow beside the organization/boundary name. Lists **All boundaries**, then **Recently used**, then every boundary you can reach grouped by organization, each with its status. Type to filter; Esc closes it. Picking a boundary keeps you on the same list narrowed to that boundary, or opens the boundary's page |
| **Create** menu (plus icon) | Anyone who may create something | Boundary, Baseline, SSP, CDEF, SAP, SAR, Evidence, POA&M — each only if you may create it. Inside a boundary the menu reads **Create in _boundary name_**, and the SSP, SAP, SAR, Evidence and POA&M forms open with that boundary already chosen |
| **Library** menu ("Shared library") | Varies per item | Control Catalogs, Baselines, Mappings, Component Definitions, Converters, Authoritative Sources, Promotion Queue, Leveraged POA&Ms, Federation Peers — each only when you may open it |
| **Review queue** (inbox icon with a count) | Approvers only | Opens the Review Queue; the count is the number of documents waiting for you |
| **Help** menu | Everyone | **Help for this page** (opens the help drawer), then **Guides** (Getting Oriented, Help Center, every other guide), then **About SPARC**: About, Resources, OSCAL overview, and any reference links the operator configured. Signed-out visitors see About and Resources only |
| Theme toggle | Everyone | Light/dark mode, saved in the browser (`localStorage` key `sparc-theme`) |
| Account menu | Signed in | Your avatar or initials and name. Lists **Profile**, **Change Password**, **Security Keys** (when security keys are turned on) and **Sign Out**. Instance administrators also see an **Administration** list: Users, Roles, Service Accounts, Auth Boundaries, Organizations, Remediation Timelines, IdP Grants, Audit Log |
| **Login** button | Signed out | Opens `/login` |

On narrow screens (under 768px) the menu names hide and only the icons show;
each icon keeps its name for screen readers.

### Organization tabs

The tab bar under the header, on any page that is not inside one boundary:

**Overview | Boundaries | Baselines | SSPs | CDEFs | SAPs | SARs | Evidence | POA&Ms | People | Settings**

| Tab | Opens | Shown to |
|-----|-------|----------|
| Overview | The home page (`/`) | Everyone signed in |
| Boundaries | `/authorization_boundaries` | Everyone signed in |
| Baselines | `/profile_documents` | When the reference library is visible to you |
| SSPs | `/ssp_documents` | Everyone signed in |
| CDEFs | `/cdef_documents` | When the reference library is visible to you |
| SAPs, SARs, Evidence, POA&Ms | `/sap_documents`, `/sar_documents`, `/evidences`, `/poam_documents` | Everyone signed in |
| People | `/admin/users` (the Users screen) | Instance administrators |
| Settings | `/admin` (the Settings page) | Administrators |

Each tab except Overview, People and Settings shows a count of the records its
list would show you. The tabs are coloured by layer: Baselines blue (Controls),
SSPs and CDEFs green (Implementation), SAPs, SARs, Evidence and POA&Ms orange
(Assessment), Boundaries purple (Enterprise).

### Boundary tabs

When you are inside one boundary — its own page, or a list filtered to it —
the tab bar shows that boundary's tabs instead:

**Overview | Baseline | SSP | CDEFs | SAPs | SARs | Evidence | POA&Ms | Leveraged POA&Ms**

- **Overview** opens the boundary's page.
- **Baseline** opens the boundary's baseline; it appears only when the boundary has one.
- The other tabs open the same lists as the organization tabs, filtered to this
  boundary, with counts for this boundary.

### Settings menu (administrators)

The **Settings** tab opens the Settings page (`/admin`), which lists every
administration screen in three groups with a one-line description. The same
menu sits in a left column beside every administration screen (it stacks above
the screen on a phone), with the current screen marked.

| Group | Entries |
|-------|---------|
| Access | Users, Roles, Service accounts, Unmatched IdP grants |
| Organization | Organizations, Authorization boundaries, Remediation timelines |
| Records | Audit log, Catalog lineage, Data migrations |

### Page frame

Every screen uses one page header: the title, any status chips, short facts or
list totals under the title, and the actions on the right (on a phone the
secondary actions fold into a **More actions** menu). Lists (SSPs, CDEFs, SAPs,
SARs, Evidence, POA&Ms, Baselines, Control Catalogs) put their filters,
including the **Boundary** filter, in a left column beside the list, and keep
their card/table view toggle.

---

## Flash Notifications

Flash messages appear as a fixed top-right overlay container managed by a `flash` Stimulus controller. Three severity levels are supported:

| Flash Key | Bootstrap Class | Usage |
|-----------|----------------|-------|
| `success` | `alert-success` | Successful operations |
| `error` | `alert-danger` | Errors and failures |
| `warning` | `alert-warning` | Non-critical alerts |

Each alert is dismissible with auto-dismiss behavior handled by the Stimulus controller.

---

## Screens by Section

### Public / Authentication

#### Login Page

| | |
|---|---|
| **Route** | `GET /login` |
| **Controller** | `SessionsController#new` |
| **Layout** | `layouts/login` |
| **Auth** | Public |
| **Reached from** | The **Login** button at the right of the header (signed out) |

The login page uses a tabbed interface that adapts based on enabled authentication methods via `SparcConfig`:

- **Local Login tab** (if `SPARC_ENABLE_LOCAL_LOGIN`): Email/password form with sign-in button. If `SPARC_ENABLE_USER_REGISTRATION=true`, shows a "Create Account" button linking to `/register`.
- **OIDC tab** (if `SPARC_ENABLE_OIDC`): Single SSO button labeled with the configured provider title. Uses a POST form to `/auth/oidc`.
- **LDAP tab** (if `SPARC_ENABLE_LDAP`): Username/password form with hidden `auth_method=ldap` field.
- **SSO Buttons** (GitHub/GitLab): Shown below the tabs when either `SparcConfig.github_enabled?` or `SparcConfig.gitlab_enabled?` returns true. POST forms to `/auth/github` and `/auth/gitlab`.
- **Security key button** (if `SparcConfig.fido2_enabled?`): "Sign in with a security key" — triggers a WebAuthn assertion (key + PIN) via the `webauthn` Stimulus controller; POST to `/session/webauthn` (options at `/session/webauthn/options`). Passwordless. (#779)
- **CAC / PIV button** (if `SparcConfig.enable_piv?`): "Sign in with your CAC / smart card" — `GET /auth/piv`, mapping the gateway-forwarded validated client certificate to a user. (#779)
- **OSCAL Overview section**: Rendered via the `sessions/_oscal_overview` partial below the login form.
- **No Sign-In Method**: If no sign-in method is configured, shows "Sign-in is not set up on this instance. Contact your administrator." with no form. SPARC fails closed in that state: every other page redirects here (#1327).

#### Security Keys (FIDO2 management)

| | |
|---|---|
| **Route** | `GET /webauthn_credentials`, `POST /webauthn_credentials/registration_options`, `POST /webauthn_credentials`, `DELETE /webauthn_credentials/:id` |
| **Controller** | `WebauthnCredentialsController` |
| **Auth** | Signed-in users; only present when `SPARC_FIDO2_ENABLED=true` (returns 404 otherwise) |
| **Reached from** | Account menu → **Security Keys** |

Enroll a FIDO2 key (optional nickname → browser prompt → key + PIN), view registered keys, and remove one. Admins reset a locked-out user's keys from the user admin page (`DELETE /admin/users/:id/reset_security_keys`). See [User Guide: Security Keys](User-Guide-Security-Keys) and [Authentication and MFA](Authentication-and-MFA).

#### Registration Page

| | |
|---|---|
| **Route** | `GET /register`, `POST /register` |
| **Controller** | `RegistrationsController#new`, `#create` |
| **Auth** | Public (only available when `SPARC_ENABLE_USER_REGISTRATION=true`) |
| **Reached from** | **Create Account** on the Login page |

Self-service account creation form with email, password, and name fields.

#### Profile Edit

| | |
|---|---|
| **Route** | `GET /profile/edit` |
| **Controller** | `ProfilesController#edit` |
| **Auth** | Signed in |
| **Actions** | `PATCH /profile/update_avatar`, `DELETE /profile/remove_avatar` |
| **Reached from** | Account menu → **Profile** |

Avatar upload and removal, display name information.

#### Change Password

| | |
|---|---|
| **Route** | `GET /password/edit`, `PATCH /password` |
| **Controller** | `PasswordsController#edit`, `#update` |
| **Auth** | Signed in |
| **Reached from** | Account menu → **Change Password** |

Current password and new password fields. Also used for forced password reset on bootstrapped admin accounts.

---

### Overview (home page)

#### Overview

| | |
|---|---|
| **Route** | `GET /` |
| **Controller** | `HomeController#index` |
| **Auth** | Required |
| **Reached from** | The **Overview** tab, or the organization name in the header |

The home page is the organization's Overview (1.18.0-rf). From top to bottom:

- **Organization header** -- the organization's name (or "All organizations" when you belong to none or several) with a two-letter tile, then links to its boundary count and people count, and the organization's contact person and email when set. The people count links to the Users screen for an instance administrator.
- **Inventory strip** -- four cards, one per OSCAL layer, each with thin count tiles: Controls (Catalogs, Baselines, Mappings), Implementation (SSPs, CDEFs, Converters), Assessment (SAPs, Evidence, SARs, POA&Ms) and Enterprise (Organizations, Auth Boundaries), on one row, each number centred over its label. Each tile links to its list and counts what the signed-in user may see; family and control totals are on the catalog list. Organizations appears only to someone the administrator screen admits.
- **Layer cards** -- one card per layer (Controls, Implementation, Assessment, Enterprise routing), with one row per screen: icon, name, count and **+ New** (shown only where the user may create that kind of record). Controls: Control Catalogs, Baselines / Profiles, Control Mapping. Implementation: SSPs, CDEFs, Converters. Assessment: SAPs, Evidence, SARs, POA&Ms. Enterprise routing: Organizations (administrators), Auth Boundaries, Federation Peers and Authoritative Sources (each when you may open it). Counts follow the same scoping as the lists: SSPs, SAPs, SARs, Evidence and POA&Ms through boundary scoping, Auth Boundaries through the boundaries you may see, the shared library in full. An instance administrator, or a deployment with authentication disabled, sees full totals.
- **Right-hand column**:
  - **Waiting on you** (approvers only) -- up to five documents submitted for your review, and a link to the Review Queue with the full count; "Nothing is waiting for your review." when empty.
  - **Start something** -- quick links to create an SSP, Evidence, a Boundary or a CDEF, each shown only when you may create it.
  - **Boundaries** -- the five boundaries you can reach that changed most recently, with status, when each was last updated and a small weekly activity chart, and **View all boundaries**.
  - **Baselines in use** -- the baselines your boundaries use, most used first, each with the number of boundaries using it.
  - **Help** -- a **Contact support** email link, when the operator set a support address.

---

### Controls Layer (mostly public)

#### Control Catalogs List

| | |
|---|---|
| **Route** | `GET /control_catalogs` |
| **Controller** | `ControlCatalogsController#index` |
| **Auth** | Public |
| **Reached from** | **Library → Control Catalogs**; the Catalogs tile on the Overview |

Summary tiles showing total catalogs, families, and controls. Table listing all catalogs with name, version, source, family count, control count, creation date, and action buttons. Header buttons: **New Catalog** and **Import from File** (links to `/control_catalogs/import`), shown to users who may write catalogs.

#### Catalog Detail

| | |
|---|---|
| **Route** | `GET /control_catalogs/:uuid` — the OSCAL document uuid. The name-derived slug and the numeric id still resolve and 301 onto it (#881) |
| **Controller** | `ControlCatalogsController#show` |
| **Auth** | Public |
| **Reached from** | A catalog's name on the Control Catalogs list |

Displays the catalog with:
- Editable metadata (name, version) via inline toggle
- Control families listed with their controls
- Metadata panel with catalog properties
- Export buttons: OSCAL (validated and unvalidated variants)
- Nested navigation to individual families and controls

#### Catalog Create / Edit

| | |
|---|---|
| **Routes** | `GET /control_catalogs/new`, `GET /control_catalogs/:id/edit` |
| **Controller** | `ControlCatalogsController#new`, `#edit` |
| **Auth** | Authenticated |
| **Reached from** | **New Catalog** on the Control Catalogs list; **+ New** on the Overview's Control Catalogs row |

Form fields: name, version, source, description. Template selector for creating from blank, NIST SP 800-53 Rev 4, or Rev 5 seed data.

#### Catalog Import

| | |
|---|---|
| **Route** | `GET /control_catalogs/import`, `POST /control_catalogs/import` |
| **Controller** | `ControlCatalogsController#import` |
| **Auth** | Authenticated |
| **Reached from** | **Import from File** on the Control Catalogs list |

File upload form accepting JSON and XML catalog files for import.

#### Control Family Detail / Edit

| | |
|---|---|
| **Routes** | `GET /control_catalogs/:uuid/control_families/:code` (e.g. `.../control_families/ac`), `GET /control_families/:id/edit`. The bare `GET /control_families/:id` 301s onto the catalog-scoped form (#881) |
| **Controller** | `ControlFamiliesController#show`, `#edit` |
| **Auth** | Public (show), Authenticated (edit) |
| **Reached from** | A family on the Catalog Detail page |

Family detail shows controls within the family. Edit form includes family code, name, and description fields. Scoped within a catalog (`/control_catalogs/:catalog_id/control_families`).

#### Catalog Control Edit

| | |
|---|---|
| **Routes** | `GET /control_catalogs/:uuid/controls/:control_id` — a control's own page, new in #881. Also `.../controls/:control_id/edit`. `:control_id` is the canonical form (`ac-2`, `ac-1a`, `ac-19.4.b.1`); the legacy `GET /catalog_controls/:id[/edit]` 301s onto it |
| **Controller** | `CatalogControlsController#edit` |
| **Auth** | Authenticated |
| **Reached from** | A control on its family's page |

Edit form for individual catalog controls with control ID, title, description, and statement fields.

#### Batch Create Controls

| | |
|---|---|
| **Route** | `GET /control_families/:control_family_id/catalog_controls/batch_new` |
| **Controller** | `CatalogControlsController#batch_new` |
| **Auth** | Authenticated |
| **Reached from** | **＋ Batch Add** on a control family's page |

Multiple control rows for bulk addition to a family. Submits via `POST batch_create`.

#### Baselines List

| | |
|---|---|
| **Route** | `GET /profile_documents` |
| **Controller** | `ProfileDocumentsController#index` |
| **Auth** | Public |
| **Reached from** | The **Baselines** tab; **Library → Baselines** |

Summary tiles with document and control counts. Lists all baseline profiles with name, control count, and priority heatmap. Header buttons: **Create from Catalog**, **Create from Profile** and **Upload New** (signed in).

#### Baseline Detail

| | |
|---|---|
| **Route** | `GET /profile_documents/:id` |
| **Controller** | `ProfileDocumentsController#show` |
| **Auth** | Public |
| **Reached from** | A baseline on the Baselines list; inside a boundary, the boundary's **Baseline** tab; **Baselines in use** on the Overview |

Shows the baseline profile with:
- Controls listed with priority information
- Per control, a **What this baseline requires** panel: the control statement
  with this baseline's parameter values substituted, the parameters themselves,
  priority, guidance and related controls. Raw OSCAL `{{ insert: param }}`
  markup is never shown — values are resolved before render.
- Inline **parameter tailoring** on that panel (text values and selection
  checkboxes, **Save parameters**), gated on `profiles.write` and hidden once
  the baseline is published. Writes through `BaselineParameterService`, the same
  service `PUT /api/v1/profile_documents/:id/parameters` uses.
- Priority heatmap grouped by NIST family
- On an editable baseline (#1270): each control's priority as a selector that
  saves in place (optional, #1357: no priority shows "—"), a checkbox per control and a
  **Select all** per family, and a bulk bar that sets priority or links/unlinks
  a back-matter resource on the selected controls. Same change as
  `PUT /api/v1/profile_documents/:id/controls/bulk`. The **Not set** tile
  filters to controls without a priority.
- Copy button (creates a duplicate profile)
- Export buttons: JSON, OSCAL (validated/unvalidated), **Resolved Catalog**
  (a conformant OSCAL resolved-profile catalog — enhancements nested inside
  their parent control, control links resolving into back-matter)
- Editable metadata via inline toggle

#### Create Baseline from Catalog

| | |
|---|---|
| **Route** | `GET /profile_documents/select_catalog` |
| **Controller** | `ProfileDocumentsController#select_catalog` |
| **Auth** | Authenticated |
| **Reached from** | **Create from Catalog** on the Baselines list |

Two-step flow: first select a source catalog, then choose which controls to include via a checklist interface. Submits via `POST create_from_catalog`.

#### Profile Control Edit

| | |
|---|---|
| **Routes** | `GET /profile_documents/:profile_document_id/profile_controls/:id/edit` |
| **Controller** | `ProfileControlsController#edit` |
| **Auth** | Authenticated |
| **Reached from** | A control's **Edit** link on the Baseline Detail page |

Edit form for individual profile controls: control ID, title, priority, tailoring notes and back-matter references. Parameter values are tailored on the Profile detail screen (#1270).

#### Control Mappings List

| | |
|---|---|
| **Route** | `GET /control_mappings` |
| **Controller** | `ControlMappingsController#index` |
| **Auth** | Public |
| **Reached from** | **Library → Mappings** |

Lists all control mappings showing name, source catalog, target catalog, status (draft/complete/deprecated), entry count, and creation date. **New Mapping** button.

#### Mapping Detail

| | |
|---|---|
| **Route** | `GET /control_mappings/:id` |
| **Controller** | `ControlMappingsController#show` |
| **Auth** | Public (view), Write permission required for editing |
| **Reached from** | A mapping on the Control Mappings list |

Two-column layout:
- **Left column**: Mapping details card -- status badge, version, method, rationale, OSCAL version, timestamps, description
- **Right column**: Catalog references card -- source and target catalogs (linked), entry count

Below the detail cards:
- **Mapping Entries table** -- columns for source control, source type, arrow indicator, target control, target type, relationship badge, remarks, and remove button (for authorized users)
- **Add Entry form row** (authorized users only) -- inline form with fields for source control ID, source type, target control ID, target type, relationship dropdown, remarks, and "Add Entry" button

Action buttons: Edit, Publish (for draft/not-complete status), Deprecate (for complete status), Export OSCAL, Back.

**Relationship types** (per NIST IR 8477): equal, equivalent, subset, superset, intersects.

#### Converters List

| | |
|---|---|
| **Route** | `GET /converters` |
| **Controller** | `ConvertersController#index` |
| **Auth** | Public (view); `converters.write` permission for mutations |
| **Reached from** | **Library → Converters** |

Lists rule-to-NIST converter registries (e.g. DISA CCI, AWS Config, AWS Security Hub) with name, source, entry count, and last-refresh timestamp. Buttons: **New Converter**, **Import STIG** (the STIG parser, `/converters/stig_parser`) and **Import JSON** (`/converters/import`).

#### Converter Detail

| | |
|---|---|
| **Route** | `GET /converters/:id` |
| **Controller** | `ConvertersController#show` |
| **Auth** | Public (view); `converters.write` for mutations |
| **Reached from** | A converter on the Converters list |

Shows the converter's mapping entries (source rule ID → NIST control IDs). Actions include Export (`GET export`), and refresh buttons that pull the latest upstream mappings: Refresh CCI (`POST refresh_cci`), Refresh AWS Config (`POST refresh_aws_config`, #494), Refresh AWS Security Hub (`POST refresh_aws_security_hub`, #494). Nested entry add/remove via `converter_entries` (`POST/DELETE /converters/:id/entries`) rendered as inline form rows.

#### Converter Create / Edit / Import / STIG Parser

| | |
|---|---|
| **Routes** | `GET /converters/new`, `GET /converters/:id/edit`, `GET /converters/import` (`POST do_import`), `GET /converters/stig_parser` (`POST import_stig`) |
| **Controller** | `ConvertersController#new`, `#edit`, `#import`, `#stig_parser` |
| **Auth** | `converters.write` |
| **Reached from** | **New Converter**, **Import JSON** and **Import STIG** on the Converters list |

Metadata form (name, source, description); import form accepting converter definition files; STIG parser upload that extracts rule → control mappings from a DISA STIG XCCDF file.

---

### Implementation Layer (auth required)

#### SSP List

| | |
|---|---|
| **Route** | `GET /ssp_documents` |
| **Controller** | `SspDocumentsController#index` |
| **Auth** | Required |
| **Reached from** | The **SSPs** tab (inside a boundary, the boundary's **SSP** tab, filtered to it) |

Summary tiles: total SSP count, total controls, completed controls.

Table columns:
| Column | Description |
|--------|-------------|
| Name | Document name (truncated with tooltip) |
| Source | Badge indicating creation method: Wizard, OSCAL Import, or File Upload (with original filename) |
| Version | SSP version string |
| Status | Completed/pending badge |
| Controls | Control count |
| OSCAL | "Enriched" or "Basic" badge |
| Created | Timestamp (`YYYY-MM-DD HH:MM`) |
| Actions | View, Enrich (if not enriched), Delete (with confirmation) |

Buttons: **Create New SSP** (links to wizard), **Upload File** (direct file upload).

#### SSP Detail

| | |
|---|---|
| **Route** | `GET /ssp_documents/:id` |
| **Controller** | `SspDocumentsController#show` |
| **Auth** | Required |
| **Reached from** | An SSP on the SSP list |

**Processing state**: If the document is not yet completed, shows either a processing spinner with auto-refresh (every 5 seconds via `<meta http-equiv="refresh">`) or a failure banner with error message.

**Completed state** displays:

1. **Header dashboard**:
   - Document type label ("System Security Plan")
   - Editable name and version (inline toggle)
   - Source filename, status, total control count
   - Compliance percentage score with color coding (green >= 80%, yellow >= 50%, red < 50%): implemented items over items that take a response, not-applicable items left out
   - Status summary chips (clickable to filter heatmap), one count per control by the status its items add up to
   - Multi-segment progress bar showing status distribution

2. **OSCAL enrichment panels** (if enriched):
   - System Characteristics card -- description, sensitivity level, system status badges
   - Components card -- up to 5 components with type badges, "+N more" indicator
   - Users card -- up to 5 users with role information
   - If not enriched, shows a yellow prompt banner with "Enrich SSP" button

3. **Compliance heatmap** -- interactive grid by control family, color-coded by status, with URL sync for filter state

4. **Control cards** -- each card shows:
   - Control ID, status pill (the status its items add up to; the summary, such as "12 of 18 implemented · 2 planned · hybrid", on hover), a Hybrid or Inherited tag from its items' origination, family code
   - Control title
   - Collapsible details section with:
     - Stated requirement block (highlighted)
     - Ordered field table (editable fields marked with pencil icon)
     - Inherited/provider statements (collapsible, purple-accented)
     - **What This Baseline Requires** (collapsible, blue-accented) -- the
       control statement with the linked baseline's parameter values
       substituted, plus that baseline's parameters, priority, guidance and
       related controls. **Read-only**: an SSP consumes the baseline, it does
       not define it. Renders the same `shared/_baseline_control_detail`
       partial the Baseline Detail screen uses.
     - Catalog guidance (collapsible, reference from source catalog)
   - Implementation Statements table: the read view of each item's answer, status, origination, responsible roles and expected completion, with the SP 800-53A objectives that test it (and the SAR's latest determination of each, read-only)
   - Edit button toggling an inline edit form: **Responses**, one block per item that takes a response (an item with nothing below it, at any depth), each with its answer, implementation status (OSCAL's five), control origination (OSCAL's five; inherited plus another is partly inherited), responsible roles (declared roles), expected completion and remarks; lead-ins (AC-2 d. "Specify:") are headings with no inputs; then the control's notes. One **Save Changes** stores them all (v1.17.5, #1312)
   - Read-only fields shown in a collapsible sub-section

Export buttons: Export OSCAL, Download JSON, Enrich, Back.

#### SSP Wizard

| | |
|---|---|
| **Route** | `GET /ssp_documents/wizard`, `POST /ssp_documents/create_from_wizard` |
| **Controller** | `SspDocumentsController#wizard`, `#create_from_wizard` |
| **Auth** | Required |
| **Reached from** | **Create New SSP** on the SSP list |

Multi-step creation flow: profile/baseline selector, CDEF selector, system details form (name, version, description).

#### SSP Enrichment

| | |
|---|---|
| **Route** | `GET /ssp_documents/:id/enrich`, `PATCH /ssp_documents/:id/update_enrich`, `POST /ssp_documents/:id/declare_role` |
| **Controller** | `SspDocumentsController#enrich`, `#update_enrich`, `#declare_role` |
| **Auth** | Required; importing and declaring need SSP write on the boundary |
| **Reached from** | **Enrich** on the SSP list or the SSP Detail page |

Form for adding OSCAL-required metadata: system characteristics (description, sensitivity level, status, authorization boundary), components (title, type, description), system users (title, description), and information types.

Saving redraws the form in place (#1340); the page doesn't reload.
- **Success:** you stay on the page with a confirmation.
- **Failure:** nothing is saved, and what you typed stays.
  - The message above the form names each refused row and field.
  - Each refused field is outlined, flagged invalid for screen readers, and has its message under it.
  - Its section opens and can't be collapsed until the field is fixed.
  - Sections you had open stay open.
- **Added rows:** an added row has **Remove row**. An added row left empty is refused, never saved as an empty row.

The **Import from canonical sources** panel adds boundary members as system
users, imports components from component definitions, and links reusable back
matter. Its **Declared roles** section lists the OSCAL roles the SSP declares
and offers the boundary's responsibility-bearing membership roles, by label, to
declare (#1134). A role NIST defines is declared with NIST's id. Any other role
is declared organization-defined and labelled that way in the list.

A component already typed `validation` also shows a **Validation** block --
validation type, certificate reference, authoritative-record URL, and the
product component it validates. These fields appear only on a validation
component (they mean nothing on any other type and the model refuses them
there), so the type is saved first and the block appears on the next open.
On export they become `validation-type` / `validation-reference` props and a
`validation-details` link on the validation component, with a `validation`
link on the product pointing back at it.

#### SSP Change Baseline

| | |
|---|---|
| **Route** | `GET /ssp_documents/:id/change_baseline` (choose and preview), `PATCH /ssp_documents/:id/change_baseline` (confirm) |
| **Controller** | `SspDocumentsController#change_baseline`, `#apply_baseline_change` |
| **Auth** | `ssp.write` on the SSP's boundary |

Moves an SSP to another published baseline (#1330). Shows what the change does first: controls added, controls in both, controls kept for their answers (marked **Not in baseline**, left out of the OSCAL export) and controls removed. A published SSP's baseline is fixed.

#### SSP Bring Up to Baseline

| | |
|---|---|
| **Route** | `GET /ssp_documents/:id/bring_up_to_baseline` (preview), `PATCH /ssp_documents/:id/bring_up_to_baseline` (confirm) |
| **Controller** | `SspDocumentsController#bring_up_to_baseline`, `#apply_bring_up_to_baseline` |
| **Auth** | `ssp.write` on the SSP's boundary |
| **Reached from** | **Bring up to baseline** on the SSP Detail page, shown while the SSP lacks controls its baseline selects |

Adds what an SSP lacks of its own baseline (#1337): the controls it selects, with their items, and the items missing from controls the SSP already has. It shows the counts first. Nothing that exists is changed or removed; a published SSP is refused.

#### SSP Editor

| | |
|---|---|
| **Route** | `GET /ssp_documents/:id/editor` |
| **Controller** | `SspDocumentsController#editor` |
| **Auth** | Required |
| **Reached from** | By URL (`/ssp_documents/:id/editor`) |

Dedicated inline editing interface using Turbo Frames for control field updates without full page reloads.

#### CDEF List

| | |
|---|---|
| **Route** | `GET /cdef_documents` |
| **Controller** | `CdefDocumentsController#index` |
| **Auth** | Required |
| **Reached from** | The **CDEFs** tab; **Library → Component Definitions** |

Summary tiles with document and control counts. Lists all component definitions with severity heatmap visualization. Header buttons (signed in): **Create New**, **Upload File** and **Terraform Wizard**.

#### CDEF Detail

| | |
|---|---|
| **Route** | `GET /cdef_documents/:id` |
| **Controller** | `CdefDocumentsController#show` |
| **Auth** | Required |
| **Reached from** | A CDEF on the CDEF list |

Controls organized by family with severity heatmap. Action buttons: Copy (duplicates the document), Export OSCAL (validated/unvalidated), Download JSON, Back. Editable metadata via inline toggle.

---

### Assessment Layer (auth required)

#### SAP List

| | |
|---|---|
| **Route** | `GET /sap_documents` |
| **Controller** | `SapDocumentsController#index` |
| **Auth** | Required |
| **Reached from** | The **SAPs** tab |

Summary tiles. Lists all assessment plans. **Create New** button, **Upload File** for import.

#### SAP Detail

| | |
|---|---|
| **Route** | `GET /sap_documents/:id` |
| **Controller** | `SapDocumentsController#show` |
| **Auth** | Required |
| **Reached from** | A SAP on the SAP list |

Controls organized by family, in NIST catalog order within each family, with the assessment method heatmap. Editable metadata via inline toggle. Export buttons: OSCAL (validated/unvalidated), JSON.

As on the SAR (#1046), the duplicate "Assessment Status by Control Family (Objective Rollup)" heatmap was removed; the method heatmap is the only family grid on this screen.

#### SAR List

| | |
|---|---|
| **Route** | `GET /sar_documents` |
| **Controller** | `SarDocumentsController#index` |
| **Auth** | Required |
| **Reached from** | The **SARs** tab |

Summary tiles: total SARs, total controls, pass/fail counts. Table listing all assessment results with name, source, version, status, control count, OSCAL status, creation date, and actions. Buttons: **Create from Wizard**, **Upload New**.

#### SAR Detail

| | |
|---|---|
| **Route** | `GET /sar_documents/:id` |
| **Controller** | `SarDocumentsController#show` |
| **Auth** | Required |
| **Reached from** | A SAR on the SAR list |

**Processing state**: Same spinner/failure pattern as SSP with auto-refresh.

**Completed state**:

1. **Header dashboard**:
   - Document type label ("Security Assessment Results")
   - Editable name and version
   - Metadata line: filename, status, test count, section count, asset count, creation method badge, OSCAL enriched badge
   - Pass rate percentage with color coding
   - Status summary chips (clickable, link-based filtering)
   - Multi-segment progress bar

2. **Filter bar** (shown when assets/environments exist):
   - Asset dropdown selector
   - Environment pill filter bar (toggleable)

3. **Section tabs** (shown when multiple sections exist): pill-style tabs for filtering by section name, with "All" option showing total count.

4. **Active filter banner**: Shows current filter state ("Showing X of Y controls") with a "Clear All" link.

5. **Results by Control Family heatmap** -- interactive grid by family, color-coded by result status. Server-side link mode for family/status filtering via URL parameters. `family` is matched case-insensitively, so a hand-typed or API-built `?family=ac` filters the same as the uppercase link the tiles emit. This is the screen's only family heatmap; a second "Assessment Status by Control Family (Objective Rollup)" block was removed in #1046 — both bound to the same control list, so clicking a tile in the lower one hid every control.

6. **Control cards** (paginated, 50 per page), listed in NIST catalog order -- family, base number, enhancement number, then raw id -- ordered in SQL (`ControlOrdering#in_control_order`) so the ordering holds across page boundaries:
   - Control ID, asset tag, environment tag, result pill, working status outline badge, family code
   - Control title
   - Collapsible details with:
     - Assessment Context panel (collapsible): subject, control status, responsibility, impact statement, control text, catalog description, SSP implementation
     - Ordered field table: date, tester, notes/weakness, recommended fix, working comments, working status, coverage_level, inherited, row number
   - Edit button with inline form: result dropdown, working status dropdown, text areas for other editable fields, read-only reference fields

**Filter parameters** (all combinable): `section`, `family`, `status`, `asset`, `environment`. Pagination preserved across filters.

Export buttons: Download JSON, Download OSCAL, Back, and the enrichment action -- **Enrich** before the document is enriched, **Edit Enrichment** after, in the same position either way. It is never absent (#1093); enrichment is iterative and the screen serves in both states.

#### SAR Wizard

| | |
|---|---|
| **Route** | `GET /sar_documents/wizard`, `POST /sar_documents/create_from_wizard` |
| **Controller** | `SarDocumentsController#wizard`, `#create_from_wizard` |
| **Auth** | Required |
| **Reached from** | **Create from Wizard** on the SAR list |

SAP selector and assessment date configuration.

#### SAR Enrichment

| | |
|---|---|
| **Route** | `GET /sar_documents/:id/enrich`, `PATCH /sar_documents/:id/update_enrich` |
| **Controller** | `SarDocumentsController#enrich`, `#update_enrich` |
| **Auth** | Required |
| **Reached from** | **Enrich** / **Edit Enrichment** on the SAR Detail page |

Form for adding OSCAL assessment result metadata: results, observations, findings, and risks. Each section is an independently collapsible `<details>` block.

**Risk card fields**: title, status (the six OSCAL `risk-status` values), description, statement, impact and likelihood (five levels -- `very-low`, `low`, `moderate`, `high`, `very-high` -- from `RiskRating::LEVELS`, exported as characterization facets), and deadline (v1.17.2, optional).

**Threat IDs, Mitigating Factors and Remediations** (#1092; remediations v1.17.2) -- a nested collapsible inside each risk card, rendered by `shared/_risk_oscal_collections`. All are repeatable rows with **+ Add** / **x** controls driven by the `oscal-repeater` Stimulus controller:

- **Threat ID** -- `system` and `id`, both full URIs as OSCAL requires (e.g. `https://attack.mitre.org` and `https://attack.mitre.org/techniques/T1078`). A non-URI value is refused on save with a message.
- **Mitigating Factor** -- a free-text `description`; its OSCAL `uuid` rides along in a hidden field and is preserved rather than regenerated per render.
- **Remediation** -- `title`, `description` and `lifecycle` (`recommendation`, `planned`, `completed`); both text fields are required, so a half-filled row is refused on save.

Saving keeps whatever a stored entry carries that the form does not edit (props, links, origins, required-assets), matching rows back by uuid (`RiskCollectionParams#normalise_form_risk_collections`, shared with the POA&M risk form). Risks and findings are matched only within the SAR being edited.

A hidden `collections_present` marker distinguishes "the form rendered these and they are now empty" from "unchanged", so removing the last row and saving clears the collection instead of silently keeping the old value.

`origins` and `risk-log` are deliberately **not** on this form; they are authorable through `Api::V1` only (see [API Reference](API-Reference)).

#### Evidence List

| | |
|---|---|
| **Route** | `GET /evidences` |
| **Controller** | `EvidencesController#index` |
| **Auth** | Required |
| **Reached from** | The **Evidence** tab |

Summary tiles. Lists all evidence items with filters for type, status, authorization boundary, and associated control. Search functionality. **Add Evidence** button for new evidence.

**Tiered Instance → Organization → Boundary (#948).** When the already-scoped collection spans more than one boundary, the list groups itself under collapsible `<details>` tiers with per-tier counts; when it does not, the flat list renders unchanged, so a single-system user never meets a tree with one branch. Counts describe the whole filtered set while the records shown are the current page, so a tier can read 24 and display 8.

Grouping is presentation only. `CollectionTiering` receives the relation *after* `boundary_scoped_relation` and the #908 filters have run, has no access to `current_user`, and adds no `where` — a per-screen spec asserts the visible set is identical before and after. Collapse state persists in `localStorage` via `tier_collapse_controller.js`; the tiers are native `<details>`, so with no JavaScript they still open and close and merely forget.

Boundary is a column in the table view (it was previously only a card chip), and a blank boundary reads **Instance-wide** — a statement about access, since such evidence is visible to every signed-in user. The same tiering applies to SSP, SAP, SAR and POA&M indexes, where a blank boundary instead reads **Not assigned to a system**, because those types are per-system by definition and a blank one is an unrepaired record rather than a sharing decision (#952). CDEFs are not tiered: `cdef_documents` has no boundary column ([#980](https://github.com/risk-sentinel/sparc/issues/980)).

#### Evidence Upload / Edit

| | |
|---|---|
| **Route** | `GET /evidences/new`, `GET /evidences/:id/edit` |
| **Controller** | `EvidencesController#new` / `#edit` |
| **Auth** | Required (`evidence.write`, boundary-scoped) |
| **Reached from** | **Create → Evidence**; **Add Evidence** on the Evidence list; **New Evidence** under Start something on the Overview; **Edit** on the Evidence Detail page |

Editable fields: **Title**, **Evidence Type**, **Status**, **Description**, **Source**, **Authorization Boundary**, **Controls** (catalog-backed picker), and the **Evidence File** dropzone (click or drag-and-drop; accepted extensions come from `EvidenceUploadPolicy`, archives excluded).

**Controls** is a type-ahead search over loaded catalogs (`control_picker_controller.js` → `GET /controls/lookup`, the session-authenticated sibling of `GET /api/v1/controls`; both run `ControlLookupService`). Selections render as removable chips and post canonical identifiers through a hidden `evidence[control_ids]` field. It replaced a free-text box, in which a typed identifier was easy to get subtly wrong — control identifiers have three legitimate forms (#852) and the one SPARC displays is not the one catalogs store. Enhancements (`ac-2.1`) are selectable in their own right. When the boundary carries a baseline the search narrows to it and says so; otherwise it covers every loaded catalog.

A link whose identifier matches no loaded catalog renders as an **unrecognised** chip rather than being hidden, so it can be seen and re-picked instead of silently discarded on save. Server-side validation of stored identifiers — across evidence, profiles, converters and mappings — is deliberately **not** part of this change; it is [#911](https://github.com/risk-sentinel/sparc/issues/911), because the rule has to be designed once against catalogs as the source of truth rather than per screen.

**Collected By** and **Collection Date** are read-only (#903). SPARC stamps both on save — UTC timestamp and the signed-in user — so collection provenance is system-recorded rather than self-asserted (NIST AU-10). They render as plain text with a "recorded automatically" note.

A file is **required** when creating an artefact type, optional when editing a record that already has one. The requirement is enforced by `dropzone_controller.js` on submit *and* by an `Evidence` validation — the input is visually hidden, and Chrome silently refuses to submit a form containing a required control it cannot focus (#902), so the native `required` attribute cannot be used and the model carries the rule as well (#947).

**Evidence Type drives the form (#947).** Choosing **Attestation** (stored as `signed_statement`) reveals an attestation block — **Attester**, **Attesting As**, **Statement**, **Attestation Date**, **Review Frequency**, **Status** — and makes the file optional, because for that type the statement *is* the evidence. `evidence_type_fields_controller.js` reveals the block, disables its fields while hidden so a stale statement cannot be submitted invisibly, and rewrites the dropzone's `data-dropzone-required-value` so the JavaScript file guard moves with the type. That last part is load-bearing: the dropzone partial defaults `required` to **true** when the local is omitted, so dropping it would re-arm the guard rather than relax it, and the submit would be cancelled before any request with nothing shown.

**Attester** lists only accounts holding a role that carries `evidence.attest` on the selected boundary (plus Instance Admins), and **Attesting As** is narrowed per attester by `attester_picker_controller.js` from a map the server embeds. The pairing is re-checked on save, so the picker cannot grant anything. Note the options are computed for the boundary the form was *rendered* with and do not refresh when the boundary select changes — tracked as [#981](https://github.com/risk-sentinel/sparc/issues/981).

**At least one control is required** on every save, create or update (#947). Evidence supporting no control appears under nothing and cannot be assessed.

Submit actions: **Upload Evidence** (or **Update Evidence**), **Save and add another** (create only, carries boundary + type forward), **Cancel**.

Feedback (#902): success confirms the **file** by name, size and SHA-256 prefix; failures render as a red flash that persists until dismissed, with the form's contents preserved. Submissions rejected before reaching Rails — an edge WAF block, a proxy size limit, a dropped connection — are reported client-side by `submit_feedback_controller.js` with the HTTP status.

#### Evidence Detail

| | |
|---|---|
| **Route** | `GET /evidences/:id` |
| **Controller** | `EvidencesController#show` |
| **Auth** | Required |
| **Reached from** | An item on the Evidence list |

File preview, linked controls, and attestation list. Actions: Edit, Delete. Nested attestation creation.

#### Attestation Create

| | |
|---|---|
| **Route** | `GET /evidences/:evidence_id/attestations/new` |
| **Controller** | `AttestationsController#new` |
| **Auth** | Required |
| **Reached from** | The Evidence Detail page |

Form fields: attester name, date, role, attestation statement. Scoped within an evidence record.

---

### POA&M Layer (auth required)

Plans of Action & Milestones. The `PoamDocument` carries a rich set of OSCAL-extensibility child entities (#423), each with its own nested admin CRUD UI, plus a leveraging-side read-only view of leveraged-system POA&Ms (#415).

#### POA&M List

| | |
|---|---|
| **Route** | `GET /poam_documents` |
| **Controller** | `PoamDocumentsController#index` |
| **Auth** | Required |
| **Reached from** | The **POA&Ms** tab |

Summary tiles with document and item counts. Lists all POA&M documents with name, item count, and creation date. **Create New** and **Upload File** buttons.

#### POA&M Detail

| | |
|---|---|
| **Route** | `GET /poam_documents/:id` |
| **Controller** | `PoamDocumentsController#show` |
| **Auth** | Required |
| **Reached from** | A POA&M on the POA&M list |

Items displayed with pagination. Filter options for risk status and impact level. **Risk Status x Impact** heat map: its columns come from `RiskRating::LEVELS`, so all five impact tiers are always drawn and a tier with no risks renders an empty column with a dash rather than disappearing (#1095). An unrecognised legacy value is appended as an extra column rather than dropped. Editable metadata via inline toggle. Publish/publish-check actions. Export buttons: OSCAL (validated/unvalidated), JSON, YAML, XML. "+ Add" buttons for each child-entity type (items, risks, remediations, observations, findings, local components) linking to the nested forms below. Below the item cards, one collapsible section per child type (`poam_documents/_record_sections`, built by `PoamDocumentsHelper#poam_record_sections`), each headed with its count, with **Edit** and **Delete** on every record (v1.17.2). Before this, only items could be edited from the page, and a risk linked to no item was not shown at all. Risks also have **Close this risk…** / **Reopen this risk…**, a disclosure holding a required note: `PATCH .../poam_risks/:id/close` and `/reopen` set the OSCAL status and append a `risk-log` entry. Remediations have **Mark completed** (`PATCH .../poam_remediations/:id/complete`, OSCAL `lifecycle: completed`). All three go through `PoamResolutionService`, as do the API's `POST /api/v1/poam_risks/:id/close`, `/reopen` and `.../remediations/:id/complete`. The Delete confirmation names what goes with the record. Item cards' related risks carry an **Edit** link. Nested back-matter resource management.

#### POA&M Item Create / Edit

| | |
|---|---|
| **Routes** | `GET /poam_documents/:poam_document_id/poam_items/new`, `.../poam_items/:id/edit` |
| **Controller** | `PoamItemsController#new`, `#edit` |
| **Auth** | Required |
| **Reached from** | **+ Add** / **Edit** on the POA&M Detail page |

Form fields: risk ID, finding source, status, impact level, remediation plan, scheduled completion date, milestones.

#### POA&M Risk Create / Edit

| | |
|---|---|
| **Routes** | `GET /poam_documents/:poam_document_id/poam_risks/new`, `.../poam_risks/:id/edit` |
| **Controller** | `PoamRisksController#new`, `#edit` |
| **Auth** | Required |
| **Reached from** | **+ Add** / **Edit** on the POA&M Detail page |

OSCAL `risk` form: title, description, statement, status, deadline, the impact/likelihood rating on the five-level `RiskRating::LEVELS` scale (`very-low`, `low`, `moderate`, `high`, `very-high`, exported as characterization facets), and (v1.17.2) **Threat IDs and Mitigating Factors**, the same section and rules as the SAR risk card. Remediations are not on this form: a POA&M keeps them as rows with their own screens. There is no link to the edit route from the POA&M page yet; it is reached by URL.

#### POA&M Remediation Create / Edit (with nested Milestones)

| | |
|---|---|
| **Routes** | `GET /poam_documents/:poam_document_id/poam_remediations/new`, `.../poam_remediations/:id/edit`; nested `.../poam_remediations/:poam_remediation_id/poam_milestones/new`, `.../poam_milestones/:id/edit` |
| **Controller** | `PoamRemediationsController`, `PoamMilestonesController` |
| **Auth** | Required |
| **Reached from** | **+ Add** / **Edit** on the POA&M Detail page |

OSCAL `response` (remediation) form: lifecycle, title, description, remarks. Milestones are nested under a remediation with their own new/edit forms (title, description, target date).

#### POA&M Observation Create / Edit

| | |
|---|---|
| **Routes** | `GET /poam_documents/:poam_document_id/poam_observations/new`, `.../poam_observations/:id/edit` |
| **Controller** | `PoamObservationsController#new`, `#edit` |
| **Auth** | Required |
| **Reached from** | **+ Add** / **Edit** on the POA&M Detail page |

OSCAL `observation` form: title, description, methods, collected/expires timestamps.

#### POA&M Finding Create / Edit

| | |
|---|---|
| **Routes** | `GET /poam_documents/:poam_document_id/poam_findings/new`, `.../poam_findings/:id/edit` |
| **Controller** | `PoamFindingsController#new`, `#edit` |
| **Auth** | Required |
| **Reached from** | **+ Add** / **Edit** on the POA&M Detail page |

OSCAL `finding` form: title, description, target/objective status, related-observation and related-risk references.

#### POA&M Local Component Create / Edit

| | |
|---|---|
| **Routes** | `GET /poam_documents/:poam_document_id/poam_local_components/new`, `.../poam_local_components/:id/edit` |
| **Controller** | `PoamLocalComponentsController#new`, `#edit` |
| **Auth** | Required |
| **Reached from** | **+ Add** / **Edit** on the POA&M Detail page |

OSCAL `local-definitions` component form: type, title, description, status — components referenced by the POA&M but not defined in a linked SSP.

#### Leveraged POA&M Documents (read-only)

| | |
|---|---|
| **Routes** | `GET /leveraged_poam_documents`, `GET /leveraged_poam_documents/:id` |
| **Controller** | `LeveragedPoamDocumentsController#index`, `#show` |
| **Auth** | Required |
| **Reached from** | **Library → Leveraged POA&Ms**; inside a boundary, the boundary's **Leveraged POA&Ms** tab |

Leveraging-side read-only view of POA&Ms inherited from a leveraged (underlying) system (#415, Scenario A). Index lists inherited POA&Ms; detail shows their items without edit controls, since the leveraging system does not own them.

---

### Authorization Boundaries

#### Authorization Boundaries List

| | |
|---|---|
| **Route** | `GET /authorization_boundaries` |
| **Controller** | `AuthorizationBoundariesController#index` |
| **Auth** | Required |
| **Reached from** | The **Boundaries** tab; **All boundaries** in the header's boundary switcher; **View all boundaries** on the Overview |

Lists the authorization boundaries the user may see (v1.17.2, #1247): every boundary for an administrator or an instance-wide read grant, otherwise those a role grants read on, the same set as the **Boundaries** tab count and the header's boundary switcher (`AuthorizationBoundary.visible_to`). The summary tiles count those boundaries. **New Authorization Boundary** shows only with an instance-level write grant.

Table columns (v1.17.2, #1248):

| Column | Shows |
|---|---|
| Name | Links to the boundary; the description is its tooltip |
| Organization | The owning organization. Shown only when the listed boundaries span more than one organization |
| Status | The lifecycle status, one colour per status (`ab_status_variant`) |
| Next decision | The next authorization decision date: amber within 90 days, red once past, a dash when unset. Click the header to sort by it (soonest first, then latest first); boundaries with no date sort last either way. The sort is `?sort=next_decision` / `?sort=-next_decision`, the same values `GET /api/v1/authorization_boundaries` accepts |
| Members | Distinct people with access, by role assignment or legacy roster |
| Environments | Environments defined on the boundary |
| Actions | **View** only. Edit and Delete are on the boundary's page |

Cards show the same fields: the organization under the name, and the next decision as a metric. Administrators keep the checkboxes and **Delete (n selected)** for bulk delete.

#### Authorization Boundary Detail

| | |
|---|---|
| **Route** | `GET /authorization_boundaries/:id` |
| **Controller** | `AuthorizationBoundariesController#show` |
| **Auth** | Required |
| **Reached from** | The header's boundary switcher; the boundary name in the header; inside a boundary, its **Overview** tab; a boundary on the Boundaries list or the Overview |

Header (v1.17.2, #1251): the name, the UUID (copy button), the status badge, the description, the authorization boundary description, and the key ATO facts on one line -- **Authorization status**, **Next decision** (the list's badge: amber within 90 days, red once past) and **Authorizing official**.

Buttons: **Build ATO Package** (write on the boundary), and a **More** menu holding **Amendments**, **CDEF Coverage**, **Download ATO Package** (when documents are attached), **Edit** (write on the boundary), **Delete** (administrators) and **All Authorization Boundaries**. When the boundary still holds SSP, SAP, SAR or POA&M documents, Delete is shown disabled with the reason, before anyone clicks it; the delete confirmation is SPARC's dialog.

Sections, in order, each collapsible with a count in its header:

| Section | Default | Notes |
|---|---|---|
| (warning) | -- | Only when more than one SSP points at the boundary |
| Boundary Completeness | Open while the boundary is **Draft** (always, then); collapsed otherwise | The header shows the summary (e.g. `3 of 11 complete`). Each row's title links to where that work is done in SPARC -- Add Member, the SSP's enrich page, Edit, Add Leveraged Authorization, Add Evidence, Amendments, Add Environment, CDEF Coverage, or the Back Matter section on this page -- shown only to someone who may act there. With no SSP, the SSP rows link to attaching one, labelled **Add SSP first**. **Guide** links to the adoption guide section |
| Artifact Summary | Open | SSP, SAP, SAR and POA&M tiles |
| Environments & Components | Collapsed | **Add Environment**, Edit and Delete for someone with write on the boundary |
| Personnel Roster | Collapsed | **Add Member** and the roster's Edit / Remove for someone with `authorization_boundaries.manage_members` |
| Evidence | Collapsed | Evidence tied to the boundary; **Add Evidence** with `evidence.write` on it. Called "Artifacts" before v1.17.2 |
| Back Matter | Collapsed | The boundary's own back-matter -- diagrams, inventory, PPSM, CRM (#1249). Shown with `authorization_boundaries.read` and `back_matter.read` on the boundary; add, edit and delete with `back_matter.write`, in any boundary status. The SSP's OSCAL export carries these resources |
| Leveraged Authorizations | Collapsed | Add, Resync and Remove for members of the boundary |
| Metadata sync status | Collapsed | Each linked document's sync with the boundary's metadata |

Your open/closed choice is remembered per section, in this browser, and applies on every boundary's page. A Draft boundary always opens Boundary Completeness.

#### Boundaries

| | |
|---|---|
| **Routes** | `GET /authorization_boundaries/:authorization_boundary_id/boundaries/new`, `GET /authorization_boundaries/:authorization_boundary_id/boundaries/:id/edit` |
| **Controller** | `BoundariesController#new`, `#edit` |
| **Auth** | Required |
| **Reached from** | **Add Environment** (and Edit) in the Environments & Components section of the boundary's page |

Form fields: name, description, environment classification.

#### Authorization Boundary Memberships

| | |
|---|---|
| **Routes** | `GET /authorization_boundaries/:authorization_boundary_id/authorization_boundary_memberships/new`, `GET /authorization_boundaries/:authorization_boundary_id/authorization_boundary_memberships/:id/edit` |
| **Controller** | `AuthorizationBoundaryMembershipsController#new`, `#edit` |
| **Auth** | Required |
| **Reached from** | **Add Member** (and Edit) in the Personnel Roster section of the boundary's page |

Add, edit, or remove team members with role assignment via dropdown.

#### ATO Package Wizard

| | |
|---|---|
| **Routes** | `GET /authorization_boundaries/:id/ato_wizard`, `POST .../create_ato_package`, `GET .../download_ato_package` |
| **Controller** | `AuthorizationBoundariesController#ato_wizard`, `#create_ato_package`, `#download_ato_package` |
| **Auth** | Required |
| **Reached from** | **Build ATO Package** on the boundary's page |

Assembles an Authorization-to-Operate package (bundled SSP/SAP/SAR/POA&M/evidence artifacts) for the boundary, then offers it as a downloadable archive. Starts from what the boundary has (v1.17.5, #1101): its baseline as settled context (or, when it has none, a picker whose choice becomes the boundary's baseline), its linked CDEFs listed as linked, and each document step on the boundary's one current document, its several listed, or Skip when it has none.

#### Leveraged Authorizations

| | |
|---|---|
| **Routes** | `GET /authorization_boundaries/:authorization_boundary_id/leveraged_authorizations/new`, `.../leveraged_authorizations/:id` (show), `POST .../leveraged_authorizations/:id/populate` |
| **Controller** | `LeveragedAuthorizationsController#new`, `#show` |
| **Auth** | Required |
| **Reached from** | The Leveraged Authorizations section of the boundary's page |

Records a leveraged (inherited) authorization on the leveraging boundary (#396). New form captures the leveraged system name/ID and party; the detail view shows the leveraged authorization with a "Populate" action that pulls inherited controls/components from the underlying system. Created on the leveraging boundary, not the leveraged one.

---

### Administration (Instance Admin only)

Every screen in this section shows the Settings menu in a left column beside it (see [Settings menu](#settings-menu-administrators)).

#### Settings

| | |
|---|---|
| **Route** | `GET /admin` |
| **Controller** | `Admin::SettingsController#index` |
| **Auth** | Administrators |
| **Reached from** | The **Settings** tab |

Page title **Settings**, with the line "Administration for this SPARC instance." Lists every administration screen in three groups -- **Access** (Users, Roles, Service accounts, Unmatched IdP grants), **Organization** (Organizations, Authorization boundaries, Remediation timelines) and **Records** (Audit log, Catalog lineage, Data migrations) -- each with its icon and a one-line description of what it is for.

#### Users List

| | |
|---|---|
| **Route** | `GET /admin/users` |
| **Controller** | `Admin::UsersController#index` |
| **Auth** | Instance Admin |
| **Reached from** | The **People** tab; **Settings → Users** |

Search input, status filter, paginated user list (25 per page). Each row shows email, display name, status, creation date. Actions: View, Suspend/Reactivate, and **New User**.

#### New User

| | |
|---|---|
| **Route** | `GET /admin/users/new` |
| **Controller** | `Admin::UsersController#new` |
| **Auth** | Instance Admin |
| **Reached from** | **New User** on the Users list |

Form fields: email, first name, last name, display name, status, Instance Admin checkbox, instance role assignments.

**No password fields (v1.15.4, #877).** The administrator does not choose the new user's credential. On save, SPARC generates a temporary password, flags the account `must_reset_password`, and shows the value once on the resulting User Detail page. Both the account creation and the credential issuance are audited (`user_created`, `admin_temporary_password_issued`).

#### User Detail

| | |
|---|---|
| **Route** | `GET /admin/users/:id` |
| **Controller** | `Admin::UsersController#show` |
| **Auth** | Instance Admin |
| **Reached from** | **View** on the Users list |

Displays:
- User identities (local, OIDC, LDAP, GitHub, GitLab)
- Instance roles assigned
- Authorization boundary roles assigned
- Recent audit events (last 50)
- **Temporary password panel** — shown only on the page load immediately following account creation or a password re-issue. The value is stored only as a bcrypt digest, so it cannot be redisplayed, only re-issued.

Actions: Edit, Suspend/Deactivate/Reactivate, Issue temporary password, Email reset link, Reset security keys.

**Last-admin protection (v1.15.4, #878).** Suspend and Deactivate are refused when the target is the last active administrator; the refusal is surfaced as an error and audited (`user_suspend_refused`, `user_deactivate_refused`). The buttons are already hidden when viewing your own account, so this guard chiefly protects the non-UI paths — the API, the service-account controller, and the inactivity sweep.

#### User Edit

| | |
|---|---|
| **Route** | `GET /admin/users/:id/edit` |
| **Controller** | `Admin::UsersController#edit` |
| **Auth** | Instance Admin |
| **Reached from** | **Edit** on the User Detail page |

Form fields: display name, instance role assignments, authorization-boundary-specific role assignments.

#### Roles List

| | |
|---|---|
| **Route** | `GET /admin/roles` |
| **Controller** | `Admin::RolesController#index` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Roles** |

Lists all roles with name, display name, scope (instance or authorization boundary), user count. "Create New" button.

#### Role Detail

| | |
|---|---|
| **Route** | `GET /admin/roles/:id` |
| **Controller** | `Admin::RolesController#show` |
| **Auth** | Instance Admin |
| **Reached from** | A role on the Roles list |

Shows assigned users and the full permission matrix for the role.

#### Role Create / Edit

| | |
|---|---|
| **Routes** | `GET /admin/roles/new`, `GET /admin/roles/:id/edit` |
| **Controller** | `Admin::RolesController#new`, `#edit` |
| **Auth** | Instance Admin |
| **Reached from** | The Roles list and the Role Detail page |

Form fields: name, display name, scope selector (instance/authorization boundary), 20 permission checkboxes covering CRUD operations across document types and admin features.

On a built-in role, each value that differs from its shipped default carries a **Differs from default** badge and a **Reset to default** button (`role-defaults` Stimulus controller), which puts the default back into the form; saving releases the override (#1259). The role detail page lists the values that differ.

#### Admin Authorization Boundaries List

| | |
|---|---|
| **Route** | `GET /admin/authorization_boundaries` |
| **Controller** | `Admin::AuthorizationBoundariesController#index` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Authorization boundaries** |

Lists all authorization boundaries with member management capabilities.

#### Admin Authorization Boundary Detail

| | |
|---|---|
| **Route** | `GET /admin/authorization_boundaries/:id` |
| **Controller** | `Admin::AuthorizationBoundariesController#show` |
| **Auth** | Instance Admin |
| **Reached from** | A boundary on the admin Authorization Boundaries list |

User-role assignments table. Actions: Add member (`POST add_member`), Remove member (`DELETE remove_member`).

#### Audit Log

| | |
|---|---|
| **Route** | `GET /admin/audit_logs` |
| **Controller** | `Admin::AuditLogsController#index` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Audit log** |

Page header titled **Audit log**, with the event count under the title and an **Export CSV** button (appends `format=csv` to current filters).

**Filter panel** (card with form):

| Filter | Type | Description |
|--------|------|-------------|
| Search | Text input | Free-text search across actions and metadata |
| User | Select dropdown | Filter by specific user (populated from all users) |
| Category | Select dropdown | Filter by event category |
| Resource Type | Select dropdown | Filter by subject type (model name) |
| Date Range | Two date inputs | Start and end date range |

Buttons: "Filter" (submit), "Clear" (reset to unfiltered).

**Results table** columns:

| Column | Description |
|--------|-------------|
| Time | Timestamp (`YYYY-MM-DD HH:MM:SS`) |
| User | Email linked to admin user detail, or "(system)" |
| Action | Color-coded badge: green (created/imported), red (failure), yellow (deleted), blue (exported/copied), primary (published), secondary (other) |
| Category | Event category text |
| Subject | Humanized subject type with ID |
| IP Address | Client IP |
| (action) | "Details" link to event detail |

Pagination below the table (shown when more than one page exists).

#### Audit Event Detail

| | |
|---|---|
| **Route** | `GET /admin/audit_logs/:id` |
| **Controller** | `Admin::AuditLogsController#show` |
| **Auth** | Instance Admin |
| **Reached from** | **Details** on an Audit Log row |

Full event metadata display: timestamp, user, action, category, subject type and ID, IP address, user agent, and any additional stored metadata.

#### Organizations

| | |
|---|---|
| **Routes** | `GET /admin/organizations`, `…/new`, `…/:id`, `…/:id/edit` (no destroy); member ops `PATCH deactivate`/`reactivate`, `POST add_member`, `DELETE remove_member` |
| **Controller** | `Admin::OrganizationsController` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Organizations**; the Organizations row or tile on the Overview (administrators) |

Manage organization entities (UUID-based audit traceability) for multi-org instances. Create/edit/detail plus soft deactivate/reactivate and member add/remove — organizations are never hard-deleted.

#### Service Accounts & API Tokens

| | |
|---|---|
| **Routes** | `GET /admin/service_accounts` (full CRUD); tokens under `/admin/users/:user_id/api_tokens`: `POST` (issue), `DELETE …/:id` (revoke), `POST …/:id/renew`, `POST …/:id/reissue`, `GET …/:id/edit` + `PATCH …/:id` (edit limits in place, #1233) |
| **Controller** | `Admin::ServiceAccountsController`, `Admin::ApiTokensController` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Service accounts** |

Create non-interactive automation identities and issue, renew, reissue and revoke their `sparc_sa_<token>` Bearer tokens. **Edit limits** changes a token's allowed endpoints and CIDRs without reissuing it. The account page shows Account Details as one strip, with API Tokens and Recent Activity each at full width below it. Tokens are listed one entry each, with their facts as labelled pairs that wrap, never as a sideways-scrolling table. A person's page in **Settings → Users** uses the same list (#1338). The plaintext token is shown **once** on creation; only a SHA-256 digest is stored. Service accounts authenticate the REST API and can bridge to a UI session via `POST /api/v1/sessions/from_token`.

#### Data Migrations

| | |
|---|---|
| **Route** | `GET /admin/data_migrations` |
| **Controller** | `Admin::DataMigrationsController` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Data migrations** |

Status view for **deferred data migrations** (v1.8.3) — migrations that register at `db:migrate` time and run their body post-boot via a Solid Queue job. Shows each migration's state (pending / running / completed / failed) so operators can confirm a long-running backfill finished after a deploy.

#### Catalog Lineage

| | |
|---|---|
| **Route** | `GET /admin/reconciliation` |
| **Controller** | `Admin::ReconciliationController#index` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Catalog lineage** |

A read-only report of every document that cannot yet name the catalog its controls come from (#911). Summary cards: **Blocking edits** (documents refused edits until a baseline is set), **Advisory** (findings to act on, not blocking anyone) and **By type** (affected / total per document type). Below them, a table per group with Type, Document, Status and What it needs. Before 1.18.0-rf this screen had no link; it is now in the Settings menu.

#### Unmatched IdP Grants

| | |
|---|---|
| **Route** | `GET /admin/idp_grants` (`POST dismiss`, `DELETE :id/restore`) |
| **Controller** | `Admin::IdpGrantsController#index` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Unmatched IdP grants**; account menu → Administration → **IdP Grants** |

Access the identity provider asked for that SPARC could not grant (#860), over a time window you can change. Sections: **By reason** (reason, users affected, sign-ins, an example grant, and actions), **Recent refusals** (the most recent 200) and **Rejected grants** (grants no longer reported, each with **Restore**). Nothing here needs clearing: once the organization, boundary or role a grant names exists, it resolves at that user's next sign-in. SPARC never creates them automatically.

#### Remediation Timelines

| | |
|---|---|
| **Route** | `GET /admin/remediation_timelines`, `PATCH /admin/remediation_timelines` |
| **Controller** | `Admin::RemediationTimelinesController` |
| **Auth** | Instance Admin |
| **Reached from** | **Settings → Remediation timelines**; account menu → Administration → **Remediation Timelines** |

A grid of days to remediate, one row per baseline level and one column per NIST criticality (#809). Each cell has a number field and its own **Save**; a cell still on its shipped value is marked "default". Used to check amendments when a control has no remediation value from its profile.

---

### Compliance Library & Document Workflow (auth required)

The Compliance Library holds authoritative back-matter sources and drives the document review/approval and cross-instance federation workflows.

#### Authoritative Sources

| | |
|---|---|
| **Routes** | `GET /authoritative_sources`, `GET /authoritative_sources/:id`, `GET /authoritative_sources/new`, `POST /authoritative_sources` |
| **Controller** | `AuthoritativeSourcesController#index`, `#show`, `#new`, `#create` |
| **Auth** | Required (any authenticated user may add a source, #646) |
| **Reached from** | **Library → Authoritative Sources**; the Authoritative Sources row on the Overview |

Library of authoritative back-matter resources (#372) usable across documents. Sources are org/boundary-scoped by default and become instance-wide via the promotion approval workflow. Index lists sources with scope; detail shows the resource and its usages; new/create adds a source.

#### Review Queue

| | |
|---|---|
| **Route** | `GET /review_queue` |
| **Controller** | `ReviewQueueController#index` |
| **Auth** | Required (reviewer permission) |
| **Reached from** | The review-queue icon (inbox with a count) in the header; the link under **Waiting on you** on the Overview |

Consolidated queue of governed documents (Control Catalog, Baseline/Profile, CDEF) submitted for review (#630). Each row links to the underlying document's approve/reject actions (`POST submit_for_review`, `POST approve`, `POST reject` on the respective document controllers).

#### Promotion Queue

| | |
|---|---|
| **Routes** | `GET /promotion_queue`, `POST /promotion_queue/:id/approve`, `POST /promotion_queue/:id/reject` |
| **Controller** | `PromotionQueueController#index` |
| **Auth** | Required (approver permission) |
| **Reached from** | **Library → Promotion Queue** |

Queue of back-matter resources requesting promotion from org/boundary scope to instance-wide authoritative scope (#372). Approve/Reject actions per row.

#### Federation Peers

| | |
|---|---|
| **Routes** | `GET /federation_peers`, `GET /federation_peers/:id`, `GET /federation_peers/new`, `GET /federation_peers/:id/edit`, `POST /federation_peers/:id/sync` |
| **Controller** | `FederationPeersController` |
| **Auth** | Required (admin/federation permission) |
| **Reached from** | **Library → Federation Peers**; the Federation Peers row on the Overview |

Manage trusted peer SPARC instances for cross-instance authoritative-source sharing (#372). List/detail/create/edit peers (name, base URL, shared-secret config); the per-peer "Sync" action exchanges HMAC-signed authoritative-source bundles with the peer.

---

### Artifacts & Back-Matter (auth required)

Durable OSCAL back-matter and evidence artifacts. Documents carry nested back-matter resources; the artifact resolver serves stable-UUID downloads.

#### Artifact Resolver

| | |
|---|---|
| **Routes** | `GET /artifacts/:uuid`, `GET /artifacts/versions/:uuid` |
| **Controller** | `ArtifactsController#show`, `#version` |
| **Auth** | Required |

No HTML screen — resolves a stable back-matter UUID to a freshly-signed download and returns a 302 redirect (#680). `versions/:uuid` resolves a specific retained content version. Referenced by durable OSCAL back-matter `href` values so links survive slug/content changes.

#### Back-Matter Resources (nested)

| | |
|---|---|
| **Routes** | `POST/PATCH/DELETE /<document>/:id/back_matter_resources/...` on `ssp_documents`, `sar_documents`, `sap_documents`, `poam_documents`, `profile_documents`, `cdef_documents`, `control_catalogs`, and `authorization_boundaries` (v1.17.2, #1249: the boundary's own back-matter, editable in any boundary status) |
| **Controller** | `BackMatterResourcesController` |
| **Auth** | Required (document write permission) |

Attach, edit, or remove OSCAL back-matter resources on a parent document, rendered as inline forms within the document detail page (no standalone index). Reusable resources can be linked from the Compliance Library rather than re-uploaded.

#### Control Back-Matter Links (nested)

| | |
|---|---|
| **Routes** | `POST/DELETE /control_catalogs/.../catalog_controls/:catalog_control_id/control_back_matter_links/...`, and `POST/DELETE /profile_documents/:profile_document_id/profile_controls/:profile_control_id/control_back_matter_links/...` (plus a `link_resource` member action) |
| **Controller** | `ControlBackMatterLinksController` |
| **Auth** | Required (write permission) |

Inline controls (within a catalog control or profile control edit view) for linking existing back-matter resources to an individual control, or unlinking them.

#### Evidence

Evidence list/detail and attestation screens are documented under the **Assessment Layer** above (`/evidences`, `/evidences/:evidence_id/attestations`).

---

### Informational / About (public)

#### About Pages

| | |
|---|---|
| **Routes** | `GET /about`, `GET /about/api`, `GET /about/quickstart`, `GET /about/resources` |
| **Controller** | `AboutController#index`, `#api_docs`, `#quickstart`, `#resources` |
| **Auth** | Public |
| **Reached from** | **Help → About** and **Help → Resources** |

Static informational pages: project overview (`/about`), REST API documentation (`/about/api`), a getting-started quickstart (`/about/quickstart`), and external OSCAL/NIST resource links (`/about/resources`).

#### OSCAL Overview

| | |
|---|---|
| **Route** | `GET /oscal-overview` |
| **Controller** | `HomeController#oscal_overview` |
| **Auth** | Public |
| **Reached from** | **Help → OSCAL overview** |

Standalone page explaining the OSCAL layer model (also embedded as a partial on the login page).

---

### REST API Endpoints

The API lives under the `Api::V1::` namespace. No UI screens -- these are JSON-only endpoints.

#### SSP Document API

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/api/v1/ssp_documents/convert` | Upload document file, queue async parsing via `DocumentConversionJob` |
| `PUT` | `/api/v1/ssp_documents/:id/update_fields` | Bulk update control fields (JSON body) |
| `GET` | `/api/v1/ssp_documents/:id/export` | Export the SSP: control-field JSON (default) or OSCAL with `format=oscal|oscal-yaml|oscal-xml` (#1181); ETag/304 |

#### SAR Document API

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/api/v1/sar_documents/convert` | Upload document file, queue async parsing |
| `PUT` | `/api/v1/sar_documents/:id/update_fields` | Bulk update control fields (JSON body) |
| `GET` | `/api/v1/sar_documents/:id/export` | Export the SAR: control-field JSON (default) or OSCAL with `format=oscal|oscal-yaml|oscal-xml` (#1181); ETag/304 |

#### Document CRUD API

`index/show/create/update/destroy` JSON CRUD is exposed for the document types below. UI screens are thin clients over these endpoints (API-first).

| Resource | Base path |
|----------|-----------|
| SSP documents | `/api/v1/ssp_documents` (+ `POST populate_from_profile`) |
| CDEF documents | `/api/v1/cdef_documents` (+ `POST source_from_profile`; `populate_from_profile` deprecated, removal v1.18.0) |
| SAR documents | `/api/v1/sar_documents` |
| SAP documents | `/api/v1/sap_documents` |
| POA&M documents | `/api/v1/poam_documents` |
| Control catalogs | `/api/v1/control_catalogs` (+ review workflow) |
| Baselines/profiles | `/api/v1/profile_documents` (+ review workflow, nested `parameters`) |
| CDEF documents | `/api/v1/cdef_documents` (+ `DELETE bulk`, bulk-apply-converter, review workflow) |
| Control mappings | `/api/v1/control_mappings` |
| Users | `/api/v1/users` |
| Authorization boundaries | `/api/v1/authorization_boundaries` (+ `DELETE bulk`, nested `ksi_validations`) |
| Federation peers | `/api/v1/federation_peers` (+ `POST :id/sync`) |

#### Compliance Library / Federation API

| Method | Endpoint | Description |
|--------|----------|-------------|
| various | `/api/v1/back_matter_resources` | Back-matter CRUD + `link`/`unlink`/`promote`/`approve_promotion`/`reject_promotion`/`archive`/`restore`/`changes`, plus `promotion_queue` and `bulk` (#375/#372) |
| `POST` | `/api/v1/authoritative_sources` | Add a library source (#646) |
| `GET/POST` | `/api/v1/authoritative_sources/export|import` | Signed-bundle federation exchange (peer via `peer` param, #372) |

#### KSI Catalog & Validation API (#107)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `GET` | `/api/v1/ksi_catalog/themes|indicators|indicators/:id|mappings` | FedRAMP 20x KSI catalog (current entries; `include_retired=true` for retired ones) |
| `POST` | `/api/v1/ksi_catalog/import` | Import the catalog from the vendored FedRAMP/rules snapshot (`dry_run=true` to preview; `catalogs.write`) |
| various | `/api/v1/authorization_boundaries/:id/ksi_validations` | Per-boundary KSI validation tracking CRUD + `summary`/`export` |

#### Translation Bridge API (#449)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/api/v1/oscal/sar_from_hdf` | HDF → OSCAL SAR |
| `POST` | `/api/v1/oscal/poam_from_hdf` | HDF → OSCAL POA&M |
| `POST` | `/api/v1/oscal/poam_from_amendments` | HDF amendments → OSCAL POA&M (#663) |
| `POST` | `/api/v1/hdf/amendments_from_oscal_poam` | OSCAL POA&M → HDF amendments |

#### Evidence, Artifacts, Discovery & Session Bridge API

| Method | Endpoint | Description |
|--------|----------|-------------|
| various | `/api/v1/evidences/:evidence_id/attestations` | Attestation records + `export` (CMS schema, #440) |
| `GET` | `/api/v1/artifacts/:uuid` | Durable UUID → signed download URL (#680) |
| `GET` | `/api/v1/artifacts/:uuid/versions|freshness` | Version timeline + review-cadence freshness data (#685) |
| `GET` | `/api/v1/available` | API discovery / endpoint listing (#250) |
| `POST` | `/api/v1/sessions/from_token` | Bearer-token → Rails session cookie bridge for UI test runners (#573) |
| `POST` | `/api/v1/admin/refresh_credentials` | Admin password rotation receiver (sparc-iac, #403) |

---

## Common UI Patterns

### Heatmaps

Rendered via the shared `_heatmap.html.erb` partial. Configuration is passed via locals:

| Parameter | Purpose |
|-----------|---------|
| `heatmap_data` | Hash of `{ family => { status => count } }` |
| `heatmap_families` | Ordered array of family codes |
| `heatmap_statuses` | Ordered array of status values |
| `title` | Grid title text |
| `color_helper` | Symbol for the color method (`:ssp_status_color`, `:sar_status_color`) |
| `filter_key` | URL parameter name for filtering |
| `legend_items` | Array of `[label, color]` pairs |
| `show_percentage` | Boolean to display percentage in cells |
| `family_url_builder` | Lambda for generating family drill-down URLs |
| `link_mode` | `:server` for server-side filtering via links, or client-side JS |

Heatmaps appear on: SSP detail, SAR detail, SAP detail, CDEF detail, Baseline detail, POA&M detail.

### Summary Tiles

Most list screens show their totals (e.g. document count, control count, completed count) as one line under the title, through the `summary` option of the shared page header (`shared/_page_header.html.erb`, 1.18.0-rf). The Authorization Boundaries list, the Converter detail and the CDEF coverage screens still use the older `_section_summary.html.erb` tiles.

### Turbo Frames

Used for inline editing of control fields in SSP and SAR detail views. The edit/view toggle is handled via vanilla JavaScript (`toggleEdit()` function) rather than Turbo Frame replacement, but the SSP editor view (`/ssp_documents/:id/editor`) uses full Turbo Frame-based field updates.

### Status Polling

Documents uploaded via file go through async processing:
1. Initial state: `pending`
2. Background job picks up: `processing`
3. Completion: `completed` or `failed`

The detail view uses `<meta http-equiv="refresh" content="5">` for auto-polling every 5 seconds until the document reaches a terminal state. The processing banner shows a CSS spinner animation and the original filename.

### OSCAL Metadata Section

Rendered via `_oscal_metadata_section.html.erb` partial at the bottom of document detail pages. Provides editable OSCAL-specific metadata fields (title, version, last-modified, etc.) with inline edit toggle.

### Dark Mode

Implemented via Bootstrap 5.3 `data-bs-theme` attribute on the `<html>` element:

1. **Initial load**: A synchronous `<script>` in `<head>` checks `localStorage.getItem("sparc-theme")` to prevent flash of unstyled content (FOUC). Falls back to `prefers-color-scheme` media query.
2. **Toggle**: A Stimulus controller (`theme`) bound to the theme toggle in the header toggles between `light` and `dark`, persisting the choice to `localStorage`.
3. **Styling**: Uses Bootstrap's built-in dark mode CSS variables plus custom `sparc-theme.css` overrides.

### Flash Notifications

Fixed-position overlay in the top-right corner. Managed by a `flash` Stimulus controller that auto-dismisses messages after a timeout. Supports dismissal via close button (`data-action="click->flash#dismiss"`).

---

## Related Issues and Pull Requests

| Reference | Description |
|-----------|-------------|
| PR #104 | Restructured login page, added OSCAL overview section (#90, #102) |
| PR #113 | Rebranded Controls Implementation to System Security Plan (#97) |
| PR #115 | Summary tiles across all index sections |
| PR #82 | Interactive heat maps by NIST family |
| Issue #81 | Interactive heat maps |
| Issue #83 | Dashboard aggregate heatmap |
| Issue #85 | Dark mode |
| Issue #87 | Responsive SPARC logo |
| PR #121 | Audit log with CSV export |
| Issue #423 | POA&M child entities (risks, remediations, milestones, observations, findings, local components) |
| Issue #415 | Leveraged-system POA&M inheritance (read-only leveraged POA&M views) |
| Issue #396 | Leveraged authorizations on the leveraging boundary |
| Issue #372 | Authoritative back-matter library + federation peers |
| Issue #646 | Any authenticated user can add an authoritative source |
| Issues #630–#634 | Review queue + document approval workflow (Catalog/Profile/CDEF) |
| Issue #680 / #685 | Durable artifact resolver + review-cadence freshness |
| Issue #494 / #499 | AWS Config / Security Hub converters + bulk-apply |
| Issue #107 | FedRAMP 20x KSI catalog + validation tracking |
| Issue #449 | HDF ↔ OSCAL translation bridge |
| Issues #1287 / #1308 | 1.18.0-rf navigation: header, organization and boundary tab bars, Settings menu, Overview home page |
