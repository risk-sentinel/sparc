class AuthorizationBoundary < ApplicationRecord
  include Sluggable
  include Searchable
  # #629 — block deletion when assessment/authorization documents are attached
  # (SSP/SAP/SAR/POA&M). Included before the `dependent:` associations so the
  # guard's before_destroy runs first and aborts before any nullify fires.
  include SafeDestroyable
  # #1390 — the FedRAMP Certification Package Overview's fields and address.
  include FedrampPackageOverview
  belongs_to :organization, optional: true
  belongs_to :profile_document, optional: true   # #395 P3: one baseline per system
  has_many :boundaries, dependent: :destroy
  has_many :authorization_boundary_memberships, dependent: :destroy
  has_many :user_roles, dependent: :destroy
  has_many :assigned_users, through: :user_roles, source: :user
  has_many :cdef_documents, through: :boundaries

  # #1244/#1245/#1247 — the permission that lets someone see a boundary at all.
  # AuthorizationBoundaryAccess guards show with it, and visible_to lists by it.
  READ_PERMISSION  = "authorization_boundaries.read"
  WRITE_PERMISSION = "authorization_boundaries.write"

  # #1249 — who may see and change a boundary's own back-matter, on both
  # surfaces (the boundary page and Api::V1::BoundaryBackMatterResourcesController),
  # each checked against that boundary.
  BACK_MATTER_READ_PERMISSIONS = [ READ_PERMISSION, "back_matter.read" ].freeze
  BACK_MATTER_WRITE_PERMISSION = "back_matter.write"

  # #1245/#1247 — the boundaries `user` may see, as ONE definition for every
  # surface that lists boundaries: the sidebar, the Enterprise menu, the
  # boundary list and its tiles, and the homepage counts. It answers exactly
  # what the show page's guard answers, so a listed boundary always opens and an
  # unlisted one never does:
  #
  #   * auth disabled, an administrator, or an instance-level read grant
  #     (Global Viewer): every boundary;
  #   * otherwise: the boundaries a role grants read on.
  #
  # Before this, the sidebar listed every boundary in the user's organizations
  # and the boundary list listed the whole instance, disclosing other systems'
  # names and statuses to people with no role on them.
  def self.visible_to(user)
    return all unless SparcConfig.any_auth_enabled?
    return none if user.nil?
    return all if user.has_permission?(READ_PERMISSION)

    where(id: user.boundary_ids_granting(READ_PERMISSION))
  end

  # #940 S3 — the information types that DETERMINE this boundary's FIPS-199
  # categorization. #1412: there is ONE copy of them, on the boundary's current
  # SSP (where OSCAL puts them). The boundary used to read a second link
  # (`ssp_information_types.authorization_boundary_id`) that no creation path
  # set, so every type added after the 2026-09-18 backfill was invisible here.
  def information_types
    current_ssp_document&.ssp_information_types || SspInformationType.none
  end

  # The SSP this boundary's screens describe (BoundarySspSync.current_ssp).
  def current_ssp_document
    BoundarySspSync.current_ssp(self)
  end

  # #1412 — mirror the facts this boundary shares with its SSPs.
  after_save { BoundarySspSync.from_boundary(self) }

  has_one  :ssp_document, dependent: :nullify
  has_one  :sap_document, dependent: :nullify
  has_one  :sar_document, dependent: :nullify
  has_many :poam_documents, dependent: :nullify
  has_many :evidences, dependent: :nullify
  has_many :ksi_validations, dependent: :destroy
  # #1249 — boundary-level back-matter (diagrams, inventory, PPSM, CRM): the
  # documents that describe the SYSTEM rather than one of its documents. The
  # boundary page manages them, the Completeness checklist counts them, and the
  # SSP's OSCAL back-matter carries them (owner, 2026-08-20: the SSP export
  # carries boundary-level back-matter).
  has_many :back_matter_resources, as: :resourceable, dependent: :destroy

  # #447 — HDF Amendment triage layer, boundary-scoped.
  has_many :scan_runs, dependent: :destroy
  # #1354 — documents received from other systems, and the connections that
  # deliver them here. A connection must be moved or removed before its
  # boundary can be.
  has_many :received_documents, dependent: :destroy
  has_many :exchange_connections, dependent: :restrict_with_error
  # #1354 — the provider's FedRAMP evaluation of each vulnerability (VER-EVA).
  has_many :fedramp_vulnerability_evaluations, dependent: :destroy
  # #1390 — its answer to each FedRAMP rule and KSI (the SDR).
  has_many :fedramp_statements, dependent: :destroy
  # #1390 — its significant changes (SCN) and incidents (IEC).
  has_many :fedramp_significant_changes, dependent: :destroy
  has_many :fedramp_incidents, dependent: :destroy
  has_many :fedramp_ongoing_reports, dependent: :destroy
  has_many :scanner_findings, dependent: :destroy
  has_many :finding_dispositions, dependent: :destroy
  has_many :risk_assessments, dependent: :destroy

  # #396: boundary-level leveraged-authorization graph. `leveraging_relationships`
  # = this boundary leverages other systems. `leveraged_relationships` = other
  # boundaries leverage this one (downstream consumers).
  has_many :leveraging_relationships, class_name: "LeveragedAuthorization",
           foreign_key: :leveraging_boundary_id, dependent: :destroy
  has_many :leveraged_relationships, class_name: "LeveragedAuthorization",
           foreign_key: :leveraged_boundary_id, dependent: :nullify

  enum :status, {
    draft: "draft",
    active: "active",
    authorized: "authorized",
    deauthorized: "deauthorized"
  }

  # #395 P3: the uuid column has a gen_random_uuid() default at the DB
  # level, but validations run before the INSERT populates it. Fill the
  # UUID on before_validation so v4 format validation passes on create.
  before_validation :assign_uuid_if_blank

  validates :name, presence: true
  # #1354 — the address of this system's FedRAMP Certification Package
  # Overview, which FedRAMP's reports name (certificationPackageOverviewUri).
  validates :fedramp_package_overview_uri,
            format: { with: %r{\Ahttps://\S+\z}, message: "must be an https:// address" }, allow_blank: true
  # Only on the transition INTO `authorized`: an already-authorized boundary
  # whose ISSO leaves must remain editable, or the gate would trap records it
  # was meant to protect.
  validate :staffed_before_authorization, if: -> { status_changed? && authorized? }
  validates :status, presence: true
  validates :uuid, presence: true,
                   format: { with: BackMatterResource::UUID_V4_REGEX }

  STATUSES = %w[draft active authorized deauthorized].freeze

  # #395 P3: single source of truth for system-level metadata. Documents
  # read these via BoundaryMetadataSyncService at edit/render time. Each
  # key maps to a setter on the document side via FIELD_TO_SETTER.
  BOUNDARY_METADATA_KEYS = %w[
    system_title short_name impact_level
    authorization_date authorization_status next_decision_date
    authorizing_official system_owner isso issm assessor
  ].freeze

  BOUNDARY_METADATA_KEYS.each do |key|
    define_method(key) { (boundary_metadata || {})[key] }
    define_method("#{key}=") { |v|
      self.boundary_metadata = (boundary_metadata || {}).merge(key => v)
    }
  end

  # ── Decision dates (#1154) ─────────────────────────────────────────────
  #
  # `authorization_date` (when the ATO in force was granted) and
  # `next_decision_date` (when the AO is next due to decide — a reauthorization
  # or the end of a conditional ATO). The SSP export carries the second as the
  # SPARC-namespace prop `next-decision-date`, whose contract is YYYY-MM-DD.
  #
  # Stored as ISO strings in boundary_metadata. A Date is written in that form,
  # and a blank value REMOVES the key rather than storing "" — an empty string
  # is not a date, and an export must never find one to emit.
  BOUNDARY_DATE_KEYS = %w[authorization_date next_decision_date].freeze

  BOUNDARY_DATE_KEYS.each do |key|
    define_method("#{key}=") { |v|
      value = v.respond_to?(:strftime) ? v.to_date.iso8601 : v.to_s.strip.presence
      current = boundary_metadata || {}
      self.boundary_metadata = value ? current.merge(key => value) : current.except(key)
    }
  end

  # SI-10 — only a CHANGED date is checked, so a legacy value already on a row
  # does not lock the record against an unrelated edit.
  validate :boundary_dates_are_iso_dates

  # ── Sorting (#1248) ────────────────────────────────────────────────────
  #
  # The orders a caller may ask for, by name, as ONE allow-list the boundary
  # list and GET /api/v1/authorization_boundaries both read. A `sort` value is
  # never interpolated into SQL; only these fixed fragments are.
  #
  # Next decision is the "what is due?" view. The dates are ISO strings
  # (YYYY-MM-DD) in boundary_metadata, so string order is date order, and
  # comparing strings means a legacy value that is not a date sorts instead of
  # raising. A boundary with no date sorts LAST in both directions: nothing is
  # due, so it is never the most urgent row.
  NEXT_DECISION_SQL = "NULLIF(authorization_boundaries.boundary_metadata->>'next_decision_date', '')"
  SORTS = {
    "next_decision"  => "#{NEXT_DECISION_SQL} ASC NULLS LAST, authorization_boundaries.name ASC",
    "-next_decision" => "#{NEXT_DECISION_SQL} DESC NULLS LAST, authorization_boundaries.name ASC"
  }.freeze

  # The relation re-ordered by an allow-listed key. An unknown or blank key
  # leaves the caller's own order in place.
  def self.sorted_by(key)
    sql = SORTS[key.to_s]
    sql ? reorder(Arel.sql(sql)) : all
  end

  # ── FIPS-199 categorization (#940 S3) ──────────────────────────────────
  #
  # The chain NIST actually defines, which SPARC had the pieces of and never
  # assembled:
  #
  #   SP 800-60 Vol 2 gives each information type PROVISIONAL C/I/A impacts
  #     -> the system owner ADJUSTS them, with rationale
  #       -> FIPS-199 takes the HIGH WATER MARK across every type and objective
  #         -> that level selects the 800-53 baseline
  #
  # Nothing computed the high water mark before this. `security_sensitivity_level`
  # was free text set by the wizard or by an OSCAL import, so it could contradict
  # the information types beneath it and nothing checked. Deriving it means the
  # categorization cannot disagree with its own inputs.
  OBJECTIVES = %i[confidentiality integrity availability].freeze

  # The impact for one objective: the high water mark across the information
  # types, falling back to the value recorded directly on the boundary when no
  # type carries one.
  def security_objective(objective)
    from_types = information_types.filter_map { |t| t.effective_impact(objective) }
    highest(from_types).presence || self[:"security_objective_#{objective}"].presence
  end

  # FIPS-199: the system's categorization is the highest impact across all three
  # objectives. One HIGH anywhere makes the system HIGH — that is the rule, and
  # it is why averaging or "mostly moderate" is wrong.
  def security_categorization
    highest(OBJECTIVES.filter_map { |o| security_objective(o) })
  end

  # True when the recorded categorization disagrees with what the information
  # types imply. The condition that was previously undetectable.
  def categorization_conflicts_with_information_types?
    derived = highest(information_types.flat_map { |t| OBJECTIVES.filter_map { |o| t.effective_impact(o) } })
    return false if derived.blank?

    stored = OBJECTIVES.filter_map { |o| self[:"security_objective_#{o}"].presence }
    return false if stored.empty?

    highest(stored) != derived
  end

  private def boundary_dates_are_iso_dates
    before = boundary_metadata_was || {}
    BOUNDARY_DATE_KEYS.each do |key|
      value = (boundary_metadata || {})[key]
      next if value.blank? || value == before[key]
      next if SparcNamespaceProps.iso_date(value)

      errors.add(key.to_sym, "must be a date in the form YYYY-MM-DD")
    end
  end

  private def highest(levels)
    order = SspInformationType::IMPACT_LEVELS
    Array(levels).compact_blank.max_by { |l| order.index(l) || -1 }
  end

  # ── Staffing gate for authorization (#1040) ────────────────────────────
  #
  # A boundary with ZERO members was valid, could reach `status: authorized`,
  # and would export an SSP. SPARC already believed in separation of duties at
  # the moment of an ACTION — a non-admin cannot approve what they submitted,
  # the person who set a disposition cannot approve it, an assessor is denied
  # `evidence.attest` — and was silent about it at the moment of STAFFING.
  #
  # #1040 called this blocked on "two competing rosters". Measured, they are not
  # competing; they answer different questions:
  #
  #   AuthorizationBoundaryMembership / user_roles
  #     WHO MAY ACT in SPARC. Access control. This is the roster.
  #   boundary_metadata[:authorizing_official, …]
  #     WHOSE NAME IS PRINTED in the OSCAL document — propagated into
  #     `authorizing_official_data` and friends by BoundaryMetadataSyncService.
  #     That person may hold no SPARC account at all.
  #
  # They share role names, which is what made them look like rivals. The gate
  # reads the ROSTER, because authorization is about who is accountable, not
  # about what a document says.
  REQUIRED_ROLES_FOR_AUTHORIZATION = %w[authorizing_official system_owner isso].freeze

  # Roles held on the roster, from BOTH assignment paths — admin-assigned
  # user_roles and boundary memberships. Reading only one is how a person added
  # through the other becomes invisible (#770 bug 3).
  def staffed_roles
    # `map`, NOT `pluck`. pluck issues a query and therefore CANNOT SEE
    # memberships built in memory but not yet saved — so staffing a boundary and
    # authorizing it in the same save would fail spuriously, which is exactly
    # what a caller would naturally write. Its own factory trait caught this.
    (authorization_boundary_memberships.map(&:role) +
      user_roles.filter_map { |ur| ur.role&.name }).compact.uniq
  end

  def missing_roles_for_authorization
    REQUIRED_ROLES_FOR_AUTHORIZATION - staffed_roles
  end

  def staffed_for_authorization? = missing_roles_for_authorization.empty?

  def linked_documents
    [ ssp_document, sap_document, sar_document, profile_document, *poam_documents ].compact
  end

  # Other boundaries this boundary inherits from (upstream systems).
  def leveraged_boundaries
    leveraging_relationships.includes(:leveraged_boundary).filter_map(&:leveraged_boundary)
  end

  # Boundaries that inherit from this boundary (downstream consumers).
  def leveraging_boundaries
    leveraged_relationships.includes(:leveraging_boundary).filter_map(&:leveraging_boundary)
  end

  def metadata_drift_for(document)
    BoundaryMetadataSyncService.new(self).drift_for(document)
  end

  def metadata_status_for(document)
    BoundaryMetadataSyncService.new(self).status_for(document)
  end

  def artifact_summary
    {
      ssp: ssp_document&.name,
      sap: sap_document&.name,
      sar: sar_document&.name,
      poam_count: poam_documents.count,
      boundary_count: boundaries.count,
      component_count: boundaries.joins(:cdef_documents).count
    }
  end

  def members_by_role
    authorization_boundary_memberships.order(:role, :user_name).group_by(&:role)
  end

  # #770 bug 3 — unified personnel roster.
  #
  # Personnel live in two systems on the same boundary (AC-3 access records):
  #   - user_roles: canonical Role-catalog assignments. The admin screen's
  #     "Add Member" writes here.
  #   - authorization_boundary_memberships: legacy string-role personnel. The
  #     boundary screen's own "Add Member" writes here.
  #
  # The boundary screen previously read only the legacy table, so anyone added
  # through admin was invisible here. This normalizes both into one list so the
  # roster reflects every assignment regardless of where it was made. Canonical
  # (user_role) entries are managed in admin and render read-only here; legacy
  # entries keep their inline edit/remove.
  PersonnelEntry = Struct.new(:name, :email, :role_label, :source, :membership, :role_key, keyword_init: true)

  # #1247/#1250 — how many PEOPLE have access to these boundaries, counted
  # once each, as ONE definition for the list's Members column and tile and the
  # Completeness checklist. People are granted access two ways: admin role
  # assignment (user_roles, which the permission checks read) and the legacy
  # membership roster. Counting either table's ROWS is wrong both ways: a
  # person with two roles has two rows, and someone recorded both ways is in
  # both. A person is identified by their account's email, else the
  # membership's email, else its name.
  def self.person_keys(boundary_ids)
    assigned = User.joins(:user_roles).where(user_roles: { authorization_boundary_id: boundary_ids })
                   .distinct.pluck(:email)
    legacy = AuthorizationBoundaryMembership.where(authorization_boundary_id: boundary_ids)
                                            .left_joins(:user)
                                            .pluck("users.email", :user_email, :user_name)
                                            .map { |account, email, name| account.presence || email.presence || "name:#{name}" }
    (assigned + legacy).map { |key| key.to_s.downcase.strip }.uniq
  end

  def people_count = self.class.person_keys([ id ]).size

  def personnel_roster
    canonical = user_roles.includes(:user, :role).map do |ur|
      PersonnelEntry.new(
        name: ur.user.display_label, email: ur.user.email,
        role_label: ur.role.display_name, source: :assigned, membership: nil, role_key: ur.role.name
      )
    end
    legacy = authorization_boundary_memberships.order(:role, :user_name).map do |m|
      PersonnelEntry.new(
        name: m.user_name, email: m.user_email,
        role_label: m.role_label, source: :membership, membership: m, role_key: m.role
      )
    end
    (canonical + legacy).sort_by { |e| [ e.role_label.to_s, e.name.to_s ] }
  end

  private

  # #629 — referential-integrity guard. A boundary cannot be deleted while it
  # still anchors a system's assessment/authorization documents. Members,
  # environments, user-roles and KSI validations continue to cascade.
  def deletion_dependencies
    deps = []
    ssp_count = SspDocument.where(authorization_boundary_id: id).count
    deps << "#{ssp_count} SSP(s)" if ssp_count > 0
    sap_count = SapDocument.where(authorization_boundary_id: id).count
    deps << "#{sap_count} Assessment Plan(s)" if sap_count > 0
    sar_count = SarDocument.where(authorization_boundary_id: id).count
    deps << "#{sar_count} Assessment Result(s)" if sar_count > 0
    poam_count = PoamDocument.where(authorization_boundary_id: id).count
    deps << "#{poam_count} POA&M(s)" if poam_count > 0
    deps
  end

  def staffed_before_authorization
    missing = missing_roles_for_authorization
    return if missing.empty?

    errors.add(:status,
               "cannot be authorized without #{missing.map { |r| r.humanize.titleize }.to_sentence} " \
               "on the personnel roster — authorization records who is accountable")
  end

  def assign_uuid_if_blank
    self.uuid = SecureRandom.uuid if uuid.blank?
  end
end
