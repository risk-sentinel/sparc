# User Guide: Component Definitions (CDEF)

A **Component Definition** describes a reusable system component — a managed
database, a logging pipeline, a hardened OS image — and the controls it
satisfies. In OSCAL terms it is the `component-definition` document. CDEFs let
you write a component's control implementation once and reuse it across many
SSPs. This guide covers creating CDEFs, applying converters in bulk, and
exporting.

**Who this is for:** platform and compliance engineers who maintain reusable
component control sets. Working with CDEFs requires authentication and a role
with CDEF permissions — see [RBAC](RBAC).

---

## Before you start

- **Access:** signed in, with `cdef.write`.
  - **Held on a boundary** (out of the box: System Owner / ISO, ISSM, ISSO,
    Cloud Service Provider, Common Control Provider and the other boundary
    roles that write documents), it creates CDEFs **for that boundary** and
    edits the CDEFs scoped to it. Choose the boundary when you create one; if
    you write for only one boundary, it is chosen for you, and a copy you make
    lands there too. A CDEF scoped to another boundary, an organization-wide or
    instance-wide CDEF, and one with no scope are read-only to you, and you
    cannot widen a CDEF's scope.
  - **Held across the instance** (the **Policy Manager** role, and the instance
    administrator), it creates and edits every CDEF at every tier.
  - Making a CDEF **organization-wide** uses your organization, so you must
    belong to one. Making it **instance-wide** (every organization on the
    instance) needs a Policy Manager or the instance administrator. Anyone else
    asks a Policy Manager to share theirs.
  - Attaching a CDEF to an environment from a boundary's own form uses it; it
    does not make it that boundary's to edit.
- **Prerequisites:** none to start; a **converter** is needed only if you plan to
  bulk-apply rule → control mappings (see
  [Converters & Imports](User-Guide-Converters-and-Imports)).
- **Where to find it:** the **CDEFs** tab, or **Library → Component
  Definitions** in the header (`/cdef_documents`). Inside a boundary, the
  boundary's **CDEFs** tab lists the CDEFs for that boundary.

---

![A Component Definition detail view showing the component, its implemented controls, and control statements](images/cdef_show.png)

*A Component Definition (CDEF) detail view.*

## At a glance

```mermaid
flowchart LR
    accTitle: Component definition flow
    accDescr: You create a CDEF and fill its controls by family, or a converter applies controls in bulk. The controls can be attached to an SSP or seed one, and exported as OSCAL or JSON.
    NEW[Create CDEF] --> CTRL[Controls by family]
    CV[Converter] -. bulk apply .-> CTRL
    CTRL --> SSP[Attach to / seed an SSP]
    CTRL --> EXP[Export OSCAL / JSON]
```

---

## Primary use cases

- **Define a reusable component** and the controls it provides, once.
- **Bulk-apply a converter** to populate a component's controls from scanner /
  benchmark mappings.
- **Feed SSPs** — attach a CDEF during SSP creation so its component
  implementations seed the plan.

The CDEF is the OSCAL `component-definition`; SSPs consume it (see
[System Security Plans](User-Guide-System-Security-Plans)).

---

## How to create a component definition

There are three ways in, on the **Create New** page (`/cdef_documents/new`):
**Upload files** someone else authored, **Author from scratch**, or generate one
**From a published profile**. Each is a separate choice with its own form: pick
one of the three cards at the top of the page and only that form shows. Nothing
you enter in one carries over to another. Each choice has its own link
(`/cdef_documents/new#upload`, `#author`, `#profile`) to send someone straight
to it. On the Component Definitions list, **Create New** opens this page and
**Upload File** opens the upload on its own: drop the files, set where the CDEF
may be used, and upload. **Create → CDEF** in the header, and **+ New** beside
CDEFs on the Overview, open the same **Create New** page.

### Author one from scratch

1. Open the **CDEFs** tab (`/cdef_documents`) and click **Create New** — or
   choose **Create → CDEF** in the header.
2. Choose **Author from scratch**.
3. Fill in what the component *is*:
   - **Document name** — what it is called inside SPARC.
   - **Component type** — what kind of thing it is: service, hardware, policy,
     process-procedure, and so on. OSCAL constrains this list. Leave it blank and
     the export falls back to `software`.
     - **`validation` is only partly supported here.** OSCAL models a
       third-party product validation — "this module is FIPS 140-2 validated,
       certificate #4282" — as a *pair* of components: the product, and a
       separate `validation` component carrying the certificate, joined by a
       link from one to the other. **A component definition exports exactly one
       component**, so it cannot carry that pair. A CDEF typed `validation` will
       carry any props and links it was imported with, but it cannot say which
       product it validates. Record validations on the
       [System Security Plan](User-Guide-System-Security-Plans#how-to-record-a-product-validation)
       instead, where a document holds many components.
   - **Component title** and **description** — what a reader of the exported
     OSCAL sees. Leave them blank to reuse the document's name and description.
   - **Control implementation source** — the catalog or profile whose controls
     this component implements. Worth setting: without it the export synthesises
     a placeholder that resolves to nothing.
   - **Control implementation description** — the narrative that accompanies the
     implemented requirements.
4. Save. You now have a component definition with no controls yet — give it a
   control basis next, either from a published profile or by adding controls
   directly.

### Upload or generate

1. Click **Upload File** and drop a file in, or click **Create New**, choose
   **From a published profile** and pick a baseline.
2. The detail page (`/cdef_documents/:id`) shows the component's controls
   organized by family, with a **severity heatmap**. Within each family,
   controls are in **NIST catalog order** — base number then enhancement.

## How to edit a component definition

1. Open the component definition and click **Edit**.
2. Change any of the fields above and save.

The **Edit** button appears only where an edit is actually allowed. It is absent
on a **published** component definition and on one **imported from AWS Labs** —
both are read-only by design. To change either, use **Copy** to make an editable
clone; the clone records what it came from, so upstream refreshes never touch it.

## How to populate controls with a converter (bulk apply)

Instead of adding controls one by one, apply a converter to map source rules to
NIST controls in bulk.

1. Open the CDEF detail page.
2. Use the **bulk-apply** action and choose the converter whose mappings you want
   (e.g. an AWS Config or STIG-derived converter).
3. Apply. The converter's rule → control mappings populate the component's
   control set; review the results in the family/heatmap view.

Keep the converter fresh first — see
[Converters & Imports](User-Guide-Converters-and-Imports).

## How to use a CDEF under more than one baseline

A component definition describes a component (a managed database, a load
balancer, an OS build) and the controls it satisfies, so the same CDEF serves any
number of baselines. Its page shows **Used under:** with every baseline it
serves. **Add a baseline** links another; **Remove** stops using it under one.
You need `cdef.write`; a published CDEF can take another baseline too, since
adding one does not change the baselines it already serves.

- **Built from a baseline**, each control names that baseline as its source, so
  the CDEF's OSCAL export does not change when it is used under others.
- **Membership** ("controls not in this document's baseline") is checked against
  all its baselines together.
- **Bulk apply** asks which baseline to compare against when there is more than
  one.

Before v1.17.5 a CDEF belonged to one baseline, and reuse meant copying it.

## How to reuse a CDEF in an SSP

When creating an SSP with the wizard, select this CDEF at the **CDEF selector**
step. Its component implementations seed the new SSP so you don't re-author them.
See [System Security Plans](User-Guide-System-Security-Plans).

## How to copy or export a CDEF

On the detail page:

- **Copy** duplicates the document as a starting point for a variant component.
- **Export OSCAL** (validated / unvalidated) emits the `component-definition`.
- **Download JSON** gives the raw document.

---

## Tips & best practices

- Build a **library of small, focused CDEFs** (one per real component) rather
  than one giant catch-all — they compose better into SSPs.
- **Bulk-apply a converter** to bootstrap coverage, then refine the narratives by
  hand.
- **Copy** an existing CDEF when a new component is a close variant of one you've
  already documented.
- Keep CDEF versions in step with the components they describe so SSP authors
  know which revision they're pulling in.

---

## Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| Bulk-apply adds no controls | Converter has no entries, or wrong converter | Refresh/verify the converter, then re-apply |
| CDEF doesn't seed the SSP | Not selected at the wizard's CDEF step | Re-run the SSP wizard and pick the CDEF |
| OSCAL export fails validation | Missing required component metadata | Fill the flagged fields, then use the validated export |
| A `validation` CDEF cannot say what it validates | A component definition exports one component, and the OSCAL validation model needs a pair | Record the validation on the SSP ([how](User-Guide-System-Security-Plans#how-to-record-a-product-validation)) |
| Can't edit the CDEF | View-only role | Request CDEF write permission ([RBAC](RBAC)) |
| A copy shows "Could not duplicate …" | The copy was refused; the message names why | Fix what it names (often a name already in use) and copy again. Nothing is left half-copied |
| AWS Labs refresh shows nothing new | The status beside **Refresh from AWS Labs** says why: queued, never started, kept nothing for its OSCAL version, or failed | See [What the last refresh did](Configuration#what-the-last-refresh-did) |

---

## Finding what you need

The component definitions list opens as **cards**, with a **☰ List** toggle if you prefer a
table. Your choice is remembered for this screen.

The component-definition list filters by **cloud partition** (AWS Commercial,
GovCloud, China), by **capability** (MFA, Encryption at Rest, and similar), and
by whether a definition carries **automated checks** — the difference between a
definition that only documents a control and one that contributes to continuous
assessment.

Search here reaches further than the name: region IDs, control IDs, capabilities
and Config-rule check IDs all match, so `us-east-1` or `SC-28` finds definitions
their titles never would.

Each card names the services inside the definition rather than just counting
them — an upstream file is often a service *family* — and flags when the services
it contains are not available in the same regions, so a partition badge never
quietly overstates where something can be used.

See [Browsing a list of documents](User-Guide-Getting-Oriented#browsing-a-list-of-documents) for how cards, lists, search and filters work — they behave the same on every list screen.

---

## Related guides

- [User Guides index](User-Guides)
- [Converters & Imports](User-Guide-Converters-and-Imports)
- [System Security Plans (SSP)](User-Guide-System-Security-Plans) — consumes
  CDEFs.
- [Control Catalogs & Baselines](User-Guide-Control-Catalogs-and-Baselines)
- [Screens & UI](Screens) — exhaustive element-level reference.
