# frozen_string_literal: true

require "csv"

# sparc-8gw — writes a boundary's FedRAMP VDR/VER migration Progress Report:
# the "Mini-SDR" (format 0.2.0, FedrampVdrMigrationSchema) that FedRAMP
# requires of every provider not fully migrated to the VDR/VER rules
# (FedRAMP notice NTC-0017), in JSON and in FedRAMP's 22-column CSV.
#
#   metadata   the format and the rules release SPARC reads; the provider
#              name, service name and FedRAMP ID from the boundary's FedRAMP
#              section; its certification type and class; the date
#   responses  one per rule, in FedRAMP's order. Status and explanation are
#              the rule's own answer (FedrampStatement: Implemented becomes
#              Fully Implemented; the implementation text is the
#              explanation); the plan, risks and compensations, and the
#              provider's explicit Not Applicable, are its progress_report.
#              The other framework's rule, which does not apply and which
#              FedRAMP's schema requires to be Not Applicable, says so in
#              FedRAMP's own terms.
#
# Owner decisions 2026-12-26: nothing is defaulted. An incomplete set is
# refused with what is missing (#gaps), and the report is validated against
# the vendored schema before it is returned. The answers given under another
# FedRAMP rules release, or with none recorded, are listed apart
# (#to_review, sparc-k26.1) and never stop the report.
#
# NIST SP 800-53: CA-5 (corrective action plans), CA-7 (continuous
# monitoring), RA-5, SI-10 (output validated against the pinned schema).
class FedrampVdrProgressReportService
  DOCUMENT_TYPE = "vdr-migration-progress-report"
  FULLY = "Fully Implemented"
  PARTIALLY = "Partially Implemented"
  NOT_IMPLEMENTED = "Not Implemented"
  # SPARC's statement status -> FedRAMP's implementation status. The last two
  # are spelled the same in both.
  STATUS = { "Implemented" => FULLY, PARTIALLY => PARTIALLY, NOT_IMPLEMENTED => NOT_IMPLEMENTED }.freeze
  NOT_APPLICABLE = FedrampVdrMigrationSchema::NOT_APPLICABLE
  WITH_RISKS = [ PARTIALLY, NOT_IMPLEMENTED ].freeze
  # The plan fields each plan status takes (FedRAMP's correctiveActionPlan).
  CAP_FIELDS = {
    "Planned" => %w[cap_target_date cap_explanation cap_confidence],
    "In Progress" => %w[cap_target_date cap_explanation cap_confidence],
    "Completed" => %w[cap_completed_date cap_explanation],
    "Pending Plan" => [],
    NOT_APPLICABLE => []
  }.freeze
  CAP_KEYS = { "cap_target_date" => "capTargetDate", "cap_explanation" => "capExplanation",
               "cap_confidence" => "capConfidence", "cap_completed_date" => "capCompletedDate" }.freeze
  RISK_KEYS = { "customer_risk" => "customerRisk", "provider_compensation" => "providerCompensation",
                "agency_compensation" => "agencyCompensation" }.freeze
  METADATA_FIELDS = { "provider_name" => "provider name", "service_name" => "service name",
                      "package_id" => "FedRAMP ID" }.freeze

  # The answers are not complete enough to file; #gaps says what is missing.
  class Incomplete < FedrampVulnerabilityReportService::Error
    attr_reader :gaps

    def initialize(gaps)
      @gaps = gaps
      super("The VDR/VER migration Progress Report is not complete: #{gaps.join('; ')}")
    end
  end

  # The forms FedRAMP takes it in.
  FORMATS = %w[json csv].freeze

  class UnknownFormat < FedrampVulnerabilityReportService::Error; end

  def self.call(boundary) = new(boundary).call

  # The format asked for, json when none: one definition for the web and API.
  def self.format!(value)
    format = value.to_s.presence || FORMATS.first
    raise UnknownFormat, "format must be #{FORMATS.join(' or ')}" unless FORMATS.include?(format)

    format
  end

  def initialize(boundary, as_of: Date.current)
    @boundary = boundary
    @as_of = as_of
  end

  def call
    found = gaps
    raise Incomplete, found if found.any?

    validated!({ "metadata" => metadata, "responses" => responses })
  end

  # FedRAMP's CSV form: one row per rule, the metadata on every row. Pass the
  # document #call returned to write the CSV of that same report.
  def csv(doc = call)
    CSV.generate do |out|
      out << FedrampVdrMigrationSchema.csv_columns
      doc["responses"].each { |rule_id, response| out << csv_row(doc["metadata"], rule_id, response) }
    end
  end

  # What the report still needs before it can be filed, as sentences; empty
  # when none. The profile and the rules release come first: until they are
  # settled the rules cannot be judged.
  def gaps
    profile = profile_gaps
    return profile if profile.any?

    metadata_gaps + rule_gaps
  end

  # sparc-k26.1 — the answers the report carries that were given under another
  # FedRAMP rules release, or with none recorded.
  def to_review = FedrampCountedList.release_review(answered_rule_ids.filter_map { |id| answers[id] })

  private

  def framework = @boundary.fedramp_profile.first
  def klass = @boundary.fedramp_profile.last

  def profile_gaps
    return [ "Set the FedRAMP certification type, path and class" ] unless @boundary.fedramp_profile_complete?

    schema = FedrampVdrMigrationSchema
    unless schema.frameworks.include?(framework) && schema.classes(framework).include?(klass)
      offered = schema.frameworks.map { |f| "#{f} Classes #{schema.classes(f).to_sentence(last_word_connector: ' and ')}" }
      return [ "FedRAMP's Progress Report takes #{offered.join(' and ')}; this boundary is #{framework} Class #{klass}" ]
    end
    return [] if schema.rules_versions.include?(FedrampRules.version)

    [ "FedRAMP's Progress Report format #{schema.schema_version} does not accept the rules release SPARC reads, " \
      "#{FedrampRules.version} (it accepts #{schema.rules_versions.join(', ')})" ]
  end

  def metadata_gaps
    missing = METADATA_FIELDS.reject { |key, _| @boundary.fedramp_value(key).to_s.strip.present? }.values
    return [] if missing.empty?

    [ "Record the boundary's FedRAMP #{missing.to_sentence(last_word_connector: ' and ')} (its FedRAMP section)" ]
  end

  # One sentence per kind of gap, naming the rules, in FedRAMP's rule order.
  # Each key is "one|more than one|what is missing".
  def rule_gaps
    checks = {
      "VDR/VER rule|VDR/VER rules|not answered" => ->(s) { s.nil? || (s.status.nil? && !s.progress_not_applicable?) },
      "VDR/VER rule|VDR/VER rules|with no explanation (the answer's implementation text)" => ->(s) { s.implementation.blank? },
      "rule FedRAMP makes mandatory|rules FedRAMP makes mandatory|recorded as Not Applicable" => ->(s) { s.progress_not_applicable? && mandatory?(s.rule_id) },
      "rule Partially or Not Implemented|rules Partially or Not Implemented|with no corrective action plan" => ->(s) { with_risks?(s) && cap(s)["cap_status"].nil? },
      "corrective action plan|corrective action plans|with no status explanation" => ->(s) { cap_status(s) && cap(s)["cap_status_explanation"].blank? },
      "Planned or In Progress plan|Planned or In Progress plans|missing its target date, explanation or confidence" => lambda { |s|
        [ "Planned", "In Progress" ].include?(cap_status(s)) && CAP_FIELDS[cap_status(s)].any? { |k| cap(s)[k].blank? }
      },
      "Completed plan|Completed plans|missing its completed date or explanation" => lambda { |s|
        cap_status(s) == "Completed" && CAP_FIELDS["Completed"].any? { |k| cap(s)[k].blank? }
      },
      "rule Partially or Not Implemented|rules Partially or Not Implemented|missing the customer risk, provider compensation or agency compensation" =>
        ->(s) { with_risks?(s) && RISK_KEYS.keys.any? { |k| cap(s)[k].blank? } },
      "rule Fully Implemented|rules Fully Implemented|with a plan that is not Completed" =>
        ->(s) { status_of(s) == FULLY && cap_status(s) && cap_status(s) != "Completed" },
      "rule Not Applicable|rules Not Applicable|with a plan that is not Not Applicable" =>
        ->(s) { s.progress_not_applicable? && cap(s)["cap_status"] && cap(s)["cap_status"] != NOT_APPLICABLE },
      "rule FedRAMP makes mandatory|rules FedRAMP makes mandatory|with a plan that is Not Applicable" =>
        ->(s) { with_risks?(s) && mandatory?(s.rule_id) && cap(s)["cap_status"] == NOT_APPLICABLE }
    }
    unanswered_check = checks.keys.first
    checks.filter_map do |key, check|
      ids = answered_rule_ids.select do |id|
        statement = answers[id]
        key == unanswered_check ? check.(statement) : statement && !checks[unanswered_check].(statement) && check.(statement)
      end
      noun, plural, what = key.split("|")
      FedrampCountedList.counted(noun, ids, what, plural: plural) if ids.any?
    end
  end

  def metadata
    { "schemaVersion" => FedrampVdrMigrationSchema.schema_version, "rulesVersion" => FedrampRules.version,
      "providerName" => @boundary.fedramp_value("provider_name").to_s.strip,
      "offeringName" => @boundary.fedramp_value("service_name").to_s.strip,
      "framework" => framework, "class" => klass, "asOfDate" => @as_of.iso8601,
      "fedrampId" => @boundary.fedramp_value("package_id").to_s.strip }
  end

  def responses
    FedrampVdrMigrationSchema.rule_ids.to_h do |id|
      [ id, forced_not_applicable.include?(id) ? forced_response(id) : response(answers.fetch(id)) ]
    end
  end

  def response(statement)
    status = status_of(statement)
    entry = { "status" => status, "explanation" => statement.implementation.to_s.strip }
    plan = corrective_action_plan(statement, status)
    entry["correctiveActionPlan"] = plan if plan
    RISK_KEYS.each { |key, name| entry[name] = cap(statement)[key] if cap(statement)[key].present? }
    entry
  end

  def corrective_action_plan(statement, status)
    plan_status = status == NOT_APPLICABLE ? NOT_APPLICABLE : cap(statement)["cap_status"]
    return nil unless plan_status

    plan = { "capStatus" => plan_status, "capStatusExplanation" => cap(statement)["cap_status_explanation"] }
    CAP_FIELDS.fetch(plan_status).each { |key| plan[CAP_KEYS.fetch(key)] = cap(statement)[key] }
    plan
  end

  # The other framework's rule, in FedRAMP's own scoping: owner decision 2,
  # "the forced one gets a fixed explanation citing FedRAMP's rule".
  def forced_response(id)
    other = (FedrampVdrMigrationSchema.frameworks - [ framework ]).first
    sentence = "#{id} applies only to #{other} offerings (FedRAMP Consolidated Rules #{FedrampRules.version})."
    { "status" => NOT_APPLICABLE, "explanation" => sentence,
      "correctiveActionPlan" => { "capStatus" => NOT_APPLICABLE, "capStatusExplanation" => sentence } }
  end

  def csv_row(meta, rule_id, response)
    plan = response["correctiveActionPlan"] || {}
    values = meta.merge("ruleId" => rule_id).merge(response.except("correctiveActionPlan")).merge(plan)
    FedrampVdrMigrationSchema.csv_columns.map { |column| values[column]&.to_s }
  end

  def status_of(statement) = statement.progress_not_applicable? ? NOT_APPLICABLE : STATUS[statement.status]
  def with_risks?(statement) = WITH_RISKS.include?(status_of(statement))
  def cap(statement) = statement.progress_report.to_h

  # The plan status the report writes: Not Applicable for a Not Applicable
  # rule, else the one recorded.
  def cap_status(statement) = statement.progress_not_applicable? ? NOT_APPLICABLE : cap(statement)["cap_status"]

  def mandatory?(rule_id)
    FedrampVdrMigrationSchema.mandatory_rule_ids.include?(rule_id) ||
      FedrampVdrMigrationSchema.profile_mandatory_rule_ids(framework, klass).include?(rule_id)
  end

  def forced_not_applicable = @forced ||= FedrampVdrMigrationSchema.forced_not_applicable_rule_ids(framework, klass)

  # The rules the provider answers: all 37 but the other framework's.
  def answered_rule_ids = FedrampVdrMigrationSchema.rule_ids - forced_not_applicable

  def answers
    @answers ||= @boundary.fedramp_statements.where(kind: FedrampRules::FRR, rule_id: FedrampVdrMigrationSchema.rule_ids)
                          .index_by(&:rule_id)
  end

  def validated!(doc)
    errors = FedrampVdrMigrationSchema.errors(doc)
    raise FedrampVulnerabilityReportService::InvalidReport.new(DOCUMENT_TYPE, errors) if errors.any?

    doc
  end
end
