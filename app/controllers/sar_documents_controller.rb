class SarDocumentsController < ApplicationController
  # 1.18.0-rf #1292 — offers the Boundary filter (BoundaryListFilter).
  boundary_list :sar

  include RiskCollectionParams
  include ReconciliationGate
  # #911 layer 2 — refuse an edit until the document names the baseline
  # its controls descend from. `set_baseline` is deliberately absent.
  before_action :enforce_reconciliation_gate!, only: %i[update update_enrich update_metadata update_objective]
  include BaselineDeclarable
  include CollectionViewable
  include CollectionTierable
  include FileUploadable
  include Publishable
  include OscalExportable
  include BoundaryScopedDocument
  boundary_scoped SarDocument, read: "sar.read", write: "sar.write", global_fallback: false
  # #929 — attach/re-point the boundary after upload. Deliberately absent from
  # `ensure_editable!`: a published document with NO boundary is the case that
  # most needs repairing, and the concern applies the draft bar to re-pointing
  # only.
  include BoundaryAttachable

  CONTROLS_PER_PAGE = 50
  NO_DESCRIPTION = "No description provided.".freeze

  before_action :set_sar_document, only: [ :set_baseline,
    :show, :update, :destroy, :download_json, :download_excel,
    :download_oscal, :download_oscal_validated, :download_oscal_unvalidated,
    :download_yaml, :download_xml, :validate_oscal_export,
    :edit_control, :status, :update_metadata, :enrich, :update_enrich,
    :publish, :publish_check, :update_objective, :associate_source,
    :attach_boundary
  ]
  before_action :ensure_editable!, only: [ :update, :update_metadata, :publish, :update_objective, :associate_source ]
  # #738: boundary-scoped access (AC-3)
  before_action :authorize_document_read!, only: [ :show, :download_json, :download_excel, :download_oscal, :download_oscal_validated, :download_oscal_unvalidated, :download_yaml, :download_xml, :enrich, :edit_control, :status, :publish_check ]
  before_action :authorize_document_write!, only: [ :create, :set_baseline, :create_from_wizard, :create_from_profile, :create_from_ssp, :update, :update_enrich, :update_metadata, :associate_source, :update_objective, :publish, :destroy, :attach_boundary ]

  helper_method :filter_params

  def index
    scope = boundary_scoped_relation(SarDocument).order(created_at: :desc)
    @total_count = scope.count
    # #967 — see ssp_documents_controller. Counting the child table directly
    # ignores both the SoftDeletable default scope and the boundary scope the
    # neighbouring tile uses. This one measured 0 inflation only because the
    # soft-deleted SARs on that instance happened to carry no controls.
    @controls_count = SarControl.where(sar_document_id: scope.reorder(nil).select(:id)).count
    @completed_count = scope.where(status: "completed").count

    # #672 — filter listed rows; the tiles above keep showing totals.
    # #1202 — the sidebar links here with `?authorization_boundary_id=`; narrow to
    # that boundary through the ONE definition the sidebar and Api::V1 also use.
    # It narrows the permission-scoped relation above, never widens it.
    build_boundary_filter(scope)
    scope = BoundaryScopedList.narrow_params(:sar, scope, params)
    scope = scope.search_text(params[:q])
    # 1.18.0-rf #1299 — status tabs: counts over the list as filtered so far,
    # then narrowed by the selected one.
    @status_tabs = StatusTabs.lifecycle(base: scope, params: params)
    @facets = active_facets(@status_tabs.keys, labels: { "lifecycle_status" => "Lifecycle" })
    @clear_facets = clear_facets_params(@status_tabs.keys)
    scope = @status_tabs.narrow(scope)

    # #888 — cards by default, remembered per screen, and paginated because a
    # card costs far more to render than a table row.
    @view_mode = resolve_view_mode(:sar_documents)
    filtered = scope
    @pagy, @sar_documents = paginate_collection(filtered)

    # #948 — tiering receives the SAME relation the list came from, already
    # boundary-scoped and already filtered. It groups; it never re-decides who
    # may see what.
    @tiering = build_tiering(scope: filtered, records: @sar_documents)
  end

  def show
    # Short-circuit for documents still being processed
    return if @sar_document.pending? || @sar_document.processing? || @sar_document.failed?

    # A stale objective flag is repaired once the catalog resolves (see the
    # service). Before the controls load, so the new objectives render now.
    @needs_reassociation = ControlObjectiveExtractorService.still_needs_reassociation!(@sar_document)

    controls_scope = @sar_document.sar_controls

    # Filter options — TRIM + DISTINCT to deduplicate values with whitespace differences
    @sections     = controls_scope.where.not(section: nil)
                                  .distinct.order(:section).pluck(:section)
    @assets       = controls_scope.where.not(subject_asset: [ nil, "" ])
                                  .pluck(Arel.sql("DISTINCT TRIM(subject_asset)")).sort
    @environments = controls_scope.where.not(subject_environment: [ nil, "" ])
                                  .pluck(Arel.sql("DISTINCT TRIM(subject_environment)")).sort

    # Apply context filters (section/asset/env) BEFORE building heatmap so
    # the family cards reflect the active context selection
    base_filtered = filter_by_context(controls_scope)

    # #1114 — the heatmap is the ASSESSMENT PLAN's shape, with progress on it.
    #
    # Owner: "the mapping that the SAP has for Examine, Interview, Test and its
    # heat map … is the right shape for the SAR with the % completed (assessed)
    # on the tiles. This gives the full picture of what is expected of the
    # assessor and the team being assessed."
    #
    # Methods answer "what is expected"; the percentage answers "how far in are
    # we". The previous tile carried a PASS RATE, which reads as progress and is
    # not — a family with one control examined and passed showed 100% while 23
    # objectives sat untouched.
    @heatmap_data, @heatmap_families, @heatmap_statuses =
      build_method_heatmap_from_scope(base_filtered)
    @assessed_pct_by_family = build_assessed_pct_by_family(base_filtered)

    # Each filter is its own method: they are independent questions asked of the
    # same scope, and inlining all three is what carried this action past the
    # cognitive-complexity threshold. Order does not matter — every one narrows.
    filtered = filter_by_family(base_filtered)
    filtered = filter_by_result(filtered)
    filtered = filter_by_assessment_method(filtered)

    # Paginate (explicit order since default_scope was removed for query performance)
    # N+1 guard: include objectives so the per-control table renders without
    # firing a query per row.
    @pagy, @controls = pagy(
      :offset,
      # NIST control order, not arrival order (ControlOrdering). `row_order` is
      # assigned sequentially at import from the source spreadsheet's order, so
      # this list read ac-1, ac-14, ac-17, ... ac-2, ac-3. It has to be ordered
      # in SQL rather than in the view, because the list is PAGINATED and
      # sorting the fetched page leaves the page boundaries wrong.
      filtered.in_control_order.includes(:sar_control_fields, :sar_control_objectives),
      limit: CONTROLS_PER_PAGE
    )

    # Catalog guidance lookup (only for the current page)
    normalized_ids = @controls.map { normalize_ctrl_id(_1.control_id) }.compact.uniq
    @catalog_guidance = CatalogControl.guidance_index(normalized_ids, catalog: sar_catalog)

    # #1114 — the control text an assessor reads must be the TAILORED text.
    #
    # The screen rendered `guidance_data["statement"]` straight from the catalog,
    # which is the untailored blob: on ac-1 that put
    # `{{ insert: param, ac-01_odp.03 }}` on the page, so an assessor was shown
    # markup where the organisation-defined value belongs. Same defect the SAP
    # generator had; this is the view that was missed when that was fixed.
    #
    # The profile's resolved catalog already substitutes parameters per part and
    # recursively (#942), so this reads it rather than resolving a second time.
    @resolved_statements = build_resolved_statements(@controls)

    # Totals for display
    @total_controls = controls_scope.count
    @filtered_count = filtered.count


    # #1114 — what the SSP CLAIMS, shown beside the assessment of it.
    #
    # Owner review: "I would expect to see the information from the SSP populated
    # for the control's assessment context." An assessment result is a judgement
    # about a claim, and the claim was nowhere on the page.
    #
    # Read LIVE from the linked SSP, never copied. `enrich_existing_controls_*`
    # already copies a few SSP fields into `sar_control_fields` — which is why
    # `ssp_status` sits on a SAR control as a snapshot that silently goes stale
    # the moment the SSP is edited. That is the dual-store trap #1113 was about;
    # a second copy of the same claim is worse than none. One query for the page.
    @ssp_context_by_control = build_ssp_context(@controls)
  end

  def update
    control = @sar_document.sar_controls.find(params[:sar_control_id])
    determined = []

    ActiveRecord::Base.transaction do
      (params[:fields] || {}).each do |field_name, value|
        field = control.sar_control_fields.find_or_initialize_by(field_name: field_name.to_s)
        field.field_value = value.to_s.strip
        field.save!
      end
      determined = record_determinations(control)
    end

    @sar_document.regenerate_oscal_uuid!
    audit_log("sar_document_updated", subject: @sar_document,
              metadata: { name: @sar_document.name, control_id: params[:sar_control_id],
                          objectives: determined.map(&:objective_id).presence }.compact)

    flash[:success] = "Assessment result updated successfully"
    flash[:success] += " (#{determined.size} #{"determination".pluralize(determined.size)} saved)" if determined.any?
    redirect_to sar_document_path(@sar_document, filter_params)
  rescue ActiveRecord::RecordNotFound
    flash[:error] = "Control not found"
    redirect_to @sar_document
  rescue StandardError => e
    flash[:error] = "Error updating: #{e.message}"
    redirect_to @sar_document
  end

  def new
    @sar_document = SarDocument.new
  end

  def create
    handle_multi_file_upload(:sar, param_key: :sar_document)
  end

  def wizard
    @sar_document = SarDocument.new
    @sap_documents = SapDocument.where(status: "completed").order(:name)
  end

  def create_from_wizard
    service = SarWizardService.new(wizard_params)
    document = service.create

    audit_log("sar_document_created", subject: document, metadata: { name: document.name, creation_method: "wizard" })

    flash[:success] = "SAR '#{document.name}' created from wizard."
    redirect_to sar_document_path(document)
  rescue StandardError => e
    flash[:error] = "Error creating SAR: #{e.message}"
    redirect_to wizard_sar_documents_path
  end

  def select_profile
    @profiles = ProfileDocument.where(lifecycle_status: "published")
                               .where.not(resolved_catalog_json: nil)
                               .includes(:control_catalog)
                               .order(updated_at: :desc)
  end

  def create_from_profile
    profile = ProfileDocument.find_by!(slug: params[:source_profile_id])
    # #952 — see the SSP twin: the boundary comes from the form.
    boundary = AuthorizationBoundary.find_by(id: params[:authorization_boundary_id])
    document = SarFromProfileService.new(profile, name: params[:sar_name],
                                         authorization_boundary: boundary).create

    audit_log("sar_document_created", subject: document,
      metadata: { name: document.name, creation_method: "profile", source_profile_id: profile.id })

    flash[:success] = "SAR '#{document.name}' created from profile '#{profile.name}'."
    redirect_to sar_document_path(document)
  rescue ArgumentError => e
    flash[:error] = e.message
    redirect_to select_profile_sar_documents_path
  rescue ActiveRecord::RecordNotFound
    flash[:error] = "Profile not found."
    redirect_to select_profile_sar_documents_path
  rescue ActiveRecord::RecordInvalid => e
    # #952 — most commonly a missing authorization boundary. Report it on the
    # picker rather than 500ing.
    flash[:error] = e.record.errors.full_messages.join(", ")
    redirect_to select_profile_sar_documents_path
  end

  def select_ssp
    @ssps = SspDocument.where(status: "completed")
                       .order(updated_at: :desc)
  end

  def create_from_ssp
    ssp = SspDocument.find_by!(slug: params[:source_ssp_id])
    # #952 — the boundary is inherited from the SSP being assessed.
    document = SarFromSspService.new(ssp, name: params[:sar_name]).create

    audit_log("sar_document_created", subject: document,
      metadata: { name: document.name, creation_method: "ssp", source_ssp_id: ssp.id })

    flash[:success] = "SAR '#{document.name}' created from SSP '#{ssp.name}'."
    redirect_to sar_document_path(document)
  rescue ArgumentError => e
    flash[:error] = e.message
    redirect_to select_ssp_sar_documents_path
  rescue ActiveRecord::RecordNotFound
    flash[:error] = "SSP not found."
    redirect_to select_ssp_sar_documents_path
  end

  def download_json
    json_data = JsonExportService.export_sar(@sar_document)

    audit_log("sar_document_exported", subject: @sar_document, metadata: { name: @sar_document.name, format: "json" })

    send_data json_data,
              filename:    "#{@sar_document.name}_#{Date.today}.json",
              type:        JSON_CONTENT_TYPE,
              disposition: "attachment"
  end

  def download_excel
    excel_data = SarExcelExportService.new(@sar_document).export

    audit_log("sar_document_exported", subject: @sar_document, metadata: { name: @sar_document.name, format: "excel" })

    send_data excel_data,
              filename:    "#{@sar_document.name}_#{Date.today}.xlsx",
              type:        "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
              disposition: "attachment"
  end

  def download_oscal
    service = OscalSarExportService.new(@sar_document)
    result = service.validation_result

    if result.valid?
      audit_log("sar_document_exported", subject: @sar_document, metadata: { name: @sar_document.name, format: "oscal" })

      send_data service.export,
                filename:    "#{@sar_document.name}_oscal_sar_#{Date.today}.json",
                type:        JSON_CONTENT_TYPE,
                disposition: "attachment"
    else
      Rails.logger.warn("OSCAL validation failed for SAR #{@sar_document.id}: #{result.errors.first(3).join('; ')}")
      flash[:warning] = SCHEMA_VALIDATION_FAILED_FLASH
      redirect_to sar_document_path(@sar_document, oscal_validation_failed: 1, oscal_format: "json")
    end
  end

  def download_oscal_validated
    service = OscalSarExportService.new(@sar_document)
    oscal_data = service.export

    audit_log("sar_document_exported", subject: @sar_document, metadata: { name: @sar_document.name, format: "oscal_validated" })

    send_data oscal_data,
              filename:    "#{@sar_document.name}_oscal_ar_#{Date.today}.json",
              type:        JSON_CONTENT_TYPE,
              disposition: "attachment"
  # A document that fails schema validation must not 500 here. This is the
  # route the OSCAL export dropdown's JSON option actually points at, and
  # download_yaml / download_xml / download_oscal all degrade to a flash and
  # a bounce back — this one raised instead, purely because it was the one
  # sibling missing the rescue.
  rescue OscalValidationError => e
    Rails.logger.warn("OSCAL validation failed for SAR #{@sar_document.id}: #{e.message.to_s.truncate(300)}")
    flash[:warning] = SCHEMA_VALIDATION_FAILED_FLASH
    redirect_to sar_document_path(@sar_document, oscal_validation_failed: 1, oscal_format: "json")
  end

  def download_oscal_unvalidated
    service = OscalSarExportService.new(@sar_document)
    oscal_data = service.export_unvalidated

    audit_log("sar_document_exported", subject: @sar_document, metadata: { name: @sar_document.name, format: "oscal_unvalidated" })

    send_data oscal_data,
              filename:    "#{@sar_document.name}_oscal_ar_unvalidated_#{Date.today}.json",
              type:        JSON_CONTENT_TYPE,
              disposition: "attachment"
  end

  def download_yaml
    service = OscalSarExportService.new(@sar_document)
    json_string = params[:skip_validation] ? service.export_unvalidated : service.export
    yaml_data = OscalExportFormatService.to_yaml(json_string)

    audit_log("sar_document_exported", subject: @sar_document, metadata: { name: @sar_document.name, format: "yaml" })

    send_data yaml_data,
              filename:    "#{@sar_document.name}_oscal_sar_#{Date.today}.yaml",
              type:        "application/x-yaml",
              disposition: "attachment"
  rescue OscalValidationError => e
    Rails.logger.warn("OSCAL YAML validation failed for SAR #{@sar_document.id}: #{e.message.to_s.truncate(300)}")
    flash[:warning] = SCHEMA_VALIDATION_FAILED_FLASH
    redirect_to sar_document_path(@sar_document, oscal_validation_failed: 1, oscal_format: "yaml")
  end

  def download_xml
    service = OscalSarExportService.new(@sar_document)
    json_string = params[:skip_validation] ? service.export_unvalidated : service.export
    xml_data = OscalExportFormatService.to_xml(json_string, :assessment_results)

    audit_log("sar_document_exported", subject: @sar_document, metadata: { name: @sar_document.name, format: "xml" })

    send_data xml_data,
              filename:    "#{@sar_document.name}_oscal_sar_#{Date.today}.xml",
              type:        "application/xml",
              disposition: "attachment"
  rescue OscalValidationError => e
    Rails.logger.warn("OSCAL XML validation failed for SAR #{@sar_document.id}: #{e.message.to_s.truncate(300)}")
    flash[:warning] = SCHEMA_VALIDATION_FAILED_FLASH
    redirect_to sar_document_path(@sar_document, oscal_validation_failed: 1, oscal_format: "xml")
  end

  def enrich
    @results      = @sar_document.sar_results.order(:position)
    @observations = @sar_document.sar_results.flat_map { |r| r.sar_observations.to_a }
    @findings     = @sar_document.sar_results.flat_map { |r| r.sar_findings.to_a }
    @risks        = @sar_document.sar_results.flat_map { |r| r.sar_risks.to_a }
  end

  def update_enrich
    ActiveRecord::Base.transaction do
      @sar_document.update!(enrich_params)
      sync_results
      sync_observations
      sync_findings
      sync_risks
      auto_generate_from_excel if params.dig(:sar_document, :auto_generate) == "1"
    end

    @sar_document.regenerate_oscal_uuid!
    audit_log("sar_document_updated", subject: @sar_document, metadata: { name: @sar_document.name, enrichment: true })

    flash[:success] = "SAR enrichment data saved."
    redirect_to sar_document_path(@sar_document)
  rescue StandardError => e
    flash[:error] = "Error saving enrichment: #{e.message}"
    redirect_to enrich_sar_document_path(@sar_document)
  end

  def edit_control
    @control = @sar_document.sar_controls
                             .includes(:sar_control_fields)
                             .find(params[:sar_control_id])
    @catalog_guidance = {}
    normalized = normalize_ctrl_id(@control.control_id)
    if normalized
      ctrl = CatalogControl.guidance_index([ normalized ], catalog: sar_catalog)[normalized]
      @catalog_guidance[normalized] = ctrl if ctrl
    end

    render partial: "sar_documents/edit_control_form",
           locals: { control: @control, sar_document: @sar_document }
  end

  def update_metadata
    if @sar_document.update(document_metadata_params)
      @sar_document.regenerate_oscal_uuid!
      audit_log("sar_document_updated", subject: @sar_document, metadata: { name: @sar_document.name, metadata_update: true })
      flash[:success] = "Document updated"
    else
      flash[:error] = @sar_document.errors.full_messages.join(", ")
    end
    redirect_to sar_document_path(@sar_document)
  end

  def status
    render json: {
      status: @sar_document.status,
      error_message: @sar_document.error_message
    }
  end

  # PATCH /sar_documents/:id/associate_source
  # Body: sar_document[sap_document_id], sar_document[ssp_document_id],
  #       sar_document[profile_document_id]. After saving the link, re-runs
  #       the enrichment pipeline so SAR controls get responsibility,
  #       implementation, and impact_statement fields from the linked SSP
  #       (directly or via SAP -> SSP).
  def associate_source
    sap_id     = params.dig(:sar_document, :sap_document_id)
    ssp_id     = params.dig(:sar_document, :ssp_document_id)
    profile_id = params.dig(:sar_document, :profile_document_id)

    @sar_document.update!(
      sap_document_id:     sap_id.presence,
      ssp_document_id:     ssp_id.presence,
      profile_document_id: profile_id.presence
    )

    # Re-run objective backfill so per-objective records pick up prose/labels
    # from the linked profile catalog now that we have a source.
    objective_count = ApplicationRecord.transaction(requires_new: true) do
      ControlObjectiveExtractorService.new(@sar_document).backfill!
    end

    # Copy back-matter resources from each linked source. Mirrors the SAP
    # pattern -- without this, a SAR import with no native back-matter
    # would never show resources even when the upstream SSP/profile has
    # them. Reads from BOTH BackMatterResource records (managed) AND
    # import_metadata["back_matter"] (imported OSCAL hashes).
    bm_count = copy_back_matter_into_sar(sap_id, ssp_id, profile_id)

    audit_log("sar_document_reprocessed", subject: @sar_document,
              metadata: { sap_id: sap_id, ssp_id: ssp_id, profile_id: profile_id,
                          objectives_assigned: objective_count,
                          back_matter_copied: bm_count })

    msg = "Source associated."
    msg += " #{objective_count} objectives populated." if objective_count > 0
    msg += " #{bm_count} back-matter resources copied." if bm_count > 0
    flash[:success] = msg
    redirect_to sar_document_path(@sar_document)
  rescue StandardError => e
    flash[:error] = "Failed to associate: #{e.message}"
    redirect_to sar_document_path(@sar_document)
  end

  # PATCH /sar_documents/:id/update_objective
  def update_objective
    objective = SarControlObjective.joins(sar_control: :sar_document)
                                   .find_by!(id: params[:objective_id],
                                             sar_documents: { id: @sar_document.id })

    permitted = params.require(:sar_control_objective)
                      .permit(:status, :assessor_name, :assessor_notes)

    # SarObjectiveDetermination keeps the control's risk in step, so a failed
    # objective reaches the POA&M. The API calls the same service.
    if SarObjectiveDetermination.new(objective).record(**permitted.to_h.symbolize_keys)
      audit_log("sar_objective_updated", subject: @sar_document,
                metadata: { objective_id: objective.objective_id, status: objective.status })
      flash[:success] = "Objective #{objective.label.presence || objective.objective_id} updated."
    else
      flash[:error] = objective.errors.full_messages.join(", ")
    end
    redirect_to sar_document_path(@sar_document, anchor: "obj-#{objective.id}")
  end

  def destroy
    name = @sar_document.name
    if @sar_document.destroy
      audit_log("sar_document_deleted", subject: @sar_document, metadata: { name: name })
      flash[:success] = "SAR '#{name}' deleted."
      redirect_to sar_documents_path
    else
      audit_log("sar_document_delete_blocked", subject: @sar_document,
        metadata: { name: name, reason: @sar_document.errors.full_messages.join(", ") })
      flash[:error] = @sar_document.errors.full_messages.join(", ")
      redirect_to sar_document_path(@sar_document)
    end
  end

  private

  # #1312 — the control's Edit form records every objective's determination in
  # its one Save, through SarObjectiveDetermination (as update_objective and the
  # API do), so a failed objective still opens the control's risk. An objective
  # left as it was changes nothing; one from another control is refused.
  # The assessor is the form's own Assessor field, or the signed-in user.
  def record_determinations(control)
    raw = params[:objectives]
    return [] unless raw.respond_to?(:keys)

    by_id = control.sar_control_objectives.index_by { _1.id.to_s }
    assessor = params.dig(:fields, :assessor).presence || current_user&.display_label
    raw.keys.filter_map do |id|
      objective = by_id[id.to_s] || raise(ArgumentError, "objective #{id} is not part of #{control.control_id}")
      attrs = raw[id].permit(:status, :assessor_notes).to_h.symbolize_keys
      attrs[:assessor_notes] = attrs[:assessor_notes].to_s.strip.presence if attrs.key?(:assessor_notes)
      next if attrs.all? { |key, value| objective.public_send(key).presence == value.presence }

      attrs[:assessor_name] = assessor if attrs[:status] && attrs[:status] != objective.status
      raise ActiveRecord::RecordInvalid, objective unless SarObjectiveDetermination.new(objective).record(**attrs)
      objective
    end
  end

  # The catalog this assessment's controls come from, through its baseline.
  def sar_catalog
    return @sar_catalog if defined?(@sar_catalog)

    @sar_catalog = (@sar_document.profile_document || @sar_document.ssp_document&.profile_document)&.control_catalog
  end

  # #1114 — the SAR control filters, one question each.
  #
  # These were four inline blocks in `show`, which is what pushed that action to
  # a cognitive complexity of 18 (Sonar `rubydre:S3776`, threshold 15). Named
  # separately they are independently readable and independently testable, and
  # the reason each is written the way it is stays attached to it.

  # Context: which slice of the system the reader is looking at. Applied BEFORE
  # the heatmap is built, so the family cards reflect the active selection.
  def filter_by_context(scope)
    scope = scope.where(section: params[:section])                 if params[:section].present?
    scope = scope.where(subject_asset: params[:asset])             if params[:asset].present?
    scope = scope.where(subject_environment: params[:environment]) if params[:environment].present?
    scope
  end

  # Raw SQL rather than `#or`, which is structurally incompatible with the joins
  # in play.
  #
  # UPCASE THE PARAMETER, not just the column (#1094). Both sides of this OR
  # require the VALUE to already be uppercase: `control_family` is stored
  # uppercase ("AC", "AT", ...) and the fallback upcases the column but not what
  # it is compared against. `control_id` is stored LOWERCASE ("ac-1"), so a
  # lowercase family is the natural thing to type or to build from an id — and it
  # returned "0 of 150 controls" while reporting that as the answer. Every family
  # tile links uppercase, so only hand-typed, bookmarked and API-built URLs were
  # affected, silently.
  #
  # Matches ControlLookupService:159 and Api::V1::CatalogControls:124, which both
  # normalise with `.to_s.upcase`; this was the one site that did not.
  def filter_by_family(scope)
    return scope if params[:family].blank?

    scope.where(
      "control_family = :family OR (control_family IS NULL AND UPPER(SPLIT_PART(control_id, '-', 1)) = :family)",
      family: params[:family].to_s.upcase
    )
  end

  # `cached_result` with a fallback to the `result` field for rows that predate
  # the denormalised column.
  def filter_by_result(scope)
    return scope if params[:status].blank?

    scope.where(
      "cached_result = :status OR (cached_result IS NULL AND sar_controls.id IN " \
      "(SELECT sar_control_id FROM sar_control_fields WHERE field_name = 'result' AND field_value = :status))",
      status: params[:status]
    )
  end

  # #1114 — the assessment METHOD the plan calls for.
  #
  # The coverage heatmap's badges are methods, so its links carry `?method=`.
  # Methods live on the linked SAP, not on `sar_controls`, so this resolves the
  # control ids carrying the method and filters on those.
  def filter_by_assessment_method(scope)
    return scope if params[:method].blank?

    wanted = params[:method].to_s.downcase
    ids = planned_methods_by_control.filter_map do |control_id, methods|
      next control_id if wanted == "multiple" && methods.size > 1
      next control_id if wanted == ApplicationHelper::LABEL_NONE.downcase && methods.empty?

      control_id if methods.include?(wanted)
    end

    # Compared canonically: the plan and the results spell control ids
    # differently ("AC-1" vs "ac-1"), and a raw match silently returns nothing.
    #
    # Stays a RELATION: the caller orders, includes and paginates this, and
    # `.select {}` on a relation returns an Array, which breaks all three.
    matching_ids = scope.pluck(:id, :control_id).filter_map do |id, control_id|
      id if ids.include?(ControlId.canonical(control_id).to_s.downcase)
    end
    scope.where(id: matching_ids)
  end

  METHOD_ORDER = %w[examine interview test].freeze

  # family => { method => count }, the same shape SAP's heatmap uses.
  #
  # The methods come from the linked SAP where there is one — the PLAN is what
  # says how a control will be assessed, and #1114's whole point is that the SAR
  # reads down the chain rather than inventing its own answer. Where no SAP is
  # linked, they come from the catalog's own 800-53A `assessment-method` parts,
  # which is the same authority the SAP itself draws on.
  def build_method_heatmap_from_scope(scope)
    methods_by_control = planned_methods_by_control
    data = {}

    scope.where.not(control_family: [ nil, "" ])
         .pluck(:control_family, :control_id).each do |family, control_id|
      methods = methods_by_control[ControlId.canonical(control_id).to_s.downcase] || []
      data[family] ||= Hash.new(0)
      if methods.empty?
        data[family][ApplicationHelper::LABEL_NONE] += 1
      else
        data[family]["multiple"] += 1 if methods.size > 1
        methods.each { |m| data[family][m] += 1 }
      end
    end

    families = data.keys.sort
    all_methods = data.values.flat_map(&:keys).uniq
    ordered = METHOD_ORDER.select { |m| all_methods.include?(m) }
    ordered << "multiple" if all_methods.include?("multiple")
    ordered += (all_methods - METHOD_ORDER - [ "multiple" ]).sort

    [ data, families, ordered ]
  end

  # canonical control id => ["examine", "interview", ...]
  def planned_methods_by_control
    sap = @sar_document.sap_document
    if sap
      return sap.sap_controls.pluck(:control_id, :assessment_method).each_with_object({}) do |(cid, raw), acc|
        acc[ControlId.canonical(cid).to_s.downcase] =
          raw.to_s.split(",").map { |m| m.strip.downcase }.reject(&:blank?).uniq
      end
    end

    # No plan linked — fall back to what 800-53A itself prescribes, in this
    # assessment's own catalog when it has one.
    CatalogControlPart
      .joins(catalog_control: :control_family)
      .where(sar_catalog ? { control_families: { control_catalog_id: sar_catalog.id } } : {})
      .where(part_name: "assessment-method")
      .pluck(Arel.sql("catalog_controls.control_id"), :props_data)
      .each_with_object(Hash.new { |h, k| h[k] = [] }) do |(cid, props), acc|
        method = Array(props).find { |pr| pr["name"] == "method" }
        next if method.nil?

        acc[ControlId.canonical(cid).to_s.downcase] |= [ method["value"].to_s.downcase ]
      end
  end

  # family => percent of that family's objectives that carry a DETERMINATION.
  #
  # "Assessed" means a determination was recorded — satisfied or not-satisfied.
  # `pending` and `in-progress` are not assessed, and `not_applicable` is a
  # scoping decision rather than an assessment, so none of them count toward
  # progress. Same rule the exporter applies when deciding what may become a
  # finding, so the tile and the artifact cannot disagree.
  def build_assessed_pct_by_family(scope)
    families = scope.where.not(control_family: [ nil, "" ]).distinct.pluck(:control_family)
    return {} if families.empty?

    # #1114 — CONTAINERS are excluded from the denominator.
    #
    # NIST's tree carries grouping nodes with a label and no prose, and there is
    # nothing to determine about them. Counting them as outstanding work made the
    # bar unreachable: ac-1 has 24 objectives of which 7 are containers, so a
    # FULLY assessed control reported 71%. A progress figure that cannot reach
    # 100% teaches the reader to distrust it.
    rows = SarControlObjective
             .joins(:sar_control)
             .determinable
             .where(sar_controls: { sar_document_id: @sar_document.id, control_family: families })
             .group("sar_controls.control_family", :status).count

    totals = Hash.new(0)
    determined = Hash.new(0)
    rows.each do |(family, status), count|
      totals[family] += count
      determined[family] += count if %w[passing failed].include?(status)
    end

    totals.each_with_object({}) do |(family, total), acc|
      acc[family] = total.zero? ? 0 : (determined[family] * 100.0 / total).round
    end
  end

  # control_id (canonical, downcased) => the control's tailored statement prose.
  #
  # Walks the statement part tree the resolved catalog carries and joins the
  # leaves, so what an assessor reads is the same text the SSP was written
  # against. Empty when no profile is reachable — the view then falls back to the
  # catalog blob, which is worse and still better than showing nothing.
  def build_resolved_statements(controls)
    profile = @sar_document.profile_document || @sar_document.ssp_document&.profile_document
    json = profile&.resolved_catalog_json
    return {} if json.blank? || controls.blank?

    # Enhancements included: they are nested under their parent control.
    nodes = []
    ResolvedCatalog.wrap(json).each_control { |control, _group| nodes << control }
    by_id = nodes.index_by { |c| ControlId.canonical(c["id"]).to_s.downcase }

    controls.each_with_object({}) do |control, acc|
      node = by_id[ControlId.canonical(control.control_id).to_s.downcase]
      next if node.nil?

      prose = []
      walk = lambda do |parts|
        Array(parts).each do |part|
          prose << part["prose"].to_s.strip if %w[statement item].include?(part["name"]) && part["prose"].present?
          walk.call(part["parts"])
        end
      end
      walk.call(node["parts"])
      acc[control.control_id.to_s] = prose.join("\n") if prose.any?
    end
  rescue StandardError
    {}
  end

  # control_id (downcased) => { status:, statements: [{label:, prose:, status:, origination:, roles:}] }
  #
  # The statements are the point. Since #1100 an SSP answers a control PER
  # addressable part — at-1 carries ten — and those individual claims are what an
  # assessor assesses. Summarising them back into one blob here would undo that
  # work on the screen that needs it most. #1312 — each item carries its own
  # status, origination and responsible roles; `status` is the summary of them.
  def build_ssp_context(controls)
    ssp = @sar_document.ssp_document
    return {} if ssp.nil? || controls.blank?

    ids = controls.map { |c| c.control_id.to_s.strip.downcase }.reject(&:blank?).uniq
    return {} if ids.empty?

    progress = SspResponseProgress.new(ssp)
    ssp.ssp_controls
       .includes(:ssp_control_fields, ssp_control_statements: { inheritance_links: :source })
       .select { |c| ids.include?(c.control_id.to_s.strip.downcase) }
       .to_h do |ssp_control|
      fields = ssp_control.ssp_control_fields.index_by(&:field_name)
      statements = ssp_control.ssp_control_statements
                              .sort_by { |s| s.row_order || 0 }
                              .filter_map { |s| ssp_item_context(s) }

      [ ssp_control.control_id.to_s.strip.downcase,
        { status:      progress.items_for(ssp_control.control_id)&.to_s,
          summary:     fields["implementation_statement"]&.field_value.presence,
          statements:  statements } ]
    end
  end

  # One SSP item as the assessor reads it, or nil when it says nothing.
  def ssp_item_context(stmt)
    prose = stmt.implementation_prose.presence
    origination = stmt.effective_origination
    return nil if prose.blank? && stmt.implementation_status.blank? && origination.empty?

    { label: stmt.label.presence || stmt.statement_id, statement_id: stmt.statement_id, prose: prose,
      status: stmt.status_label,
      origination: origination.map { SspControlStatement::ORIGINATION_LABELS[_1] }.join(" + ").presence,
      roles: Array(stmt.responsible_roles_data).filter_map { _1.is_a?(Hash) ? _1["role-id"] : _1 }.join(", ").presence }
  end

  def document_metadata_params
    # #929 — permitted by Api::V1 all along, but not here.
    permitted = params.require(:sar_document).permit(:name, :sar_version, :oscal_version, :description, :published,
      :authorization_boundary_id)
    merge_metadata_extra(permitted, :sar_document)
  end

  def wizard_params
    params.permit(
      :name, :description, :sap_document_id,
      # #952 — a SAR must belong to an authorization boundary.
      :authorization_boundary_id,
      :assessment_start, :assessment_end
    )
  end

  def enrich_params
    params.require(:sar_document).permit(
      :description, :import_ap_href, :oscal_version,
      :assessment_start, :assessment_end
    )
  end

  # ── Enrichment sync helpers ──────────────────────────────────────

  def sync_results
    incoming = params.dig(:sar_document, :results) || []
    existing_ids = @sar_document.sar_results.ids
    seen_ids = []

    incoming.each_with_index do |r_params, idx|
      r_params = r_params.permit(:id, :title, :description, :start_time, :end_time)
      if r_params[:id].present? && existing_ids.include?(r_params[:id].to_i)
        record = @sar_document.sar_results.find(r_params[:id])
        record.update!(r_params.except(:id).merge(position: idx))
        seen_ids << record.id
      else
        next if r_params[:start_time].blank?
        record = @sar_document.sar_results.create!(
          uuid: SecureRandom.uuid,
          title: r_params[:title].presence || "Assessment Result",
          description: r_params[:description],
          start_time: r_params[:start_time],
          end_time: r_params[:end_time],
          position: idx
        )
        seen_ids << record.id
      end
    end

    @sar_document.sar_results.where.not(id: seen_ids).destroy_all if incoming.any?
  end

  def sync_observations
    incoming = params.dig(:sar_document, :observations) || []
    return if incoming.empty?

    default_result = @sar_document.sar_results.first
    return unless default_result

    existing_ids = default_result.sar_observations.pluck(:id)
    seen_ids = []

    incoming.each do |o_params|
      o_params = o_params.permit(:id, :sar_result_id, :title, :description, :collected)
      result = if o_params[:sar_result_id].present?
        @sar_document.sar_results.find_by(id: o_params[:sar_result_id]) || default_result
      else
        default_result
      end

      if o_params[:id].present? && existing_ids.include?(o_params[:id].to_i)
        record = SarObservation.find(o_params[:id])
        record.update!(o_params.except(:id, :sar_result_id))
        seen_ids << record.id
      else
        record = result.sar_observations.create!(
          uuid: SecureRandom.uuid,
          title: o_params[:title].presence || "Observation",
          description: o_params[:description].presence || NO_DESCRIPTION,
          collected: o_params[:collected].present? ? o_params[:collected] : Time.current
        )
        seen_ids << record.id
      end
    end
  end

  def sync_findings
    incoming = params.dig(:sar_document, :findings) || []
    return if incoming.empty?

    default_result = @sar_document.sar_results.first
    return unless default_result

    incoming.each do |f_params|
      f_params = f_params.permit(:id, :sar_result_id, :title, :description, :target_control_id, :target_status)
      result = if f_params[:sar_result_id].present?
        @sar_document.sar_results.find_by(id: f_params[:sar_result_id]) || default_result
      else
        default_result
      end

      target_data = {
        "type" => "objective-id",
        "target-id" => f_params[:target_control_id].presence || "unknown",
        "status" => { "state" => f_params[:target_status].presence || "not-satisfied" }
      }

      if f_params[:id].present?
        # Scoped to THIS document. A bare `SarFinding.find_by(id:)` let anyone who
        # may edit one SAR overwrite a finding in another, by id. (AC-3)
        record = SarFinding.joins(:sar_result).where(sar_results: { sar_document_id: @sar_document.id })
                           .find_by(id: f_params[:id])
        record&.update!(
          title: f_params[:title],
          description: f_params[:description],
          target_data: target_data
        )
      else
        result.sar_findings.create!(
          uuid: SecureRandom.uuid,
          title: f_params[:title].presence || "Finding",
          description: f_params[:description].presence || NO_DESCRIPTION,
          target_data: target_data
        )
      end
    end
  end

  SAR_RISK_FORM_COLLECTIONS = %i[threat_ids_data mitigating_factors_data remediations_data].freeze

  def document_risks
    SarRisk.joins(:sar_result).where(sar_results: { sar_document_id: @sar_document.id })
  end

  # The result a submitted risk belongs to: the one it names on this SAR, else
  # the SAR's first result.
  def risk_result(sar_result_id, default_result)
    return default_result if sar_result_id.blank?

    @sar_document.sar_results.find_by(id: sar_result_id) || default_result
  end

  def sync_risks
    incoming = params.dig(:sar_document, :risks) || []
    return if incoming.empty?

    default_result = @sar_document.sar_results.first
    return unless default_result

    incoming.each do |r_params|
      # #1090 — statement is OSCAL-required and impact/likelihood are the
      # rating; none of the three could be entered before, so every SAR risk
      # in the estate carried a blank rating and the exporter had nothing to
      # put in `characterizations`.
      # #1092 — the OSCAL collections the form now offers. Shapes come from
      # RiskCollectionParams so the form and Api::V1 accept the same thing.
      # v1.17.2 — deadline and remediations, the last two OSCAL risk fields the
      # card could not author. The API has accepted both since #1092.
      r_params = r_params.permit(:id, :sar_result_id, :title, :description, :status,
                                 :statement, :impact, :likelihood, :deadline, :collections_present,
                                 threat_ids_data: RiskCollectionParams::THREAT_IDS,
                                 mitigating_factors_data: RiskCollectionParams::MITIGATING_FACTORS,
                                 remediations_data: RiskCollectionParams::REMEDIATIONS)
      result = risk_result(r_params[:sar_result_id], default_result)

      # Scoped to THIS document, as results and observations already were: a
      # bare `SarRisk.find_by(id:)` let anyone who may edit one SAR overwrite a
      # risk in another, by id. (AC-3)
      record = document_risks.find_by(id: r_params[:id]) if r_params[:id].present?
      attrs = normalise_form_risk_collections(r_params, record: record, collections: SAR_RISK_FORM_COLLECTIONS)

      if r_params[:id].present?
        record&.update!(attrs.except(:id, :sar_result_id))
      else
        result.sar_risks.create!(
          uuid: SecureRandom.uuid,
          title: r_params[:title].presence || "Risk",
          description: r_params[:description].presence || NO_DESCRIPTION,
          statement: r_params[:statement].presence || NO_DESCRIPTION,
          impact: r_params[:impact].presence,
          likelihood: r_params[:likelihood].presence,
          status: r_params[:status].presence || "open",
          deadline: r_params[:deadline].presence,
          threat_ids_data: attrs[:threat_ids_data] || [],
          mitigating_factors_data: attrs[:mitigating_factors_data] || [],
          remediations_data: attrs[:remediations_data] || []
        )
      end
    end
  end

  def auto_generate_from_excel
    return if @sar_document.sar_results.exists?

    result = @sar_document.sar_results.create!(
      uuid: SecureRandom.uuid,
      title: "Assessment Results for #{@sar_document.name}",
      description: "Auto-generated from Excel assessment data.",
      start_time: @sar_document.assessment_start || @sar_document.created_at || Time.current,
      end_time: @sar_document.assessment_end || Time.current,
      position: 0
    )

    @sar_document.sar_controls.includes(:sar_control_fields).find_each do |control|
      next if control.control_id.blank?

      field_map = control.sar_control_fields.index_by(&:field_name)
      result_val = field_map["result"]&.field_value.presence || "Not Tested"

      # Create observation
      obs = result.sar_observations.create!(
        uuid: SecureRandom.uuid,
        title: "Assessment of #{control.control_id}",
        description: "Control: #{control.control_id}\nResult: #{result_val}",
        collected: @sar_document.assessment_start || @sar_document.created_at || Time.current,
        methods_data: [ "TEST" ]
      )

      # Create finding
      control_id = control.control_id.strip.downcase.gsub(/\s+/, "-").gsub("(", ".").gsub(")", "")
      status_state = result_val.to_s.downcase.start_with?("pass") ? "satisfied" : "not-satisfied"

      finding = result.sar_findings.create!(
        uuid: SecureRandom.uuid,
        title: "Finding for #{control.control_id}",
        description: "Assessment finding for control #{control.control_id}: #{result_val}",
        target_data: {
          "type" => "objective-id",
          "target-id" => control_id,
          "status" => { "state" => status_state }
        }
      )

      # Link finding to observation
      SarFindingObservation.create!(sar_finding: finding, sar_observation: obs)
    end
  end

  # #1114 — REMOVED, along with the copying it existed to do.
  #
  # It walked every SAR control and copied `responsibility`, `implementation` and
  # `impact_statement` from the linked SSP. Those were SNAPSHOTS: stale from the
  # SSP's next edit, and blank on every document this had never been run against,
  # which is what the owner saw. The screen reads the SSP live
  # (`build_ssp_context`), so a copy is a second answer to the same question that
  # can only diverge — the dual-store trap of #1113.
  #
  # `87e2cb80` emptied the mappings hash but left the walk in place, so it went on
  # loading every SSP control and iterating an empty hash on each association.
  # Sonar found the unused local; the pointless walk was the part that mattered.
  #
  # NOTE: an earlier comment here claimed `ssp_status` was "still copied below".
  # It is not written here at all — `SarFromSspService` writes it when a SAR is
  # generated from an SSP (`sar_from_ssp_service.rb:108`). The claim was wrong.

  def resolve_linked_ssp_for_sar(sar)
    return SspDocument.find_by(id: sar.ssp_document_id) if sar.ssp_document_id.present?
    return nil if sar.sap_document_id.blank?
    sap = SapDocument.find_by(id: sar.sap_document_id)
    return nil if sap.nil? || sap.ssp_document_id.blank?
    SspDocument.find_by(id: sap.ssp_document_id)
  end

  # Copy back-matter resources from each linked source (SAP + its chained
  # SSP/profile, the directly linked SSP, the directly linked profile)
  # into this SAR. All back-matter is now first-class
  # BackMatterResource rows (#583) — a single pass over
  # source.back_matter_resources is sufficient. Idempotent on the
  # upstream UUID (tracked via resource_data["source_uuid"]). Returns
  # count of newly-created records.
  def copy_back_matter_into_sar(sap_id, ssp_id, profile_id)
    sources = gather_back_matter_sources(sap_id, ssp_id, profile_id)

    # source_uuids tracks which upstream UUIDs we've already copied so a
    # second associate_source call doesn't produce duplicates.
    existing_source_uuids = @sar_document.back_matter_resources
                                         .pluck(:uuid, :resource_data)
                                         .map { |u, d| (d || {})["source_uuid"] || u }
                                         .to_set
    copied = 0

    sources.each do |source|
      next unless source.respond_to?(:back_matter_resources)
      source.back_matter_resources.each do |src_bm|
        next if existing_source_uuids.include?(src_bm.uuid)
        # UUID is globally unique at the DB level, so we generate a
        # new UUID for the SAR's copy and stash the original in
        # resource_data["source_uuid"] for traceability.
        merged_data = (src_bm.resource_data || {}).merge("source_uuid" => src_bm.uuid)
        @sar_document.back_matter_resources.create!(
          uuid:          SecureRandom.uuid,
          title:         src_bm.title,
          description:   src_bm.description,
          rel:           src_bm.rel,
          media_type:    src_bm.media_type,
          href:          src_bm.href,
          source:        "imported",
          resource_data: merged_data
        )
        existing_source_uuids << src_bm.uuid
        copied += 1
      end
    end

    copied
  end

  # Collects the upstream documents whose back-matter should be copied into
  # the SAR (extracted from #copy_back_matter_into_sar to bound complexity).
  def gather_back_matter_sources(sap_id, ssp_id, profile_id)
    sources = []
    if sap_id.present?
      sap = SapDocument.find_by(id: sap_id)
      if sap
        sources << sap
        sources << SspDocument.find_by(id: sap.ssp_document_id)         if sap.ssp_document_id.present?
        sources << ProfileDocument.find_by(id: sap.profile_document_id) if sap.profile_document_id.present?
      end
    end
    sources << SspDocument.find_by(id: ssp_id)         if ssp_id.present?
    sources << ProfileDocument.find_by(id: profile_id) if profile_id.present?
    sources.compact!
    sources.uniq!
    sources
  end

  def set_sar_document
    @sar_document = SarDocument.find_by!(slug: params[:id])
  end

  # OscalExportable hooks
  def oscal_export_document = @sar_document
  def oscal_export_service(doc) = OscalSarExportService.new(doc)
  def oscal_document_type_label = "SAR"

  def publish_config
    {
      document: @sar_document,
      audit_event: "sar_document_published",
      redirect_path: sar_document_path(@sar_document),
      label: "SAR"
    }
  end

  def ensure_editable!
    return unless @sar_document.published_lifecycle?

    flash[:error] = "This SAR is published and read-only. Create a copy to make changes."
    redirect_to sar_document_path(@sar_document)
  end

  def filter_params
    params.except(:controller, :action, :id)
          .permit(:section, :family, :status, :method, :asset, :environment, :page).to_h
  end

  SAR_STATUS_ORDER = [
    "Pass", "Failed",
    "Final Satisfied", "Final - Not Satisfied", "Not Satisfied", "Not Specified",
    # Legacy
    "Partial", "Fail", "Not Tested", "Not Applicable"
  ].freeze

  def build_heatmap_from_scope(scope)
    scope = scope.where.not(control_id: [ nil, "" ])

    # Use denormalized columns if available, otherwise fall back to SQL extraction
    has_denormalized = scope.where.not(control_family: nil).exists?

    if has_denormalized
      rows = scope.group(:control_family, :cached_result).count
    else
      # Fallback for pre-existing data without denormalized columns:
      # join to sar_control_fields for result, compute family from control_id
      rows = {}
      scope.includes(:sar_control_fields).find_each(batch_size: 1000) do |control|
        family = control.control_id.to_s.split("-").first.upcase
        next if family.blank?
        result_field = control.sar_control_fields.find { |f| f.field_name == "result" }
        status = result_field&.field_value.presence || "(Unknown)"
        rows[[ family, status ]] ||= 0
        rows[[ family, status ]] += 1
      end
    end

    data = {}
    rows.each do |(family, result), count|
      status = result.presence || "(Unknown)"
      data[family] ||= {}
      data[family][status] = count
    end

    families     = data.keys.sort
    all_statuses = data.values.flat_map(&:keys).uniq
    ordered      = SAR_STATUS_ORDER.select { |s| all_statuses.include?(s) }
    ordered     += (all_statuses - SAR_STATUS_ORDER).sort

    [ data, families, ordered ]
  end

  OBJECTIVE_STATUS_ORDER = %w[failed in-progress pending passing not_applicable not_assessed].freeze
end
