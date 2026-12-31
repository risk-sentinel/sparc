# User Guide: System Security Plans (SSP)

A **System Security Plan** documents how your system implements each control in
its baseline. In SPARC an SSP is the OSCAL `system-security-plan` document: you
create it from a baseline, enrich it with system metadata, record an
implementation status and narrative for every control, and export it as OSCAL.
This guide walks the full lifecycle.

**Who this is for:** ISSOs, control authors, and system owners. Working with SSPs
requires authentication and a role with SSP permissions — see [RBAC](RBAC).

---


> **A boundary is required.** From v1.16.0 this document type must belong to an
> authorization boundary, chosen when you create it. One created before that rule
> without a boundary is visible to Instance Admins only until it is attached —
> see [Authorization Boundaries](User-Guide-Authorization-Boundaries) for how.

## Before you start

- **Access:** signed in, with a role that permits creating/editing SSPs.
- **Prerequisites:** a **baseline** (profile) to build from — see
  [Control Catalogs & Baselines](User-Guide-Control-Catalogs-and-Baselines).
  Optionally a **Component Definition (CDEF)** to seed component narratives.
- **Where to find it:** the **SSPs** tab (`/ssp_documents`). Inside a
  boundary, the boundary's **SSP** tab shows only that boundary's plan.

---

![A System Security Plan detail view showing system characteristics, control implementations, and status](images/ssp_show.png)

*A System Security Plan (SSP) detail view.*

## At a glance

```mermaid
stateDiagram-v2
    accTitle: System security plan lifecycle
    accDescr: An SSP starts as a draft, from the wizard, an upload or an import. It is enriched with system characteristics, components and users, in progress while you set a status and narrative per control, complete when every control is addressed, and then exported as OSCAL or JSON.
    [*] --> Draft: Wizard / Upload / Import
    Draft --> Enriched: Add system characteristics, components, users
    Enriched --> InProgress: Set status + narrative per control
    InProgress --> Complete: All controls addressed
    Complete --> Exported: Export OSCAL / JSON
    Exported --> [*]
```

---

## Primary use cases

- **Author a new SSP** from a baseline and document control implementations.
- **Import an existing OSCAL SSP** and continue editing it in SPARC.
- **Enrich an SSP** with the OSCAL-required system metadata (characteristics,
  components, users) needed for a valid export.
- **Produce a submission-ready OSCAL SSP** for the authorization package.

The SSP is the `system-security-plan` in the OSCAL implementation layer; it feeds
the assessment layer (SAP/SAR) and the ATO package.

---

## How to create an SSP with the wizard

1. Open the **SSPs** tab (`/ssp_documents`).
2. Click **Create New SSP** to open the wizard (`/ssp_documents/wizard`).
3. **Select a baseline/profile** — this determines the control set. Only
   **published** baselines are listed: the SSP's statement parts come from the
   resolved catalog publishing produces.
4. **Select a CDEF** (optional) — to seed component-provided implementations.
5. Enter **system details**: name, version, description, and choose the
   **Authorization Boundary** the SSP belongs to (required).
6. Submit. SPARC generates the SSP with one control entry per baseline control,
   and a row for each of its statement parts to answer, exactly as **Create from
   profile** does.

## How to import or upload an existing SSP

- From the SSP list, use **Upload File** to submit an existing document.
  **Create → SSP** in the header (or **+ New** beside SSPs on the Overview) opens
  the same upload page. Inside a boundary, the menu reads **Create in** *(the
  boundary's name)* and the upload form has that boundary already chosen. The
  page also links to the wizard (**or Create from Wizard**) and to **Create from
  Published Profile**.
- Uploaded files are parsed asynchronously — the detail page shows a **processing
  spinner** and refreshes every few seconds until it reaches **completed** (or
  shows a **failure banner** if parsing fails).
- The **Source** badge on the list marks how each SSP was created: **Wizard**,
  **OSCAL Import**, or **File Upload**.

## How to enrich an SSP

Enrichment adds the OSCAL metadata an SSP needs beyond control narratives.

1. On the SSP list or detail page, click **Enrich** (`/ssp_documents/:id/enrich`).
   The detail page shows an **"Enrich SSP"** prompt when a document is still
   **Basic** rather than **Enriched**.
2. Complete the form:
   - **System characteristics** — description, sensitivity level, system status,
     authorization boundary.
   - **Components** — title, type, description for each system component.
   - **System users** — title and description.
   - **Information types.** For each type, its SP 800-60 **provisional**
     confidentiality, integrity and availability impact, and, where the system
     owner adjusts one, the **adjusted** impact and the reason. The adjusted
     value is the one in force. The boundary's categorization is the highest
     impact in force across all types and objectives (FIPS-199).

   The C/I/A objectives, baseline, short name, date authorized and
   authorization boundary description entered here also appear on the SSP's
   boundary, and an edit made on the boundary appears here. A published SSP
   keeps the values it was published with.

   **+ Add** adds a row; **Remove row** takes off a row you added and haven't
   saved yet.
3. Click **Save Enrichment Data**. You stay on the Enrich page, where you
   were, with **SSP enrichment data saved.** above the form. The detail page
   now shows the **System Characteristics**, **Components**, and **Users**
   cards, and the OSCAL badge flips to **Enriched**.

If anything can't be saved, nothing is saved. The page doesn't reload:
- what you typed stays;
- the message above the form names each row and field, for example
  "Component 3: Title can't be blank";
- each of those fields is outlined in red with its message under it;
- a section holding one opens, and stays open until you fix the field or
  remove the row;
- sections you had open stay open.

### Declaring the roles an SSP uses

Every role an OSCAL document names, whether for a system user or as the
responsible role on a statement, has to be **declared** in the document first.
A reference to an undeclared role still passes schema validation, but a tool
reading the document can't resolve it.

You don't type role identifiers. The enrich page's **Import from canonical
sources** panel has a **Declared roles** section:

1. Expand **Declared roles**. It lists each role the SSP declares, with its
   OSCAL id. A new SSP declares four by default: Prepared By, System Owner,
   Authorizing Official and Information System Security Officer.
2. Pick a role from **Declare a boundary role** and click **Declare role**.

The list offers your authorization boundary's membership roles — the same
roles you assign on the boundary's personnel roster, including any your
administrator added through `SPARC_AUTH_BOUNDARY_ROLES`. Each becomes an OSCAL
role in one of two ways:

- **NIST defines an equivalent** → the role is declared with NIST's id, so any
  OSCAL tool recognises it. *ISSO* becomes `information-system-security-officer`.
- **NIST doesn't** → the role is declared **organization-defined** and marked
  with your deployment's namespace. The list flags these as
  *(organization-defined)* before you pick one.

Roles that grant a level of access rather than a responsibility (*View Only*,
*Project Member*) aren't offered, because naming one as responsible for a
control makes a claim an assessor can't evaluate. Roles already declared aren't
offered again.

**Add boundary member(s) as system users** declares roles for you: each
imported person's boundary role is resolved the same way and declared before
the user references it. Access-only roles are included here, because a viewer
is still a system user.

Pipelines can do the same thing through the API — see
[SSP Roles](https://github.com/risk-sentinel/sparc/blob/main/docs/api/endpoints/ssp-roles.md).

## How to document control implementations

The SSP detail page (`/ssp_documents/:id`) is where the real work happens.

1. Use the **compliance heatmap** or **status chips** to jump to the controls
   you need — chips filter the control cards by status. Controls are listed in
   **NIST catalog order** — family, then base number, then enhancement (AC-1,
   AC-2, AC-2(1), AC-3 … AC-17, AC-18).
2. Expand a **control card** to see its stated requirement, catalog guidance, and
   any inherited/provider statements.
   - **What This Baseline Requires** shows the control language with the
     linked baseline's organization-defined values already substituted, plus
     that baseline's parameters, priority, guidance and related controls. It is
     **read-only here** — an SSP consumes the baseline, it does not define it.
     To change a value, tailor it on the baseline itself (see
     [Control Catalogs and Baselines](User-Guide-Control-Catalogs-and-Baselines#how-to-tailor-a-baselines-parameters)).
     It also lists the control's **implementation statements** — the lettered
     sub-parts (`ac-1a`, `ac-1a.1`, …) — with the same values substituted.

     ![The read-only What This Baseline Requires panel on an SSP control card, showing the resolved control statement, parameters, guidance and implementation statements](images/ssp-baseline-requires.png)
3. The **Implementation Statements** table under the control language is the
   read view of every item's answer: its status, origination, responsible roles
   and expected completion, and under each item the **SP 800-53A objectives**
   that test it (with the assessor's latest determination once an assessment
   exists).
4. Click **Edit** on the card. **Responses** opens with one block for every item
   the baseline requires a response from, nested as the catalog nests them. An
   item takes a response when nothing sits below it, at any depth: AC-2 has 18
   (a, b, c, d.1–d.3, e, f, g, h.1–h.3, i.1–i.3, j, k, l). A lead-in such as
   AC-2 d. ("Specify:") takes no input; it is a heading showing the state of the
   items under it. Each item sets everything about itself:
   - **The answer**, how this system meets the item.
   - **Implementation status**, OSCAL's five: **Implemented**, **Partial**,
     **Planned**, **Alternative** (a different implementation is in place) or
     **Not applicable**. A new SSP starts with none: choose one when you answer
     the item. An assessment generated from this SSP records each **Planned** or
     **Partial** item as a known finding.
   - **Control origination**, OSCAL's five: **Organization**,
     **System-specific**, **Customer-configured**, **Customer-provided**,
     **Inherited**. Inherited alone is fully inherited; Inherited with another is
     partly inherited (NIST's hybrid). An item linked to a leveraged
     authorization takes its origination from the link.
   - **Responsible roles**, picked from the roles the SSP declares.
   - **Expected completion**, for an item that is not in place yet (exported in
     the item's remarks).
   - **Remarks**.

   Enhancements are answered the same way: each is its own control with its own
   items. The control itself has no status of its own: its card shows what its
   items add up to ("12 of 18 implemented · 2 planned · hybrid"). An SSP written
   before items were answered individually keeps its control-level narrative,
   shown and exported.
5. **Save Changes** stores every item you changed, and the control's notes, in
   one save (an item you leave as it was changes nothing). The **compliance
   percentage** at the top (implemented items over the items that take a
   response) updates as you go, and so does **Responses answered** beside it (see
   [How much is left to write](#how-much-is-left-to-write)).

**Upgrading to v1.17.5:** an SSP that recorded status, control type,
responsible entities or expected completion once per control has each value
copied onto every item that takes a response, in OSCAL's terms: Implemented →
Implemented, Deferred → Planned, Will Not Implement → Alternative, Not
Applicable → Not applicable; System Specific → System-specific, Inherited from
provider → Inherited. What does not map (a hybrid, whose inherited share is per
item; a responsible entity that is not a declared role; a date that is not one;
the retired control application and coverage level) is added to the control's
**notes**, so nothing is lost. An item's own answer is never overwritten.

### How much is left to write

**Responses answered** at the top of an SSP counts what the plan still needs
written, in responses rather than controls. It reads "*answered* of *required*",
with the inherited, hybrid and owed counts beneath. Each control card shows the
same count for that control ("4/6 answered"), and every row in its Statements table
says where that response stands.

- **What counts as a response.** One per statement part with no parts below it
  (AC-1 has six: `a.1.(a)`, `a.1.(b)`, `a.2`, `b`, `c.1`, `c.2`), and one for an
  enhancement or control that has no parts. The count comes from the SSP's own
  **baseline**: the controls its profile selects, as the profile tailors them.
  An agency's tailored baseline, a FedRAMP baseline and a NIST baseline each
  count what they select. A part with no row yet counts as owed; it does not
  drop out of the total.
- **Inherited.** A response a leveraged system provides in full. It counts as
  answered.
- **Hybrid.** NIST's term for a control part the leveraged system provides in
  part, handing the rest back. The provider's part is shown read-only above the
  row's box; the box is for this system's part. It is owed until you write it.
- **Customer responsibility.** A part the leveraged system hands back entirely.
  It is owed until you write it.
- **Implemented.** This system's own text, written here or filled in from a CDEF.
- **Text from a CDEF** counts as implemented, and the row says so until someone
  confirms it describes this system. Click **Mark reviewed** to keep it as it
  is, or edit it to make it your own. A CDEF refresh that changes the text
  clears the mark.
- **Text written above its parts** (on `ac-1_smt` when AC-1 has lettered parts)
  answers none of them, and the row says so. Move each part's text into its row.
- A control the baseline does not select shows **Not in baseline** and is not
  counted.

The compliance percentage rates the same items by their implementation status
(implemented over everything not marked not applicable); the two figures answer
different questions: whether an item is answered, and what the answer says.

### Answering a control statement by statement

NIST divides most controls into lettered **statements** — `ac-1a`, `ac-1a.1`,
`ac-1b` and so on — and an assessor is expected to see how the system satisfies
**each one**, not the control as a whole. AC-1 alone has nine.

The **Statements** table on a control card lists them individually, indented to
show nesting. **Each row shows the requirement it answers**, with the
baseline's organization-defined values filled in, beside its own response,
status, origination and responsible roles. You answer them in the card's
**Edit** form (see above). Write against the statement you are answering rather
than describing the whole control in one box, and the export will say exactly
which requirement each response covers. Each **enhancement** (AC-2(1), …) is a
control card of its own, with its own items.

A few things worth knowing:

- **Parameter values are substituted per statement.** If `ac-1a.1` carries
  `{{ insert: param, ac-01_odp.03 }}`, the value appears in that statement's
  text — not in a single block of prose for the whole control.
- **Some controls have no statements.** About thirty base controls in Rev 5.2.0
  carry only guidance, and those show no Statements table. That is the catalog's
  shape, not a missing row.
- **Existing plans were filled in automatically.** A plan written before this
  gained one row per statement, and anything already written was kept — no
  response was replaced or discarded.
- **The export follows.** The OSCAL `system-security-plan` emits one
  `statement` per addressable part under each `implemented-requirement`. Your
  response is that statement's **by-component description** for this system,
  which is where OSCAL tools look for an implementation; the item's status is
  that by-component's `implementation-status`, its origination one
  `control-origination` prop per value on the statement, and its expected
  completion a line in the statement's remarks.

### Where an SSP is edited

Everything in an SSP is edited from its own page, or through the API:

- **A control's Edit form**: each item's response, status, origination, roles,
  expected completion and remarks, and the control's notes, in one Save
  ([above](#how-to-document-control-implementations)).
- **Add Reference** on a control: back-matter references.
- **Edit** on the SSP header: the document's details, such as its name and
  description.
- **Enrich**: system characteristics; components, users and information types;
  importing components from CDEFs; [declaring roles](#declaring-the-roles-an-ssp-uses);
  importing the boundary's users; importing back-matter references
  ([How to enrich an SSP](#how-to-enrich-an-ssp)).
- **Refresh Inherited**: pulls the current text from linked CDEFs into
  inherited items.
- **Change baseline**: moves the SSP to another published baseline
  ([below](#changing-the-baseline-an-ssp-is-based-on)).
- **API**: `PUT /api/v1/ssp_documents/:id/update_fields`, and the field-import
  preview and confirm endpoints ([API Reference](API-Reference)).

## Changing the baseline an SSP is based on

An SSP follows one baseline. To move it to another, open the SSP and choose
**Change baseline** (shown while the SSP is not published), then pick a
published baseline and **Show what changes**. Nothing changes until you confirm.
The page lists:

- **Added** — controls the new baseline selects that the SSP does not have yet.
  They are created with every item ready to answer.
- **In both** — controls both baselines select. They are left exactly as they
  are, answers included.
- **Kept for their answers** — controls the new baseline does not select that
  already hold an answer (a response, status, origination, roles, remarks, a
  date, or an inherited answer). They stay on the SSP, marked **Not in
  baseline**, and are left out of the OSCAL export.
- **Removed** — controls the new baseline does not select that hold no answer.

Confirm with **Change baseline to "…"**. The SSP page then says what was done,
and the change is recorded in the audit log. A **published** SSP's baseline is
fixed: create a copy to change it. The API does the same through
`GET` / `POST /api/v1/ssp_documents/:id/change_baseline`.

## Bringing an SSP up to its baseline

An SSP can hold fewer controls than its baseline selects. For example, an
imported SSP with 41 controls on a baseline that selects 370 shows
"0 of 370 responses answered" but lists only its 41 controls. While anything
is missing, the SSP page offers **Bring up to baseline** (not on a published
SSP). It shows, before anything changes:

- the controls the baseline selects that the SSP lacks, added with every item
  ready to answer;
- the items missing from controls the SSP already has, added.

Nothing that exists is changed or removed, answers included, and controls
outside the baseline are left alone. Confirm with **Add … controls and …
items**. The SSP page then says what was added, and the addition is recorded
in the audit log. Running it again adds nothing. The API does the same through
`GET` / `POST /api/v1/ssp_documents/:id/bring_up_to_baseline`.

Items come from the stored catalog behind the baseline. If a control's items
(a., b., c., …) still don't appear, that catalog holds no item breakdown for
the control; re-import the catalog with its parts.

## How to export an SSP

On the detail page use **Export OSCAL** (for the OSCAL `system-security-plan`)
or **Download JSON**. Export when the compliance score and control statuses
reflect the current state you want to submit.

What the OSCAL export says about the system as a whole:

- **Who is responsible.** The people on the boundary's personnel roster are
  named in their roles (`responsible-parties`): system owner, authorizing
  official, ISSO, and any roles your instance adds. View Only and Team Member
  are access levels, not responsibilities, so they are not listed. A person
  with an account carries the same identifier in every SSP, plus their OIDC
  identity, so another system can match them to a signed-in user. Keep the
  roster current before you export.
- **The sensitivity level.** If you have not recorded one, it is the highest of
  the SSP's confidentiality, integrity and availability objectives (FIPS-199).
- **A signature**, when your administrator has set up export signing
  ([Configuration](Configuration#oscal-export-signing)).

---

## Tips & best practices

- **Enrich early.** Several export validations depend on system characteristics,
  components, and users — filling them up front avoids a late scramble.
- Drive completion with the **status chips**: filter to *Not set* or *Planned*
  controls and work the list down until the compliance score is where you need it.
- Reuse **CDEFs** for common components (a managed database, a logging stack) so
  the same implementation narrative isn't retyped across systems.
- Watch the **colour of the compliance score**: green ≥ 80%, yellow ≥ 50%, red
  < 50% — a quick signal of how close the SSP is.

---

## How to record a product validation

A FedRAMP or FISMA package leans on validated cryptography, and "this module is
FIPS 140-2 validated, certificate #4282" is exactly the claim an assessor checks
and an AO relies on.

OSCAL models it as a **pair** of components — the product, and a separate
component of type `validation` carrying the certificate — because the
certificate is an assertion *about* the product, made by someone else. SPARC
follows that model:

1. Open **Enrich** on the SSP and add the **product** component (type
   `software`, `hardware`, and so on) if it is not already there. Save.
2. Add a second component with type **Validation**, titled for the certificate.
   Save.
3. Re-open **Enrich**. The validation component now shows a **Validation**
   block. Fill in:
   - **Validation type** — the scheme, e.g. `fips-140-2`
   - **Certificate reference** — the certificate number
   - **Authoritative record (URL)** — where the certificate can be verified
   - **Validates which component** — the product it is about
4. Save.

![The Validation block on an SSP component in the Enrich screen, with validation type, certificate reference, authoritative record URL and the component it validates](images/ssp-component-validation.png)

The validation fields appear only on a component already typed `validation`;
they mean nothing on any other type and are refused there rather than stored
somewhere no export looks. That is why the type is saved first.

On export, the validation component carries `validation-type` and
`validation-reference` props and a `validation-details` link to the
authoritative record, and the product carries a `validation` link back to it —
so a consumer can follow the claim in either direction.

Component definitions (CDEFs) support this only partly: a CDEF exports exactly
one component and cannot carry a pair. See
[Component Definitions](User-Guide-Component-Definitions).

---

## Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| SSP stuck on the processing spinner | Async parse still running, or it failed | Wait for auto-refresh; if a failure banner appears, check the file and re-upload |
| "Enrich SSP" banner won't go away | System metadata not saved | Complete and save the enrichment form |
| OSCAL export fails validation | Missing enrichment or required control fields | Enrich the SSP and fill the flagged control fields, then re-export |
| Compliance score seems stuck | Control edits not saved | Re-open the control card, set the status, and save |
| Can't edit control cards | View-only role | Request SSP write permission ([RBAC](RBAC)) |
| **What This Baseline Requires** shows no panel on a control | The SSP has no linked baseline, or its catalog carries no statement for that control | Link the SSP to its baseline, or check the control in the catalog |
| A control shows no **Statements** table | That control genuinely has no statements — roughly thirty Rev 5.2.0 base controls carry only guidance | Nothing to fix; answer the control on the card itself |
| Statements appear for some controls but not others in an older plan | The catalog was imported before SPARC stored the statement tree | Re-import the catalog, then re-open the SSP |
| A parameter value on the SSP looks wrong | It comes from the baseline, not the SSP | Change it on the baseline, then re-open the SSP |
| **Responses answered** doesn't move when a control's text is filled in | The text sits above the parts that need it (the row says "Written above its parts") | Move each part's text into its own row |
| A control card shows **Not in baseline** | The SSP's profile does not select that control | Nothing is owed for it; change the baseline if it should be |
| **Baseline not set** — the SSP imports a profile SPARC cannot find, and it can't be edited | The profile named in the file isn't loaded, or is named differently | Choose the right profile in the banner's **Profile** list and click **Set baseline**. This works even if the SSP has other problems; the confirmation lists anything still outstanding |
| **No boundary linked** on an SSP | The SSP was uploaded without a boundary, or before a boundary was required | Pick the boundary in the banner's **Link to a boundary** list and click **Link boundary**. A boundary already linked to a different SSP says so in the list — check that one first |
| The boundary page warns that several SSPs point at it | More than one SSP is linked to the same boundary, but a boundary has one SSP | Open each SSP listed in the warning and keep the right one linked |


An SSP with no boundary shows the **Link to a boundary** control in its banner:

![The No boundary linked banner with its Link to a boundary control](images/ssp-repair-banner.png)

---

## Finding what you need

The system security plans list opens as **cards**, with a **☰ List** toggle if you prefer a
table. Your choice is remembered for this screen.

See [Browsing a list of documents](User-Guide-Getting-Oriented#browsing-a-list-of-documents) for how cards, lists, search and filters work — they behave the same on every list screen.

---

## Related guides

- [User Guides index](User-Guides)
- [Control Catalogs & Baselines](User-Guide-Control-Catalogs-and-Baselines) —
  source of the SSP's control set.
- [Component Definitions (CDEF)](User-Guide-Component-Definitions)
- [Security Assessment Plan (SAP)](User-Guide-Assessment-Plans) — the next step.
- [Screens & UI](Screens) — exhaustive element-level reference.
