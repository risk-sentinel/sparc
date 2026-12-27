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

  def fedramp_document_filename(stem, release: FedrampRules.version)
    "#{[ "#{@boundary.slug || @boundary.uuid}-fedramp-#{stem}", release ].compact.join('-')}.json"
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
  # saves it as.
  def render_fedramp_document(doc, stem, release: FedrampRules.version)
    response.headers["Content-Disposition"] = ActionDispatch::Http::ContentDisposition.format(
      disposition: "inline", filename: fedramp_document_filename(stem, release: release)
    )
    render json: doc
  end
end
