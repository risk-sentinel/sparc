# frozen_string_literal: true

# A FedRAMP Consolidated Rules release by FedRAMP's own name for it
# (sparc-2ud). CR26 records the baseline and a two-digit version apart
# (info.meta.baseline "CR26", info.version "33") and names the release
# "CR26.v33" in its changelog, tags and ZIPs. The 2026.11.02.01 format has no
# baseline: its version is the name.
#
# Plain Ruby, so that bin/ksi_upstream_diff.rb, which runs without Rails, and
# FedrampRules.version_of share this one definition.
module FedrampReleaseName
  module_function

  def of(rules)
    info = rules.is_a?(Hash) ? rules["info"] : nil
    return nil unless info.is_a?(Hash)

    number = info["version"]
    baseline = info["meta"].is_a?(Hash) ? info["meta"]["baseline"].to_s.strip : ""
    baseline.empty? ? number : "#{baseline}.v#{number}"
  end
end
