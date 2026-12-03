# frozen_string_literal: true

# #1412 — the facts an authorization boundary and its SSP both hold, kept the
# same in both places.
#
# WHY TWO-WAY
#
# The same facts (C/I/A objectives, the baseline, the short name, the date
# authorized, the boundary description) are stored on the boundary and on its
# SSP. Users edit them on the SSP (Enrich, the wizards, an OSCAL import); the
# boundary's screens, its adoption guide and its FIPS-199 categorization read
# the boundary. Nothing carried one to the other, so a user corrected the SSP,
# reloaded the boundary, and saw the old state.
#
# Both records keep their own columns (owner, 2026-12-02): the SSP stays a
# complete document on its own, and its OSCAL export reads only itself. A save
# on either side mirrors the changed fields to the other, inside the same
# transaction, from model callbacks, so no write path (screen, API, wizard,
# import) can skip it.
#
# THREE RULES
#
#   * A PUBLISHED SSP IS FROZEN. It is an authorization record: it keeps the
#     values it was published with, in both directions. The boundary may move
#     on; `differences` reports where they now differ.
#   * An IMPORT, a NEW SSP, and an SSP MOVED to another boundary only fill
#     blanks, on either side. They never overwrite a value someone recorded.
#     Where both sides hold different values, that is reported, not resolved.
#   * The mirror write uses `update_columns`, so it runs no callbacks: it can
#     not recurse, and it does not re-run validations the originating save
#     already passed.
#
# NOT MIRRORED, deliberately:
#   * the boundary's `status` / `authorization_status` vs the SSP's
#     `system_status`: authorization state vs OSCAL's operational state
#     (`operational`, `under-development`, ...). Different facts.
#   * `security_sensitivity_level`: an OSCAL field of the SSP; the boundary's
#     level is DERIVED (high water mark), not recorded.
#   * information types: there is ONE copy, on the SSP (where OSCAL puts them).
#     The boundary reads its SSP's types; nothing to mirror.
#
# NIST SP 800-53 Rev 5: PL-2 (the SSP), RA-2 (security categorization),
# CA-6 (the record the authorizing official relies on).
class BoundarySspSync
  # boundary attribute => SSP attribute
  FIELDS = {
    security_objective_confidentiality: :security_objective_confidentiality,
    security_objective_integrity:       :security_objective_integrity,
    security_objective_availability:    :security_objective_availability,
    authorization_boundary_description: :authorization_boundary_description,
    profile_document_id:                :profile_document_id,
    short_name:                         :system_name_short,
    authorization_date:                 :date_authorized
  }.freeze

  # Stored inside the boundary's `boundary_metadata` JSON rather than a column.
  METADATA_FIELDS = %i[short_name authorization_date].freeze

  LABELS = {
    security_objective_confidentiality: "Confidentiality objective",
    security_objective_integrity:       "Integrity objective",
    security_objective_availability:    "Availability objective",
    authorization_boundary_description: "Authorization boundary description",
    profile_document_id:                "Baseline",
    short_name:                         "Short name",
    authorization_date:                 "Date authorized"
  }.freeze

  Difference = Struct.new(:field, :label, :boundary, :ssp, keyword_init: true)

  class << self
    # After an SSP save.
    def from_ssp(ssp)
      return unless mirrorable?(ssp)

      boundary = ssp.authorization_boundary
      return if boundary.nil?

      if fill_only?(ssp)
        fill_blanks(boundary, ssp)
      else
        changed = FIELDS.select { |_b, s| ssp.saved_change_to_attribute?(s) }
        write_boundary(boundary, changed.keys.index_with { |b| ssp_value(ssp, b) })
      end
    end

    # After a boundary save: every editable SSP of the boundary follows. A
    # boundary can hold a published SSP and its editable copy at once; the
    # published one stays frozen.
    def from_boundary(boundary)
      changed = FIELDS.keys.select { |b| boundary_changed?(boundary, b) }
      return if changed.empty?

      values = changed.index_with { |b| boundary_value(boundary, b) }
      editable_ssps(boundary).each { |ssp| write_ssp(ssp, values) }
    end

    # The SSP the boundary's screens describe: the most recently updated
    # editable one, else the most recently updated published one.
    def current_ssp(boundary)
      scope = SspDocument.where(authorization_boundary_id: boundary.id).order(updated_at: :desc, id: :desc)
      scope.where.not(lifecycle_status: "published").first || scope.first
    end

    def editable_ssps(boundary)
      SspDocument.where(authorization_boundary_id: boundary.id).where.not(lifecycle_status: "published")
    end

    # Fill whichever side is blank from the other; leave differing values.
    # Used for imports, new SSPs, moved SSPs, and the backfill of existing
    # installs. Returns what it wrote.
    def fill_blanks(boundary, ssp)
      return { boundary: {}, ssp: {} } unless mirrorable?(ssp)

      to_boundary = {}
      to_ssp = {}
      FIELDS.each_key do |b|
        bv = boundary_value(boundary, b)
        sv = ssp_value(ssp, b)
        if bv.blank? && sv.present? then to_boundary[b] = sv
        elsif sv.blank? && bv.present? then to_ssp[b] = bv
        end
      end
      write_boundary(boundary, to_boundary)
      write_ssp(ssp, to_ssp)
      { boundary: to_boundary, ssp: to_ssp }
    end

    # Fields where the boundary and its SSP both hold a value and disagree.
    # Empty when they are in step. For a published SSP this is "the boundary
    # has moved on since publication", which is legitimate but worth showing.
    def differences(boundary, ssp = current_ssp(boundary))
      return [] if ssp.nil?

      FIELDS.each_key.filter_map do |b|
        bv = boundary_value(boundary, b)
        sv = ssp_value(ssp, b)
        next if bv.blank? || sv.blank? || bv == sv

        Difference.new(field: b, label: LABELS.fetch(b), boundary: bv, ssp: sv)
      end
    end

    # The value in the boundary's vocabulary, normalised for comparison:
    # strings stripped, dates as ISO-8601 strings.
    def boundary_value(boundary, field)
      raw = METADATA_FIELDS.include?(field) ? (boundary.boundary_metadata || {})[field.to_s] : boundary[field]
      normalise(field, raw)
    end

    def ssp_value(ssp, field)
      normalise(field, ssp[FIELDS.fetch(field)])
    end

    private

    def mirrorable?(ssp)
      ssp.present? && !ssp.published_lifecycle? && ssp.deleted_at.nil?
    end

    # A new SSP, one just moved to another boundary, or one an import is
    # writing: fill blanks only, never overwrite the boundary.
    def fill_only?(ssp)
      ssp.boundary_sync_mode == :fill_blank ||
        ssp.saved_change_to_id? ||
        ssp.saved_change_to_authorization_boundary_id?
    end

    def boundary_changed?(boundary, field)
      return boundary.saved_change_to_attribute?(field) unless METADATA_FIELDS.include?(field)
      return false unless boundary.saved_change_to_boundary_metadata?

      before, after = boundary.saved_change_to_boundary_metadata
      (before || {})[field.to_s] != (after || {})[field.to_s]
    end

    def normalise(field, value)
      return nil if value.blank?
      return value.to_date.iso8601 if field == :authorization_date && value.respond_to?(:to_date)
      return value.to_s.strip.presence if value.is_a?(String)

      value
    end

    def write_boundary(boundary, values)
      values = values.reject { |b, v| boundary_value(boundary, b) == v }
      return if values.empty?

      columns = values.except(*METADATA_FIELDS)
      meta = values.slice(*METADATA_FIELDS)
      if meta.any?
        merged = (boundary.boundary_metadata || {}).dup
        meta.each { |k, v| v.nil? ? merged.delete(k.to_s) : merged[k.to_s] = v }
        columns[:boundary_metadata] = merged
      end
      boundary.update_columns(columns.merge(updated_at: Time.current))
    end

    def write_ssp(ssp, values)
      values = values.reject { |b, v| ssp_value(ssp, b) == v }
      return if values.empty?

      ssp.update_columns(values.transform_keys { |b| FIELDS.fetch(b) }.merge(updated_at: Time.current))
    end
  end
end
