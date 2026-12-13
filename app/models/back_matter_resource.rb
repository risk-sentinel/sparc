# Managed back-matter resource for OSCAL documents.
#
# Represents a single resource in the OSCAL back-matter section with a
# persistent UUID for traceability. Can optionally link to an Evidence
# record for evidence-as-resource integration.
#
# Sources:
#   "managed"       — created by users in SPARC
#   "imported"      — preserved from OSCAL import
#   "sparc"         — auto-generated SPARC identifier
#   "authoritative" — instance/policy-curated reference; admin-only create,
#                     or arrived via promotion / federation
#
# NIST SA-10: Developer Configuration Management
# NIST AC-3 / AC-6: promotion approval gated by role + boundary scope
# NIST AU-2: every state-changing action recorded in BackMatterResourceChange
class BackMatterResource < ApplicationRecord
  include Searchable
  # A back-matter resource has a title, not a name, and is often hunted by URL.
  searchable_on :title, :description, :href
  UUID_V4_REGEX = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i
  # What OSCAL accepts as a UUID: its UUIDDatatype is "a type 4 ('random' or
  # 'pseudorandom') or type 5 UUID per RFC 4122" (lib/oscal_schemas/*, the
  # version position is [45]). Every OSCAL UUID SPARC validates or imports is
  # checked against this, never against UUID_V4_REGEX, which describes only
  # what SecureRandom.uuid produces.
  OSCAL_UUID_REGEX = /\A[0-9a-f]{8}-[0-9a-f]{4}-[45][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/i

  PROMOTION_STATES = %w[none pending_review approved rejected].freeze
  SOURCES          = %w[managed imported sparc authoritative].freeze

  # OSCAL link relationship types per NIST SP 800-53 / OSCAL v1.1.2
  REL_VALUES = %w[
    reference
    depends-on
    validation
    proof-of-compliance
    provided-by
    used-by
    uses-service
    baseline-template
    diagram
    predecessor-version
    successor-version
    incorporated-into
  ].freeze

  # IANA media types commonly used in OSCAL compliance documents
  MEDIA_TYPE_OPTIONS = [
    [ "PDF", "application/pdf" ],
    [ "Word (.docx)", "application/vnd.openxmlformats-officedocument.wordprocessingml.document" ],
    [ "Excel (.xlsx)", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" ],
    [ "HTML", "text/html" ],
    [ "Plain Text", "text/plain" ],
    [ "PNG Image", "image/png" ],
    [ "JPEG Image", "image/jpeg" ],
    [ "OSCAL JSON", "application/oscal+json" ],
    [ "OSCAL XML", "application/oscal+xml" ],
    [ "OSCAL YAML", "application/oscal+yaml" ],
    [ "YAML", "application/yaml" ],
    [ "JSON", "application/json" ],
    [ "XML", "application/xml" ],
    [ "CSV", "text/csv" ]
  ].freeze

  belongs_to :resourceable, polymorphic: true, optional: true
  belongs_to :evidence, optional: true
  belongs_to :organization, optional: true
  belongs_to :promoted_from_organization,
             class_name: "Organization", optional: true
  belongs_to :promoted_from_authorization_boundary,
             class_name: "AuthorizationBoundary", optional: true
  belongs_to :approved_by_user, class_name: "User", optional: true
  belongs_to :superseded_by, class_name: "BackMatterResource", optional: true
  has_many   :supersedes, class_name: "BackMatterResource",
             foreign_key: :superseded_by_id, dependent: :nullify, inverse_of: :superseded_by
  has_many   :control_back_matter_links, dependent: :destroy
  has_many   :changes_log, class_name: "BackMatterResourceChange",
             dependent: :destroy, inverse_of: :back_matter_resource

  validates :title, presence: true
  validates :uuid, presence: true, uniqueness: true,
            format: { with: OSCAL_UUID_REGEX, message: "must be a version 4 or version 5 UUID, as OSCAL requires" }
  validates :source, inclusion: { in: SOURCES }
  validates :rel, inclusion: { in: REL_VALUES, message: "must be a valid OSCAL link relationship" },
            allow_blank: true
  validates :promotion_status, inclusion: { in: PROMOTION_STATES }
  validate  :href_scheme_is_safe

  # #1249 — what a back-matter resource may belong to, as ONE definition. The
  # web controller's nested routes (BackMatterResourcesController::PARENT_PARAMS)
  # derive from it, and the model refuses anything else, so every surface that
  # writes `resourceable_*` (Api::V1 create/update, imports, services) is held
  # to the same list.
  #
  # Api::V1::BackMatterResourcesController permitted `resourceable_type` and
  # `resourceable_id` unchecked, so a caller could point a resource at ANY model
  # class (User, ApiToken, ...) or at a record that did not exist, and reading
  # `resourceable` would then load an arbitrary row. A resource with no owner
  # (both nil) is a library entry and stays valid.
  #
  # NIST 800-53: SI-10 (input validation), AC-3 (access enforcement).
  RESOURCEABLE_TYPES = %w[
    SspDocument SarDocument SapDocument CdefDocument PoamDocument
    ProfileDocument ControlCatalog AuthorizationBoundary LeveragedAuthorization
  ].freeze

  # A blank type from a form or JSON body means "no owner", not a type named "".
  normalizes :resourceable_type, with: ->(value) { value.presence }

  validates :resourceable_type, inclusion: { in: RESOURCEABLE_TYPES, message: "is not a type that can own back-matter" },
                                allow_nil: true
  # Only when the owner CHANGES, so a row whose owner was soft-deleted later
  # stays editable.
  validate :resourceable_exists, if: -> { will_save_change_to_resourceable_type? || will_save_change_to_resourceable_id? }

  # #897 — `href` is operator-writable on BOTH surfaces
  # (back_matter_resources_controller.rb permits it, as does the Api::V1
  # equivalent) and is rendered straight into an anchor's href attribute in four
  # views. ERB escaping does not help here: it blocks quote-breaking, not a
  # `javascript:` scheme. Before this, `href: "javascript:alert(1)"` was a
  # perfectly valid record.
  #
  # NOT the `FederationPeer#base_url` rule, which requires an absolute http(s)
  # URL. OSCAL hrefs are overwhelmingly NOT absolute URLs — across this repo's
  # own OSCAL corpus they are ~25,485 fragment references (`#<uuid>`) and 38
  # relative paths against 872 http(s) URLs. Requiring a scheme would reject
  # ~97% of legitimate values and break catalog import outright.
  #
  # So the rule is about the scheme, not the shape: if there IS one it must be
  # http or https; a value with no scheme (fragment or relative path) is inert
  # in an href and is allowed. That blocks javascript:, data:, vbscript: and
  # file: without touching valid OSCAL.
  #
  # NIST 800-53: SI-10 (input validation), SC-18 (mobile code).
  SAFE_HREF_SCHEMES = %w[http https].freeze
  HREF_SCHEME_REGEX = /\A([a-zA-Z][a-zA-Z0-9+.\-]*):/

  def href_scheme_is_safe
    return if href.blank?

    match = HREF_SCHEME_REGEX.match(href.to_s.strip)
    return if match.nil? # fragment or relative path — no scheme to abuse

    return if SAFE_HREF_SCHEMES.include?(match[1].downcase)

    errors.add(:href, "scheme must be http or https (got #{match[1].downcase}:)")
  end

  # #1249 — the owner must be named whole and must exist. The type is checked
  # against RESOURCEABLE_TYPES by the inclusion validation above before it is
  # ever turned into a class here.
  def resourceable_exists
    return if resourceable_type.nil? && resourceable_id.nil?

    if resourceable_type.blank? || resourceable_id.blank?
      errors.add(:resourceable, "must name both a type and an id")
      return
    end
    return unless RESOURCEABLE_TYPES.include?(resourceable_type)
    return if resourceable_type.constantize.exists?(id: resourceable_id)

    errors.add(:resourceable, "#{resourceable_type} #{resourceable_id} does not exist")
  end

  scope :managed, -> { where(source: "managed") }
  scope :imported, -> { where(source: "imported") }
  scope :authoritative, -> { where(source: "authoritative") }
  scope :for_document, ->(doc) { where(resourceable: doc) }
  scope :globally_available, -> { where(globally_available: true) }
  scope :org_available, ->(org_id) {
    where(organization_id: org_id).or(where(globally_available: true))
  }
  scope :pending_promotion, -> { where(promotion_status: "pending_review") }
  # #1270 — the resources a user may link to a control: their organization's
  # and the globally available ones, or only the global ones for a user in no
  # organization. One rule for the control Edit screen and the bulk edit.
  def self.linkable_by(user)
    org = user&.organizations&.first
    org ? org_available(org.id) : globally_available
  end
  # The control types a back-matter resource may be linked to. Defined ONCE:
  # this list was inline in Api::V1::BackMatterResourcesController#link, and a
  # second copy in the web controller would have been the third place the same
  # value lived. #1039.
  LINKABLE_CONTROL_TYPES = %w[
    CatalogControl CdefControl ProfileControl SspControl SarControl SapControl
  ].freeze

  scope :active,   -> { where(archived_at: nil) }

  # The Authoritative Sources screen's rows for `user`: every active resource
  # for an administrator, otherwise the global ones plus their organizations'.
  # ONE definition, read by the screen and by the organization Overview's box
  # (1.18.0-rf), so the box's count is the list's.
  def self.authoritative_sources_for(user)
    return active if user.instance_administrator?

    org_ids = user.organizations.ids
    org_ids.any? ? active.where("globally_available = ? OR organization_id IN (?)", true, org_ids) : active.where(globally_available: true)
  end
  scope :archived, -> { where.not(archived_at: nil) }
  scope :federated, -> { where.not(federated_from_instance: nil) }

  # ── State helpers ─────────────────────────────────────────────────────
  def archived?       = archived_at.present?
  def pending_promotion? = promotion_status == "pending_review"
  def approved?       = promotion_status == "approved"
  def rejected?       = promotion_status == "rejected"
  def federated?      = federated_from_instance.present?
  def authoritative?  = source == "authoritative"

  # UUID used for cross-instance dedup. Federated resources retain their
  # source-instance UUID in `original_uuid`; locally-created resources fall
  # back to their own `uuid`.
  def federation_dedup_uuid
    original_uuid.presence || uuid
  end

  # Build an OSCAL-compliant resource hash for export.
  def to_oscal_resource
    resource = {
      "uuid"  => oscal_resource_uuid,
      "title" => title
    }
    resource["description"] = description if description.present?

    rlinks = build_rlinks
    resource["rlinks"] = rlinks if rlinks.any?

    props = oscal_resource_props
    resource["props"] = props if props.present?

    remarks = resource_data&.dig("remarks")
    resource["remarks"] = remarks if remarks.present?

    resource
  end

  # `/authoritative_sources/2500/edit` told a reader nothing; every sibling
  # surface in the app puts a human-readable token in the path. This is the
  # `id-slug` form, so `find` still resolves it — "2500-nist-sp-800-53".to_i
  # is 2500 — and nothing that looks the record up has to change. The API keeps
  # emitting the numeric `id` in JSON; only the path segment gains the slug.
  def to_param
    slug = title.to_s.parameterize
    slug.present? ? "#{id}-#{slug}" : id.to_s
  end

  private

  # Evidence-backed resources emit the CURRENT content-version UUID (#680), so a
  # stable link (the resolver href) paired with a changing UUID gives drift
  # detection. Imported/authoritative resources keep their stored uuid.
  def oscal_resource_uuid
    artifact_version&.uuid || uuid
  end

  # Adds the drift-detection props for evidence-backed resources: a stable
  # `logical-id` (match the same artifact across documents) + the `reviewed-date`
  # (the as-of date feeding ODP review-cadence deltas, #685).
  def oscal_resource_props
    props = Array(resource_data&.dig("props"))
    version = artifact_version
    return props.presence unless version

    props + [
      { "name" => "logical-id",    "value" => evidence.uuid },
      { "name" => "reviewed-date", "value" => version.reviewed_at&.utc&.iso8601 }
    ].reject { |p| p["value"].blank? }
  end

  def artifact_version
    return nil unless evidence&.respond_to?(:current_artifact_version)

    evidence.current_artifact_version
  end

  def build_rlinks
    links = []

    if evidence&.uuid.present? && evidence.file&.attached?
      # SPARC-managed evidence: emit the durable resolver href (#680) — a single,
      # immutable link that survives rename/re-upload/signed-URL rotation —
      # rather than the stored bare filename.
      link = { "href" => evidence.oscal_resolver_url }
      mt = media_type.presence || evidence.file.content_type
      link["media-type"] = mt if mt.present?
      links << link
    elsif href.present?
      # Imported / authoritative / external resources: preserve the stored href.
      link = { "href" => href }
      link["media-type"] = media_type if media_type.present?
      links << link
    end

    links
  end
end
