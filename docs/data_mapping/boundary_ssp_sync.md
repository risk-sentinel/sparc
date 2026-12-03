# Boundary ↔ SSP: facts held in both places (#1412)

An authorization boundary and its SSP store some of the same facts. This page
records, for each one, where it lives and how the copies stay the same.
The mechanism is `BoundarySspSync` (`app/services/boundary_ssp_sync.rb`).

## Mirrored both ways

Both records keep their column. A save on either side writes the changed
fields to the other in the same transaction, from `after_save` on
`SspDocument` and `AuthorizationBoundary`, so every write path (screens, API,
wizards, imports) is covered.

| Fact | Boundary | SSP | OSCAL (SSP export) |
|---|---|---|---|
| Confidentiality objective | `security_objective_confidentiality` | `security_objective_confidentiality` | `security-impact-level.security-objective-confidentiality` |
| Integrity objective | `security_objective_integrity` | `security_objective_integrity` | `security-impact-level.security-objective-integrity` |
| Availability objective | `security_objective_availability` | `security_objective_availability` | `security-impact-level.security-objective-availability` |
| Authorization boundary description | `authorization_boundary_description` | `authorization_boundary_description` | `authorization-boundary.description` |
| Baseline | `profile_document_id` | `profile_document_id` | `import-profile` |
| Short name | `boundary_metadata["short_name"]` | `system_name_short` | `system-name-short` |
| Date authorized | `boundary_metadata["authorization_date"]` (ISO date) | `date_authorized` | `date-authorized` |

Rules:

- **A published SSP is frozen.** Neither direction writes it; it keeps the
  values it was published with. A boundary may hold a published SSP and its
  editable copy at once; boundary edits reach every editable SSP.
- **Import, new SSP, SSP moved to another boundary: fill blanks only.** A value
  the other side already records is never overwritten
  (`SspDocument#boundary_sync_mode = :fill_blank`, set by
  `SspJsonParserService`, which every SSP import format goes through).
- **A disagreement is reported, not resolved.** `BoundarySspSync.differences`
  feeds the boundary page's *Metadata sync status* and the readiness
  classification row. Editing either side ends it.
- Existing installs: the deferred data migration
  `20261202120000_backfill_boundary_ssp_sync` fills each side's blanks from the
  other and leaves disagreements on both sides.

## One copy only

| Fact | Lives on | Read by the boundary as |
|---|---|---|
| Information types (SP 800-60), with provisional and adjusted C/I/A impacts | the SSP (`ssp_information_types`), as in OSCAL `system-information` | `AuthorizationBoundary#information_types`, the current SSP's types. The column `ssp_information_types.authorization_boundary_id` is no longer read |
| The system's categorization | derived, never stored | `AuthorizationBoundary#security_categorization`: high water mark of the types' impacts in force, else the recorded objectives |

The **current SSP** of a boundary is its most recently updated editable SSP,
else its most recently updated published one (`BoundarySspSync.current_ssp`).

## Deliberately not mirrored

| Boundary | SSP | Why |
|---|---|---|
| `status`, `boundary_metadata["authorization_status"]` (authorization state) | `system_status` (OSCAL operational state: `operational`, `under-development`, ...) | Different facts with different vocabularies |
| `boundary_metadata["impact_level"]` | `security_sensitivity_level` | The SSP field is OSCAL's own; the boundary's level is derived (above) |
| roster (users + roles), `boundary_metadata` people fields | `metadata_extra.roles`, responsible parties, `ssp_users` | Personnel reconciliation is a separate design; out of #1412's scope |
| CDEFs through sub-boundaries | CDEFs bound to the SSP | Both are real bindings; the readiness row counts their union |
