# frozen_string_literal: true

# #1390 — a boundary's answer to each FedRAMP rule and Key Security Indicator
# (FedrampStatement), which its Security Decision Record carries:
#
#   GET /api/v1/authorization_boundaries/:id/fedramp_statements[?kind=frr|ksi]
#       every rule that applies to the boundary's certification profile (or
#       every KSI), each with its statement (null when not answered)
#   GET /api/v1/authorization_boundaries/:id/fedramp_statements/:kind/:rule_id
#   PUT /api/v1/authorization_boundaries/:id/fedramp_statements/:kind/:rule_id
#       record it: 201 the first time, 200 after; only the fields sent change
#
# 422 when FedRAMP is not enabled for the boundary, for a rule that does not
# apply to it, or for a value the SDR schema does not allow.
#
# Reading needs evidence.read on the boundary, recording evidence.write, or
# an instance administrator. Each change is audited.
#
# NIST SP 800-53: PL-2, CA-2, AC-3 / AC-6, AU-12.
class Api::V1::FedrampStatementsController < Api::V1::BaseController
  include FedrampApiResource

  before_action :set_boundary
  before_action :authorize_read!, only: %i[index show]
  before_action :authorize_write!, only: :update
  before_action :require_fedramp!

  rescue_from FedrampStatementService::Error do |e|
    render json: { error: e.message }, status: :unprocessable_content
  end

  # GET .../fedramp_statements[?kind=frr|ksi]
  # `orphaned` (sparc-2ud): the boundary's answers to rules that no longer
  # apply (reason "removed" or "not_applicable"), kept and reported, read-only.
  def index
    kind = params[:kind].presence || FedrampRules::FRR
    entries = service.entries(kind)
    orphans = service.orphaned(kind)
    type, path, klass = @boundary.fedramp_profile
    render json: {
      data: entries.map { |e| serialize(kind, e.rule, e.statement) },
      orphaned: orphans.map { |o| { kind: kind, rule_id: o.rule_id, reason: o.reason.to_s, answer: answer_json(o.statement) } },
      meta: { kind: kind, certification_type: type, certification_path: path, certification_class: klass,
              sdr_version: @boundary.fedramp_sdr_version, rules_version: FedrampRules.version,
              total: entries.size, answered: entries.count(&:statement), orphaned: orphans.size }
    }
  end

  # GET .../fedramp_statements/:kind/:rule_id
  def show
    rule = service.find!(params[:kind], params[:rule_id])
    statement = @boundary.fedramp_statements.find_by(kind: params[:kind], rule_id: rule.id)
    render json: { data: serialize(params[:kind], rule, statement) }
  end

  # PUT .../fedramp_statements/:kind/:rule_id
  def update
    result = service.record(kind: params[:kind], rule_id: params[:rule_id], attributes: statement_params,
                            user: current_user)
    audit_log("fedramp_statement_recorded", subject: @boundary,
              metadata: { authorization_boundary_id: @boundary.id, kind: params[:kind], rule_id: params[:rule_id],
                          created: result.created, changed: result.changes, status: result.statement.status })
    render json: { data: serialize(params[:kind], service.find!(params[:kind], params[:rule_id]), result.statement) },
           status: result.created ? :created : :ok
  end

  private

  def service = (@service ||= FedrampStatementService.new(@boundary))

  def statement_params
    # FedrampStatementService::FIELDS, KSI_FIELDS and FRR_FIELDS, spelled out
    # so bin/api_postman_check.rb can read the body this endpoint takes.
    body = permit_strictly(:fedramp_statement, :status, :implementation, :validation, :assessment,
                           tests: [], evidence: FedrampStatement::EVIDENCE_KEYS,
                           progress_report: FedrampStatement::PROGRESS_KEYS).to_h
    refuse_unknown_progress_keys!
    body
  end

  # sparc-8gw — permit_strictly checks the top-level fields; a key inside
  # progress_report the report does not have is refused too, never dropped.
  def refuse_unknown_progress_keys!
    sent = params.dig(:fedramp_statement, :progress_report)
    return unless sent.respond_to?(:to_unsafe_h)

    unknown = sent.to_unsafe_h.keys.map(&:to_s) - FedrampStatement::PROGRESS_KEYS
    return if unknown.empty?

    name = ->(key) { "progress_report.#{key}" }
    raise UnrecognizedFields.new(unknown.map(&name), FedrampStatement::PROGRESS_KEYS.map(&name))
  end

  def serialize(kind, rule, statement)
    base = { kind: kind, rule_id: rule.id, name: rule.name, statement: rule.statement }
    # sparc-8rw — a KSI's force is the one for the boundary's 20x class, nil without one.
    kind_fields = if kind == FedrampRules::KSI
      { theme: rule.theme, controls: rule.controls, force: rule.force(@boundary.fedramp_ksi_class) }
    else
      { family: rule.family, force: rule.force }
    end
    base.merge!(kind_fields)
    base.merge(answer: statement && answer_json(statement))
  end

  def answer_json(statement)
    { status: statement.status, implementation: statement.implementation, validation: statement.validation,
      assessment: statement.assessment, tests: statement.tests, evidence: statement.evidence,
      updated_at: statement.updated_at&.iso8601, updated_by_id: statement.updated_by_id,
      rules_version: statement.rules_version, progress_report: statement.progress_report }
  end

  def authorize_read!
    authorize_boundary_permission!("evidence.read", "Not authorized to read this boundary's FedRAMP statements")
  end

  def authorize_write!
    authorize_boundary_permission!("evidence.write", "Not authorized to record this boundary's FedRAMP statements")
  end
end
