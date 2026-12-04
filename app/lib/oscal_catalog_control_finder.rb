# frozen_string_literal: true

# Finds one control, by lowercase id, in an OSCAL catalog's JSON tree: the
# catalog's top-level controls, their nested (enhancement) controls, and every
# group's controls and sub-groups, depth first in document order.
#
# One definition for the catalog-part and assessment-objective extractors,
# which each carried an identical copy (#1401).
module OscalCatalogControlFinder
  extend self

  # @param groups [Array<Hash>] OSCAL `groups`
  # @param controls [Array<Hash>] OSCAL `controls`
  # @param target [String] the control id, already downcased
  # @return [Hash, nil] the control's JSON node
  def find(groups, controls, target)
    in_controls(controls, target) ||
      groups.lazy.filter_map { |group| find(group["groups"] || [], group["controls"] || [], target) }.first
  end

  def in_controls(controls, target)
    controls.lazy.filter_map do |ctrl|
      ctrl["id"].to_s.downcase == target ? ctrl : in_controls(ctrl["controls"] || [], target)
    end.first
  end
end
