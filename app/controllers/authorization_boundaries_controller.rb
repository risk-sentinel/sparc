class AuthorizationBoundariesController < ApplicationController
  include CollectionViewable
  include BulkDestroyable
  include AuthorizationBoundaryAccess

  before_action :set_authorization_boundary, only: [
    :show, :edit, :update, :destroy,
    :ato_wizard, :create_ato_package, :download_ato_package,
    :attach_document
  ]

  # #929 — document types that carry `authorization_boundary_id` and can
  # therefore be attached to a boundary after upload. CDEF is deliberately
  # absent: it has no such column, and its scope is re-pointed through
  # CdefScopeService instead.
  ATTACHABLE_TYPES = %w[ssp sap sar poam].freeze
  # #1244 — every action checks the caller against THIS boundary
  # (AuthorizationBoundaryAccess). Only bulk_destroy used to be guarded, so any
  # signed-in user who knew a slug could read, edit or delete a boundary and
  # build or download its ATO package. Delete is administrator-only, as on the
  # API (#629 for bulk).
  before_action :authorize_boundary_read!,   only: %i[show download_ato_package]
  before_action :authorize_boundary_write!,  only: %i[edit update attach_document ato_wizard create_ato_package]
  before_action :authorize_boundary_create!, only: %i[new create]
  before_action :authorize_admin!,           only: %i[destroy bulk_destroy]

  def index
    # #1247 — only the boundaries this user may see (visible_to, the sidebar's
    # set), and the tiles count those. The list and tiles covered the whole
    # instance, disclosing other systems to people with no role on them.
    scope = AuthorizationBoundary.visible_to(current_user).order(updated_at: :desc)
    @total_count = scope.count
    @active_count = scope.where(status: "active").count
    @member_count = AuthorizationBoundary.person_keys(scope.reorder(nil).select(:id)).size

    # #1248 — the Organization column appears only when the boundaries this user
    # may see span more than one organization; otherwise every row would say
    # the same thing.
    @show_organization = scope.reorder(nil).where.not(organization_id: nil)
                              .distinct.count(:organization_id) > 1

    # 1.18.0-rf — the Boundaries tab: filters in the left
    # column, counted on the visible set before any filter applies.
    scope = filter_boundary_tab(scope)

    # #672 — filter listed rows; the tiles above keep showing totals.
    scope = scope.search_text(params[:q])

    # #1248 — Next decision is sortable, through the model's allow-list (the
    # API reads the same one). Anything else keeps the default order.
    @sort = params[:sort].to_s if AuthorizationBoundary::SORTS.key?(params[:sort].to_s)
    scope = scope.sorted_by(@sort).includes(:organization)

    # #888 — cards by default, remembered per screen, and paginated.
    @view_mode = resolve_view_mode(:authorization_boundaries)
    @pagy, @authorization_boundaries = paginate_collection(scope)
    load_boundary_tab_rows
  end

  def show
    @boundaries = @authorization_boundary.boundaries.includes(:cdef_documents).order(:name)
    # #770 bug 3 — unified roster so personnel added via admin (user_roles) are
    # visible here alongside legacy memberships. AC-3: reflects the full set of
    # subjects granted access to this boundary regardless of assignment path.
    @personnel = @authorization_boundary.personnel_roster
    @summary   = @authorization_boundary.artifact_summary
    # #770 bug 5 — boundary-scoped evidence artifacts (already the source of
    # OSCAL back-matter via evidence -> back_matter_resource), surfaced here so
    # they can be managed from the boundary screen.
    @evidences = @authorization_boundary.evidences.order(created_at: :desc)
    # #940 — the same service the API serves at .../readiness, so the screen and
    # the endpoint cannot disagree. Read-only, so it is safe on every page load.
    @readiness = BoundaryReadinessService.new(@authorization_boundary).report
    # A boundary has ONE SSP (`has_one`), which silently shows whichever row it
    # finds first when several point here. Production has no shell to look, so
    # the drift is reported on the screen that would otherwise hide it.
    @linked_ssps = SspDocument.where(authorization_boundary_id: @authorization_boundary.id).order(:name).to_a
    # 1.18.0-rf #1301 — the boundary home's facts (shell only; built lazily).
    @home = BoundaryHome.new(@authorization_boundary)
  end

  # GET /authorization_boundaries/:id/attach_document?type=ssp
  #
  # #929 — the Artifact Summary's "Add…" tile used to link to the plain index of
  # every document of that type, with no reference to the boundary you came
  # from, so it could not do the one thing it advertised. This screen offers the
  # two ways to fill an empty slot: attach a document that belongs to no
  # boundary, or upload a new one with this boundary pre-selected.
  def attach_document
    @document_type = params[:type].to_s
    unless ATTACHABLE_TYPES.include?(@document_type)
      flash[:error] = "Unknown document type."
      return redirect_to authorization_boundary_path(@authorization_boundary)
    end

    @document_class = DocumentTypeRegistry.for(@document_type).document_class
    @candidates     = attachable_candidates(@document_class)
  end

  def new
    @authorization_boundary = AuthorizationBoundary.new
  end

  def create
    @authorization_boundary = AuthorizationBoundary.new(authorization_boundary_params)

    if @authorization_boundary.save
      audit_log("authorization_boundary_created", subject: @authorization_boundary, metadata: { name: @authorization_boundary.name })
      flash[:success] = "Authorization boundary '#{@authorization_boundary.name}' created."
      redirect_to @authorization_boundary
    else
      flash.now[:error] = @authorization_boundary.errors.full_messages.join(", ")
      render :new, status: :unprocessable_content
    end
  end

  def edit
    # Empty action: renders edit.html.erb; the record is loaded by a set_* before_action.
  end

  def update
    metadata_or_profile_changed =
      authorization_boundary_params.key?(:boundary_metadata) ||
      authorization_boundary_params.key?(:profile_document_id) ||
      AuthorizationBoundary::BOUNDARY_DATE_KEYS.any? { |k| authorization_boundary_params.key?(k) }

    if @authorization_boundary.update(authorization_boundary_params)
      audit_log("authorization_boundary_updated", subject: @authorization_boundary, metadata: { name: @authorization_boundary.name })
      # #395 P3: when boundary-level metadata changes, propagate to all
      # linked documents in the background.
      BoundaryMetadataSyncJob.perform_later(@authorization_boundary.id) if metadata_or_profile_changed
      flash[:success] = "Authorization boundary updated."
      redirect_to @authorization_boundary
    else
      flash.now[:error] = @authorization_boundary.errors.full_messages.join(", ")
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    name = @authorization_boundary.name
    # #629 — honor the referential-integrity guard: only flash success if the
    # destroy actually happened (previously it always claimed success + logged
    # the delete before attempting it).
    if @authorization_boundary.destroy
      audit_log("authorization_boundary_deleted", subject: @authorization_boundary, metadata: { name: name })
      flash[:success] = "Authorization boundary '#{name}' deleted."
      redirect_to authorization_boundaries_path
    else
      audit_log("authorization_boundary_delete_blocked", subject: @authorization_boundary,
        metadata: { name: name, reason: @authorization_boundary.errors.full_messages.join(", ") })
      flash[:error] = @authorization_boundary.errors.full_messages.join(", ")
      redirect_to @authorization_boundary
    end
  end

  # DELETE /authorization_boundaries/bulk_destroy (#629) — admin-only.
  def bulk_destroy
    perform_bulk_destroy(
      model_class:   AuthorizationBoundary,
      redirect_path: authorization_boundaries_path,
      label:         "authorization boundary"
    )
  end

  # ── ATO Package Wizard ─────────────────────────────────────────

  def ato_wizard
    @memberships = @authorization_boundary.authorization_boundary_memberships.order(:role)
    # #1101 — the wizard starts from what the boundary already knows. Its
    # baseline, once set, is settled context rather than a question; its CDEFs
    # are shown as linked; and each document step defaults to the boundary's
    # own document when it has exactly one.
    @boundary_profile = @authorization_boundary.profile_document
    @profiles    = ProfileDocument.ssp_ready.order(:name)
    @boundary_cdefs = @authorization_boundary.cdef_documents.distinct.order(:name).to_a
    @cdefs       = CdefDocument.where(status: "completed").where.not(id: @boundary_cdefs.map(&:id)).order(:name)
    # #1244 — this boundary's documents only (plus boundary-less ones for an
    # administrator). The wizard listed every completed document on the
    # instance, and "select existing" then moved the chosen one in.
    @ssps        = ato_candidates(SspDocument).where(status: "completed").order(:name)
    @saps        = ato_candidates(SapDocument).where(status: "completed").order(:name)
    @sars        = ato_candidates(SarDocument).where(status: "completed").order(:name)
    @poams       = ato_candidates(PoamDocument).where(status: "completed").order(:name)
    @step_defaults = { ssp: @ssps, sap: @saps, sar: @sars, poam: @poams }
                       .transform_values { |candidates| AtoWizardStep.for(@authorization_boundary, candidates) }

    # Warn if required roles are missing
    roles = @memberships.pluck(:role)
    @missing_roles = []
    @missing_roles << "System Owner" unless roles.include?("system_owner")
    @missing_roles << "Authorizing Official" unless roles.include?("authorizing_official")
  end

  def create_ato_package
    service = AtoPackageService.new(@authorization_boundary, ato_package_params,
                                    existing_scope: method(:ato_candidates))
    service.create

    audit_log("ato_package_created", subject: @authorization_boundary,
      metadata: { name: @authorization_boundary.name })

    flash[:success] = "ATO package built for '#{@authorization_boundary.name}'."
    redirect_to authorization_boundary_path(@authorization_boundary)
  rescue StandardError => e
    flash[:error] = "Error building ATO package: #{e.message}"
    redirect_to ato_wizard_authorization_boundary_path(@authorization_boundary)
  end

  def download_ato_package
    service = AtoPackageExportService.new(@authorization_boundary)
    zip_data = service.generate_zip

    audit_log("ato_package_exported", subject: @authorization_boundary,
      metadata: { name: @authorization_boundary.name })

    send_data zip_data,
              filename: "#{@authorization_boundary.name}_ato_package_#{Date.today}.zip",
              type: "application/zip",
              disposition: "attachment"
  end

  private

  # 1.18.0-rf — "Assigned to me" (a role on the boundary) and status, each a
  # link in the Boundaries tab's left column with its count over `visible`.
  def filter_boundary_tab(visible)
    mine = current_user ? visible.where(id: current_user.user_roles.select(:authorization_boundary_id)) : visible.none
    @boundary_tab = {
      total: visible.count,
      mine: mine.count,
      statuses: visible.reorder(nil).group(:status).count,
      status: (params[:status].to_s if AuthorizationBoundary::STATUSES.include?(params[:status].to_s)),
      mine_selected: params[:mine] == "1"
    }
    scope = @boundary_tab[:mine_selected] ? mine : visible
    @boundary_tab[:status] ? scope.where(status: @boundary_tab[:status]) : scope
  end

  # The rows' figures, one query each for the whole page: open POA&Ms and
  # evidence as each boundary's list counts them (BoundaryScopedList, from the
  # lists' own relations), and the weekly activity behind the sparklines.
  def load_boundary_tab_rows
    ids = @authorization_boundaries.map(&:id)
    # #1412 — information types live on the boundary's current SSP now, chosen
    # per boundary (BoundarySspSync.current_ssp), so they are not preloadable;
    # the categorization column reads them per row.
    ActiveRecord::Associations::Preloader.new(records: @authorization_boundaries.to_a,
                                              associations: %i[profile_document]).call
    @row_counts = {
      poam: BoundaryScopedList.counts_by_boundary(:poam, BoundaryScopedDocument.index_relation(PoamDocumentsController, current_user)),
      evidence: BoundaryScopedList.counts_by_boundary(:evidence, BoundaryScopedDocument.index_relation(EvidencesController, current_user))
    }
    @activity = BoundaryActivity.weekly(ids)
  end

  def access_boundary = @authorization_boundary

  # #1244 — the documents the ATO wizard may link: those already on this
  # boundary, and boundary-less ones on the terms attach_document offers them.
  # A document on ANOTHER boundary is never a candidate; moving one needs write
  # on both boundaries, through the document's own attach_boundary.
  def ato_candidates(document_class)
    document_class.where(authorization_boundary_id: @authorization_boundary.id)
                  .or(attachable_candidates(document_class).unscope(:order))
  end

  def set_authorization_boundary
    @authorization_boundary = AuthorizationBoundary.find_by!(slug: params[:id])
  end

  # Documents belonging to no boundary that this user may be offered (#929).
  #
  # Follows the same rule as BoundaryScopedDocument#boundary_scoped_relation:
  # a boundary-less SSP/SAP/SAR/POA&M is visible to Instance-Admins only (#952),
  # in every configuration (#1327).
  # A non-admin therefore sees an empty list here and repairs an orphan by
  # asking an admin — deliberate, and the reason the empty state says so.
  def attachable_candidates(document_class)
    orphans = document_class.where(authorization_boundary_id: nil).order(created_at: :desc)
    return orphans if current_user&.instance_administrator?

    document_class.none
  end

  def authorization_boundary_params
    params.require(:authorization_boundary).permit(
      :name, :description, :status, :authorization_boundary_description,
      :profile_document_id,                                       # #395 P3
      :fedramp_package_overview_uri,                              # #1354
      # #1154 — top-level, NOT inside boundary_metadata: assigning that hash
      # replaces it whole, so a form posting two dates would erase the rest.
      # The accessors merge one key at a time.
      *AuthorizationBoundary::BOUNDARY_DATE_KEYS,
      :fedramp_overview_from_sparc, :fedramp_enabled,             # #1390
      :fedramp_active_agencies,                                   # #1390, one per line
      boundary_metadata: AuthorizationBoundary::BOUNDARY_METADATA_KEYS,  # #395 P3
      **AuthorizationBoundary::PERMITTED_PARAMS                          # #1390
    ).tap do |permitted|
      # #1390 — the form marks its contacts list, so removing every row
      # clears it (an empty list posts no fields at all).
      permitted[:fedramp_contacts] ||= [] if params[:authorization_boundary][:fedramp_contacts_listed].present?
    end
  end

  def ato_package_params
    params.permit(
      :profile_mode, :profile_document_id,
      :cdef_mode,
      :ssp_mode, :ssp_document_id, :ssp_name, :ssp_description,
      :system_status, :security_sensitivity_level,
      :security_objective_confidentiality, :security_objective_integrity,
      :security_objective_availability, :authorization_boundary_description,
      :sap_mode, :sap_document_id, :sap_name, :sap_description,
      :assessment_type, :assessment_start, :assessment_end,
      :sar_mode, :sar_document_id, :sar_name, :sar_description,
      :sar_assessment_start, :sar_assessment_end,
      :poam_mode, :poam_document_id, :poam_name, :poam_description,
      cdef_document_ids: []
    )
  end
end
