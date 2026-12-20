# Builds an OSCAL v1.1.2 Plan of Action and Milestones JSON document
# from a PoamDocument and its relational records. Validates against
# the official NIST JSON schema before returning.
#
# Usage:
#   service = OscalPoamExportService.new(poam_document)
#   json_string = service.export            # validates, raises on failure
#   json_string = service.export_unvalidated # skips validation
#   result      = service.validation_result  # inspect errors without raising
#
class OscalPoamExportService
  DEFAULT_OSCAL_VERSION = OscalSchema::DEFAULT_VERSION
  OSCAL_VERSION = DEFAULT_OSCAL_VERSION # backward compat

  # OSCAL element names reused across the export build.
  RELATED_OBSERVATIONS = "related-observations".freeze
  OBSERVATION_UUID     = "observation-uuid".freeze
  RISK_UUID            = "risk-uuid".freeze

  def initialize(poam_document)
    @document = poam_document
    eager_load_associations
  end

  def export
    data = build_poam
    OscalSchemaValidationService.validate!(:poam, data, version: effective_oscal_version)
    SparcNamespacePropsRule.validate!(:poam, data) # #1154
    JSON.pretty_generate(data)
  end

  def export_unvalidated
    JSON.pretty_generate(build_poam)
  end

  def validation_result
    data = build_poam
    OscalSchemaValidationService.validate(:poam, data, version: effective_oscal_version)
  end


  def effective_oscal_version
    @document.oscal_export_version
  end

  private

  def eager_load_associations
    # Ordered so repeated exports of an unchanged document are identical.
    @observations = @document.poam_observations.order(:id).to_a
    @risks = @document.poam_risks.includes(
      poam_remediations: :poam_milestones,
      poam_risk_observations: :poam_observation
    ).order(:id).to_a
    @findings = @document.poam_findings.includes(
      :poam_finding_observations, :poam_finding_risks
    ).order(:id).to_a
    @components = @document.poam_local_components.order(:id).to_a
    @items = @document.poam_items.order(:row_order).includes(
      :poam_item_risks, :poam_item_observations, :poam_item_findings
    ).to_a
  end

  def build_poam
    {
      "plan-of-action-and-milestones" => {
        "uuid"              => @document.uuid,
        "metadata"          => build_metadata,
        "import-ssp"        => build_import_ssp,
        "system-id"         => build_system_id,
        "local-definitions" => build_local_definitions,
        "observations"      => build_observations,
        "risks"             => build_risks,
        "findings"          => build_findings,
        "poam-items"        => build_poam_items,
        "back-matter"       => build_back_matter
      }.compact
    }
  end

  # #395 P2: prefer the linked SspDocument FK, fall back to the round-trip
  # `import_metadata["import_ssp"]` payload, then synthesize a minimal
  # `{href:"#"}` placeholder so the field is always present.
  def build_import_ssp
    if (href = OscalMetadata.import_href_for(@document.ssp_document))
      return { "href" => href }
    end
    @document.import_metadata&.dig("import_ssp") || { "href" => "#" }
  end

  def build_metadata
    org_party_uuid = OscalUuidService.org_party_uuid_for(@document)
    metadata = @document.build_oscal_metadata(
      default_version: @document.poam_version || "1.0.0",
      default_roles: [
        { "id" => "prepared-by", "title" => "Prepared By" }
      ],
      default_parties: [
        { "uuid" => org_party_uuid,
          "type" => "organization", "name" => SparcConfig.oscal_org_name }
      ]
    )
    SparcNamespaceProps.tag_organization_party!(metadata, org_party_uuid) # #1154
  end

  def build_system_id
    return nil if @document.system_id.blank?
    {
      "identifier-type" => "http://ietf.org/rfc/rfc4122",
      "id" => @document.system_id
    }
  end

  # ── Observations ─────────────────────────────────────────────────

  def build_observations
    return nil if @observations.empty?
    @observations.map do |obs|
      {
        "uuid"               => obs.uuid,
        "title"              => obs.title,
        "description"        => obs.description,
        "methods"            => obs.methods_data.presence,
        "types"              => obs.types_data.presence,
        "origins"            => obs.origins_data.presence,
        "subjects"           => obs.subjects_data.presence,
        "relevant-evidence"  => obs.relevant_evidence_data.presence,
        "collected"          => obs.collected&.iso8601,
        "expires"            => obs.expires&.iso8601,
        "props"              => obs.props_data.presence,
        "links"              => obs.links_data.presence,
        "remarks"            => obs.remarks
      }.compact
    end
  end

  # ── Risks ────────────────────────────────────────────────────────

  def build_risks
    return nil if @risks.empty?
    @risks.map do |risk|
      {
        "uuid"                => risk.uuid,
        "title"               => risk.title,
        "description"         => risk.description,
        # `statement` is REQUIRED by OSCAL and is substantive risk content. Never
        # synthesise it from another field or a placeholder — that yields a POA&M
        # that passes schema validation while misrepresenting the risk. If it is
        # missing, validation must fail so the author supplies it.
        "statement"           => risk.statement,
        "status"              => risk.status,
        "origins"             => risk.origins_data.presence,
        "threat-ids"          => risk.threat_ids_data.presence,
        "characterizations"   => risk.characterizations_for_export,
        "mitigating-factors"  => risk.mitigating_factors_data.presence,
        "deadline"            => risk.deadline&.iso8601,
        "remediations"        => build_remediations(risk),
        "risk-log"            => risk.risk_log_data.presence,
        RELATED_OBSERVATIONS => build_risk_observations(risk),
        # #1154 — blocks-ato / condition-expires / trigger from their columns.
        "props"               => SparcNamespaceProps.risk_export_props(risk),
        "links"               => risk.links_data.presence,
        "remarks"             => risk.remarks
      }.compact
    end
  end

  def build_remediations(risk)
    rems = risk.poam_remediations.sort_by(&:position)
    return nil if rems.empty?

    rems.map do |rem|
      {
        "uuid"             => rem.uuid,
        "lifecycle"        => rem.lifecycle,
        "title"            => rem.title,
        "description"      => rem.description,
        "origins"          => rem.origins_data.presence,
        "required-assets"  => rem.required_assets_data.presence,
        "tasks"            => build_milestones(rem),
        "props"            => rem.props_data.presence,
        "links"            => rem.links_data.presence,
        "remarks"          => rem.remarks
      }.compact
    end
  end

  def build_milestones(remediation)
    milestones = remediation.poam_milestones.sort_by(&:position)
    return nil if milestones.empty?

    milestones.map do |ms|
      {
        "uuid"               => ms.uuid,
        "type"               => ms.milestone_type,
        "title"              => ms.title,
        "description"        => ms.description,
        "timing"             => ms.timing_data.presence,
        "props"              => ms.props_data.presence,
        "links"              => ms.links_data.presence,
        "responsible-roles"  => ms.responsible_roles_data.presence,
        "subjects"           => ms.subjects_data.presence,
        "remarks"            => ms.remarks
      }.compact
    end
  end

  def build_risk_observations(risk)
    obs_uuids = risk.poam_risk_observations.map { |ro| ro.poam_observation.uuid }
    return nil if obs_uuids.empty?
    obs_uuids.map { |uuid| { OBSERVATION_UUID => uuid } }
  end

  # ── Findings ─────────────────────────────────────────────────────

  # #852 — `target_data` is stored verbatim from whatever produced the finding:
  # an OSCAL import, the API, or HDF aggregation. Its `target-id` is
  # TokenDatatype in the POA&M schema, so a finding carrying "AC-2 (1)" made the
  # whole document fail validation at export — the #840 shape of failure, where
  # the user meets the problem only when publishing.
  #
  # Normalising the FORM on the way out is not synthesising content: the target
  # still names exactly the control the assessment recorded, written the way
  # every other document writes it. Anything without a `target-id` is passed
  # through untouched.
  def normalized_target(finding)
    target = finding.target_data.presence
    return target unless target.is_a?(Hash)

    raw = target["target-id"] || target[:"target-id"]
    return target if raw.blank?

    target.merge("target-id" => ControlId.canonical(raw))
  end

  def build_findings
    return nil if @findings.empty?
    @findings.map do |finding|
      {
        "uuid"                          => finding.uuid,
        "title"                         => finding.title,
        "description"                   => finding.description,
        "target"                        => normalized_target(finding),
        "implementation-statement-uuid" => finding.implementation_statement_uuid,
        "origins"                       => finding.origins_data.presence,
        RELATED_OBSERVATIONS          => finding.poam_finding_observations.map { |fo|
          { OBSERVATION_UUID => fo.poam_observation_id ? PoamObservation.find(fo.poam_observation_id).uuid : nil }
        }.select { |o| o[OBSERVATION_UUID] }.presence,
        "related-risks"                 => finding.poam_finding_risks.map { |fr|
          { RISK_UUID => fr.poam_risk_id ? PoamRisk.find(fr.poam_risk_id).uuid : nil }
        }.select { |r| r[RISK_UUID] }.presence,
        "props"                         => finding.props_data.presence,
        "links"                         => finding.links_data.presence,
        "remarks"                       => finding.remarks
      }.compact
    end
  end

  # ── Local definitions ────────────────────────────────────────────

  def build_local_definitions
    parts = {}

    if @components.any?
      parts["components"] = @components.map do |comp|
        {
          "uuid"               => comp.uuid,
          "type"               => comp.component_type,
          "title"              => comp.title,
          "description"        => comp.description,
          "purpose"            => comp.purpose,
          "status"             => build_component_status(comp),
          "responsible-roles"  => comp.responsible_roles_data.presence,
          "protocols"          => comp.protocols_data.presence,
          "props"              => comp.props_data.presence,
          "links"              => comp.links_data.presence,
          "remarks"            => comp.remarks
        }.compact
      end
    end

    # Merge preserved local-definitions extra (inventory-items, assessment-assets, etc.)
    extra = @document.local_definitions_extra || {}
    parts.merge!(extra) if extra.present?

    parts.presence
  end

  def build_component_status(comp)
    return nil if comp.status_state.blank?
    {
      "state"   => comp.status_state,
      "remarks" => comp.status_remarks
    }.compact
  end

  # ── POA&M Items ──────────────────────────────────────────────────

  def build_poam_items
    @items.map do |item|
      # #393: when item is linked to an SSP implementation statement,
      # add a `link[rel="related"]` pointing at the statement UUID so
      # consumers can resolve the implementation context.
      links = Array(item.links_data)
      if item.ssp_control_statement_id.present? && (stmt = item.ssp_control_statement)
        links += [ {
          "href"      => "##{stmt.uuid}",
          "rel"       => "related",
          "media-type" => "application/oscal+json",
          "text"      => "Implementation statement #{stmt.statement_id}"
        } ]
      end

      entry = {
        "uuid"        => item.uuid,
        "title"       => item.title,
        "description" => item.description,
        "origins"     => item.origins_data.presence,
        "props"       => item.props_data.presence,
        "links"       => links.presence,
        "remarks"     => item.remarks
      }

      # Related observations (from join table)
      obs_uuids = item.poam_item_observations.map { |io| io.poam_observation_id }
      if obs_uuids.any?
        obs_records = @observations.select { |o| obs_uuids.include?(o.id) }
        entry[RELATED_OBSERVATIONS] = obs_records.map { |o| { OBSERVATION_UUID => o.uuid } }
      end

      # Related risks (from join table)
      risk_ids = item.poam_item_risks.map { |ir| ir.poam_risk_id }
      if risk_ids.any?
        risk_records = @risks.select { |r| risk_ids.include?(r.id) }
        entry["related-risks"] = risk_records.map { |r| { RISK_UUID => r.uuid } }
      end

      # Related findings (from join table)
      finding_ids = item.poam_item_findings.map { |if_rec| if_rec.poam_finding_id }
      if finding_ids.any?
        finding_records = @findings.select { |f| finding_ids.include?(f.id) }
        entry["related-findings"] = finding_records.map { |f| { "finding-uuid" => f.uuid } }
      end

      entry.compact
    end
  end

  # ── Back matter ──────────────────────────────────────────────────

  def build_back_matter
    @document.build_oscal_back_matter
  end
end
