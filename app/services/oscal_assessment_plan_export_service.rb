# Builds an OSCAL v1.1.2 Assessment Plan (SAP) JSON document from a
# SapDocument and its controls.  Validates the output against the official
# NIST JSON schema before returning.
#
# The OSCAL assessment-plan model requires structural sections including
# metadata, import-ssp, reviewed-controls, and assessment-subjects.
# This exporter populates these from the SAP document's controls and
# linked SSP/Profile references.
#
# Usage:
#   service = OscalAssessmentPlanExportService.new(sap_document)
#   json_string = service.export            # validates, raises on failure
#   json_string = service.export_unvalidated # skips validation
#   result      = service.validation_result  # inspect errors without raising
#
class OscalAssessmentPlanExportService
  include OscalExportReconciliation

  DEFAULT_OSCAL_VERSION = OscalSchema::DEFAULT_VERSION
  OSCAL_VERSION = DEFAULT_OSCAL_VERSION # backward compat

  def initialize(sap_document)
    @document = sap_document
  end

  def export
    # #911 layer 2 — never publish a control-id that resolves to no loaded
    # catalog. TokenDatatype constrains the character set, not existence.
    refuse_unresolvable_controls!(label: "Assessment plan", name: @document.name,
                                  control_ids: @document.sap_controls.pluck(:control_id))
    data = build_assessment_plan
    OscalSchemaValidationService.validate!(:assessment_plan, data, version: effective_oscal_version)
    JSON.pretty_generate(data)
  end

  def export_unvalidated
    JSON.pretty_generate(build_assessment_plan)
  end

  def validation_result
    data = build_assessment_plan
    OscalSchemaValidationService.validate(:assessment_plan, data, version: effective_oscal_version)
  end


  def effective_oscal_version
    @document.oscal_export_version
  end

  private

  def build_assessment_plan
    {
      "assessment-plan" => {
        "uuid"                => @document.uuid,
        "metadata"            => build_metadata,
        "import-ssp"          => build_import_ssp,
        "local-definitions"   => build_local_definitions,
        "terms-and-conditions" => build_terms_and_conditions,
        "reviewed-controls"   => build_reviewed_controls,
        "assessment-subjects" => build_assessment_subjects,
        "assessment-assets"   => build_assessment_assets,
        "back-matter"         => build_back_matter
      }.compact
    }
  end

  # ── Metadata ───────────────────────────────────────────────────────

  def build_metadata
    meta = @document.build_oscal_metadata(
      default_version: @document.sap_version || "1.0.0",
      default_roles: build_roles,
      default_parties: build_parties
    )
    append_assessment_type_prop(meta)
    meta
  end

  def append_assessment_type_prop(meta)
    return unless @document.assessment_type.present?

    meta["props"] ||= []
    unless meta["props"].any? { |p| p["name"] == "assessment-type" }
      meta["props"] << { "name" => "assessment-type", "ns" => OscalNamespace.instance, "value" => @document.assessment_type }
    end
  end

  def build_roles
    roles = [
      { "id" => "assessor",       "title" => "Assessor" },
      { "id" => "assessment-lead", "title" => "Assessment Lead" },
      { "id" => "system-owner",   "title" => "System Owner" },
      { "id" => "csp-operations", "title" => "CSP Operations" }
    ]

    assessor_names = @document.sap_controls.where.not(assessor_name: [ nil, "" ])
                              .distinct.pluck(:assessor_name)
    assessor_names.each do |name|
      roles << { "id" => "assessor-#{name.parameterize}", "title" => name }
    end

    roles
  end

  def build_parties
    parties = [
      {
        "uuid" => OscalUuidService.org_party_uuid_for(@document),
        "type" => "organization",
        "name" => "Assessment Organization (#{SparcConfig.oscal_org_name})"
      }
    ]

    assessor_names = @document.sap_controls.where.not(assessor_name: [ nil, "" ])
                              .distinct.pluck(:assessor_name)
    assessor_names.each do |name|
      parties << {
        "uuid" => OscalUuidService.derived(@document.uuid, "sap-assessor-party", name),
        "type" => "person",
        "name" => name
      }
    end

    parties
  end

  # ── Import SSP ─────────────────────────────────────────────────────

  def build_import_ssp
    # #395 P2: emit `uuid:<sibling.uuid>` so a re-imported document can
    # round-trip back to the same SspDocument. Falls back to "#" only
    # when the SSP isn't linked (NIST schema requires the field).
    href = OscalMetadata.import_href_for(@document.ssp_document) || "#"
    { "href" => href }
  end

  # ── Local Definitions ──────────────────────────────────────────────

  def build_local_definitions
    # Bucket controls by individual method. Multi-method controls
    # (assessment_method like "examine,interview") appear in each
    # method's bucket so the OSCAL output reflects all methods.
    # ORDER BY is load-bearing, not tidiness: without it Postgres returns rows
    # in whatever order it likes, so the bucket insertion order — and hence
    # the order of the emitted activities — varies between exports of the same
    # document. Two exports then differ despite being semantically identical,
    # which breaks diffing, hashing and signing of artifacts. Line ~230
    # already orders the same association this way.
    method_buckets = Hash.new { |h, k| h[k] = [] }
    @document.sap_controls
             .includes(:sap_control_objectives)
             .where.not(assessment_method: [ nil, "" ])
             .order(:row_order, :id).each do |ctrl|
      ctrl.assessment_methods.each { |m| method_buckets[m] << ctrl }
    end

    activities = method_buckets.map do |method, controls_for_method|
      {
        "uuid"        => OscalUuidService.derived(@document.uuid, "sap-activity", method),
        "title"       => "#{method.titleize} Assessment Activities",
        "description" => "Assessment activities using the #{method} method.",
        "props" => [
          { "name" => "method", "value" => method.upcase }
        ],
        "steps" => controls_for_method.map do |ctrl|
          step = {
            "uuid"        => OscalUuidService.derived(@document.uuid, "sap-step", method, ctrl.uuid),
            "title"       => "Assess #{ctrl.control_id}",
            "description" => ctrl.aggregate_objective_text.presence ||
                             "Assess #{ctrl.control_id} using #{method} method."
          }
          if ctrl.test_case.present?
            step["remarks"] = ctrl.test_case
          end
          step
        end,
        "related-controls" => {
          "control-selections" => [
            {
              "include-controls" => controls_for_method.map { |ctrl| build_include_control(ctrl) }
            }
          ]
        }
      }
    end

    return nil if activities.empty?
    { "activities" => activities }
  end

  # Builds an OSCAL include-controls[] entry. `statement-ids` names STATEMENT
  # parts (`ac-1_smt.a`); objective ids (`ac-1_obj.a-1`) used to be written
  # there, which an OSCAL reader takes as statements that do not exist. The
  # objectives are named in `control-objective-selections` instead.
  def build_include_control(ctrl)
    { "control-id" => normalize_control_id(ctrl.control_id) }
  end

  # ── Terms and Conditions ───────────────────────────────────────────

  def build_terms_and_conditions
    parts = []

    if @document.assessment_start.present? || @document.assessment_end.present?
      schedule_text = ""
      schedule_text += "Start: #{@document.assessment_start}" if @document.assessment_start.present?
      schedule_text += " | End: #{@document.assessment_end}" if @document.assessment_end.present?

      # #1106 — `assessment-schedule` is not a NIST-defined PART name (parts and
      # props are separate vocabularies; neither list contains it). A part with
      # no `ns` claims NIST defined it, exactly as a prop does.
      parts << {
        "name" => "assessment-schedule",
        "ns" => OscalNamespace.instance,
        "title" => "Assessment Schedule",
        "prose" => schedule_text
      }
    end

    if @document.description.present?
      parts << {
        "name" => "assessment-scope",
        "ns" => OscalNamespace.instance,
        "title" => "Assessment Scope",
        "prose" => @document.description
      }
    end

    return nil if parts.empty?
    { "parts" => parts }
  end

  # ── Reviewed Controls ──────────────────────────────────────────────

  def build_reviewed_controls
    controls = @document.sap_controls.order(:row_order)

    control_selections = [ {
      "include-controls" => controls.map { |ctrl| { "control-id" => normalize_control_id(ctrl.control_id) } }
    } ]

    selections = { "control-selections" => control_selections }

    # The 800-53A objectives this plan assesses, named as objectives.
    objective_ids = SapControlObjective.where(sap_control_id: controls.map(&:id))
                                       .order(:sap_control_id, :row_order).pluck(:objective_id)
    if objective_ids.any?
      selections["control-objective-selections"] = [
        { "include-objectives" => objective_ids.map { |id| { "objective-id" => id } } }
      ]
    end
    selections
  end

  # ── Assessment Subjects ────────────────────────────────────────────

  def build_assessment_subjects
    [
      {
        "type"        => "component",
        "description" => "System components included in this assessment.",
        "include-all" => {}
      }
    ]
  end

  # ── Assessment Assets ──────────────────────────────────────────────

  def build_assessment_assets
    assessment_platforms = [
      {
        "uuid"  => OscalUuidService.derived(@document.uuid, "sap-assessment-platform"),
        "title" => "Assessment Platform",
        "props" => [
          { "name" => "type", "ns" => OscalNamespace.instance, "value" => "manual" }
        ]
      }
    ]

    {
      "assessment-platforms" => assessment_platforms
    }
  end

  # ── Helpers ────────────────────────────────────────────────────────

  # #852 — delegated to the one canonical implementation. This was one of
  # several byte-identical private copies; ControlId.canonical reproduces them
  # exactly (including the OSCAL TokenDatatype conversion of "AC-2 (1)" to
  # "ac-2.1") and additionally removes zero padding, so "AC-02" and "ac-2"
  # finally name the same control.
  def normalize_control_id(raw_id)
    ControlId.canonical(raw_id)
  end

  def build_back_matter
    @document.build_oscal_back_matter
  end
end
