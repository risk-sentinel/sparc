# frozen_string_literal: true

# sparc-k26.1 — the FedRAMP Consolidated Rules release (FedrampRules.version,
# e.g. "CR26.v33") a FedRAMP record was saved under, for point-in-time review
# (owner 2026-12-26). SPARC sets it on every save that changes the record; a
# save that changes nothing keeps it, so it never claims a re-confirmation
# nobody made, and a value a caller sends is discarded. A record saved before
# this existed keeps nil: "release not recorded".
#
# NIST SP 800-53: AU-3 (content of records: what the answer was made
# against), CM-3 (the rules release is part of the configuration it answers).
module FedrampRulesVersioned
  extend ActiveSupport::Concern

  # Changes that do not make a record an answer under the current release.
  BOOKKEEPING = %w[rules_version updated_at updated_by_id].freeze

  included do
    before_save :stamp_rules_version
  end

  private

  def stamp_rules_version
    if new_record? || (changed - BOOKKEEPING).any?
      self.rules_version = FedrampRules.version
    else
      restore_attributes([ :rules_version ])
    end
  end
end
