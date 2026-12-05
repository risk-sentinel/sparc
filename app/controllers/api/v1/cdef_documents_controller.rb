# REST API for Component Definition (CDEF) Document management.
#
# All endpoints require Bearer token authentication.
#
# #1032 — writes require `cdef.write`, matching the web controller. They were
# open to any authenticated user until then, so the permission existed, the web
# enforced it, and the API did not: `cdef.write` could be routed around by using
# it. CDEF was the only API document controller with ungated writes.
#
# GET    /api/v1/cdef_documents          — list (filterable)
# GET    /api/v1/cdef_documents/:id      — show
# POST   /api/v1/cdef_documents          — create
# PATCH  /api/v1/cdef_documents/:id      — update
# DELETE /api/v1/cdef_documents/:id      — delete (soft-delete)
#
# NIST 800-53 Controls:
#   AC-3 Access Enforcement (Bearer token auth on all endpoints)
#   AC-6 Least Privilege (authenticated user access)
#   AU-12 Audit Record Generation (mutations logged via audit_log)
# See: docs/compliance/nist-sp800-53-rev5-mapping.md
#
class Api::V1::CdefDocumentsController < Api::V1::BaseController
  include ReconciliationGate
  # #1181 — the OSCAL export body, shared with every other document type.
  include OscalApiExport

  include DocumentApprovalApi
  include FieldImportable
  # #1031 — file ingest; a CDEF is normally authored elsewhere.
  include DocumentFileIngestApi
  before_action :set_cdef, only: [ :show, :update, :destroy, :link_profile, :unlink_profile, :bulk_apply_converter_preview, :bulk_apply_converter_confirm, :source_from_profile, :submit_for_review, :approve, :reject, :import_fields_preview, :import_fields_confirm, :update_scope, :export, :export_signature ]
  # #629 — bulk delete is admin-only.
  before_action :authorize_admin!, only: [ :bulk_destroy ]
  # #1032 — every write gated on `cdef.write`, the same permission and the same
  # action list as the web controller, and the same shape as every sibling API
  # controller (SSP/SAR/SAP/POA&M `authorize_document_write!`, Profile
  # `authorize_profiles_write!`, catalogs `authorize_catalogs_write!`).
  #
  # Not listed here, and deliberately: `bulk_destroy` is admin-only, the
  # field-import pair is gated on `converters.write` (#499), and `approve` /
  # `reject` carry their own authority check inside DocumentApprovalService —
  # adding `cdef.write` to those would change who can approve, which is a
  # different decision.
  #
  # #1258 — `cdef.write` instance-level, or on the boundary the CDEF is scoped
  # to (CdefWriteAccess, shared with the web). Bulk apply and field import write
  # the CDEF too, so they need it as well as converters.write (owner,
  # 2026-10-24). `approve` / `reject` stay as above (#1275).
  include CdefWriteGuards
  before_action :authorize_cdef_write!, only: [ :update, :destroy, :source_from_profile, :submit_for_review,
                                                :link_profile, :unlink_profile,
                                                :update_scope, :bulk_apply_converter_preview,
                                                :bulk_apply_converter_confirm,
                                                :import_fields_preview, :import_fields_confirm ]
  before_action :authorize_cdef_destination!, only: [ :create, :import, :update_scope ]
  # #716 — field import is a bulk mutation; gate it like bulk-apply (converters.write).
  before_action :authorize_bulk_apply!, only: [ :import_fields_preview, :import_fields_confirm ]

  # #716 — FieldImportable hook (CDEF loads into @cdef).
  def field_import_document = @cdef

  # #1031 — DocumentFileIngestApi hook.
  def ingest_type_key = :cdef

  # GET /api/v1/cdef_documents
  def index
    scope = CdefDocument.order(created_at: :desc)
    scope = scope.where(status: params[:status]) if params[:status].present?
    scope = scope.where("name ILIKE ?", "%#{params[:name]}%") if params[:name].present?
    scope = scope.where(cdef_type: params[:cdef_type]) if params[:cdef_type].present?

    # Issue #466 — filter by provenance. source_type=aws_labs returns only
    # AWS-Labs-sourced CDEFs (the inventory); source_type=user_upload
    # excludes them.
    if params[:source_type].present?
      scope = scope.where("import_metadata->>'source_type' = ?", params[:source_type])
    end

    # #887 §5 — free-text search and the browse facets, shared with the web
    # index. Before this, `?q=` here matched name/description only while the
    # UI also matched regions, control ids and capabilities, and the facets
    # did not exist on the API at all.
    query = CdefBrowseQuery.new(params, scope: scope)
    # 1.18.0-rf #1300 — coverage of the boundary's baseline, and sorting by
    # it, as on the list screen: only when `authorization_boundary_id` names a
    # boundary the caller can reach that has a resolved baseline.
    baseline = coverage_baseline_for_index
    if baseline && params[:sort] == "coverage"
      all = query.documents.to_a
      coverage = CdefBaselineGapService.coverage_for(all.map(&:id), baseline)
      result = paginate(all.sort_by { |doc| [ -coverage.dig(doc.id, :pct).to_f, doc.name.to_s.downcase ] })
    else
      result = paginate(query.documents)
      coverage = CdefBaselineGapService.coverage_for(result[:data].map(&:id), baseline) if baseline
    end
    @listing_facts = CdefControl.listing_facts(result[:data].map(&:id))
    @coverage = coverage && { baseline: baseline, by_id: coverage }

    # Summarise only the page, the way the card view does.
    summaries = CdefComponent.summary_for(result[:data].map(&:id))
    # #1089 — one query for the page's baseline links, not one per CDEF.
    @profile_links = CdefDocumentProfileDocument.where(cdef_document_id: result[:data].map(&:id))
                                                .pluck(:cdef_document_id, :profile_document_id)
                                                .group_by(&:first).transform_values { |pairs| pairs.map(&:last) }

    render json: {
      data: result[:data].map { |c| serialize_cdef(c, summary: summaries[c.id]) },
      meta: result[:meta].merge(facets: query.applied_facets)
    }
  end

  # GET /api/v1/cdef_documents/:id
  def show
    render json: {
      data: serialize_cdef(@cdef, detailed: true,
                                  summary: CdefComponent.summary_for([ @cdef.id ])[@cdef.id])
    }
  end

  # POST /api/v1/cdef_documents
  def create
    attrs = cdef_params.except(:scope, :authorization_boundary_id)
    cdef = CdefDocument.new(attrs)
    return if refuse_unauthorized_publication!(cdef, attrs)

    # #498 slice 2 — route through CdefMutationService for post-save
    # OSCAL validation. Empty-CDEF creates skip validation legitimately
    # (the service handles that), so a metadata-only create still works.
    CdefMutationService.apply(cdef) do |c|
      c.save!
      apply_requested_cdef_scope!(c) # #1258 — the scope the guard checked
    end
    finalize_unprocessed_create(cdef)   # #618 — no file to parse ⇒ don't hang in `pending`

    audit_log("cdef_document_created", subject: cdef, metadata: { name: cdef.name })
    render json: { data: serialize_cdef(cdef) }, status: :created
  rescue CdefMutationService::ValidationError, ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # PATCH /api/v1/cdef_documents/:id
  def update
    # #911 layer 2 — OSCAL requires `control-implementation/@source`: a
    # component claims to implement controls FROM something. Refuse the edit
    # until it says what. Declaring the profile is itself permitted.
    return unless enforce_reconciliation!(@cdef, cdef_params)
    return if refuse_unauthorized_publication!(@cdef, cdef_params)

    # #498 slice 1 — route the mutation through CdefMutationService so
    # the post-mutation OSCAL hash is validated against the NIST
    # component-definition schema before the transaction commits. A
    # mutation that would produce an invalid OSCAL document is
    # rejected with 422 instead of silently persisting.
    CdefMutationService.apply(@cdef) do |c|
      c.update!(cdef_params)
    end

    audit_log("cdef_document_updated", subject: @cdef, metadata: { name: @cdef.name })
    # #555 — return the detailed shape so callers can read-after-write.
    render json: { data: serialize_cdef(@cdef, detailed: true) }
  rescue CdefMutationService::ValidationError => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # PATCH /api/v1/cdef_documents/:id/scope
  #
  # #929 — parity with the web `update_scope`, so the UI stays a thin client
  # over the API rather than the only place a CDEF's scope can be re-pointed.
  # Body: { "scope": "instance" | "global" | "boundary", "authorization_boundary_id": N }
  def update_scope
    # #1032 — the inline `cdef.write` check that used to live here is now the
    # shared before_action above. It was correct, but it was one gate plus a
    # special case, which is how the two drift.
    #
    # #980/#1257 — instance-wide publishes this CDEF to EVERY organization on
    # the instance; CdefScopeService.may_scope_instance? decides who may, the
    # same definition the web surface reads. `apply` deliberately carries no
    # such check (it serves the console and the seeds), so each HTTP surface
    # must.
    # NIST 800-53: AC-3 (access enforcement), AC-6 (least privilege).
    if params[:scope].to_s == "instance" && !CdefScopeService.may_scope_instance?(current_user)
      return render json: { error: CdefScopeService::INSTANCE_SCOPE_REFUSAL },
                    status: :forbidden
    end

    CdefScopeService.apply(@cdef,
      scope: params[:scope],
      authorization_boundary_id: params[:authorization_boundary_id],
      organization_id: current_user&.organizations&.first&.id)

    audit_log("cdef_document_scope_updated", subject: @cdef,
      metadata: { name: @cdef.name, scope: params[:scope].to_s,
                  authorization_boundary_id: CdefScopeService.current_boundary_id(@cdef) })
    render json: { data: serialize_cdef(@cdef, detailed: true) }
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # POST /api/v1/cdef_documents/:id/bulk_apply_converter/preview
  # #499 slice 3 — return the changeset a Converter would apply to this
  # CDEF (no writes), plus a HMAC-signed token the confirm endpoint
  # (slice 4) will replay.
  def bulk_apply_converter_preview
    authorize_bulk_apply!

    converter = Converter.find_by(id: params[:converter_id]) ||
                Converter.find_by(uuid: params[:converter_id])
    return render(json: { error: "Converter not found" }, status: :not_found) unless converter

    if @cdef.aws_labs_source?
      return render(
        json: { error: "Cannot bulk-apply to an AWS-Labs-sourced CDEF — clone first" },
        status: :unprocessable_content
      )
    end

    service = CdefBulkApplyService.new(
      cdef:                     @cdef,
      converter:                converter,
      target_rev:               params[:target_rev],
      source_ids:               params[:source_ids],
      only_missing_vs_baseline: ActiveModel::Type::Boolean.new.cast(params[:only_missing_vs_baseline]),
      baseline_profile_id:      params[:baseline_profile_id].presence # #1089
    )

    result = service.preview

    audit_log_api("cdef_bulk_apply_converter_previewed", @cdef,
                  converter_id: converter.id, ready: result.stats[:ready])
    render json: {
      data: {
        cdef_id:        @cdef.id,
        cdef_slug:      @cdef.slug,
        converter_id:   converter.id,
        converter_uuid: converter.uuid,
        target_rev:     params[:target_rev],
        token:          result.token,
        stats:          result.stats,
        rows:           result.rows.map(&:to_h)
      }
    }
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_content
  end

  # POST /api/v1/cdef_documents/:id/bulk_apply_converter/confirm
  # #499 slice 4 — replay a preview token and apply ready rows via
  # CdefMutationService (transactional + OSCAL-validated).
  def bulk_apply_converter_confirm
    authorize_bulk_apply!

    if @cdef.aws_labs_source?
      return render(
        json: { error: "Cannot bulk-apply to an AWS-Labs-sourced CDEF — clone first" },
        status: :unprocessable_content
      )
    end

    selected = params[:selected_target_ids].respond_to?(:to_unsafe_h) ? params[:selected_target_ids].to_unsafe_h : Hash(params[:selected_target_ids])

    result = CdefBulkApplyService.apply!(
      cdef:                @cdef,
      token:               params[:token].to_s,
      selected_target_ids: selected,
      user:                current_user
    )

    render json: { data: { cdef_id: @cdef.id, cdef_slug: @cdef.slug, **result } }
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_content
  rescue CdefMutationService::ValidationError => e
    render json: { error: "OSCAL validation failed: #{e.message.truncate(200)}" }, status: :unprocessable_content
  end

  # POST /api/v1/cdef_documents/:id/source_from_profile
  #
  # #628 — give a metadata-only CDEF shell a control basis instead of a dead
  # end. #982 renamed it: OSCAL reaches a profile from a component-definition
  # only through `control-implementation/@source`, never an import. The old
  # `populate_from_profile` path still routes here (deprecated, removal
  # v1.18.0) so integrators are not broken by the correction.
  def source_from_profile
    profile = find_published_profile(params[:source_profile_id])
    return render(json: { error: "Published profile not found" }, status: :not_found) unless profile

    CdefFromProfileService.new(profile).populate(@cdef)

    audit_log("cdef_control_implementation_sourced_from_profile", subject: @cdef,
              metadata: { name: @cdef.name, source_profile_id: profile.id, source_profile_name: profile.name })
    render json: { data: serialize_cdef(@cdef, detailed: true) }
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_content
  rescue CdefMutationService::ValidationError => e
    render json: { error: "OSCAL validation failed: #{e.message.truncate(200)}" }, status: :unprocessable_content
  end

  # POST /api/v1/cdef_documents/:id/profiles { profile_document_id }
  # #1089 — use this CDEF under another baseline (id or slug). Idempotent.
  def link_profile
    profile = find_profile(params[:profile_document_id])
    return render(json: { error: "Profile not found" }, status: :not_found) unless profile

    @cdef.link_profile!(profile)
    audit_log_api("cdef_profile_linked", @cdef, profile_document_id: profile.id)
    render json: { data: serialize_cdef(@cdef.reload, detailed: true) }
  end

  # DELETE /api/v1/cdef_documents/:id/profiles/:profile_document_id
  def unlink_profile
    profile = @cdef.profile_documents.find_by(id: params[:profile_document_id])
    return render(json: { error: "Not used under that profile" }, status: :not_found) unless profile

    @cdef.unlink_profile!(profile)
    audit_log_api("cdef_profile_unlinked", @cdef, profile_document_id: profile.id)
    render json: { data: serialize_cdef(@cdef.reload, detailed: true) }
  end

  # DELETE /api/v1/cdef_documents/bulk
  # #629 — admin-only bulk delete; honors the referential-integrity guard and
  # returns a per-id partial-success result.
  def bulk_destroy
    # #1018 — parse before deleting. `params[:ids]` used to be read straight
    # off the request, so a misspelled key deleted nothing and answered 200
    # with zeros: "nothing to do" and "I did not understand you" were the same
    # response, on an endpoint whose job is deletion.
    payload = BulkDestroyPayload.parse(params)
    unless payload.valid?
      return render json: {
        error: "The request body could not be parsed as a bulk delete. Nothing was changed.",
        details: payload.errors,
        expected: BulkDestroyPayload::EXPECTED
      }, status: :unprocessable_content
    end

    result = BulkDestroyService.new(
      model_class: CdefDocument, ids: payload.ids,
      user: current_user, ip_address: request.remote_ip
    ).call
    render json: {
      data: { deleted: result.deleted, blocked: result.blocked, missing: result.missing },
      meta: { deleted: result.deleted.size, blocked: result.blocked.size, missing: result.missing.size }
    }
  end

  # DELETE /api/v1/cdef_documents/:id
  def destroy
    @cdef.soft_delete!

    audit_log("cdef_document_deleted", subject: @cdef, metadata: { name: @cdef.name })
    render json: { data: { id: @cdef.id, slug: @cdef.slug, deleted: true } }
  end

  # GET /api/v1/cdef_documents/:id/export
  #
  # #1026 — the field-import endpoints WRITE control fields (notes,
  # implementation_narrative, implementation_status, control_origin,
  # responsible_roles, set_parameters, status_override) and until this action
  # existed nothing in the API read them back: `show` reports `controls_count`
  # and carries no `controls`. The write's own `applied` count was the only
  # evidence a caller had, which is the shape #994 was filed for.
  #
  # Authenticated-user read, matching `show` and the web `download_json` — a
  # CDEF is instance-global, not boundary-scoped, so there is no boundary to
  # scope this to. `CdefDocument#to_json_data` already emitted `controls:` with
  # each control's fields; only the route was missing.
  # GET /api/v1/cdef_documents/:id/export[?format=&validate=]
  #
  # #1029 — the OSCAL component definition, the artifact a CDEF exists to
  # produce, could be downloaded only in a browser. The web carries five
  # actions for it (download_oscal, download_oscal_validated,
  # download_oscal_unvalidated, download_yaml, download_xml) because a browser
  # download needs a distinct URL per variant. An API does not: they are one
  # resource in three serialisations, with validation as a flag, so this is one
  # endpoint with `format` and `validate` rather than five routes.
  #
  #   format=fields (default) SPARC's own control-field JSON — unchanged, so
  #                           existing callers of this endpoint are unaffected
  #   format=oscal            OSCAL component definition, JSON
  #   format=oscal-yaml       the same document as YAML
  #   format=oscal-xml        the same document as XML
  #
  #   validate=true (default for the OSCAL formats) validates against the NIST
  #   schema and REFUSES a document that does not conform. The web path
  #   degrades to a flash and a redirect; an API has to say so in the response,
  #   so an invalid document is a 422 naming the errors rather than a file the
  #   caller discovers is unusable later. `validate=false` is the deliberate
  #   escape hatch and maps to `export_unvalidated`.
  #
  #   Conditional GET (#1154/#1181): a strong ETag over the exported bytes —
  #   an If-None-Match that still matches answers 304. See OscalApiExport.
  #
  # The body lives in OscalApiExport (#1181), shared with the SSP, SAP, SAR,
  # POA&M and mapping-collection exports; this action only names the pieces.
  def export
    render_oscal_api_export(
      document: @cdef,
      service: OscalComponentDefinitionExportService.new(@cdef),
      xml_model: :component_definition,
      label: "component definition",
      audit_action: "cdef_document_exported",
      fields: -> { JsonExportService.export_cdef(@cdef) }
    )
  end

  # #1423 — the detached signature over this export (ExportSigner).
  def export_signature
    render_oscal_export_signature(service: OscalComponentDefinitionExportService.new(@cdef), label: "component definition")
  end

  private

  def set_cdef
    @cdef = CdefDocument.find_by!(slug: params[:id])
  end

  # #630 — DocumentApprovalApi hook.
  def approval_document = @cdef

  # #628 — resolve a published profile by slug or numeric id. Only published
  # profiles with a resolved catalog are a valid control basis.
  def find_published_profile(id_or_slug)
    id_or_slug = id_or_slug.to_s
    scope = ProfileDocument.where(lifecycle_status: "published")
    profile = if id_or_slug.match?(/\A\d+\z/)
      scope.find_by(id: id_or_slug)
    else
      scope.find_by(slug: id_or_slug)
    end
    profile
  end

  # #1089 — any loaded profile, by id or slug.
  def find_profile(id_or_slug)
    id_or_slug = id_or_slug.to_s
    id_or_slug.match?(/\A\d+\z/) ? ProfileDocument.find_by(id: id_or_slug) : ProfileDocument.find_by(slug: id_or_slug)
  end

  # #1032 — the same helper name and body as the web controller's, so the two
  # gates cannot drift apart.
  # #1258 — CdefWriteGuards' hooks.
  def cdef_write_target = @cdef

  # update_scope takes the flat body it always has. create and import read
  # `cdef_document[scope]` / `[authorization_boundary_id]`, where the file
  # ingest reads a document's boundary (DocumentFileIngestApi): one source for
  # the guard and the write.
  def cdef_scope_params
    return [ params[:scope], params[:authorization_boundary_id] ] if action_name == "update_scope"

    nested = params[:cdef_document].respond_to?(:dig) ? params[:cdef_document] : {}
    [ nested[:scope], nested[:authorization_boundary_id] ]
  end

  # DocumentFileIngestApi hook: an imported CDEF takes the requested scope in
  # the transaction that creates it.
  def after_ingest_create(document) = apply_requested_cdef_scope!(document)

  # #499 slice 3 — bulk-apply gated on converters.write (matches the
  # existing AWS Labs refresh authorization).
  def authorize_bulk_apply!
    return if current_user.instance_administrator?
    return if current_user.has_permission?("converters.write")

    raise NotAuthorizedError, "Not authorized to bulk-apply converters"
  end

  # #499 slice 4 — minimal AuditEvent wrapper for API context (the
  # controller's auditable concern lives in Auditable; mirror it here
  # for the API base controller which is ActionController::API).
  def audit_log_api(action, subject, metadata = {})
    AuditEvent.log(
      user:       current_user,
      action:     action,
      ip_address: request.remote_ip,
      user_agent: request.user_agent,
      subject:    subject,
      metadata:   metadata
    )
  end

  def cdef_params
    permitted = permit_strictly(:cdef_document,
      :name, :description, :cdef_type, :cdef_version, :benchmark_id,
      :lifecycle_status, :file_type,
      *OSCAL_METADATA_FIELDS,
      # #944 — the component's own OSCAL fields. The exporter hardcoded these,
      # so an integrator could create a CDEF over the API and still had no way
      # to say what kind of component it described.
      :component_type, :component_title, :component_description,
      :control_implementation_source, :control_implementation_description,
      # #1258 — a new CDEF's scope; create only (update_scope changes it after).
      *(action_name == "create" ? %i[scope authorization_boundary_id] : []),
      also_accepts: [ OSCAL_METADATA_PARAM ]
    )
    with_oscal_metadata(permitted, :cdef_document, @cdef)
  end

  # The baseline of the boundary `authorization_boundary_id` names, when the
  # caller can reach that boundary and its baseline is resolved; nil
  # otherwise (including `none` and an unknown or unreachable id).
  def coverage_baseline_for_index
    id = params[BoundaryScopedList::PARAM].to_s
    return unless id.match?(/\A\d+\z/)

    profile = AuthorizationBoundary.visible_to(current_user).find_by(id: id)&.profile_document
    profile if profile&.resolved_catalog_json.present?
  end

  def serialize_cdef(cdef, detailed: false, summary: nil)
    data = {
      id: cdef.id,
      slug: cdef.slug,
      uuid: cdef.uuid,
      name: cdef.name,
      # #1089 — every baseline this CDEF is used under.
      profile_document_ids: (@profile_links ? @profile_links.fetch(cdef.id, []) : cdef.profile_document_ids).sort,
      status: cdef.status,
      lifecycle_status: cdef.lifecycle_status,
      # #627/#628 — content-completeness is distinct from the parse `status`.
      # A metadata-only create is `status: completed` yet content-incomplete.
      content_complete: cdef.content_complete?,
      content_completeness_gaps: cdef.content_completeness_gaps,
      # #968 item 3 — a degraded import must be visible to whoever reads the
      # document, not only in a log line. `index_components` swallows an indexer
      # failure by design so a parsed document is not lost; without this the
      # result was indistinguishable from a clean import at every surface.
      # INDEX-level, not detail-only: the whole point is that a consumer listing
      # documents can see which ones understate their components.
      component_index_degraded: cdef.component_index_degraded?,
      component_index_failed_at: cdef.component_index_failed_at,
      # #1103 — the same contract for NIST enrichment. The controls are intact
      # but carry no NIST reference, so every NIST-oriented view understates the
      # document while it looks perfectly healthy. Index-level for the same
      # reason as above: a consumer listing documents can see which ones are
      # unmapped rather than opening each one.
      nist_enrichment_degraded: cdef.nist_enrichment_degraded?,
      nist_enrichment_failed_at: cdef.nist_enrichment_failed_at,
      file_type: cdef.file_type,
      cdef_type: cdef.cdef_type,
      cdef_version: cdef.cdef_version,
      benchmark_id: cdef.benchmark_id,
      created_at: cdef.created_at.iso8601,
      updated_at: cdef.updated_at.iso8601
    }

    if detailed
      data[:description] = cdef.description
      data[:oscal_version] = cdef.oscal_version
      data[:controls_count] = cdef.cdef_controls.count

      # #1038 — the scope, reported so `update_scope` can be confirmed by a read
      # instead of only by the write's own 200. Nothing in the API exposed it:
      # not this serializer, not `show`, and the index ignores a `scope` or
      # `authorization_boundary_id` parameter, so the only way to see whether a
      # component definition was global or pinned to one boundary was a Rails
      # console. Getting that wrong silently widens what every other boundary's
      # composition includes.
      #
      # ADDED, never renamed: three new keys cannot break a consumer, and the
      # shape question in #1036 is deliberately left alone.
      boundary_id = CdefScopeService.current_boundary_id(cdef)
      data[:globally_available] = cdef.globally_available
      data[:authorization_boundary_id] = boundary_id
      data[:scope] = boundary_id.present? ? "boundary" : "global"
      # #1257 — `scope` says "global" for organization-wide and instance-wide
      # alike, so an instance-wide change could not be confirmed by a read.
      # Added beside it, not in place of it: "boundary" | "organization" |
      # "instance", from CdefDocument#scope_tier.
      data[:scope_tier] = cdef.scope_tier.to_s

      # #944 — the component's own OSCAL fields, reported so a consumer can see
      # what will be exported rather than discovering the hardcoded defaults
      # from the artifact. DETAIL only: five authoring fields on every index row
      # is payload nobody asked for, and `description` already sets that
      # precedent.
      data[:component_type] = cdef.component_type
      data[:component_title] = cdef.component_title
      data[:component_description] = cdef.component_description
      data[:control_implementation_source] = cdef.control_implementation_source
      data[:control_implementation_description] = cdef.control_implementation_description

      # #911 — lineage and unmapped STIG rules in ONE object, carrying the
      # remedy. Same shape whether advisory or the body of a 422 refusal, so an
      # integrator writes one handler; `blocking` is what tells them apart.
      reconciliation = cdef.reconciliation
      data[:reconciliation] = reconciliation if reconciliation
    end

    # Issue #466 — expose AWS Labs provenance on every row so API consumers
    # can distinguish ingested from user-authored CDEFs.
    if cdef.aws_labs_source?
      data[:source] = {
        type: "aws_labs",
        url: cdef.source_url,
        sha: cdef.import_metadata["source_sha"],
        oscal_version: cdef.import_metadata["source_oscal_version"],
        fetched_at: cdef.import_metadata["fetched_at"]
      }
    elsif cdef.cloned_from_id.present?
      data[:source] = { type: "cloned", cloned_from_id: cdef.cloned_from_id }
    end

    # #887 — the enriched shape the card view renders. It is derived from the
    # component index rather than computed in the view, so an API consumer sees
    # the same services, partitions, capabilities and check coverage a user
    # does. `components` is a real state when nothing has been indexed yet, so
    # the empty summary is returned rather than omitting the key.
    data[:components] = serialize_component_summary(summary || CdefComponent.empty_summary)

    # 1.18.0-rf #1300 — what the list screen shows on each row: where it came
    # from (CdefDocument::SOURCES), the distinct controls it covers and their
    # NIST families, and — on an index filtered to a boundary with a baseline —
    # its coverage of that baseline.
    if @listing_facts
      facts = @listing_facts[cdef.id] || CdefControl.empty_listing_facts
      data[:source_kind] = cdef.source_kind
      data[:controls_covered] = facts[:controls]
      data[:families] = facts[:families]
      if @coverage && (cov = @coverage[:by_id][cdef.id])
        data[:baseline_coverage] = cov.merge(profile_document_id: @coverage[:baseline].id)
      end
    end

    # The detailed shape lists the components themselves. On the index that
    # would be a row-count multiplier for no benefit — the roll-up is what a
    # list needs.
    if detailed
      data[:component_details] = cdef.cdef_components
                                    .order(Arel.sql("component_type = 'service' DESC"), :title)
                                    .map { |c| serialize_component(c) }
    end

    append_oscal_fields(data, cdef, detailed: detailed)
  end

  def serialize_component_summary(summary)
    {
      count: summary[:component_count],
      service_count: summary[:service_count],
      # 1.18.0-rf #1300 — what the definition applies to.
      component_types: summary[:component_types],
      service_titles: summary[:service_titles],
      description: summary[:primary_description],
      partitions: summary[:partitions].map do |p|
        { id: p, label: CdefComponent.partition_label(p) }
      end,
      # False means the services in this definition are NOT available in the
      # same places, so the unioned partition list overstates any one of them.
      partitions_uniform: summary[:partitions_uniform],
      region_count: summary[:region_count],
      availability: summary[:availability],
      lifecycle_stages: summary[:lifecycle_stages],
      capabilities: {
        declared: summary[:declared_capabilities],
        derived: summary[:derived_capabilities]
      },
      check_count: summary[:check_count],
      # Controls the upstream definition asserts itself, vs those SPARC mapped
      # in. Kept apart so a consumer can tell what the vendor claimed.
      control_counts: {
        native: summary[:native_control_count],
        enriched: summary[:enriched_control_count]
      },
      mapping_sources: summary[:mapping_sources]
    }
  end

  def serialize_component(component)
    {
      uuid: component.component_uuid,
      type: component.component_type,
      title: component.title,
      description: component.description,
      service_id: component.service_id,
      region_ids: component.region_ids,
      partitions: component.partitions.map do |p|
        { id: p, label: CdefComponent.partition_label(p) }
      end,
      availability: component.availability,
      lifecycle_stage: component.lifecycle_stage,
      capabilities: {
        declared: component.declared_capabilities,
        derived: component.derived_capabilities
      },
      has_checks: component.has_checks,
      check_ids: component.check_ids,
      control_ids: {
        native: component.native_control_ids,
        enriched: component.enriched_control_ids
      },
      mapping_sources: component.mapping_sources
    }
  end
end
