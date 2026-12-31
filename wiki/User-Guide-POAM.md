# User Guide: Plan of Action & Milestones (POA&M)

A **POA&M** tracks known weaknesses and how they will be fixed. In OSCAL it is
the `plan-of-action-and-milestones` document, and SPARC models its full set of
child entities — items, risks, remediations (with milestones), observations,
findings, and local components. This guide covers creating a POA&M, managing its
entities, publishing it, and viewing inherited POA&Ms from a leveraged system.

**Who this is for:** ISSOs and remediation owners tracking open findings to
closure. Working with POA&Ms requires authentication and a role with POA&M
permissions — see [RBAC](RBAC).

---


> **A boundary is required.** From v1.16.0 this document type must belong to an
> authorization boundary, chosen when you create it. One created before that rule
> without a boundary is visible to Instance Admins only until it is attached —
> see [Authorization Boundaries](User-Guide-Authorization-Boundaries) for how.

## Before you start

- **Access:** signed in, with a role that permits creating/editing POA&Ms.
- **Prerequisites:** typically a **SAR** whose findings you are tracking — see
  [Assessment Results](User-Guide-Assessment-Results).
- **Where to find it:** the **POA&Ms** tab (`/poam_documents`). Inside a
  boundary, its own **POA&Ms** tab lists only that boundary's POA&Ms.

---

![A Plan of Action and Milestones detail view showing POA&M items, milestones, and remediation status](images/poam_show.png)

*A Plan of Action & Milestones (POA&M) detail view.*

## At a glance

```mermaid
flowchart TD
    accTitle: What a POA&M holds
    accDescr: SAR findings feed a POA&M document, which holds items, risks, remediations with their milestones, observations, findings and local components, and is published and exported.
    SAR[SAR findings] --> POAM["POA&M document"]
    POAM --> ITEM[Items]
    POAM --> RISK[Risks]
    POAM --> REM[Remediations]
    REM --> MS[Milestones]
    POAM --> OBS[Observations]
    POAM --> FIND[Findings]
    POAM --> LC[Local components]
    POAM --> PUB[Publish + export]
```

---

## Primary use cases

- **Track open findings to closure** — one item per weakness, with a scheduled
  completion date and milestones.
- **Model OSCAL risk detail** — risks, remediations, observations, and findings
  as first-class entities.
- **Publish a POA&M** for the authorization package and export it as OSCAL.
- **View inherited POA&Ms** from a leveraged (underlying) system, read-only.

The POA&M is the OSCAL `plan-of-action-and-milestones`; it consumes SAR findings
and is bundled into the ATO package.

---

## How to create a POA&M

1. Choose **Create → POA&M** in the header. Inside a boundary the menu is
   headed **Create in** and the boundary's name, and the new POA&M has that
   boundary already chosen. You can also open the **POA&Ms** tab and click
   **Create New**, or **Upload File** to import an existing OSCAL POA&M.
2. Provide the document metadata.
3. Save. The detail page (`/poam_documents/:id`) shows items with a **risk
   distribution heatmap** and a section per child-entity type.

## How to add and manage entities

The POA&M detail page has a section for each entity type, each with a **New**
button that opens a nested form.

- **Item** (`.../poam_items/new`) — the core POA&M line: risk ID, finding source,
  status, impact level, remediation plan, scheduled completion date, milestones.
- **Risk** (`.../poam_risks/new`) — OSCAL `risk`: title, description, statement,
  status, deadline, and the **impact** and **likelihood** rating. Both are rated
  on the five-level scale NIST SP 800-30 and FedRAMP use — **Very Low, Low,
  Moderate, High, Very High** — and both are exported as OSCAL risk
  *characterization facets*, so a rating chosen here reaches the artifact.
  The risk also records the authorizing official's decision about it:
  **Blocks the ATO?** (*Not decided*, *Yes*, *No*), **Condition expires** (the
  date a conditional acceptance lapses) and **Reopen trigger** — when the
  decision must be revisited, written as `score` or `blockers`, a comparison and
  a number, for example `score<0.85` or `blockers>0`. All three are exported on
  the risk for dashboards such as sparc-horizon. The status list includes
  **Remediating**.
  Under **Threat IDs and Mitigating Factors** you record the threat the risk
  realises (the catalogue and the threat, both as full URIs, for example
  `https://attack.mitre.org` and `https://attack.mitre.org/techniques/T1078`)
  and anything already in place that reduces it. They work as on the SAR risk
  card; see [Assessment Results](User-Guide-Assessment-Results).

  ![A POA&M risk's Threat IDs and Mitigating Factors section, with one threat ID given as two URIs and one mitigating factor](images/poam-risk-collections.png)

  ![The risk's decision fields: Blocks the ATO?, Condition expires and Reopen trigger](images/poam-risk-decision-fields.png)
- **Remediation** (`.../poam_remediations/new`) — OSCAL `response`: lifecycle,
  title, description, remarks. **Milestones** are nested under a remediation
  (`.../poam_remediations/:id/poam_milestones/new`) with title, description, and
  target date.
- **Observation** (`.../poam_observations/new`) — title, description, methods,
  collected/expires timestamps.
- **Finding** (`.../poam_findings/new`) — title, description, target/objective
  status, and references to related observations and risks.
- **Local component** (`.../poam_local_components/new`) — a component referenced
  by the POA&M but not defined in a linked SSP (type, title, description,
  status).

Each entity has **New** and **Edit** forms. Below the items, the detail page has
a section for each kind of record (**Risks**, **Remediations**, **Observations**,
**Findings**, **Components**), headed with its count. Every record has a row
there with **Edit** and **Delete**, including a risk that no item links to yet.
Risks inside an item card also have an **Edit** link.

![The POA&M page's record sections: risks with Edit, Delete and Close, a closed risk with its badge, and remediations with Mark completed](images/poam-record-sections.png)

*The record sections below the items. One risk is closed, and one remediation is completed.*

### Resolving, not deleting

**Delete** is for a record that should never have existed. A risk or remediation
that was dealt with is **resolved**, and the POA&M keeps it. NIST SP 800-53 CA-5
and PM-4 have the POA&M document the remedial action taken, and deleting the
record erases that.

- **Close this risk…** asks how it was resolved. The note is required. The risk's
  status becomes **closed**, and an entry is added to its OSCAL *risk log* with
  the note, the time and the status change. The exported POA&M carries it.
  Closed risks stay listed, with a *closed* badge.
- **Reopen this risk…** reverses it, again with a note, and adds its own risk-log
  entry. The earlier entry is kept, so the log reads as the risk's history.
- **Mark completed** on a remediation sets its OSCAL lifecycle to **completed**.
- Observations, findings and components have no status in OSCAL, so they have
  Edit and Delete only. Their resolution is recorded on the risk they relate to.
- The other risk statuses (*Investigating*, *Remediating*, the deviations) are
  set on the risk's **Edit** form.

Deleting a risk also deletes its remediations and their milestones. The
confirmation says so and points you at **Close** instead. Every close, reopen,
completion and delete is in the audit log.

## How to filter and review

On the detail page, use the **risk status** and **impact level** filters and the
**Risk Status × Impact** heat map to focus on the items that matter. Items are
paginated.

The heat map always shows **all five impact tiers**, whether or not any risk sits
in one. An empty column reads as "no risks at this level", which is itself a
finding — before, a tier with no rows had no column at all, and "none at High"
was indistinguishable from "High isn't part of the scale". A tier with no risks
shows a dash.

## How to publish and export

- Use **Publish** (with a **publish-check** first) to mark the POA&M published.
- Export via **OSCAL** (validated / unvalidated), **JSON**, **YAML**, or **XML**
  from the detail page.

## How to view inherited (leveraged) POA&Ms

If your boundary leverages an underlying system, its POA&Ms appear read-only
under **Library → Leveraged POA&Ms** (`/leveraged_poam_documents`), or on the
boundary's own **Leveraged POA&Ms** tab, which lists only the POA&Ms of the
systems that boundary leverages. The index
lists inherited POA&Ms and the detail view shows their items without edit
controls — you don't own them, so you can see but not change them. Record the
leveraged relationship on your boundary first (see
[Authorization Boundaries](User-Guide-Authorization-Boundaries)).

---

## Tips & best practices

- Create **one item per weakness**, each traceable to the SAR finding it came
  from — clean traceability is what reviewers look for.
- Attach **milestones** with real target dates to every remediation; a POA&M item
  without milestones is hard to manage and hard to defend.
- Run the **publish-check** before publishing to catch incomplete items early.
- Use **local components** only for things not already modeled in a linked SSP,
  to avoid duplicate component definitions.

---

## Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| Publish blocked | Publish-check found incomplete items | Fix the flagged items, then publish |
| A milestone form isn't available | You're not under a remediation | Open the remediation first, then add its milestones |
| Leveraged POA&Ms are empty | No leveraged authorization recorded / populated | Record the leveraged authorization on the boundary, then **Resync** it |
| OSCAL export fails validation | Missing required item/risk fields | Fill the flagged fields, then use the validated export |
| Can't edit entities | View-only role | Request POA&M write permission ([RBAC](RBAC)) |
| A risk rated **Medium** now reads **Moderate** | The rating scale moved to the five NIST SP 800-30 / FedRAMP levels, and existing `medium` ratings were migrated | Nothing to do — the rating is unchanged, only its spelling |

---

## Finding what you need

The POA&Ms list opens as **cards**, with a **☰ List** toggle if you prefer a
table. Your choice is remembered for this screen.

POA&Ms filter by **status**, **OSCAL version**, **revision**, **authorization
boundary**, **added by** and a **created between** date range.

Leveraged POA&Ms — those owned by a system you inherit from — are listed on
their own screen (**Library → Leveraged POA&Ms**, or a boundary's **Leveraged
POA&Ms** tab) and are read-only, which the cards state plainly.

See [Browsing a list of documents](User-Guide-Getting-Oriented#browsing-a-list-of-documents) for how cards, lists, search and filters work — they behave the same on every list screen.

---

## Related guides

- [User Guides index](User-Guides)
- [Security Assessment Results (SAR)](User-Guide-Assessment-Results) — source of findings.
- [Authorization Boundaries](User-Guide-Authorization-Boundaries) — leveraged
  authorizations.
- [Evidence & Attestations](User-Guide-Evidence-and-Attestations)
- [Screens & UI](Screens) — exhaustive element-level reference.
