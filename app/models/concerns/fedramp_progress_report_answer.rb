# frozen_string_literal: true

# sparc-8gw — what a VDR/VER migration rule's answer adds for FedRAMP's
# Progress Report (the Mini-SDR, FedrampVdrProgressReportService), in one
# jsonb column, progress_report, beside the answer it extends: the answer's
# own status and implementation text are the Mini-SDR's status and
# explanation (owner decision 2026-12-26, "1 - a").
#
#   not_applicable            the provider's explicit Not Applicable (the
#                             answer then has no implementation status)
#   cap_status, cap_status_explanation, cap_target_date, cap_explanation,
#   cap_confidence, cap_completed_date
#                             the corrective action plan
#   customer_risk, provider_compensation, agency_compensation
#                             required by FedRAMP for a rule Partially or Not
#                             Implemented
#
# Assigning MERGES, as the boundary's FedRAMP package does: a key sent blank
# is removed, a key not sent is kept, so a partial API update never erases
# the rest. Values are checked against the vendored format here; whether the
# set is complete enough to file is the report's question, so an answer can
# be filled in over time.
#
# NIST SP 800-53: CA-5 (plan of action and milestones), SI-10.
module FedrampProgressReportAnswer
  extend ActiveSupport::Concern

  PROGRESS_TEXT_KEYS = %w[cap_status_explanation cap_explanation customer_risk provider_compensation
                          agency_compensation].freeze
  PROGRESS_DATE_KEYS = %w[cap_target_date cap_completed_date].freeze
  PROGRESS_KEYS = ([ "not_applicable", "cap_status", "cap_confidence" ] + PROGRESS_TEXT_KEYS + PROGRESS_DATE_KEYS).freeze
  PROGRESS_LABELS = { "cap_status" => "plan status", "cap_target_date" => "target date",
                      "cap_completed_date" => "completed date", "cap_confidence" => "confidence" }.freeze

  included do
    validate :progress_report_is_valid
  end

  def progress_report=(attrs)
    attrs = attrs.to_unsafe_h if attrs.respond_to?(:to_unsafe_h)
    merged = (self[:progress_report] || {}).dup
    (attrs || {}).each do |key, value|
      key = key.to_s
      next unless PROGRESS_KEYS.include?(key)

      value = normalize_progress_value(key, value)
      value.nil? ? merged.delete(key) : merged[key] = value
    end
    super(merged)
  end

  def progress_not_applicable? = progress_report.to_h["not_applicable"] == true

  def progress_rule? = kind == FedrampRules::FRR && FedrampVdrMigrationSchema.rule_ids.include?(rule_id)

  # FedRAMP's 14 rules that can never be Not Applicable, and the rule the
  # boundary's framework and class make mandatory.
  def progress_mandatory? = progress_mandatory_rule_ids.include?(rule_id)

  private

  def normalize_progress_value(key, value)
    return (ActiveModel::Type::Boolean.new.cast(value) ? true : nil) if key == "not_applicable"

    text = value.is_a?(Numeric) ? value : value.to_s.strip.presence
    return text unless key == "cap_confidence" && text.is_a?(String)

    Integer(text, exception: false) || Float(text, exception: false) || text
  end

  def progress_report_is_valid
    report = progress_report.to_h
    return if report.empty?
    return errors.add(:progress_report, "is recorded only for the VDR/VER migration rules") unless progress_rule?

    progress_values_are_valid(report)
    progress_not_applicable_is_allowed if progress_not_applicable?
  end

  def progress_values_are_valid(report)
    if report["cap_status"] && !FedrampVdrMigrationSchema.cap_statuses.include?(report["cap_status"])
      errors.add(:progress_report, "plan status must be one of: #{FedrampVdrMigrationSchema.cap_statuses.join(', ')}")
    end
    PROGRESS_DATE_KEYS.each do |key|
      next if report[key].nil? || SparcNamespaceProps.iso_date(report[key])

      errors.add(:progress_report, "#{PROGRESS_LABELS[key]} must be a date in the form YYYY-MM-DD")
    end
    confidence = report["cap_confidence"]
    unless confidence.nil? || (confidence.is_a?(Numeric) && confidence.between?(0, 100))
      errors.add(:progress_report, "confidence must be a number from 0 to 100")
    end
    PROGRESS_TEXT_KEYS.each do |key|
      next unless report[key].to_s.length > FedrampStatement::MAX_TEXT

      errors.add(:progress_report, "#{key.humanize(capitalize: false)} is too long (at most #{FedrampStatement::MAX_TEXT} characters)")
    end
  end

  # FedRAMP's 14 rules that can never be Not Applicable, and the rule the
  # boundary's framework and class make mandatory, refuse it.
  def progress_not_applicable_is_allowed
    if status.present?
      errors.add(:progress_report, "a rule that is Not Applicable has no implementation status; clear the status")
    end
    return unless progress_mandatory?

    errors.add(:progress_report, "#{rule_id} can never be Not Applicable (FedRAMP's Mini-SDR)")
  end

  def progress_mandatory_rule_ids
    type, _path, klass = authorization_boundary&.fedramp_profile
    FedrampVdrMigrationSchema.mandatory_rule_ids + FedrampVdrMigrationSchema.profile_mandatory_rule_ids(type, klass)
  end
end
