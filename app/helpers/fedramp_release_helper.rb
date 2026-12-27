# frozen_string_literal: true

# sparc-k26.1 — the line a FedRAMP record's screen shows naming the FedRAMP
# rules release it was saved under (owner 2026-12-26): a verb per record
# type, the release in force too when the record's is another, and "Release
# not recorded" for a record saved before SPARC stored it. Nothing is
# inferred: the release named is the one stored on the record.
#
# NIST SP 800-53: AU-3 (content of records).
module FedrampReleaseHelper
  RELEASE_VERBS = {
    "FedrampStatement" => "Answered",
    "FedrampIncident" => "Recorded",
    "FedrampSignificantChange" => "Recorded",
    "FedrampOngoingReport" => "Issued",
    "FedrampVulnerabilityEvaluation" => "Evaluated"
  }.freeze

  def fedramp_release_text(record)
    verb = RELEASE_VERBS.fetch(record.class.name)
    release = record.rules_version
    return "Release not recorded" if release.nil?

    current = FedrampRules.version
    release == current ? "#{verb} under #{release}" : "#{verb} under #{release} · the rules are now #{current}"
  end

  def fedramp_release_line(record, css: "small text-muted mb-1")
    tag.p(fedramp_release_text(record), class: css, data: { testid: "fedramp-release" })
  end
end
