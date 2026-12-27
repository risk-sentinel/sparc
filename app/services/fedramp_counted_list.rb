# frozen_string_literal: true

# One way to word what a FedRAMP document still lacks, or what to review in
# it: "3 FedRAMP rules not answered: A, B, C", naming at most SAMPLE ids. The
# Security Decision Record and the VDR/VER migration Progress Report both list
# their gaps this way (#1390, sparc-8gw).
module FedrampCountedList
  SAMPLE = 10

  module_function

  # `plural` names more than one when adding an s to `noun` does not
  # ("rules Partially Implemented", not "rule Partially Implementeds").
  def counted(noun, ids, what, plural: "#{noun}s")
    sample = ids.first(SAMPLE).join(", ")
    more = ids.size > SAMPLE ? ", and #{ids.size - SAMPLE} more" : ""
    "#{ids.size} #{ids.size == 1 ? noun : plural} #{what}: #{sample}#{more}"
  end

  # sparc-k26.1 — the answers given under another FedRAMP rules release, or
  # with none recorded, as sentences: one per other release (oldest name
  # first), then those with none. Empty when every answer was given under the
  # release in force. For the receiver to check; never a gap.
  def release_review(statements, current: FedrampRules.version)
    stale = statements.reject { |s| s.rules_version == current }
    unrecorded, other = stale.partition { |s| s.rules_version.nil? }
    list = other.group_by(&:rules_version).sort.map do |release, answers|
      counted("answer", answers.map(&:rule_id), "given under another release (#{release})")
    end
    list << counted("answer", unrecorded.map(&:rule_id), "with no release recorded") if unrecorded.any?
    list
  end
end
