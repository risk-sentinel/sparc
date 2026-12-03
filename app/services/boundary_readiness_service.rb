# frozen_string_literal: true

# #940 — what does SPARC actually KNOW about this boundary?
#
# Read-only. Answers the question an onboarding team and their AO both have:
# how complete is this boundary's documentation, and what is still missing?
#
# WHAT THIS IS NOT
#
# The original spec described a scoring CLI with green/amber/red verdicts and a
# CI gate, organised into invented lifecycle phases. The owner redirected it
# (2026-09-12): what is wanted is a completeness report tied to the decisions a
# boundary actually makes when adopting OSCAL. So the sections here map 1:1 onto
# the wiki's "Adopting OSCAL" guide, not onto phases — a reader can move from a
# gap straight to the page that explains how to close it.
#
# FOUR STATES, AND THE FOURTH IS THE IMPORTANT ONE
#
#   :complete      SPARC holds what it needs
#   :partial       present but incomplete — the most actionable state
#   :absent        nothing recorded
#   :not_modelled  SPARC CANNOT ANSWER THIS. Not a failure of the boundary.
#
# `:not_modelled` exists because a completeness report that silently omits what
# it cannot see is worse than one that says so — it reads as "nothing to do"
# when the truth is "nobody can tell". Environments are the live example: the
# owner asked for "1 to n environments documented" and SPARC models environments
# nowhere, so the report says exactly that rather than scoring it.
#
# NIST 800-53: CA-2 (assessments), CA-5 (POA&M), PM-5 (system inventory).
class BoundaryReadinessService
  # `roles` (#1250) carries the personnel row's raw role keys for API callers;
  # `detail` is the sentence a person reads.
  Section = Struct.new(:key, :title, :status, :count, :detail, :guide_anchor, :roles, keyword_init: true)

  # #1250 — sections where "absent" is a legitimate answer, not a gap: a system
  # may inherit nothing. Shown as "None (optional)" and kept out of the red
  # "not started" count. One definition; the screen's badge reads it.
  OPTIONAL_SECTIONS = %i[leveraged].freeze

  STATES = %i[complete partial absent not_modelled].freeze

  def initialize(boundary)
    @boundary = boundary
    # #1412 — the SSP the boundary's screens describe: its editable SSP when it
    # has one, not whichever row `has_one` happens to return (a published SSP
    # and its editable copy share a boundary).
    @ssp = boundary.current_ssp_document
  end

  def report
    {
      boundary: { id: @boundary.id, uuid: @boundary.uuid, name: @boundary.name, slug: @boundary.slug },
      sections: sections.map { |s| s.to_h },
      summary: summary
    }
  end

  def sections
    [
      personnel,
      classification,
      profile,
      ssp_section,
      components,
      back_matter,
      leveraged,
      cdefs,
      evidence,
      scans,
      environments
    ]
  end

  private

  attr_reader :boundary, :ssp

  def summary
    optional_none, counted = sections.partition { |s| s.status == :absent && OPTIONAL_SECTIONS.include?(s.key) }
    counts = counted.group_by(&:status).transform_values(&:size)
    STATES.index_with { |state| counts.fetch(state, 0) }.merge(optional_none: optional_none.size)
  end

  # ── The adoption decisions, in the order the guide asks them ─────────────

  # "A boundary with no Authorizing Official is not one anyone can act on."
  #
  # #1250 — read BOTH ways people are granted access, as the roster, the
  # #1040 authorization gate and the list's Members column do. This read only
  # the legacy memberships, so a boundary staffed entirely by admin role
  # assignment passed the gate and listed its people, while this row (and the
  # API) said "No one is on the roster".
  def personnel
    count = boundary.people_count
    roles = boundary.staffed_roles.sort

    Section.new(
      key: :personnel, title: "Personnel and roles", count: count, roles: roles,
      status: count.zero? ? :absent : (REQUIRED_ROLES.all? { |r| roles.include?(r) } ? :complete : :partial),
      detail: count.zero? ? "No one is on the roster" : "#{count} on the roster: #{role_names(roles).join(', ')}",
      guide_anchor: "1-who-is-on-the-team-and-what-are-their-roles"
    )
  end

  # Display names for role keys ("authorizing_official" -> "Authorizing
  # Official"), from the role catalog where the key is a role, else titleized.
  def role_names(keys)
    names = Role.where(name: keys).pluck(:name, :display_name).to_h
    keys.map { |key| names[key].presence || key.to_s.titleize }
  end

  # FIPS-199, read from the BOUNDARY (#940 S3) — the categorization is of the
  # system, derived as the high water mark across its information types. It
  # selects the baseline, so it is the one section that gates the usefulness of
  # several others.
  def classification
    level = boundary.security_categorization
    types = boundary.information_types.count
    conflict = boundary.categorization_conflicts_with_information_types?
    # #1412 — the boundary and its SSP mirror each other; where they still
    # disagree (an import, or a published SSP the boundary has moved on from)
    # say so rather than picking one.
    ssp_differs = ssp && BoundarySspSync.differences(boundary, ssp).any? { |d| d.field.to_s.start_with?("security_objective_") }

    status = if level.blank? then :absent
    elsif conflict || ssp_differs || types.zero? then :partial
    else :complete
    end

    detail = classification_detail(level, types, conflict)
    detail = "#{detail}; the SSP records different objectives" if level.present? && ssp_differs

    Section.new(
      key: :classification, title: "Security categorization", count: types, status: status,
      detail: detail,
      guide_anchor: "3-what-is-the-classification"
    )
  end

  def classification_detail(level, types, conflict)
    return "No system categorization, and no information types to derive one from" if level.blank?

    # The stored value is `fips-199-moderate`; a person reads "Moderate". This
    # string is rendered verbatim on the boundary screen, so it must not leak
    # the storage vocabulary.
    base = "#{SspInformationType.impact_label(level)} (high water mark)"
    return "#{base}, but the recorded objectives CONTRADICT the information types" if conflict
    return "#{base}, recorded directly — no SP 800-60 information types justify it" if types.zero?

    "#{base} across #{types} information type(s)"
  end

  def profile
    doc = boundary.profile_document

    Section.new(
      key: :profile, title: "Profile / baseline", count: doc ? 1 : 0,
      status: doc ? :complete : :absent,
      detail: doc ? doc.name.to_s : "No baseline bound — controls are not yet determined",
      guide_anchor: "3-what-is-the-classification"
    )
  end

  def ssp_section
    Section.new(
      key: :ssp, title: "System Security Plan", count: ssp ? 1 : 0,
      status: ssp ? :complete : :absent,
      detail: ssp ? "#{ssp.name} (#{ssp.creation_method})" : "No SSP",
      guide_anchor: "5-do-you-already-have-an-ssp"
    )
  end

  # Typing everything `this-system` is the path of least resistance and costs
  # the ability to say what is inherited, shared or operated — so a single
  # undifferentiated component is reported as PARTIAL, not complete.
  def components
    return absent_without_ssp(:components, COMPONENTS_TITLE, COMPONENTS_GUIDE_ANCHOR) if ssp.nil?

    all = ssp.ssp_components
    count = all.count
    typed = all.distinct.pluck(:component_type).compact
    with_protocols = all.reject { |c| c.protocols_data.blank? }.size

    status = if count.zero? then :absent
    elsif typed == [ SspComponent::THIS_SYSTEM ] || with_protocols.zero? then :partial
    else :complete
    end

    Section.new(
      key: :components, title: COMPONENTS_TITLE, count: count, status: status,
      detail: count.zero? ? "No components recorded" :
              "#{count} component(s); types: #{typed.join(', ')}; #{with_protocols} with ports/protocols",
      guide_anchor: COMPONENTS_GUIDE_ANCHOR
    )
  end

  # Register before you resolve — a profile resolving over dangling references
  # exports something that cites documents nobody registered.
  #
  # #1249 — read through the association the boundary page writes to, so the
  # row can turn Complete from the screen.
  def back_matter
    count = boundary.back_matter_resources.count

    Section.new(
      key: :back_matter, title: "Back-matter documents", count: count,
      status: count.zero? ? :absent : :complete,
      detail: count.zero? ? "No boundary documents registered (diagrams, inventory, PPSM, CRM)" :
                            "#{count} resource(s) registered",
      guide_anchor: "4-which-documents-become-back-matter"
    )
  end

  def leveraged
    count = boundary.leveraged_relationships.count

    Section.new(
      key: :leveraged, title: "Leveraged authorizations", count: count,
      status: count.zero? ? :absent : :complete,
      detail: count.zero? ? "Nothing recorded as leveraged — every control reads as system-specific" :
                            "#{count} leveraged relationship(s)",
      guide_anchor: "6-what-are-you-leveraging"
    )
  end

  # #1412 — CDEFs reach a boundary two ways: bound to its SSP, or through its
  # sub-boundaries. Counted once each.
  def cdefs
    ids = boundary.cdef_documents.ids
    ids |= ssp.cdef_documents.ids if ssp
    count = ids.size

    Section.new(
      key: :cdefs, title: "Component definitions", count: count,
      status: count.zero? ? :absent : :complete,
      detail: count.zero? ? "No CDEFs bound" : "#{count} CDEF(s) bound",
      guide_anchor: "6-what-are-you-leveraging"
    )
  end

  # No `partial` state here, deliberately. The first version had one for
  # "evidence exists but links to no control" — that state CANNOT OCCUR: Evidence
  # validates "Link at least one control — evidence that supports no control
  # cannot be assessed and appears under nothing." The invariant is enforced at
  # the model, so reporting on it would be dead code pretending to be a check.
  def evidence
    count = boundary.evidences.count
    linked = EvidenceControlLink.where(evidence_id: boundary.evidences.select(:id))
                                .select(:evidence_id).distinct.count

    Section.new(
      key: :evidence, title: "Evidence", count: count,
      status: count.zero? ? :absent : :complete,
      detail: count.zero? ? "No evidence uploaded" : "#{count} item(s), #{linked} linked to controls",
      guide_anchor: "9-how-will-you-provide-evidence"
    )
  end

  def scans
    count = boundary.scan_runs.count
    latest = boundary.scan_runs.maximum(:ingested_at)

    Section.new(
      key: :scans, title: "Scan results (HDF)", count: count,
      status: count.zero? ? :absent : :complete,
      detail: count.zero? ? "No scan results ingested" :
                            "#{count} run(s); most recent #{latest&.to_date}",
      guide_anchor: "9-how-will-you-provide-evidence"
    )
  end

  # Environments ARE modelled — on `Boundary`, the sub-boundary of an
  # authorization boundary, which carries an `environment` column. I first
  # reported this as `not_modelled` after grepping AuthorizationBoundary,
  # SspDocument, SspComponent and CdefDocument and never checking `Boundary`,
  # which is exactly where it lives.
  #
  # The owner's rule: 1..n environments before it is green. A boundary with no
  # sub-boundary has not said where it runs; one whose sub-boundaries carry no
  # environment has named the pieces without saying which environment each is.
  def environments
    all = boundary.boundaries
    count = all.count
    named = all.filter_map { |sub| sub.environment.presence }.uniq

    # No `partial` branch: `Boundary` validates `environment` as present, so a
    # sub-boundary that names no environment cannot exist. A check for it would
    # be dead code — the second time this report tried to report on a state the
    # model already makes impossible (evidence links were the first).
    Section.new(
      key: :environments, title: "Environments", count: count,
      status: count.zero? ? :absent : :complete,
      detail: count.zero? ? "No environments recorded — the boundary does not say where it runs" :
                            "#{count} recorded: #{named.sort.join(', ')}",
      guide_anchor: COMPONENTS_GUIDE_ANCHOR
    )
  end

  REQUIRED_ROLES = %w[system_owner isso authorizing_official].freeze

  # Named once. The first version titled this section "Components" when there was
  # no SSP and "Components, ports and protocols" otherwise — a heading that
  # changes with the data is one a reader cannot search for, and its own spec
  # caught it.
  COMPONENTS_TITLE = "Components, ports and protocols"
  COMPONENTS_GUIDE_ANCHOR = "2-what-makes-up-the-boundary"

  def absent_without_ssp(key, title, anchor)
    Section.new(key: key, title: title, count: 0, status: :absent,
                detail: "No SSP, so nothing is recorded", guide_anchor: anchor)
  end
end
