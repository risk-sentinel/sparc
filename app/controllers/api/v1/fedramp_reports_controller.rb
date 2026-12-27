# frozen_string_literal: true

# #1354 / #1384 — the boundary's FedRAMP vulnerability reports, written by
# FedrampVulnerabilityReportService:
#
#   GET /api/v1/authorization_boundaries/:id/fedramp/vulnerability_detail_report  (VER-RPT-VDT)
#   GET /api/v1/authorization_boundaries/:id/fedramp/accepted_vulnerability_info  (VER-RPT-AVI)
#       [?from=ISO8601&to=ISO8601]   default: the 30 days ending now
#   GET /api/v1/authorization_boundaries/:id/fedramp/historical_ver_activity      (VER-TFR-MRH, #1390)
#       [?from=ISO8601&to=ISO8601]   default: the 12 months ending now
#   GET /api/v1/authorization_boundaries/:id/fedramp/certification_package_overview (FRC-CSO-PKG, #1390)
#       written by FedrampPackageOverviewService; names no overview address
#   GET /api/v1/authorization_boundaries/:id/fedramp/progress_report[?format=csv]  (sparc-8gw)
#       FedRAMP's VDR/VER migration Progress Report (Mini-SDR, NTC-0017), by
#       FedrampVdrProgressReportService; 422 with the gaps while incomplete;
#       X-SPARC-Progress-To-Review counts the answers given under another
#       FedRAMP rules release, or with none recorded
#   GET /api/v1/authorization_boundaries/:id/fedramp/security_decision_record      (SDR-CSO-FRR, #1390)
#       written by FedrampSecurityDecisionRecordService from what is recorded;
#       the X-SPARC-SDR-Gaps header counts what FedRAMP still requires of it;
#       X-SPARC-SDR-To-Review counts the answers it carries that were given
#       under another FedRAMP rules release, or with none recorded (sparc-k26.1)
#
# The response body IS the FedRAMP document (not wrapped), with `$schema`
# naming the FedRAMP schema it validates against.
#
#   422 — the boundary has no FedRAMP Certification Package Overview address,
#         or the period is not usable; for the overview, the boundary does not
#         yet record a field it requires (the message lists them);
#   502 — SPARC built a report that fails its own FedRAMP schema or
#         completeness check. It is never returned: the fault is SPARC's, not
#         the caller's (as Api::V1::TranslationsController refuses invalid OSCAL).
#
# Permission: `evidence.read` on the boundary, or an instance administrator.
# Each download is audited.
#
# NIST SP 800-53: RA-5, CA-7, CA-5, SI-2 (the reports), AC-3 / AC-6
# (boundary-scoped permission), AU-12 (each download audited).
class Api::V1::FedrampReportsController < Api::V1::BaseController
  UUID_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  include RequiresFedramp
  include FedrampDocumentRelease

  before_action :set_boundary
  before_action :authorize_read!
  before_action :require_fedramp!

  rescue_from FedrampVulnerabilityReportService::MissingPackageOverview,
              FedrampVulnerabilityReportService::InvalidPeriod,
              FedrampPackageOverviewService::Incomplete,
              FedrampVdrProgressReportService::UnknownFormat do |e|
    render json: { error: e.message }, status: :unprocessable_content
  end

  rescue_from FedrampVdrProgressReportService::Incomplete do |e|
    render json: { error: e.message, details: e.gaps }, status: :unprocessable_content
  end

  rescue_from FedrampVulnerabilityReportService::InvalidReport do |e|
    render json: {
      error: "SPARC produced an invalid report",
      document_type: e.document_type,
      details: e.errors,
      note: "SPARC validates every FedRAMP report it writes against the pinned FedRAMP schema and will not " \
            "return an invalid one. This is a defect in SPARC, not in the request."
    }, status: :bad_gateway
  end

  # GET .../fedramp/vulnerability_detail_report
  def vulnerability_detail_report
    doc = FedrampVulnerabilityReportService.vulnerability_detail_report(@boundary, from: params[:from], to: params[:to])
    audit("fedramp_vulnerability_detail_report_exported", doc, doc["vulnerabilities"].size)
    render_fedramp_document(doc, "vdr")
  end

  # GET .../fedramp/accepted_vulnerability_info
  def accepted_vulnerability_info
    doc = FedrampVulnerabilityReportService.accepted_vulnerability_info(@boundary, from: params[:from], to: params[:to])
    audit("fedramp_accepted_vulnerability_info_exported", doc, doc["acceptedVulnerabilities"].size)
    render_fedramp_document(doc, "avi")
  end

  # GET .../fedramp/historical_ver_activity
  def historical_ver_activity
    doc = FedrampVulnerabilityReportService.historical_ver_activity(@boundary, from: params[:from], to: params[:to])
    count = doc["activeVulnerabilities"].size + doc["acceptedVulnerabilities"].size
    audit("fedramp_historical_ver_activity_exported", doc, count)
    render_fedramp_document(doc, "ver-history")
  end

  # GET .../fedramp/certification_package_overview
  def certification_package_overview
    doc = FedrampPackageOverviewService.call(@boundary)
    audit_fedramp_document("fedramp_certification_package_overview_exported",
                           { authorization_boundary_id: @boundary.id, contacts: doc["contactInformation"].size })
    render_fedramp_document(doc, "package-overview")
  end

  # GET .../fedramp/security_decision_record
  def security_decision_record
    service = FedrampSecurityDecisionRecordService.new(@boundary)
    doc = service.call
    gaps = service.gaps
    to_review = service.to_review
    audit_fedramp_document("fedramp_security_decision_record_exported",
                           { authorization_boundary_id: @boundary.id, version: doc.dig("metadata", "version"),
                             requirements: doc["fedRampRequirements"].size, gaps: gaps.size,
                             to_review: to_review.size })
    response.headers["X-SPARC-SDR-Gaps"] = gaps.size.to_s
    response.headers["X-SPARC-SDR-To-Review"] = to_review.size.to_s
    render_fedramp_document(doc, "sdr")
  end

  # GET .../fedramp/progress_report[?format=csv]
  def progress_report
    format = FedrampVdrProgressReportService.format!(params[:format])
    service = FedrampVdrProgressReportService.new(@boundary)
    doc = audit_progress_report(service, format)
    response.headers["X-SPARC-Progress-To-Review"] = service.to_review.size.to_s
    return send_fedramp_csv(service.csv(doc), "vdr-progress", disposition: "inline") if format == "csv"

    render_fedramp_document(doc, "vdr-progress")
  end

  private

  # The historical activity carries no reportPeriod; its generatedAt is
  # recorded instead.
  def audit(action, doc, count)
    audit_fedramp_document(action, { authorization_boundary_id: @boundary.id, vulnerabilities: count,
                                     from: doc.dig("reportPeriod", "from"), to: doc.dig("reportPeriod", "to"),
                                     generated_at: doc["generatedAt"] }.compact)
  end

  def set_boundary
    key = params[:id].to_s
    @boundary =
      if key.match?(/\A\d+\z/)
        AuthorizationBoundary.find(key)
      elsif key.match?(UUID_FORMAT)
        AuthorizationBoundary.find_by(uuid: key.downcase) || AuthorizationBoundary.find_by!(slug: key)
      else
        AuthorizationBoundary.find_by!(slug: key)
      end
  end

  def authorize_read!
    return if current_user.instance_administrator?
    return if current_user.has_permission?("evidence.read", authorization_boundary_id: @boundary.id)

    raise NotAuthorizedError, "Not authorized to read this boundary's FedRAMP reports"
  end
end
