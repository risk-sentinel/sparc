# frozen_string_literal: true

# sparc-k26.1 — a FedRAMP document SPARC writes carries no rules-release field
# or value: FedRAMP's vendored schemas define none (only the Mini-SDR has its
# own metadata.rulesVersion, sparc-8gw), so the release goes in the download's
# file name and audit event instead. Passes only when the document also
# validates against its vendored schema.
RSpec::Matchers.define :be_a_fedramp_document_naming_no_release do
  match do |doc|
    json = JSON.generate(doc)
    @errors = DocumentValidationService.call(json, format: "fedramp").errors
    @mentions = json.scan(/rules_?version|CR\d{2}\.v\d+/i)
    @errors.empty? && @mentions.empty?
  end

  failure_message do
    "expected a FedRAMP document that validates and names no rules release; " \
      "schema errors: #{@errors.inspect}; release mentions: #{@mentions.inspect}"
  end
end
