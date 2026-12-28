# FedRAMP Reports API

A boundary's FedRAMP reports (#1354, #1384, #1390). The vulnerability reports are written from its scanner findings, finding dispositions and the provider's FedRAMP evaluation of each vulnerability:

- the **Vulnerability Detail Report** (FedRAMP rule VER-RPT-VDT), against FedRAMP's `fedramp-vulnerability-detail-report-schema-2026-06-24.json`;
- the **Accepted Vulnerability Info** (VER-RPT-AVI), against `fedramp-accepted-vulnerability-info-schema-2026-06-24.json`;
- the **Historical Vulnerability Activity** (VER-TFR-MRH), against `fedramp-historical-ver-activity-schema-2026-06-24.json`: both lists in one snapshot, for automated retrieval.

The **Certification Package Overview** (FRC-CSO-PKG), against `fedramp-certification-package-overview-schema-2026-06-24.json`, is written from the boundary's FedRAMP fields and contacts (`fedramp_package`, `fedramp_contacts`; see [Authorization Boundaries](authorization-boundaries.md)). It includes service identification (with the boundary's certification profile: `certificationType`, and, when recorded, `certificationPath` and `certificationClass`; the Agency path is Rev5 only), service properties, the trust center and the contacts. It does not yet include the assessor, advisors, certified services or third-party information resources.

The **Security Decision Record** (SDR-CSO-FRR, SDR-CSO-MTD, SDR-CSX-KSI), against `fedramp-security-decision-record-schema-2026-06-24.json`, is written from what is recorded:

- `metadata`: `version` is the boundary's `fedramp_sdr_version`, which counts each change to its [FedRAMP statements](fedramp-statements.md); `lastUpdated` the newest statement or SSP change; `updateSource` this SPARC and the boundary's UUID;
- `portsAndProtocols`: one entry per OSCAL protocol and port range on the SSP's components, with the component's `encryption` property and its purpose (or description) when recorded;
- `securityControls`: the SSP's controls, each with a status from its statements. Each status maps to FedRAMP's of the same name: `implemented` → Implemented, `partial` → Partially Implemented, `planned` → Planned, `alternative` → Alternative Implementation, `not-applicable` → Not Applicable. Not-applicable statements are set aside when others have a status; if the rest agree, the control takes their status, and any other mix is Partially Implemented. A control whose statements are all not applicable is Not Applicable, and one with no status recorded has none. Each control also carries its implementation prose and its set-parameters; for Rev5, FedRAMP's assigned value fills any parameter the SSP leaves unset (FRC-CSF-ACP);
- `fedRampRequirements` and `keySecurityIndicators`: the boundary's answered rules that apply to its profile, and its answered KSIs; each paragraph of a text field is one statement.

The record is written from whatever is recorded. What FedRAMP still requires of it (unanswered rules, unanswered KSIs for 20x, Rev5 baseline controls missing from the SSP per FRC-CSF-BSL, ports and protocols) is counted in the `X-SPARC-SDR-Gaps` response header and listed on the boundary's FedRAMP page.

The answers the record carries that were given under another FedRAMP rules release, or with no release recorded, are counted apart in the `X-SPARC-SDR-To-Review` header and listed under "To review" on the boundary's FedRAMP page (sparc-k26.1). They are not gaps: FedRAMP requires nothing more of them, and the receiver decides whether an answer given under an older release still holds. They never block the download, and `X-SPARC-SDR-Gaps` does not count them.

The **VDR/VER migration Progress Report** (the "Mini-SDR", FedRAMP notice NTC-0017), against FedRAMP's `implementation-status.schema.json` (format 0.2.0, vendored from FedRAMP/vdr-migration), is written from the boundary's answers to the 37 VDR/VER rules; see [the Progress Report](#the-vdrver-migration-progress-report-mini-sdr).

The response body is the FedRAMP document itself, with `$schema` naming the schema it validates against (the Progress Report's format has no `$schema`). SPARC validates every report against that pinned schema, and checks that every required field is filled in, before returning it.

## The FedRAMP rules release

Every FedRAMP record SPARC stores (rule and KSI answers, incidents, significant changes, Ongoing Certification Reports and vulnerability evaluations) carries `rules_version`: the vendored FedRAMP Consolidated Rules release in force when it was last changed, named the way FedRAMP does (`CR26.v33`). SPARC sets it; a client cannot. A record saved before SPARC stored releases has `null`, shown as "Release not recorded"; SPARC never guesses one.

A FedRAMP document names its release in the file name it is saved under, never inside the document: FedRAMP's schemas define no such field. The API's `Content-Disposition: attachment; filename="..."` header gives that name, and the browser download uses the same one. It is an attachment, never inline, because the documents carry text users wrote:

| Document | File name |
|---|---|
| Vulnerability Detail Report | `<boundary>-fedramp-vdr-CR26.v33.json` |
| Accepted Vulnerability Info | `<boundary>-fedramp-avi-CR26.v33.json` |
| Historical Vulnerability Activity | `<boundary>-fedramp-ver-history-CR26.v33.json` |
| Certification Package Overview | `<boundary>-fedramp-package-overview-CR26.v33.json` |
| Security Decision Record | `<boundary>-fedramp-sdr-CR26.v33.json` |
| VDR/VER migration Progress Report | `<boundary>-fedramp-vdr-progress-CR26.v33.json`, or `.csv` |
| [Ongoing Certification Report](fedramp-ongoing-reports.md), draft | `<boundary>-fedramp-ocr-draft-<to>-CR26.v33.json` |
| Ongoing Certification Report, issued (web download) | `<boundary>-fedramp-ocr-<to>-<release it was issued under>.json` |
| [Incident Report](fedramp-incidents.md) | `<boundary>-fedramp-incident-<uuid>-<initial\|ongoing\|final>-CR26.v33.json` |
| [Significant Change Notification](fedramp-significant-changes.md) | `<boundary>-fedramp-scn-<uuid>-CR26.v33.json` |

`<boundary>` is the boundary's slug (its UUID when it has none). A document written now carries the release in force. An issued Ongoing Certification Report carries the release stored with it; one issued before SPARC stored releases has no release in its name. Each download's audit event records the same `rules_version`.

## Endpoints

| Method | Path | Description |
|---|---|---|
| GET | `/api/v1/authorization_boundaries/:id/fedramp/vulnerability_detail_report` | The Vulnerability Detail Report for a period |
| GET | `/api/v1/authorization_boundaries/:id/fedramp/accepted_vulnerability_info` | The Accepted Vulnerability Info for a period |
| GET | `/api/v1/authorization_boundaries/:id/fedramp/historical_ver_activity` | The Historical Vulnerability Activity: active and accepted vulnerabilities together, by default for the 12 months ending now |
| GET | `/api/v1/authorization_boundaries/:id/fedramp/certification_package_overview` | The Certification Package Overview. It takes no parameters |
| GET | `/api/v1/authorization_boundaries/:id/fedramp/security_decision_record` | The Security Decision Record. It takes no parameters |
| GET | `/api/v1/authorization_boundaries/:id/fedramp/progress_report` | The VDR/VER migration Progress Report (Mini-SDR): JSON, or FedRAMP's CSV with `?format=csv` |

The boundary may be named by id, slug or UUID. The three vulnerability reports are also listed in the boundary's [exchange index](exchange-index.md) once the boundary has a FedRAMP Certification Package Overview address. The overview is listed once the boundary records every field it requires.

## The overview address

Each vulnerability report names the overview's address (`certificationPackageOverviewUri`). It is one of:

- the boundary's `fedramp_package_overview_uri`, normally where the provider's trust center publishes the overview (FedRAMP requires a trust center, CDS-CSO-UTC);
- SPARC's own endpoint above, when the boundary sets `fedramp_overview_from_sparc`. The address is `SPARC_APP_URL` plus `/api/v1/authorization_boundaries/<boundary UUID>/fedramp/certification_package_overview`, so `SPARC_APP_URL` must be an `https://` address. Readers need a SPARC token, so this endpoint does not by itself meet FedRAMP's trust center rules (CDS-TRC).

The boundary's `fedramp_overview_address` gives the address in effect.

## Authentication and authorization

A valid Bearer token whose user holds `evidence.read` on the boundary (or across the instance), or an instance administrator.

Each download is recorded in the audit log as `fedramp_vulnerability_detail_report_exported`, `fedramp_accepted_vulnerability_info_exported` or `fedramp_historical_ver_activity_exported`, with who downloaded it, the period (or, for the historical activity, its `generatedAt`) and how many vulnerabilities it listed. The overview is recorded as `fedramp_certification_package_overview_exported`, with how many contacts it listed; the SDR as `fedramp_security_decision_record_exported`, with its version, how many rules it carries, how many gaps remain and how many answers are to review (`to_review`); the Progress Report as `fedramp_vdr_progress_report_exported`, with its `format`, how many rules it answers (`responses`) and how many answers are to review. Every download's event also records its `rules_version`.

## The VDR/VER migration Progress Report (Mini-SDR)

FedRAMP requires a provider not yet fully migrated to its VDR/VER rules to file a Progress Report (NTC-0017). Its Mini-SDR is one response for each of the 37 VDR/VER rules, in JSON or in FedRAMP's 22-column CSV (one row per rule, the metadata on every row, in the column order of FedRAMP's CSV Schema).

| Field | Source |
|---|---|
| `metadata.schemaVersion` | `0.2.0`, the vendored format |
| `metadata.rulesVersion` | The FedRAMP rules release SPARC reads (`CR26.v33`); the format accepts `2026.11.02.01`, `CR26.v33` and `CR26.v34` |
| `metadata.providerName`, `offeringName`, `fedrampId` | The boundary's `fedramp_package`: `provider_name`, `service_name`, `package_id` |
| `metadata.framework`, `class` | The boundary's certification type and class. FedRAMP's report takes Rev5 Classes B, C and D and 20x Classes B and C |
| `metadata.asOfDate` | The day it is written (UTC) |
| `responses.<rule>.status` | The rule's [answer](fedramp-statements.md): `Implemented` is Fully Implemented, the others by name; Not Applicable when the answer's `progress_report.not_applicable` is set |
| `responses.<rule>.explanation` | The answer's `implementation` text |
| `responses.<rule>.correctiveActionPlan` | The answer's `progress_report` plan fields: `cap_status` and `cap_status_explanation`, then those the plan's status takes (Planned and In Progress: target date, explanation, confidence; Completed: completed date and explanation). A Not Applicable rule's plan is Not Applicable |
| `responses.<rule>.customerRisk`, `providerCompensation`, `agencyCompensation` | The answer's `progress_report`; required for a rule Partially or Not Implemented |

Each framework has one rule that applies only to it: VDR-TFR-MVF to Rev5 and VDR-TFR-MVX to 20x. The other framework's rule does not apply, and FedRAMP's format requires it to be Not Applicable. SPARC writes it so, explaining it in FedRAMP's own terms: "VDR-TFR-MVF applies only to Rev5 offerings (FedRAMP Consolidated Rules CR26.v33)."

**Nothing is defaulted.** While anything FedRAMP requires is missing, the endpoint answers `422` and `details` lists it, for example `36 VDR/VER rules not answered: VDR-CSO-DET, ...`:

- the certification profile, a class the report takes, the rules release, and the provider name, service name and FedRAMP ID;
- an unanswered rule, or one with no explanation;
- a rule Partially or Not Implemented without a corrective action plan, or without its customer risk and compensations;
- a plan without its status explanation, or without the fields its status needs;
- a plan whose status FedRAMP's format does not allow for the rule's status (a Fully Implemented rule's plan must be Completed; a rule FedRAMP makes mandatory cannot have a Not Applicable plan);
- Not Applicable on one of FedRAMP's 14 mandatory rules, or on the rule the profile makes mandatory.

The boundary's FedRAMP page lists the same gaps on its Progress Report card. The answers given under another FedRAMP rules release, or with none recorded, are counted in the `X-SPARC-Progress-To-Review` header; they never stop the report.

## Parameters

| Parameter | Description |
|---|---|
| `from` | Start of the report period: an ISO 8601 date-time, or a date (the start of that day, UTC). Default: 30 days before `to`; for the historical activity, 12 months before `to` |
| `to` | End of the report period: an ISO 8601 date-time, or a date (the end of that day, UTC). Default: now |
| `format` | Progress Report only: `json` (the default) or `csv`; any other value is `422` |

## What the reports contain

**A vulnerability** is a control whose scanner findings have ever failed. Its `providerTrackingId` is the control id, the one key that stays the same across scans. `detection.detectedAt` is its earliest failing result and `detection.detectionSource` that result's scanner.

**The period:** a report lists every vulnerability detected on or before `to` that was not resolved before `from`, so one active at any time in the period or resolved within it. Each is reported in its state at `to`.

**Accepted vulnerabilities** are listed in the Accepted Vulnerability Info and **not** in the Vulnerability Detail Report (VER-RPT-VDT: "UNLESS it is an accepted vulnerability"). A vulnerability that is not remediated and not a false positive is accepted when:

1. an approved disposition in force accepts the risk: its NIST risk prop is `accepted`, or it is a `waiver` or `operationalRequirement` (NIST response type `accept`). `acceptanceRationale` is the disposition's reason; or
2. it was not remediated within 192 days of its evaluation (VER-TFR-MAV). `acceptanceRationale` says so.

| Field | Source |
|---|---|
| `providerTrackingId` | The control id |
| `detection` | The earliest failing finding: when, and its scanner |
| `vulnerabilityDescription` | The newest finding's title and description; the control id and "(no description in the scan)" when the scan gave neither |
| `evaluationCompletedAt`, `isInternetReachable`, `isLikelyExploitable`, `currentRating`, `supplementaryRiskInformation` | The provider's FedRAMP evaluation |
| `painReductionEvents` | Each fall in the evaluation's N-rating, with when it was recorded |
| `projectedNextReduction` | The evaluation's planned next reduction; left out once resolved |
| `overdueStatus` | See below |
| `finalDisposition` | `False Positive` (an approved falsePositive), `Remediated` (the newest result passes or is not applicable), `Partially Mitigated` (an approved riskAdjustment, still detected); left out while still active |

`overdueStatus.isOverdue` is `false` once resolved, and for a vulnerability accepted by a disposition. It is `true` when 192 days have passed since evaluation (VER-TFR-MAV), or when a vulnerability has gone unevaluated for more than 14 days, the longest VER-TFR-EVU time frame. An unevaluated vulnerability more than 2 and up to 14 days old has no `overdueStatus`: it depends on the certification class, which SPARC does not record for a boundary.

**The historical activity** lists the same entries as the two reports for its period: `activeVulnerabilities` holds the Vulnerability Detail Report's, and `acceptedVulnerabilities` the Accepted Vulnerability Info's, each with its `acceptanceRationale`. FedRAMP's schema gives it no `reportPeriod`; it carries `generatedAt`, when the snapshot was built. Its default window, the 12 months ending now, spans the 192 days after which a vulnerability not remediated is accepted.

Fields SPARC does not know are left out, never sent empty or null. `potentialAgencyImpact` (a description of the impact) is not written: SPARC records the N-rating, not a description.

```json
{
  "$schema": "https://fedramp.gov/schemas/fedramp-vulnerability-detail-report-schema-2026-06-24.json",
  "certificationPackageOverviewUri": "https://provider.example/package/cpo.json",
  "reportPeriod": { "from": "2026-10-21T00:00:00Z", "to": "2026-11-20T00:00:00Z" },
  "vulnerabilities": [
    {
      "providerTrackingId": "CVE-2026-1234",
      "detection": { "detectedAt": "2026-11-02T09:14:00Z", "detectionSource": "trivy" },
      "vulnerabilityDescription": "openssl: heap overflow\n\nA crafted certificate overflows ...",
      "evaluationCompletedAt": "2026-11-04T15:00:00Z",
      "isInternetReachable": true,
      "isLikelyExploitable": false,
      "currentRating": 2,
      "painReductionEvents": [ { "reducedAt": "2026-11-10T12:00:00Z", "rating": 2 } ],
      "projectedNextReduction": { "estimatedAt": "2026-11-30T00:00:00Z", "targetRating": 0 },
      "overdueStatus": { "isOverdue": false }
    }
  ]
}
```

## Errors

| Status | When |
|---|---|
| `401` | No token, or an invalid one |
| `403` | No `evidence.read` on this boundary |
| `404` | No such boundary |
| `422` | For the Progress Report: anything it still needs (`details` lists it), or a `format` it does not write. For the others: FedRAMP is not enabled for the boundary (`fedramp_enabled`, #1390); the boundary has no FedRAMP Certification Package Overview address (or names SPARC's own endpoint while `SPARC_APP_URL` is not `https://`), or `from` / `to` is not an ISO 8601 date or date-time, or `from` is not before `to`. For the overview: the boundary does not yet record a field it requires, or a Security or Sales contact; the error lists what is missing |
| `502` | SPARC built a report that fails FedRAMP's schema or its completeness check. It is not returned; the body is `{ "error": "SPARC produced an invalid report", "details": [...] }`. This is a defect in SPARC, not in the request |

## NIST SP 800-53

PL-2 (the overview's system description), RA-5 (vulnerability monitoring), CA-7 (continuous monitoring), CA-5 (accepted vulnerabilities), SI-2 (flaw remediation status), AC-3 / AC-6 (boundary-scoped permission), AU-12 (each download audited).
