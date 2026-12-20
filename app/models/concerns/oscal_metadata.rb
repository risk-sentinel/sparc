module OscalMetadata
  extend ActiveSupport::Concern

  included do
    before_update :enforce_oscal_uuid_immutability
    has_many :back_matter_resources, as: :resourceable, dependent: :destroy
  end

  DEFAULT_OSCAL_VERSION = OscalSchema::DEFAULT_VERSION
  OSCAL_VERSION = DEFAULT_OSCAL_VERSION # backward compat

  # #395 P2 / #946: resolve an OSCAL `import-*.href` value to a SPARC document.
  #
  # SPARC writes `uuid:<...>` on export, so that form was the only one the
  # resolver understood. Everyone else writes something different — OSCAL's own
  # examples use a `#<uuid>` fragment, and real files carry bare UUIDs or a
  # filename with the UUID in it. Against those the resolver returned nil
  # silently, the FK stayed unset, and the document could never reach the
  # baseline it declared it was based on.
  #
  # So the rule is: find a UUID ANYWHERE in the href and resolve THAT. A UUID
  # is an identity, and matching one is not a guess.
  #
  # What it still refuses to do is match by NAME. A href of
  # "NIST_SP-800-53_rev5_LOW-baseline_profile.json" names a file, and picking
  # the loaded profile whose title looks similar would invent a lineage claim
  # nobody made — the exact inference #911 forbids. Anchor placeholders
  # (`#system-security-plan`) carry no UUID and so still return nil, leaving
  # callers to fall back to boundary-sibling lookup via BoundaryLinkInheritance.
  UUID_IN_HREF = /\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/

  def self.resolve_import_href(href, target_class)
    return nil if href.blank?

    uuid = href.to_s[UUID_IN_HREF]
    return nil if uuid.blank?

    target_class.find_by(uuid: uuid)
  end

  # #395 P2: build the export-side `import-*.href` for a sibling document.
  # Returns nil when sibling is nil so callers can fall back to "#" (NIST
  # schema requires the field to be present even when unresolved).
  def self.import_href_for(sibling)
    return nil unless sibling.respond_to?(:uuid)
    sib_uuid = sibling.uuid
    sib_uuid.present? ? "uuid:#{sib_uuid}" : nil
  end

  METADATA_EXTRA_KEYS = %w[
    roles parties responsible-parties revisions props links document-ids
    locations remarks
  ].freeze

  # Read helpers for metadata_extra sub-fields
  METADATA_EXTRA_KEYS.each do |key|
    method_name = "oscal_#{key.tr('-', '_')}"
    define_method(method_name) do
      (metadata_extra || {})[key] || []
    end
  end

  # Write helpers to update individual metadata_extra sub-fields
  METADATA_EXTRA_KEYS.each do |key|
    method_name = "oscal_#{key.tr('-', '_')}="
    define_method(method_name) do |value|
      self.metadata_extra = (metadata_extra || {}).merge(key => value)
    end
  end

  # Unified version accessor regardless of document type
  # Parties declared in metadata_extra["parties"] — used by the origins
  # picker on POAM child entities (#416/#423) to resolve actor-uuid
  # references. Each party is `{ "uuid", "type", "name", ... }`.
  def oscal_parties
    Array(metadata_extra&.dig("parties"))
  end

  # Each document type's own version column; a document has exactly one.
  DOCUMENT_VERSION_ATTRIBUTES = %i[ssp_version sar_version sap_version poam_version
                                   cdef_version profile_version].freeze

  def oscal_document_version
    attribute = DOCUMENT_VERSION_ATTRIBUTES.find { |name| respond_to?(name) }
    attribute && public_send(attribute)
  end

  # Build the OSCAL metadata hash for export.
  # Includes all required fields (title, version, oscal-version, last-modified)
  # plus all optional fields stored in metadata_extra (revisions, document-ids,
  # responsible-parties, props, links, locations, remarks).
  #
  # Options:
  #   default_version: fallback version string (default: "1.0.0")
  #   default_roles: array of default role hashes
  #   default_parties: array of default party hashes
  # Defensive parse of the `published` value into an ISO-8601 string, or nil.
  # If the stored value isn't a valid datetime (e.g. legacy "true" bool-string),
  # return nil rather than emit a value that fails OSCAL metadata.published
  # schema validation (#584). Extracted to bound #build_oscal_metadata complexity.
  def oscal_published_timestamp
    return nil unless respond_to?(:published) && published.present?

    if published.is_a?(String)
      begin
        Time.parse(published).iso8601
      rescue ArgumentError, TypeError
        nil
      end
    else
      published.iso8601
    end
  end

  # The release this record's OSCAL export declares and is validated against
  # (OscalSchema.export_version, D5). Every export service validates at this
  # release and #build_oscal_metadata declares it, so the two cannot differ.
  def oscal_export_version = OscalSchema.export_version(oscal_version)

  def build_oscal_metadata(default_version: "1.0.0", default_roles: nil, default_parties: nil)
    base = {
      "title"         => name,
      "version"       => oscal_document_version || default_version,
      "oscal-version" => oscal_export_version,
      "last-modified" => updated_at&.iso8601 || Time.current.iso8601
    }

    iso = oscal_published_timestamp
    base["published"] = iso if iso

    # Allowlist filter: METADATA_EXTRA_KEYS are the OSCAL spec metadata
    # fields. Anything else parked in metadata_extra (#451) — internal
    # SPARC bookkeeping like ProgressTrackable's processing_stage /
    # processing_message / processing_*_at, import_warnings, etc. —
    # is filtered out before export. OSCAL schemas reject additional
    # properties under metadata, so leaking these would fail validation.
    extra = (metadata_extra || {}).slice(*METADATA_EXTRA_KEYS)

    # #1116 — merged PER KEY, not all-or-nothing.
    #
    # This was `if extra.any? … else …`, so a document carrying ANY one
    # allowlisted key lost the defaults for all the others. METADATA_EXTRA_KEYS
    # includes `parties`, `links` and `remarks`, which means a document that
    # recorded a single remark exported with NO roles — and every `role-id` in
    # it then resolved to nothing. Schema validation cannot see that: the
    # document is structurally perfect and refers to nothing.
    #
    # `extra` is merged LAST so authored values still win over defaults.
    defaults = default_oscal_metadata_extras
    defaults["roles"] = default_roles if default_roles.present?
    defaults["parties"] = default_parties if default_parties.present?

    base.merge(defaults.merge(extra))
  end

  # ── Declared roles (#1116) ────────────────────────────────────────────────
  #
  # A `role-id` used anywhere in the document must resolve to one of these.
  # OscalConformanceService enforces that; these helpers are what the UI and the
  # API offer so an author PICKS rather than types.

  # The roles this document declares. Falls back to the SAME defaults the
  # exporter emits — a document that has authored no roles still DECLARES the
  # defaults in `metadata.roles`, so the picker must offer them and the
  # referential guard must accept them. Reading only the authored list made a
  # fresh document reject every role it was about to export.
  def declared_roles
    # `key?`, NOT `.presence`. An author who removes the last role has declared
    # NONE, which is different from never having authored any — and `.presence`
    # conflates them, silently resurrecting the defaults the author just deleted.
    return oscal_roles if metadata_extra&.key?("roles")

    default_declared_roles
  end

  # Overridden per document type. Empty here: a model with no default roles
  # declares none, and inventing some would put ids in a document that its
  # exporter never emits.
  def default_declared_roles = []

  def declared_role_ids = declared_roles.filter_map { |r| r["id"] }.uniq

  # [title, id] pairs for a select. Title is what a person recognises; the id is
  # what OSCAL stores — the "English in front, machine identifier behind" shape.
  def declared_role_options
    declared_roles.map { |r| [ r["title"].presence || OscalRole.humanize(r["id"]), r["id"] ] }
  end

  # Roles NIST suggests that this document has not declared yet — offered by the
  # picker so an author adopts NIST's canonical id instead of inventing one.
  def undeclared_suggested_roles
    declared = declared_role_ids.to_set
    OscalRole.suggested(oscal_version || DEFAULT_OSCAL_VERSION)
             .reject { |r| declared.include?(r["id"]) }
  end

  # #1134 — declare the OSCAL role each boundary-membership role resolves to and
  # return `{ membership_role => role-id }`, so a caller writes a reference only
  # to something this document now declares. Resolution is
  # `OscalRole.from_membership_role`, the one place the import, the API and the
  # migration all go through.
  #
  # Assigns in memory; the caller saves. Writes nothing when every role is
  # already declared, so a document that has authored no roles keeps declaring
  # the defaults implicitly rather than having them frozen into its metadata.
  def declare_membership_roles(membership_roles)
    version  = role_vocabulary_version
    declared = declared_roles
    known    = declared.filter_map { |r| r["id"] }.to_set
    added    = []

    resolved = membership_roles.map(&:to_s).reject(&:blank?).uniq.index_with do |value|
      role = OscalRole.from_membership_role(value, version)
      added << role if known.add?(role["id"])
      role["id"]
    end

    self.oscal_roles = declared + added if added.any?
    resolved
  end

  # #1134 — declare ONE role an author picked from the boundary vocabulary: the
  # path the API and the enrich page share, so they refuse the same things.
  # Only the responsibility-bearing subset is accepted (owner-decided); the
  # boundary import resolves every member's role through
  # `declare_membership_roles` directly, because a user's `role-ids` claims no
  # responsibility. Assigns in memory; the caller saves. Returns the role.
  def declare_responsible_membership_role(membership_role)
    value = membership_role.to_s.strip
    unless OscalRole.membership_role_options.any? { |(_label, v)| v == value }
      raise OscalRole::DeclarationError,
            "membership role #{value.inspect} is not a responsibility-bearing boundary role"
    end

    role_id = OscalRole.from_membership_role(value, role_vocabulary_version)["id"]
    raise OscalRole::DeclarationError, "role #{role_id.inspect} is already declared" if declared_role_ids.include?(role_id)

    declare_membership_roles([ value ])
    declared_roles.find { |r| r["id"] == role_id }
  end

  # What a picker offers: each responsibility-bearing membership role, with the
  # OSCAL role it resolves to and whether this document already declares it.
  def membership_role_choices
    declared = declared_role_ids.to_set
    version  = role_vocabulary_version

    OscalRole.membership_role_options.map do |label, value|
      role = OscalRole.from_membership_role(value, version)
      { membership_role: value, label: label, role_id: role["id"],
        organization_defined: OscalRole.organization_defined?(role), declared: declared.include?(role["id"]) }
    end
  end

  # A document may carry an OSCAL version we ship no conformance dataset for
  # (an import from 1.0.x, say). Resolving against an empty vocabulary would
  # push every NIST-named role onto organization-defined, so fall back to the
  # default — the same rule `ResolveFreeTextResponsibleRoles` applies.
  def role_vocabulary_version
    version = oscal_version.presence || DEFAULT_OSCAL_VERSION
    OscalRole.suggested_ids(version).any? ? version : DEFAULT_OSCAL_VERSION
  end

  # Merge metadata from a parent/source document (inheritance)
  # Child fields take precedence over parent fields.
  def inherit_metadata_from(source)
    return unless source.respond_to?(:metadata_extra)

    parent_extra = source.metadata_extra || {}
    child_extra  = self.metadata_extra || {}

    merged = {}
    METADATA_EXTRA_KEYS.each do |key|
      parent_val = parent_extra[key]
      child_val  = child_extra[key]

      merged[key] = if child_val.present?
        child_val
      elsif parent_val.present?
        deep_copy(parent_val)
      end
    end

    # Merge array fields (roles, parties) by combining unique entries
    %w[roles parties].each do |key|
      if parent_extra[key].is_a?(Array) && child_extra[key].is_a?(Array)
        merged[key] = merge_unique_entries(parent_extra[key], child_extra[key], key == "roles" ? "id" : "uuid")
      end
    end

    self.metadata_extra = merged.compact
  end

  # Assign the OSCAL UUID from an imported document. Validates the UUID
  # format (OSCAL: an RFC 4122 version 4 or 5 UUID) and checks for collisions with existing documents
  # before assignment. On collision or invalid format, keeps the auto-generated
  # UUID and preserves the original in import_metadata for audit trail.
  #
  # NIST SI-10: Information Input Validation
  # NIST AU-10: Non-repudiation (UUID lineage)
  def assign_oscal_uuid!(source_uuid)
    return if source_uuid.blank?
    return unless persisted?

    uuid_col = self.class.column_names.include?("oscal_uuid") ? :oscal_uuid : :uuid

    # Check for collision with existing document of same type
    existing = self.class.where(uuid_col => source_uuid).where.not(id: id).first
    if existing
      store_replaced_uuid(source_uuid, collision_with: existing.id)
      Rails.logger.warn("[OSCAL UUID] Collision detected: #{source_uuid} already belongs to #{self.class.name}##{existing.id}. Assigned fresh UUID to #{self.class.name}##{id}.")
      return
    end

    # OSCAL accepts a version 4 or 5 UUID. The stored reason code predates
    # that wording and is kept: existing records carry it.
    unless source_uuid.match?(BackMatterResource::OSCAL_UUID_REGEX)
      store_replaced_uuid(source_uuid, reason: "non_rfc4122_format")
      Rails.logger.warn("[OSCAL UUID] Not a version 4 or 5 UUID, which OSCAL requires: #{source_uuid}. Assigned fresh UUID to #{self.class.name}##{id}.")
      return
    end

    # Detect obvious placeholder/sequential UUIDs (e.g., a1b2c3d4-1111-4000-a000-000000000008)
    # These are technically valid UUIDs but clearly not generated.
    if placeholder_uuid?(source_uuid)
      store_replaced_uuid(source_uuid, reason: "placeholder_pattern")
      Rails.logger.warn("[OSCAL UUID] Placeholder UUID detected: #{source_uuid}. Assigned fresh UUID to #{self.class.name}##{id}.")
      return
    end

    update_column(uuid_col, source_uuid)
  end

  # Record that a source UUID was replaced during import, preserving
  # the original for audit trail and traceability.
  def store_replaced_uuid(original_uuid, collision_with: nil, reason: nil)
    meta = (import_metadata || {}).dup
    meta["original_uuid"] = original_uuid
    meta["uuid_replaced"] = true
    meta["uuid_collision_with"] = collision_with if collision_with
    meta["uuid_replace_reason"] = reason || "collision"
    update_column(:import_metadata, meta)
  end

  # Regenerate the document UUID after a content change.
  # Per OSCAL spec, every content modification must produce a new root UUID
  # and an updated last-modified timestamp.  The last-modified is handled
  # dynamically at export time (Time.current.iso8601), but the UUID is
  # persisted and must be explicitly regenerated.
  #
  # Uses update_column to bypass the enforce_oscal_uuid_immutability
  # callback, which is designed to prevent accidental overwrites during
  # normal attribute assignment — not intentional regeneration.
  def regenerate_oscal_uuid!
    return unless persisted? && self.class.column_names.include?("uuid")
    update_column(:uuid, SecureRandom.uuid)
  end

  # Build an OSCAL-compliant back-matter resource identifying SPARC as the
  # document manager. Uses a persistent UUID stored in import_metadata so
  # the same UUID is used across exports (traceability).
  def sparc_back_matter_resource
    uuid = import_metadata&.dig("sparc_resource_uuid")
    unless uuid
      uuid = SecureRandom.uuid
      if persisted?
        update_column(:import_metadata,
          (import_metadata || {}).merge("sparc_resource_uuid" => uuid))
      end
    end

    {
      "uuid"        => uuid,
      "title"       => "SPARC Document Source",
      "description" => "Managed by #{SparcConfig.app_name}",
      "rlinks"      => [
        { "href" => SparcConfig.app_url, "media-type" => "text/html" }
      ]
    }
  end

  # Build the OSCAL back-matter hash for export. Merges managed resources,
  # imported resources (deduplicated), and the SPARC identifier resource.
  def build_oscal_back_matter
    BackMatterBuilder.new(self).build
  end

  private

  # Detect placeholder/sequential UUIDs that are technically valid v4
  # format but clearly not randomly generated. These patterns indicate
  # developer placeholders (e.g., a1b2c3d4-1111-4000-a000-000000000008).
  PLACEHOLDER_PATTERNS = [
    /\A(.)\1{7}-/,                          # First 8 chars all the same (00000000-, aaaaaaaa-)
    /0{6,}/,                                # 6+ consecutive zeros
    /\Aa1b2c3d4-/i,                         # Known sparc-iac placeholder prefix
    /\A12345678-/,                           # Sequential digits
    /\A(.)(.)\1\2\1\2\1\2-/                 # Repeating 2-char pattern (abababab-)
  ].freeze

  def placeholder_uuid?(uuid)
    PLACEHOLDER_PATTERNS.any? { |pattern| uuid.match?(pattern) }
  end

  def enforce_oscal_uuid_immutability
    return unless respond_to?(:uuid) && respond_to?(:uuid_changed?)
    self.uuid = uuid_was if uuid_changed? && uuid_was.present?
  end

  def default_oscal_metadata_extras
    {
      "roles" => [ { "id" => "prepared-by", "title" => "Prepared By" } ],
      "parties" => [ {
        "uuid" => SecureRandom.uuid,
        "type" => "organization",
        "name" => "SPARC Export"
      } ]
    }
  end

  # Merge two arrays of hashes, deduplicating by a key field
  def merge_unique_entries(parent_arr, child_arr, key_field)
    combined = (parent_arr + child_arr)
    combined.uniq { |entry| entry[key_field] }
  end

  def deep_copy(obj)
    JSON.parse(obj.to_json)
  end
end
