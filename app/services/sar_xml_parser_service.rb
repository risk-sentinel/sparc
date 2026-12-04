# Parses an OSCAL Assessment Results XML file by converting XML nodes to
# intermediate hashes then delegating to SarJsonParserService#parse_from_hash.
#
class SarXmlParserService
  include ProgressTrackable

  # OSCAL element/attribute names reused across the XML→hash walk.
  OSCAL_VERSION    = "oscal-version".freeze
  LAST_MODIFIED    = "last-modified".freeze
  OBSERVATION_UUID = "observation-uuid".freeze
  CONTROL_ID       = "control-id".freeze
  ROLE_ID          = "role-id".freeze
  MEDIA_TYPE       = "media-type".freeze
  XMLNS_ORIGIN     = "xmlns:origin".freeze
  RESPONSIBLE_PARTIES = "responsible-parties".freeze
  INCLUDE_ALL         = "include-all".freeze
  SUBJECT_UUID        = "subject-uuid".freeze
  SUBJECT_XPATH       = "xmlns:subject".freeze

  OSCAL_NS = "http://csrc.nist.gov/ns/oscal/1.0".freeze

  def initialize(document, file_path)
    @document  = document
    @file_path = file_path
  end

  def parse
    update_processing_stage!(:reading_file)
    xml = File.read(@file_path).force_encoding("UTF-8")
    doc = XmlSecurity.parse(xml)
    root = doc.at_xpath("xmlns:assessment-results", "xmlns" => OSCAL_NS) ||
           doc.at_xpath("assessment-results") ||
           raise(DocumentParseError, "Invalid OSCAL Assessment Results XML: missing <assessment-results> root")

    ar_hash = build_ar_hash(root)
    data = { "assessment-results" => ar_hash }

    update_processing_stage!(:creating_records)
    json_parser = SarJsonParserService.new(@document, nil)
    json_parser.parse_from_hash(data)
  end

  private

  def responsible_parties(node, ns)
    node.xpath("xmlns:responsible-party", ns).map { |rp| responsible_party_to_hash(rp) }
  end

  # OSCAL's include-all is an empty object when present.
  def include_all(node, ns)
    node.at_xpath("xmlns:include-all", ns) ? {} : nil
  end

  # ── Top-level assembly ───────────────────────────────────────────

  def build_ar_hash(root)
    {
      "uuid"              => root["uuid"],
      "metadata"          => metadata_to_hash(root.at_xpath("xmlns:metadata", ns)),
      "import-ap"         => import_ap_to_hash(root.at_xpath("xmlns:import-ap", ns)),
      "local-definitions" => local_definitions_to_hash(root.at_xpath("xmlns:local-definitions", ns)),
      "results"           => root.xpath("xmlns:result", ns).map { |r| result_to_hash(r) },
      "back-matter"       => back_matter_to_hash(root.at_xpath("xmlns:back-matter", ns))
    }.compact
  end

  # ── Metadata ──────────────────────────────────────────────────

  def metadata_to_hash(node)
    return nil unless node
    {
      "title"         => text(node, "title"),
      "version"       => text(node, "version"),
      OSCAL_VERSION => text(node, OSCAL_VERSION),
      LAST_MODIFIED => text(node, LAST_MODIFIED),
      "revisions"     => node.xpath("xmlns:revisions/xmlns:revision", ns).map { |r| revision_to_hash(r) }.presence,
      "roles"         => node.xpath("xmlns:role", ns).map { |r| role_to_hash(r) },
      "parties"       => node.xpath("xmlns:party", ns).map { |p| party_to_hash(p) },
      RESPONSIBLE_PARTIES => responsible_parties(node, ns),
      "remarks"       => text(node, "remarks")
    }.compact
  end

  def revision_to_hash(node)
    {
      "title"         => text(node, "title"),
      "version"       => text(node, "version"),
      OSCAL_VERSION => text(node, OSCAL_VERSION),
      LAST_MODIFIED => text(node, LAST_MODIFIED),
      "links"         => parse_links(node),
      "remarks"       => text(node, "remarks")
    }.compact
  end

  def role_to_hash(node)
    { "id" => node["id"], "title" => text(node, "title") }.compact
  end

  def party_to_hash(node)
    {
      "uuid"       => node["uuid"],
      "type"       => node["type"],
      "name"       => text(node, "name"),
      "short-name" => text(node, "short-name"),
      "links"      => parse_links(node),
      "member-of-organizations" => node.xpath("xmlns:member-of-organization", ns).map(&:text).presence
    }.compact
  end

  def responsible_party_to_hash(node)
    {
      ROLE_ID     => node[ROLE_ID],
      "party-uuids" => node.xpath("xmlns:party-uuid", ns).map(&:text)
    }.compact
  end

  # ── Import AP ──────────────────────────────────────────────────

  def import_ap_to_hash(node)
    return nil unless node
    { "href" => node["href"] }.compact
  end

  # ── Local definitions ──────────────────────────────────────────

  def local_definitions_to_hash(node)
    return nil unless node
    {
      "components" => node.xpath("xmlns:component", ns).map { |c| component_to_hash(c) },
      "activities" => node.xpath("xmlns:activity", ns).map { |a| activity_to_hash(a) }
    }.compact
  end

  def component_to_hash(node)
    status_node = node.at_xpath("xmlns:status", ns)
    {
      "uuid"              => node["uuid"],
      "type"              => node["type"],
      "title"             => text(node, "title"),
      "description"       => text(node, "description"),
      "purpose"           => text(node, "purpose"),
      "status"            => status_node ? { "state" => status_node["state"], "remarks" => text(status_node, "remarks") }.compact : nil,
      "responsible-roles" => node.xpath("xmlns:responsible-role", ns).map { |rr| { ROLE_ID => rr[ROLE_ID] } },
      "protocols"         => node.xpath("xmlns:protocol", ns).map { |p| { "uuid" => p["uuid"], "name" => p["name"] }.compact },
      "props"             => parse_props(node),
      "links"             => parse_links(node),
      "remarks"           => text(node, "remarks")
    }.compact
  end

  def activity_to_hash(node)
    {
      "uuid"        => node["uuid"],
      "title"       => text(node, "title"),
      "description" => text(node, "description"),
      "props"       => parse_props(node),
      "links"       => parse_links(node),
      "steps"       => node.xpath("xmlns:step", ns).map { |s| step_to_hash(s) },
      "related-controls" => related_controls_to_hash(node.at_xpath("xmlns:related-controls", ns)),
      "remarks"     => text(node, "remarks")
    }.compact
  end

  def step_to_hash(node)
    {
      "uuid"        => node["uuid"],
      "title"       => text(node, "title"),
      "description" => text(node, "description"),
      "remarks"     => text(node, "remarks")
    }.compact
  end

  # ── Result ─────────────────────────────────────────────────────

  def result_to_hash(node)
    {
      "uuid"              => node["uuid"],
      "title"             => text(node, "title"),
      "description"       => text(node, "description"),
      "start"             => text(node, "start"),
      "end"               => text(node, "end"),
      "reviewed-controls" => reviewed_controls_to_hash(node.at_xpath("xmlns:reviewed-controls", ns)),
      "assessment-log"    => assessment_log_to_hash(node.at_xpath("xmlns:assessment-log", ns)),
      "attestations"      => node.xpath("xmlns:attestation", ns).map { |a| attestation_to_hash(a) },
      "observations"      => node.xpath("xmlns:observation", ns).map { |o| observation_to_hash(o) },
      "risks"             => node.xpath("xmlns:risk", ns).map { |r| risk_to_hash(r) },
      "findings"          => node.xpath("xmlns:finding", ns).map { |f| finding_to_hash(f) },
      "props"             => parse_props(node),
      "links"             => parse_links(node),
      "remarks"           => text(node, "remarks")
    }.compact
  end

  def reviewed_controls_to_hash(node)
    return nil unless node
    {
      "control-selections" => node.xpath("xmlns:control-selection", ns).map { |cs| control_selection_to_hash(cs) },
      "control-objective-selections" => node.xpath("xmlns:control-objective-selection", ns).map { |cos| control_objective_selection_to_hash(cos) }.presence
    }.compact
  end

  def control_selection_to_hash(node)
    {
      "description"      => text(node, "description"),
      INCLUDE_ALL      => include_all(node, ns),
      "include-controls" => node.xpath("xmlns:include-control", ns).map { |c| { CONTROL_ID => c[CONTROL_ID] } },
      "exclude-controls" => node.xpath("xmlns:exclude-control", ns).map { |c| { CONTROL_ID => c[CONTROL_ID] } }.presence
    }.compact
  end

  def control_objective_selection_to_hash(node)
    {
      INCLUDE_ALL       => include_all(node, ns),
      "include-objectives" => node.xpath("xmlns:include-objective", ns).map { |o| { "objective-id" => o["objective-id"] } }.presence
    }.compact
  end

  def related_controls_to_hash(node)
    return nil unless node
    reviewed_controls_to_hash(node)
  end

  # #1133 — the assessment log and the risk log share their first fields but
  # not the rest, so each has its own entry parser. One parser for both
  # silently dropped logged-by, related-task, status-change and
  # related-response, which the JSON importer keeps and the exporter emits.
  def assessment_log_to_hash(node)
    return nil unless node
    {
      "entries" => node.xpath("xmlns:entry", ns).map { |e| assessment_log_entry_to_hash(e) }
    }.compact
  end

  def assessment_log_entry_to_hash(node)
    log_entry_to_hash(node).merge(
      "related-tasks" => node.xpath("xmlns:related-task", ns).map { |t| related_task_to_hash(t) }.presence
    ).compact
  end

  # The fields both logs' entries carry, in schema order; remarks come last.
  # Empty props and links are left out: the schema gives both minItems 1, and
  # the exporter emits the entry as stored.
  def log_entry_to_hash(node)
    {
      "uuid"        => node["uuid"],
      "title"       => text(node, "title"),
      "description" => text(node, "description"),
      "start"       => text(node, "start"),
      "end"         => text(node, "end"),
      "props"       => parse_props(node).presence,
      "links"       => parse_links(node).presence,
      "logged-by"   => node.xpath("xmlns:logged-by", ns).map { |l| logged_by_to_hash(l) }.presence,
      "remarks"     => text(node, "remarks")
    }.compact
  end

  def logged_by_to_hash(node)
    {
      "party-uuid" => node["party-uuid"],
      ROLE_ID      => node[ROLE_ID],
      "remarks"    => text(node, "remarks")
    }.compact
  end

  def related_task_to_hash(node)
    identified = node.at_xpath("xmlns:identified-subject", ns)
    {
      "task-uuid"           => node["task-uuid"],
      "props"               => parse_props(node).presence,
      "links"               => parse_links(node).presence,
      RESPONSIBLE_PARTIES => responsible_parties(node, ns).presence,
      "subjects"            => node.xpath(SUBJECT_XPATH, ns).map { |s| assessment_subject_to_hash(s) }.presence,
      "identified-subject"  => identified && {
        "subject-placeholder-uuid" => identified["subject-placeholder-uuid"],
        "subjects"                 => identified.xpath(SUBJECT_XPATH, ns).map { |s| assessment_subject_to_hash(s) }
      },
      "remarks"             => text(node, "remarks")
    }.compact
  end

  # An assessment subject (a selection of subjects), not a subject reference.
  def assessment_subject_to_hash(node)
    {
      "type"             => node["type"],
      "description"      => text(node, "description"),
      "props"            => parse_props(node).presence,
      "links"            => parse_links(node).presence,
      INCLUDE_ALL      => include_all(node, ns),
      "include-subjects" => node.xpath("xmlns:include-subject", ns).map { |r| subject_reference_to_hash(r) }.presence,
      "exclude-subjects" => node.xpath("xmlns:exclude-subject", ns).map { |r| subject_reference_to_hash(r) }.presence,
      "remarks"          => text(node, "remarks")
    }.compact
  end

  # The schema gives props and links minItems 1, so an empty list is left out
  # rather than emitted on export.
  def subject_reference_to_hash(node)
    {
      SUBJECT_UUID => node[SUBJECT_UUID],
      "type"         => node["type"],
      "title"        => text(node, "title"),
      "props"        => parse_props(node).presence,
      "links"        => parse_links(node).presence,
      "remarks"      => text(node, "remarks")
    }.compact
  end

  def attestation_to_hash(node)
    {
      RESPONSIBLE_PARTIES => responsible_parties(node, ns),
      "parts"               => node.xpath("xmlns:part", ns).map { |p| part_to_hash(p) }
    }.compact
  end

  def part_to_hash(node)
    {
      "uuid"  => node["uuid"],
      "name"  => node["name"],
      "title" => text(node, "title"),
      "prose" => text(node, "p") || node.text.presence,
      "props" => parse_props(node),
      "links" => parse_links(node),
      "parts" => node.xpath("xmlns:part", ns).map { |p| part_to_hash(p) }.presence
    }.compact
  end

  # ── Observation ────────────────────────────────────────────────

  def observation_to_hash(node)
    {
      "uuid"               => node["uuid"],
      "title"              => text(node, "title"),
      "description"        => text(node, "description"),
      "methods"            => node.xpath("xmlns:method", ns).map(&:text),
      "types"              => node.xpath("xmlns:type", ns).map(&:text),
      "origins"            => node.xpath(XMLNS_ORIGIN, ns).map { |o| origin_to_hash(o) },
      "subjects"           => node.xpath(SUBJECT_XPATH, ns).map { |s| subject_to_hash(s) },
      "relevant-evidence"  => node.xpath("xmlns:relevant-evidence", ns).map { |re| relevant_evidence_to_hash(re) },
      "collected"          => text(node, "collected"),
      "expires"            => text(node, "expires"),
      "props"              => parse_props(node),
      "links"              => parse_links(node),
      "remarks"            => text(node, "remarks")
    }.compact
  end

  def origin_to_hash(node)
    {
      "actors" => node.xpath("xmlns:actor", ns).map { |a| { "type" => a["type"], "actor-uuid" => a["actor-uuid"] }.compact }
    }.compact
  end

  def subject_to_hash(node)
    {
      SUBJECT_UUID => node[SUBJECT_UUID],
      "type"         => node["type"],
      "title"        => text(node, "title"),
      "props"        => parse_props(node),
      "links"        => parse_links(node),
      "remarks"      => text(node, "remarks")
    }.compact
  end

  def relevant_evidence_to_hash(node)
    {
      "href"        => node["href"],
      "description" => text(node, "description"),
      "props"       => parse_props(node),
      "links"       => parse_links(node),
      "remarks"     => text(node, "remarks")
    }.compact
  end

  # ── Risk ───────────────────────────────────────────────────────

  def risk_to_hash(node)
    {
      "uuid"                 => node["uuid"],
      "title"                => text(node, "title"),
      "description"          => text(node, "description"),
      "statement"            => text(node, "statement"),
      "status"               => text(node, "status"),
      "origins"              => node.xpath(XMLNS_ORIGIN, ns).map { |o| origin_to_hash(o) },
      "threat-ids"           => node.xpath("xmlns:threat-id", ns).map { |t| { "system" => t["system"], "href" => t["href"], "id" => t.text }.compact },
      "characterizations"    => node.xpath("xmlns:characterization", ns).map { |c| characterization_to_hash(c) },
      "mitigating-factors"   => node.xpath("xmlns:mitigating-factor", ns).map { |m| mitigating_factor_to_hash(m) },
      "deadline"             => text(node, "deadline"),
      "remediations"         => node.xpath("xmlns:remediation", ns).map { |r| remediation_to_hash(r) },
      "risk-log"             => risk_log_to_hash(node.at_xpath("xmlns:risk-log", ns)),
      "related-observations" => node.xpath("xmlns:related-observation", ns).map { |ro| { OBSERVATION_UUID => ro[OBSERVATION_UUID] } },
      "props"                => parse_props(node),
      "links"                => parse_links(node),
      "remarks"              => text(node, "remarks")
    }.compact
  end

  def characterization_to_hash(node)
    {
      "origin" => origin_to_hash(node.at_xpath(XMLNS_ORIGIN, ns)),
      "facets" => node.xpath("xmlns:facet", ns).map { |f| { "name" => f["name"], "system" => f["system"], "value" => f["value"] }.compact }
    }.compact
  end

  def mitigating_factor_to_hash(node)
    {
      "uuid"        => node["uuid"],
      "description" => text(node, "description"),
      "props"       => parse_props(node),
      "links"       => parse_links(node)
    }.compact
  end

  def remediation_to_hash(node)
    {
      "uuid"        => node["uuid"],
      "lifecycle"   => node["lifecycle"],
      "title"       => text(node, "title"),
      "description" => text(node, "description"),
      "props"       => parse_props(node),
      "links"       => parse_links(node),
      "remarks"     => text(node, "remarks")
    }.compact
  end

  def risk_log_to_hash(node)
    return nil unless node
    {
      "entries" => node.xpath("xmlns:entry", ns).map { |e| risk_log_entry_to_hash(e) }
    }.compact
  end

  def risk_log_entry_to_hash(node)
    log_entry_to_hash(node).merge(
      "status-change"     => text(node, "status-change"),
      "related-responses" => node.xpath("xmlns:related-response", ns).map { |r| related_response_to_hash(r) }.presence
    ).compact
  end

  def related_response_to_hash(node)
    {
      "response-uuid" => node["response-uuid"],
      "props"         => parse_props(node).presence,
      "links"         => parse_links(node).presence,
      "related-tasks" => node.xpath("xmlns:related-task", ns).map { |t| related_task_to_hash(t) }.presence,
      "remarks"       => text(node, "remarks")
    }.compact
  end

  # ── Finding ────────────────────────────────────────────────────

  def finding_to_hash(node)
    {
      "uuid"                          => node["uuid"],
      "title"                         => text(node, "title"),
      "description"                   => text(node, "description"),
      "target"                        => target_to_hash(node.at_xpath("xmlns:target", ns)),
      "implementation-statement-uuid" => node["implementation-statement-uuid"],
      "origins"                       => node.xpath(XMLNS_ORIGIN, ns).map { |o| origin_to_hash(o) },
      "related-observations"          => node.xpath("xmlns:related-observation", ns).map { |ro| { OBSERVATION_UUID => ro[OBSERVATION_UUID] } },
      "related-risks"                 => node.xpath("xmlns:associated-risk|xmlns:related-risk", ns).map { |rr| { "risk-uuid" => rr["risk-uuid"] } },
      "props"                         => parse_props(node),
      "links"                         => parse_links(node),
      "remarks"                       => text(node, "remarks")
    }.compact
  end

  def target_to_hash(node)
    return nil unless node
    status_node = node.at_xpath("xmlns:status", ns)
    {
      "type"      => node["type"],
      "target-id" => node["target-id"],
      "title"     => text(node, "title"),
      "status"    => status_node ? { "state" => status_node["state"], "reason" => status_node["reason"], "remarks" => text(status_node, "remarks") }.compact : nil,
      "props"     => parse_props(node),
      "links"     => parse_links(node)
    }.compact
  end

  # ── Back matter ────────────────────────────────────────────────

  def back_matter_to_hash(node)
    return nil unless node
    {
      "resources" => node.xpath("xmlns:resource", ns).map { |r| resource_to_hash(r) }
    }.compact
  end

  def resource_to_hash(node)
    {
      "uuid"        => node["uuid"],
      "title"       => text(node, "title"),
      "description" => text(node, "description"),
      "rlinks"      => node.xpath("xmlns:rlink", ns).map { |rl| { "href" => rl["href"], MEDIA_TYPE => rl[MEDIA_TYPE] }.compact },
      "props"       => parse_props(node),
      "remarks"     => text(node, "remarks")
    }.compact
  end

  # ── Common helpers ──────────────────────────────────────────────

  def ns
    { "xmlns" => OSCAL_NS }
  end

  def text(node, child_name)
    node&.at_xpath("xmlns:#{child_name}", ns)&.text&.presence
  end

  def parse_props(node)
    node.xpath("xmlns:prop", ns).map do |p|
      { "name" => p["name"], "value" => p["value"], "ns" => p["ns"], "uuid" => p["uuid"], "class" => p["class"] }.compact
    end
  end

  def parse_links(node)
    node.xpath("xmlns:link", ns).map do |l|
      { "href" => l["href"], "rel" => l["rel"], MEDIA_TYPE => l[MEDIA_TYPE], "text" => l.text.presence }.compact
    end
  end
end
