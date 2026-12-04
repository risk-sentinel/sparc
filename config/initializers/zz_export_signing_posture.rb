# frozen_string_literal: true

# #1423 — at boot, whether this instance signs its OSCAL exports.
#
#   * no key: a WARN, because consumers that verify exports before trusting
#     them (SPARC Horizon) will refuse what this instance sends;
#   * an unusable key: an ERROR, because every OSCAL JSON export will be
#     refused until it is fixed (ExportSigner never serves one unsigned).
#
# NIST 800-53: CM-6 (configuration reported at start-up), SC-12, SC-13.
Rails.application.config.after_initialize do
  # `assets:precompile` boots the app purely to build assets (#785).
  next if ENV["SECRET_KEY_BASE_DUMMY"].present?

  if !ExportSigner.configured?
    Rails.logger.warn("[SPARC] OSCAL exports are not signed: #{ExportSigner::KEY_ENV} is not set. " \
                      "Consumers that verify exports before trusting them will refuse them; " \
                      "see docs/ENVIRONMENT_VARIABLES.md.")
  elsif (problem = ExportSigner.configuration_problem)
    Rails.logger.error("[SPARC] OSCAL exports will be REFUSED: #{problem}.")
  else
    Rails.logger.info("[SPARC] OSCAL exports are signed (#{ExportSigner.key_id(ExportSigner.current_key)}).")
  end
end
