# frozen_string_literal: true

# sparc-k26.1 — names the FedRAMP rules release (FedrampRules.version, e.g.
# CR26.v33) a FedRAMP document was produced under, in the file name the
# document is saved as and in the audit event of its download. A reviewer can
# then tell, later, which release a file was written against.
#
# The release goes only in the file name and the audit event, never inside the
# document: FedRAMP's document schemas define no such field (owner 2026-12-26,
# "release appearance as proposed").
#
# A document generated now carries the release in force. A stored document (an
# issued Ongoing Certification Report) passes the release it was issued under;
# one issued before SPARC recorded releases has none, and its file name then
# carries no release rather than a guessed one.
#
# The including controller sets @boundary.
#
# NIST SP 800-53: AU-3 (content of audit records), AU-12.
module FedrampDocumentRelease
  extend ActiveSupport::Concern

  private

  def fedramp_document_filename(stem, release: FedrampRules.version, extension: "json")
    "#{[ "#{@boundary.slug || @boundary.uuid}-fedramp-#{stem}", release ].compact.join('-')}.#{extension}"
  end

  def audit_fedramp_document(action, metadata, release: FedrampRules.version)
    audit_log(action, subject: @boundary, metadata: metadata.merge(rules_version: release))
  end

  # Web: the browser saves the download under this name.
  def send_fedramp_document(doc, stem, release: FedrampRules.version)
    send_data JSON.pretty_generate(doc), filename: fedramp_document_filename(stem, release: release),
                                         type: "application/json", disposition: "attachment"
  end

  # API: the body stays the document; the header names the file a client
  # saves it as. An attachment, never inline: the document carries text users
  # wrote, so a browser must not render it (#894).
  def render_fedramp_document(doc, stem, release: FedrampRules.version)
    response.headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(
      disposition: "attachment", filename: fedramp_document_filename(stem, release: release)
    )
    render json: doc
  end

  # sparc-8gw — writes the VDR/VER migration Progress Report and audits its
  # download, the same on the web and the API. Returns the JSON document;
  # raises FedrampVdrProgressReportService::Incomplete, audited nowhere, while
  # the report cannot be filed. The release is the report's own
  # metadata.rulesVersion as well as the file name's.
  def audit_progress_report(service, format)
    doc = service.call
    audit_fedramp_document("fedramp_vdr_progress_report_exported",
                           { authorization_boundary_id: @boundary.id, format: format,
                             responses: doc["responses"].size, to_review: service.to_review.size },
                           release: doc.dig("metadata", "rulesVersion"))
    doc
  end

  # sparc-8gw — a document FedRAMP also takes as CSV (the Progress Report's
  # Mini-SDR), named the same way, as an attachment on the web and the API.
  def send_fedramp_csv(csv, stem)
    send_data csv, filename: fedramp_document_filename(stem, extension: "csv"), type: "text/csv",
                   disposition: "attachment"
  end
end
