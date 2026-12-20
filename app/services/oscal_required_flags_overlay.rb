# frozen_string_literal: true

# OscalRequiredFlagsOverlay — the `required` lists NIST's OSCAL 1.2.0–1.2.3
# JSON Schemas lost (usnistgov/OSCAL#2312, open), restored in memory when a
# schema is loaded for validation (sparc-dh6, owner decision D4).
#
# From 1.2.0, assemblies whose model has a choice are generated as an `anyOf`
# of branches that each carry the properties but neither branch carries the
# `required` list, so a document missing these flags passes the JSON Schema
# while the XSD of the same release rejects it. Measured against SPARC's
# schema bundle (2026-12-20): exactly these definitions lost exactly these
# lists from 1.1.3 to each of 1.2.0, 1.2.1, 1.2.2 and 1.2.3 — the issue's list.
# The overlay puts each list back on the definition itself, where 1.1.3 has it.
#
#   oscal-control-common:parameter               id         (catalog, profile*)
#   oscal-metadata:metadata  → parties items     uuid, type (every model)
#   oscal-profile:import                         href       (profile)
#   oscal-profile:modify     → set-parameters    param-id   (profile)
#   oscal-assessment-common:assessment-subject   type       (AP, AR, POA&M)
#
#   * parameter is defined in every model's schema but only reachable from a
#     catalog or profile document.
#
# Not included: the SSP's system-implementation stopped requiring `users` in
# 1.2.0 too, but there the 1.2.3 XSD agrees (user minOccurs 0): a deliberate
# NIST change, not this defect.
#
# The pinned schema files and the oscal_schemas rows are never changed: the
# overlay works on a copy, after the schema is loaded (a row's cached
# preprocessed_schema included). Remove it when NIST releases a fix.
#
# NIST 800-53: SI-10 (information input validation). See:
# docs/compliance/nist-sp800-53-rev5-mapping.md
module OscalRequiredFlagsOverlay
  ISSUE = "https://github.com/usnistgov/OSCAL/issues/2312"

  # The releases whose JSON Schemas carry the defect.
  RELEASES = %w[1.2.0 1.2.1 1.2.2 1.2.3].freeze

  # Each definition (by its name after the model prefix), the object within it
  # that lost its list, and the list 1.1.3 requires there.
  TARGETS = [
    { definition: "oscal-control-common:parameter", path: [], required: %w[id] },
    { definition: "oscal-metadata:metadata", path: %w[properties parties items], required: %w[uuid type] },
    { definition: "oscal-profile:import", path: [], required: %w[href] },
    { definition: "oscal-profile:modify", path: %w[properties set-parameters items], required: %w[param-id] },
    { definition: "oscal-assessment-common:assessment-subject", path: [], required: %w[type] }
  ].freeze

  extend self

  def applies_to?(release) = RELEASES.include?(release.to_s)

  # The TARGETS this schema defines, each with the definition key and the
  # object the list goes on.
  def targets_in(schema)
    definitions = schema["definitions"] || {}
    TARGETS.flat_map do |target|
      definitions.filter_map do |key, definition|
        next unless key.end_with?("-#{target[:definition]}")

        node = target[:path].empty? ? definition : definition.dig(*target[:path])
        target.merge(key: key, node: node) if node.is_a?(Hash)
      end
    end
  end

  # A copy of `schema` with the lists restored when `release` carries the
  # defect; `schema` itself otherwise. The argument is never modified.
  def apply(schema, release)
    return schema unless applies_to?(release)

    schema.deep_dup.tap do |copy|
      targets_in(copy).each { |target| target[:node]["required"] = Array(target[:node]["required"]) | target[:required] }
    end
  end
end
