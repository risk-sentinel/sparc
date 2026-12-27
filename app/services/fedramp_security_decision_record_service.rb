# frozen_string_literal: true

# #1390 — writes a boundary's FedRAMP Security Decision Record (SDR-CSO-FRR,
# SDR-CSO-MTD, SDR-CSX-KSI) from what SPARC records:
#
#   metadata            version: the boundary's fedramp_sdr_version (it counts
#                       each change to its statements; the schema's version is
#                       a free string); lastUpdated: the newest statement or
#                       SSP change; updateSource: this SPARC
#   portsAndProtocols   the SSP components' OSCAL protocols: one entry per
#                       protocol and port range (encryption and purpose from
#                       the component when it records them)
#   securityControls    the SSP's controls: status from their statements,
#                       description from their implementation prose, parameter
#                       values from their set-parameters. For Rev5, FedRAMP's
#                       assigned value fills a parameter the SSP leaves unset
#                       (FRC-CSF-ACP)
#   fedRampRequirements the boundary's answered FedRAMP rules that apply to
#                       its profile (FedrampStatement, kind frr)
#   keySecurityIndicators its answered KSIs (kind ksi)
#
# The record is written from whatever is recorded, and validated against the
# pinned schema and for completeness before it is returned. What FedRAMP still
# requires of it is listed separately (#gaps): unanswered rules, unanswered
# KSIs for 20x, Rev5 baseline controls missing from the SSP (FRC-CSF-BSL), and
# ports and protocols. The answers it carries that were given under another
# FedRAMP rules release, or with none recorded, are listed apart (#to_review,
# sparc-k26.1): they are for the receiver to check, not missing, and nothing
# in that list blocks the record.
#
# NIST SP 800-53: PL-2 (security documentation), CA-2, CM-7 (ports and
# protocols), SI-10 (output validated against the pinned schema).
class FedrampSecurityDecisionRecordService
  DOCUMENT_TYPE = FedrampStatement::DOCUMENT_TYPE
  # Each SPARC implementation status as the SDR's controlImplementationStatus
  # (SDR 1.1.2, FedRAMP/schemas 5ab5b8a; FedRAMP's Rev5 SDR rule lists the same
  # five). One entry per SspControlStatement::IMPLEMENTATION_STATUSES value.
  NOT_APPLICABLE = "not-applicable"
  PARTIALLY_IMPLEMENTED = "Partially Implemented"
  STATUS = { "implemented" => "Implemented", "partial" => PARTIALLY_IMPLEMENTED, "planned" => "Planned",
             "alternative" => "Alternative Implementation", NOT_APPLICABLE => "Not Applicable" }.freeze
  GAP_SAMPLE = 10
  # sparc-8rw — how readiness names a KSI FedRAMP does not make MUST (ksi_gaps).
  # Any other force FedRAMP's schema allows (MUST NOT, SHOULD NOT) is named by
  # the force alone, in the parenthesis.
  FORCE_WORDS = { "SHOULD" => "recommended", "MAY" => "optional" }.freeze

  def self.call(boundary) = new(boundary).call

  def initialize(boundary)
    @boundary = boundary
  end

  def call
    doc = header.merge(
      "metadata" => metadata,
      "portsAndProtocols" => ports_and_protocols,
      "securityControls" => security_controls,
      "fedRampRequirements" => requirements,
      "keySecurityIndicators" => indicators
    )
    validated!(doc.reject { |k, v| v.is_a?(Array) && v.empty? && k != "fedRampRequirements" })
  end

  # What FedRAMP still requires of the record, as sentences; empty when none.
  def gaps
    type, _path, klass = @boundary.fedramp_profile
    list = []
    list << "Set the FedRAMP certification type, path and class" unless @boundary.fedramp_profile_complete?
    list << "Link an SSP to the boundary" if ssp.nil?
    unanswered = @boundary.fedramp_applicable_rules.map(&:id) - answered(FedrampRules::FRR).keys
    list << counted("FedRAMP rule", unanswered, "not answered") if unanswered.any?
    list.concat(ksi_gaps) if type == "20x"
    if type == "Rev5" && klass.present?
      missing = FedrampRules.rev5_baseline(klass) - controls.keys
      list << counted("Rev5 Class #{klass} baseline control", missing, "not in the SSP") if missing.any?
    end
    list << "No ports and protocols recorded on the SSP's components" if ports_and_protocols.empty?
    list
  end

  # sparc-k26.1 — the answers the record carries that were not given under the
  # release in force, as sentences: one per other release (oldest name first),
  # then those with no release recorded. Empty when none. Not part of #gaps.
  def to_review
    current = FedrampRules.version
    stale = (carried(FedrampRules::FRR) + carried(FedrampRules::KSI)).reject { |s| s.rules_version == current }
    unrecorded, other = stale.partition { |s| s.rules_version.nil? }
    list = other.group_by(&:rules_version).sort.map do |release, answers|
      counted("answer", answers.map(&:rule_id), "given under another release (#{release})")
    end
    list << counted("answer", unrecorded.map(&:rule_id), "with no release recorded") if unrecorded.any?
    list
  end

  private

  def header
    FedrampVulnerabilityReportService.new(@boundary).header(DOCUMENT_TYPE)
  end

  def metadata
    times = [ @boundary.fedramp_statements.maximum(:updated_at), ssp&.updated_at, @boundary.updated_at ].compact
    { "version" => @boundary.fedramp_sdr_version.to_s,
      "lastUpdated" => times.max.utc.iso8601,
      "updateSource" => "SPARC #{SparcConfig::VERSION}, boundary #{@boundary.uuid}" }
  end

  def ssp = (@ssp ||= @boundary.ssp_document)

  def ports_and_protocols
    @ports_and_protocols ||= Array(ssp&.ssp_components).flat_map do |component|
      props = Array(component.props_data).to_h { |p| [ p["name"].to_s, p["value"] ] }
      Array(component.protocols_data).flat_map do |protocol|
        ranges = Array(protocol["port-ranges"]).presence || [ {} ]
        ranges.map do |range|
          { "serviceName" => [ component.title, protocol["title"].presence || protocol["name"] ].compact_blank.join(": "),
            "portNumber" => port_number(range), "transportProtocol" => range["transport"],
            "encryption" => props["encryption"], "purpose" => component.purpose.presence || component.description.presence
          }.compact_blank
        end
      end
    end
  end

  def port_number(range)
    return nil if range["start"].blank?

    range["end"].present? && range["end"] != range["start"] ? "#{range['start']}-#{range['end']}" : range["start"].to_s
  end

  # The SSP's controls by catalog id, with their statements.
  def controls
    @controls ||= begin
      return {} if ssp.nil?

      ssp.ssp_controls.includes(:ssp_control_statements).to_h { |c| [ c.control_id.to_s.downcase, c ] }
    end
  end

  def security_controls
    type, _path, klass = @boundary.fedramp_profile
    wanted = type == "Rev5" && klass.present? ? FedrampRules.rev5_baseline(klass) | controls.keys : controls.keys
    wanted.filter_map { |id| controls[id] && control_entry(id, controls[id], fill_parameters: type == "Rev5") }
  end

  def control_entry(id, control, fill_parameters:)
    statements = control.ssp_control_statements.sort_by(&:row_order)
    params = statements.flat_map { |s| Array(s.set_parameters_data) }
                       .select { |p| p.is_a?(Hash) && p["param-id"].present? }
                       .to_h { |p| [ p["param-id"], Array(p["values"]).join(", ") ] }
    params = FedrampRules.control_parameters.fetch(id, {}).merge(params) if fill_parameters
    prose = statements.filter_map { |s| s.implementation_prose.presence }.join("\n\n")
    { "controlId" => fedramp_control_id(id),
      "parameterValues" => params.compact_blank.map { |pid, value| { "parameterId" => pid, "parameterValue" => value } },
      "controlImplementationStatus" => control_status(statements),
      "controlImplementationDescription" => prose.presence }.compact.reject { |_, v| v == [] }
  end

  # Not-applicable statements are set aside when others have a status; if the
  # rest agree, the control takes their status, and any other mix is Partially
  # Implemented. All not applicable → Not Applicable; nothing recorded →
  # omitted. (Owner-decided 2026-12-13.)
  def control_status(statements)
    states = statements.map(&:implementation_status).compact_blank.uniq
    return nil if states.empty?

    applicable = states - [ NOT_APPLICABLE ]
    return STATUS[NOT_APPLICABLE] if applicable.empty?
    return STATUS.fetch(applicable.first) if applicable.size == 1

    PARTIALLY_IMPLEMENTED
  end

  # "ac-2.1" => "AC-2(1)"
  def fedramp_control_id(id)
    base, enhancement = id.split(".", 2)
    "#{base.upcase}#{"(#{enhancement})" if enhancement}"
  end

  def answered(kind)
    @answered ||= {}
    @answered[kind] ||= @boundary.fedramp_statements.where(kind: kind).reject(&:blank_statement?).index_by(&:rule_id)
  end

  # The answers the record carries, in FedRAMP's order: the rules that apply
  # to the profile, and every KSI FedRAMP's rules have.
  def carried(kind)
    ids = kind == FedrampRules::KSI ? FedrampRules.ksis.map(&:id) : @boundary.fedramp_applicable_rules.map(&:id)
    answered(kind).values_at(*ids).compact
  end

  def requirements
    carried(FedrampRules::FRR).map do |s|
      { "frrID" => s.rule_id, "frrImplementationStatus" => s.status,
        "frrImplementation" => lines(s.implementation), "frrValidation" => lines(s.validation),
        "frrAssessment" => lines(s.assessment) }.compact.reject { |k, v| v == [] && k != "frrImplementation" }
    end
  end

  def indicators
    carried(FedrampRules::KSI).map do |s|
      { "ksiId" => s.rule_id, "ksiImplementationStatus" => s.status,
        "ksiImplementation" => lines(s.implementation), "ksiValidation" => lines(s.validation),
        "ksiAssessment" => lines(s.assessment), "ksiTests" => Array(s.tests),
        "ksiEvidence" => Array(s.evidence).map { |e| evidence(e) } }.compact
    end
  end

  def evidence(entry)
    { "evidenceType" => entry["evidence_type"], "evidenceDescription" => entry["description"],
      "evidenceLocation" => entry["location"], "evidenceText" => entry["text"],
      "lastUpdated" => entry["last_updated"] }.compact_blank
  end

  # One statement per paragraph, as the schema's arrays of statements.
  def lines(text) = text.to_s.split(/\n\s*\n/).map(&:strip).compact_blank

  # sparc-8rw — the unanswered KSIs (SDR-CSX-KSI). With the class known, only
  # those FedRAMP makes MUST for it are required; the others are named apart,
  # by what FedRAMP's force makes them (MAY: optional). Until the class is
  # known, and for a KSI with no force for the class, they count as required.
  def ksi_gaps
    unanswered = FedrampRules.ksis.reject { |k| answered(FedrampRules::KSI).key?(k.id) }
    klass = @boundary.fedramp_ksi_class
    required, other = unanswered.partition { |k| k.force(klass).nil? || k.force(klass) == "MUST" }
    scope = klass ? "20x Class #{klass}" : "20x"
    gaps = []
    gaps << counted("Key Security Indicator", required.map(&:id), "not answered (required for #{scope})") if required.any?
    other.group_by { |k| k.force(klass) }.each do |force, ksis|
      noun = [ FORCE_WORDS[force], "Key Security Indicator" ].compact.join(" ")
      gaps << counted(noun, ksis.map(&:id), "not answered (#{force} for #{scope})")
    end
    gaps
  end

  def counted(noun, ids, what)
    sample = ids.first(GAP_SAMPLE).join(", ")
    more = ids.size > GAP_SAMPLE ? ", and #{ids.size - GAP_SAMPLE} more" : ""
    "#{ids.size} #{noun}#{'s' unless ids.size == 1} #{what}: #{sample}#{more}"
  end

  def validated!(doc) = FedrampVulnerabilityReportService.validated!(DOCUMENT_TYPE, doc)
end
