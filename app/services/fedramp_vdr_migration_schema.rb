# frozen_string_literal: true

require "digest"
require "json_schemer"

# sparc-8gw — FedRAMP's VDR/VER migration Progress Report format (the
# "Mini-SDR", format 0.2.0; FedRAMP notice NTC-0017), vendored byte for byte
# under lib/data/fedramp/vdr-migration/ with its provenance in
# implementation-status.provenance.json.
#
# Everything SPARC needs to know about the format is read from FedRAMP's own
# files, so SPARC never keeps a second copy of it: the 37 rules and their
# order, the rules that can never be Not Applicable, the rule each framework
# and class makes mandatory or forces to Not Applicable, the statuses, the
# classes each framework may file under, the rules releases accepted, and the
# CSV's column order. The schema is checked against its pinned SHA-256 before
# it is used.
#
# NIST SP 800-53: SI-7 (integrity of the vendored schema), SR-4 (provenance),
# SI-10 (output validated against the pinned schema).
module FedrampVdrMigrationSchema
  class Error < StandardError; end

  DIR = Rails.root.join("lib/data/fedramp/vdr-migration").freeze
  PROVENANCE = DIR.join("implementation-status.provenance.json").freeze
  SCHEMA_FILE = "implementation-status.schema.json"
  CSV_SCHEMA_FILE = "implementation-status.csvs"
  MANDATORY_REF = "#/$defs/mandatoryResponse"
  NOT_APPLICABLE = "Not Applicable"

  class << self
    def document = (@document ||= JSON.parse(pinned(SCHEMA_FILE)))

    def schema_version = metadata_property("schemaVersion").fetch("const")
    def rules_versions = metadata_property("rulesVersion").fetch("enum")
    def frameworks = metadata_property("framework").fetch("enum")
    def statuses = document.dig("$defs", "response", "properties", "status", "enum")
    def cap_statuses = document.dig("$defs", "correctiveActionPlan", "properties", "capStatus", "enum")

    # The 37 rules, in FedRAMP's order.
    def rule_ids = document.dig("properties", "responses", "required")

    # The rules that can never be Not Applicable, whatever the profile.
    def mandatory_rule_ids
      responses = document.dig("properties", "responses", "properties")
      rule_ids.select { |id| Array(responses.dig(id, "allOf")).any? { |s| s["$ref"] == MANDATORY_REF } }
    end

    # The rules the profile's framework and class make mandatory beyond those.
    def profile_mandatory_rule_ids(framework, klass)
      profile_rules(framework, klass).select { |_, s| s["$ref"] == MANDATORY_REF }.keys
    end

    # The other framework's rule, which must be Not Applicable for the profile.
    def forced_not_applicable_rule_ids(framework, klass)
      profile_rules(framework, klass).select { |_, s| s.dig("properties", "status", "const") == NOT_APPLICABLE }.keys
    end

    # The classes a framework may file under (20x: B and C only).
    def classes(framework)
      narrowed = Array(document.dig("$defs", "metadata", "allOf")).find do |rule|
        rule.dig("if", "properties", "framework", "const") == framework
      end
      narrowed&.dig("then", "properties", "class", "enum") || metadata_property("class").fetch("enum")
    end

    # The CSV's columns, in the CSV Schema's order.
    def csv_columns
      @csv_columns ||= begin
        lines = pinned(CSV_SCHEMA_FILE).force_encoding(Encoding::UTF_8).lines
        total = lines.find { |l| l.start_with?("@totalColumns") }.to_s[/\d+/].to_i
        columns = lines.filter_map { |l| l[/\A([A-Za-z]+):/, 1] }
        raise Error, "#{CSV_SCHEMA_FILE}: #{columns.size} columns, @totalColumns #{total}" unless columns.size == total

        columns.freeze
      end
    end

    # The schema's errors for a document, as { pointer:, message: }; empty when valid.
    def errors(doc)
      schemer.validate(doc).map { |e| { pointer: e["data_pointer"], message: e["error"] } }
    end

    def reset! = (@document = @csv_columns = @schemer = @pins = nil)

    private

    def schemer = (@schemer ||= JSONSchemer.schema(document, format: true))

    def metadata_property(name) = document.dig("$defs", "metadata", "properties", name)

    # The schema's top-level conditions for one framework and class: rule id
    # => what it requires of that rule's response.
    def profile_rules(framework, klass)
      Array(document["allOf"]).each_with_object({}) do |rule, found|
        meta = rule.dig("if", "properties", "metadata", "properties") || {}
        next unless meta.dig("framework", "const") == framework && meta.dig("class", "const") == klass

        found.merge!(rule.dig("then", "properties", "responses", "properties") || {})
      end
    end

    def pinned(file)
      pin = pins.dig("files", file) || raise(Error, "#{file} has no pin in #{PROVENANCE.basename}")
      raw = File.binread(DIR.join(file))
      actual = Digest::SHA256.hexdigest(raw)
      raise Error, "#{file}: SHA-256 #{actual} does not match the pinned #{pin['sha256']}" unless actual == pin["sha256"]

      raw
    end

    def pins = (@pins ||= JSON.parse(File.read(PROVENANCE)))
  end
end
