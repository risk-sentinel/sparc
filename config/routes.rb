Rails.application.routes.draw do
  # UUID (8-4-4-4-12 hex) constraint shared by the artifact resolver routes (#680).
  uuid_constraint = /[0-9a-fA-F-]{36}/

  # #881 — the catalog-scoped control member path, and the options that make it
  # work. `format: false` plus the constraint are load-bearing: canonical
  # control ids contain dots (1478 of 2447 distinct ids), and Rails would
  # otherwise read `/controls/ac-19.4.b.1` as id `ac-19.4.b` with format `1`,
  # silently resolving the PARENT control.
  # #716 — the bulk editable-field import pair (preview -> confirm). Four
  # document types draw an identical pair of paths; naming them once means a
  # change to the route shape cannot reach three of them and quietly miss the
  # fourth. The `to:` differs per type and stays inline.
  field_import_preview = "fields/import/preview"
  field_import_confirm = "fields/import/confirm"

  control_member       = "controls/:id"
  control_member_opts  = { constraints: { id: /[^\/]+/ }, format: false }

  root "home#index"
  get "oscal-overview", to: "home#oscal_overview", as: :oscal_overview
  get "about",          to: "about#index",         as: :about
  get "about/api",      to: "about#api_docs",      as: :about_api
  get "about/quickstart", to: "about#quickstart",  as: :about_quickstart
  get "about/resources", to: "about#resources",   as: :about_resources

  # ── In-app Help Center / User Guides (#784) ───────────────────────────
  # The image route is declared BEFORE the :slug show route so "images" is
  # not swallowed as a guide slug.
  get "help",                  to: "help#index",  as: :help
  get "help/images/:filename", to: "help#image",  as: :help_image,
      constraints: { filename: /[\w\-.]+\.(?:png|jpe?g|gif|svg|webp)/i }
  # The guide slug derives from the wiki filename, so renaming
  # User-Guide-Trust-Store.md -> User-Guide-Compliance-Library.md moved the URL.
  # Keep the old link working for bookmarks and anything already published.
  get "help/trust-store", to: redirect("/help/compliance-library")
  get "help/:slug",            to: "help#show",    as: :help_guide,
      constraints: { slug: /[a-z0-9-]+/ }

  # ── Authentication ────────────────────────────────────────────────────
  get    "login",  to: "sessions#new",     as: :login
  post   "login",  to: "sessions#create"
  delete "logout", to: "sessions#destroy", as: :logout

  # Self-service registration
  get  "register", to: "registrations#new",    as: :register
  post "register", to: "registrations#create"

  # Password change (forced reset for bootstrapped admin)
  resource :password, only: [ :edit, :update ]

  # #841 — redeeming an admin-issued reset. Unauthenticated by necessity: the
  # user cannot sign in, which is the problem being solved. Authority is the
  # single-use, expiring token.
  get   "password/reset/:token", to: "password_resets#edit",   as: :edit_password_reset
  patch "password/reset/:token", to: "password_resets#update", as: :password_reset

  # FIDO2 security keys — enroll (WebAuthn attestation ceremony), list, revoke (#779)
  resources :webauthn_credentials, only: [ :index, :create, :destroy ] do
    post :registration_options, on: :collection
  end

  # Passwordless FIDO2 sign-in — the security key + PIN is the login (#779)
  post "session/webauthn/options", to: "webauthn_sessions#options", as: :webauthn_authentication_options
  post "session/webauthn",         to: "webauthn_sessions#create",  as: :webauthn_session

  # PIV / CAC smart-card sign-in — the proxy-validated client cert is the login (#779)
  get "auth/piv", to: "piv_sessions#create", as: :piv_session

  # User profile (avatar upload)
  resource :profile, only: [ :edit ] do
    patch :update_avatar, on: :member
    delete :remove_avatar, on: :member
  end

  # OmniAuth callbacks (GitHub, GitLab, OIDC)
  match "auth/:provider/callback", to: "omniauth_callbacks#create", via: [ :get, :post ]
  get "auth/failure", to: "omniauth_callbacks#failure"

  # ── Health (#1151) ─────────────────────────────────────────────────────
  # Liveness and readiness for load balancers and orchestrators. Unauthenticated
  # by necessity; `/up/ready` returns counts only. Both are excluded from the
  # SSL redirect and silenced in the logs (config/environments/production.rb).
  get "up", to: "health#show", as: :health_liveness
  get "up/ready", to: "health#ready", as: :health_readiness

  # ── Security telemetry ────────────────────────────────────────────────
  # CSP violation report sink (#528, epic #650). The CSP header's report-uri
  # points here; browsers POST violation reports which we log as structured
  # telemetry. Rate-limited per-IP by Rack::Attack.
  post "security/csp-violations", to: "security/csp_reports#create", as: :csp_violation_reports

  resources :authorization_boundaries do
    collection do
      # #629 — admin-only multi-row delete from the index.
      delete "bulk_destroy", to: "authorization_boundaries#bulk_destroy"
    end
    member do
      get  :ato_wizard
      post :create_ato_package
      get  :download_ato_package
      # #929 — where the Artifact Summary's "Add…" tile now leads: attach an
      # existing boundary-less document, or upload one with this boundary
      # pre-selected.
      get  :attach_document
      # #1354 / #1384 — the boundary's FedRAMP vulnerability reports (VER-RPT-VDT,
      # VER-RPT-AVI), downloaded from the triage page.
      get "triage/fedramp/vulnerability_detail_report", to: "fedramp_reports#vulnerability_detail_report",
                                                        as: :triage_fedramp_vulnerability_detail_report
      get "triage/fedramp/accepted_vulnerability_info", to: "fedramp_reports#accepted_vulnerability_info",
                                                        as: :triage_fedramp_accepted_vulnerability_info
      # #1390 — VER-TFR-MRH, the historical activity (12 months by default).
      get "triage/fedramp/historical_ver_activity", to: "fedramp_reports#historical_ver_activity",
                                                    as: :triage_fedramp_historical_ver_activity
      # #1390 — the boundary's FedRAMP page: its answer to each FedRAMP rule
      # and Key Security Indicator (the Security Decision Record's content).
      get   "fedramp", to: "fedramp_statements#index", as: :fedramp
      get   "fedramp/security_decision_record", to: "fedramp_reports#security_decision_record",
                                                as: :fedramp_security_decision_record
      # sparc-8gw — the VDR/VER migration Progress Report (Mini-SDR), JSON or ?format=csv.
      get   "fedramp/progress_report", to: "fedramp_reports#progress_report", as: :fedramp_progress_report
      patch "fedramp/statements/:kind/:rule_id", to: "fedramp_statements#update", as: :fedramp_statement,
                                                 constraints: { kind: /frr|ksi/, rule_id: /[A-Z]{3}(-[A-Z]{2,4}){1,2}/ }
      # #1390 — the FedRAMP page's Significant changes (SCN) and Incidents (IEC) tabs.
      get   "fedramp/changes", to: "fedramp_significant_changes#index", as: :fedramp_significant_changes
      post  "fedramp/changes", to: "fedramp_significant_changes#create"
      get   "fedramp/changes/:change_id", to: "fedramp_significant_changes#show", as: :fedramp_significant_change
      patch "fedramp/changes/:change_id", to: "fedramp_significant_changes#update"
      get   "fedramp/changes/:change_id/notification", to: "fedramp_significant_changes#notification",
                                                       as: :fedramp_significant_change_notification
      post  "fedramp/changes/:change_id/notices", to: "fedramp_significant_changes#record_notice",
                                                  as: :fedramp_significant_change_notices
      get   "fedramp/incidents", to: "fedramp_incidents#index", as: :fedramp_incidents
      post  "fedramp/incidents", to: "fedramp_incidents#create"
      get   "fedramp/incidents/:incident_id", to: "fedramp_incidents#show", as: :fedramp_incident
      patch "fedramp/incidents/:incident_id", to: "fedramp_incidents#update"
      get   "fedramp/incidents/:incident_id/report", to: "fedramp_incidents#report", as: :fedramp_incident_report
      post  "fedramp/incidents/:incident_id/reports", to: "fedramp_incidents#record_report",
                                                      as: :fedramp_incident_reports
      # #1390 — the Ongoing Certification Report (CCM-OCR-AVL).
      get  "fedramp/ongoing_reports", to: "fedramp_ongoing_reports#index", as: :fedramp_ongoing_reports
      get  "fedramp/ongoing_reports/draft", to: "fedramp_ongoing_reports#draft", as: :draft_fedramp_ongoing_reports
      post "fedramp/ongoing_reports", to: "fedramp_ongoing_reports#create"
      get  "fedramp/ongoing_reports/:report_id", to: "fedramp_ongoing_reports#show", as: :fedramp_ongoing_report
      get  "fedramp/ongoing_reports/:report_id/document", to: "fedramp_ongoing_reports#document",
                                                          as: :document_fedramp_ongoing_report
      # #1390 — FRC-CSO-PKG, the Certification Package Overview.
      get "triage/fedramp/certification_package_overview", to: "fedramp_reports#certification_package_overview",
                                                           as: :triage_fedramp_certification_package_overview
      # #447 — HDF Amendment triage UI (thin client over the triage services).
      get    :triage,              to: "hdf_triage#show"
      post   "triage/ingest",      to: "hdf_triage#ingest",            as: :triage_ingest
      post   "triage/disposition", to: "hdf_triage#disposition",       as: :triage_disposition
      delete "triage/disposition", to: "hdf_triage#clear_disposition", as: :triage_clear_disposition
      # #809 — approve/reject an amendment disposition; aggregate findings; signed package.
      post   "triage/disposition/approve", to: "hdf_triage#approve_disposition", as: :triage_approve_disposition
      post   "triage/disposition/reject",  to: "hdf_triage#reject_disposition",  as: :triage_reject_disposition
      post   "triage/aggregate",   to: "hdf_triage#aggregate",         as: :triage_aggregate
      get    "triage/amendments",  to: "hdf_triage#amendments",        as: :triage_amendments
      get    "triage/poam",        to: "hdf_triage#poam",              as: :triage_poam
      get    "triage/package",     to: "hdf_triage#package",           as: :triage_package
      # #1354 / #1384 — record a finding's FedRAMP evaluation (IRV, LEV, N-rating).
      post   "triage/fedramp_evaluation", to: "hdf_triage#fedramp_evaluation", as: :triage_fedramp_evaluation
    end
    # #1354 — documents this boundary received from other systems or by upload,
    # each reviewed by the receiving boundary.
    resources :received_documents, only: [ :index, :show, :create ] do
      member do
        get  :file,    to: "received_documents#file"
        # #1390 part G — the review, to share with the provider out of band.
        get  :review_export, to: "received_documents#review_export"
        post :accept,  to: "received_documents#accept"
        post :respond, to: "received_documents#respond"
        post :reject,  to: "received_documents#reject"
      end
    end
    resources :boundaries, only: [ :new, :create, :edit, :update, :destroy ]
    resources :memberships,
      controller: "authorization_boundary_memberships",
      only: [ :new, :create, :edit, :update, :destroy ]
    # #396: leveraged authorizations are created on the leveraging boundary
    resources :leveraged_authorizations, only: [ :new, :create, :show, :destroy ] do
      member do
        post :populate
      end
    end
    # #1249 — boundary-level back-matter (diagrams, inventory, PPSM, CRM), from
    # the boundary page's Back Matter section.
    resources :back_matter_resources, only: [ :create, :update, :destroy ]
  end

  # #1332 — no `edit`: an SSP is edited on its own page (control Edit forms,
  # Enrich, the header Edit) and through the API; there was never an edit page.
  resources :ssp_documents, except: [ :edit ] do
    member do
      # #929 — attach or re-point this document's authorization boundary
      # after upload. Serves the document screen and the boundary "Add…" tile.
      patch :attach_boundary
      # #911 — the write the reconciliation gate exists to provoke.
      patch :set_baseline, to: "ssp_documents#set_baseline"
      # #1330 — change the baseline: choose one and see what changes (GET),
      # then confirm it (PATCH).
      get :change_baseline
      patch :change_baseline, action: :apply_baseline_change
      # #1337 — bring the SSP up to its own baseline: see what is added (GET),
      # then confirm it (PATCH).
      get :bring_up_to_baseline, to: "ssp_documents#bring_up_to_baseline"
      patch :bring_up_to_baseline, to: "ssp_documents#apply_bring_up_to_baseline"
      patch :update_metadata
      patch :update_statement
      patch :publish
      get :publish_check
      get :download_json
      get :download_oscal
      get :download_oscal_validated
      get :download_oscal_unvalidated
      get :download_yaml
      get :download_xml
      get :validate_oscal_export
      get :status
      get :enrich
      patch :update_enrich
      # #737: pull system users from authorization-boundary members
      post :import_boundary_users
      # #1134: declare an OSCAL role picked from the boundary vocabulary
      post :declare_role
      # #737: import system components from linked / org-wide component definitions
      post :import_cdef_components
      # #737: link existing (reusable) back-matter resources onto this SSP
      post :import_back_matter
      post :create_control_resource
      post :link_control_resource
      delete :unlink_control_resource
      # #398: bulk refresh inherited statements from all linked CDEFs
      post :refresh_inherited_statements
      post :reset_inherited_statement
      # #1242: confirm a CDEF-filled statement is true of this system
      post :mark_statement_reviewed
      # #628: populate an existing empty SSP from a published profile so a
      # metadata-only shell isn't a dead end.
      get :attach_profile
      post :populate_from_profile
    end
    collection do
      get :wizard
      post :create_from_wizard
      get :select_profile
      post :create_from_profile
    end
    resources :back_matter_resources, only: [ :create, :update, :destroy ]
  end

  # #1332 — no `edit`: a SAR is edited per control (edit_control below).
  resources :sar_documents, except: [ :edit ] do
    member do
      # #929 — attach or re-point this document's authorization boundary
      # after upload. Serves the document screen and the boundary "Add…" tile.
      patch :attach_boundary
      # #911 — the write the reconciliation gate exists to provoke.
      patch :set_baseline, to: "sar_documents#set_baseline"
      patch :update_metadata
      patch :publish
      get :publish_check
      get :download_json
      get :download_excel
      get :download_oscal
      get :download_oscal_validated
      get :download_oscal_unvalidated
      get :download_yaml
      get :download_xml
      get :validate_oscal_export
      get :status
      get :enrich
      patch :update_enrich
      patch :update_objective
      patch :associate_source
      get "edit_control/:sar_control_id", action: :edit_control, as: :edit_control
    end
    collection do
      get :wizard
      post :create_from_wizard
      get :select_profile
      post :create_from_profile
      get :select_ssp
      post :create_from_ssp
    end
    resources :back_matter_resources, only: [ :create, :update, :destroy ]
  end

  # #1332 — no `edit`/`update`: a profile is changed through its controls,
  # parameters and the review workflow below.
  resources :profile_documents, except: [ :edit, :update ] do
    member do
      # #911 — the write the reconciliation gate exists to provoke.
      patch :set_baseline, to: "profile_documents#set_baseline"
      patch :update_metadata
      get :download_json
      get :download_oscal
      get :download_oscal_validated
      get :download_oscal_unvalidated
      get :download_yaml
      get :download_xml
      get :validate_oscal_export
      get :status
      post :copy
      patch :publish
      get :publish_check
      get :download_resolved_catalog
      get :manage_controls
      patch :update_controls
      # #630/#632/#633 — review/approval workflow (profile + baseline).
      post :submit_for_review, to: "profile_documents#submit_for_review"
      post :approve, to: "profile_documents#approve"
      post :reject, to: "profile_documents#reject"
    end
    collection do
      get :select_catalog
      post :create_from_catalog
      get :select_profile
      post :create_from_profile
    end
    resources :profile_controls, only: [ :new, :create, :edit, :update, :destroy ] do
      resources :control_back_matter_links, only: [ :create, :destroy ]
      post :link_resource, on: :member, controller: "control_back_matter_links", action: "link"
      # #997 — tailor one control's ODP values from the Profile screen itself.
      # Writes through BaselineParameterService, the same service
      # PUT /api/v1/profile_documents/:id/parameters uses, so the web form and
      # the API cannot validate a tailoring decision differently.
      patch :parameters, on: :member, action: "update_parameters"
      # #1270 — priority and back-matter links on many controls at once; the
      # inline priority selector is the same change for one. Shares
      # ProfileControlBulkEditService with PUT /api/v1/profile_documents/:id/controls/bulk.
      patch :bulk, on: :collection
    end
    resources :back_matter_resources, only: [ :create, :update, :destroy ]
  end

  # #1332 — no `edit`: a SAP's controls are edited on its own page.
  resources :sap_documents, except: [ :edit ] do
    member do
      # #929 — attach or re-point this document's authorization boundary
      # after upload. Serves the document screen and the boundary "Add…" tile.
      patch :attach_boundary
      # #911 — the write the reconciliation gate exists to provoke.
      patch :set_baseline, to: "sap_documents#set_baseline"
      patch :update_metadata
      patch :publish
      get :publish_check
      get :download_json
      get :download_oscal
      get :download_oscal_validated
      get :download_oscal_unvalidated
      get :download_yaml
      get :download_xml
      get :validate_oscal_export
      get :status
      patch :associate_source
      patch :update_objective
    end
    resources :back_matter_resources, only: [ :create, :update, :destroy ]
  end

  # #1332 — no `edit`: a POA&M is edited through its items, risks,
  # remediations and findings, each with its own routes below.
  resources :poam_documents, except: [ :edit ] do
    member do
      # #929 — attach or re-point this document's authorization boundary
      # after upload. Serves the document screen and the boundary "Add…" tile.
      patch :attach_boundary
      # #911 — the write the reconciliation gate exists to provoke.
      patch :set_baseline, to: "poam_documents#set_baseline"
      patch :update_metadata
      patch :publish
      get :publish_check
      get :download_json
      get :download_oscal
      get :download_oscal_validated
      get :download_oscal_unvalidated
      get :download_yaml
      get :download_xml
      get :validate_oscal_export
      get :status
    end
    resources :poam_items, only: [ :new, :create, :edit, :update, :destroy ]
    # POAM child entities (#423) — full admin UI for OSCAL extensibility
    resources :poam_risks, only: [ :new, :create, :edit, :update, :destroy ] do
      # v1.17.2 — resolving a risk is not deleting it (PoamResolutionService).
      member do
        patch :close, to: "poam_risks#close"
        patch :reopen, to: "poam_risks#reopen"
      end
    end
    resources :poam_remediations, only: [ :new, :create, :edit, :update, :destroy ] do
      member do
        patch :complete, to: "poam_remediations#complete"
      end
      resources :poam_milestones, only: [ :new, :create, :edit, :update, :destroy ]
    end
    resources :poam_observations, only: [ :new, :create, :edit, :update, :destroy ]
    resources :poam_findings, only: [ :new, :create, :edit, :update, :destroy ]
    resources :poam_local_components, only: [ :new, :create, :edit, :update, :destroy ]
    resources :back_matter_resources, only: [ :create, :update, :destroy ]
  end

  # Leveraging-side read-only view of leveraged-system POA&Ms (#415 Scenario A)
  resources :leveraged_poam_documents, only: %i[index show]

  # #902 follow-up — JSON for the evidence control picker. Session-authenticated
  # sibling of GET /api/v1/controls; both run ControlLookupService, because the
  # API excludes cookies and the browser cannot send a Bearer token.
  get "controls/lookup", to: "control_lookups#index", as: :control_lookup, defaults: { format: :json }

  # #981 — JSON for the evidence attester picker, refreshed when the boundary
  # select changes. Session-authenticated sibling of
  # GET /api/v1/attestations/eligible; both run AttesterEligibilityService,
  # because the API excludes cookies and the browser cannot send a Bearer token.
  get "attestations/eligible", to: "attester_eligibility#index",
      as: :attester_eligibility, defaults: { format: :json }

  resources :evidences do
    resources :attestations, only: [ :new, :create, :destroy ]
  end

  # Durable artifact resolver (#680) — stable UUID → freshly-signed download;
  # versions/:uuid resolves a specific retained content version.
  get "artifacts/versions/:uuid", to: "artifacts#version", as: :artifact_version,
      constraints: { uuid: uuid_constraint }
  get "artifacts/:uuid", to: "artifacts#show", as: :artifact,
      constraints: { uuid: uuid_constraint }

  # #904 — Terraform → CDEF coverage wizard. `analyze` renders a report and
  # persists nothing; `create` saves one from the signed token that report
  # carried, so the uploaded state is never needed twice and never stored.
  resources :cdef_coverage, only: [ :new, :index, :show, :create ] do
    collection do
      post :analyze
    end
  end

  resources :cdef_documents do
    member do
      # #911 — the write the reconciliation gate exists to provoke.
      patch :set_baseline, to: "cdef_documents#set_baseline"
      # #1089 — a CDEF serves many baselines: add or remove one.
      post :link_profile, to: "cdef_documents#link_profile"
      delete :unlink_profile, to: "cdef_documents#unlink_profile"
      patch :update_metadata
      patch :update_field
      # #929 — re-point a CDEF's scope (boundary-specific <-> global) after
      # upload; it could previously be set at create and by no route after.
      patch :update_scope
      patch :update_statement
      patch :publish
      get :publish_check
      # #630/#634 — review/approval workflow.
      post :submit_for_review, to: "cdef_documents#submit_for_review"
      post :approve, to: "cdef_documents#approve"
      post :reject, to: "cdef_documents#reject"
      get :download_json
      get :download_oscal
      get :download_oscal_validated
      get :download_oscal_unvalidated
      get :download_yaml
      get :download_xml
      get :validate_oscal_export
      get :status
      post :copy
      post :create_control_resource
      post :link_control_resource
      delete :unlink_control_resource
      # #499 slice 5 — bulk-apply Converter UI (preview-then-confirm).
      get  :bulk_apply
      post :bulk_apply_preview
      post :bulk_apply_confirm
      # #628/#982: give an empty CDEF its control-implementation basis from a
      # published profile, so a metadata-only shell isn't a dead end.
      #
      # Named for the OSCAL relationship rather than the SSP's. An SSP has
      # `import-profile` as a first-class element, so `populate_from_profile`
      # is correct there; a component-definition has no such import
      # (`import-component-definition` imports another CDEF) and reaches a
      # profile only as `control-implementation/@source`. The CDEF path had
      # borrowed the SSP's vocabulary for a relationship OSCAL does not have.
      get :select_profile_source
      post :source_from_profile
    end
    collection do
      get :select_profile
      post :create_from_profile
      # #629 — admin-only multi-row delete from the index.
      delete "bulk_destroy", to: "cdef_documents#bulk_destroy"
      # #488 — admin trigger for AwsLabsCdefRefreshJob, RBAC gated on
      # converters.write to match the DISA CCI refresh button precedent.
      post :refresh_aws_labs
    end
    resources :back_matter_resources, only: [ :create, :update, :destroy ]
  end

  resources :control_catalogs do
    member do
      patch :update_metadata
      patch :publish
      get :publish_check
      # #630/#631 — review/approval workflow.
      post :submit_for_review, to: "control_catalogs#submit_for_review"
      post :approve, to: "control_catalogs#approve"
      post :reject, to: "control_catalogs#reject"
      get :download_oscal
      get :download_oscal_validated
      get :download_oscal_unvalidated
      get :download_yaml
      get :download_xml
      get :validate_oscal_export
      get :baseline_controls
      patch :update_baseline
      patch :bulk_update_baselines
      patch :acknowledge_warnings
      patch :revalidate
    end
    collection do
      get  :import
      post :import
    end
    # #1332 — no nested `index`: the catalog page lists its families and
    # each family page its controls.
    resources :control_families, shallow: true, except: [ :index ] do
      resources :catalog_controls, shallow: true, except: [ :index ] do
        collection do
          get :batch_new
          post :batch_create
        end
        resources :control_back_matter_links, only: [ :create, :destroy ]
        post :link_resource, on: :member, controller: "control_back_matter_links", action: "link"
      end
    end
    resources :back_matter_resources, only: [ :create, :update, :destroy ]

    # #881 — the readable control URL:
    #   /control_catalogs/nist-800-53-rev5/controls/ac-19.4.b.1
    #
    # Catalog-scoped rather than family-scoped: control_id is unique per family,
    # but it already encodes its family, and (catalog, canonical_id) is unique —
    # verified across all 4054 seeded controls. A family segment would be noise.
    #
    # `format: false` and the constraint are load-bearing, not decoration.
    # Canonical ids contain dots (1478 of 2447 distinct ids do), and Rails would
    # otherwise parse `/controls/ac-19.4.b.1` as id `ac-19.4.b` with format `1`.
    # That does not raise — it silently resolves the PARENT control, i.e. the
    # exact "stops before the sub-part" failure this issue is about.
    # #881 — families are catalog-scoped and addressed by their code (`ac`),
    # not a database id. Declared before the control routes so "control_families"
    # is never swallowed by the `controls/:id` pattern.
    get "control_families/:id", to: "control_families#show", as: :family,
        constraints: { id: /[^\/]+/ }, format: false

    get    "#{control_member}/edit", to: "catalog_controls#edit",   **control_member_opts, as: :edit_control
    get    control_member,           to: "catalog_controls#show",   **control_member_opts
    patch  control_member,           to: "catalog_controls#update", **control_member_opts, as: :control
    put    control_member,           to: "catalog_controls#update", **control_member_opts
    delete control_member,           to: "catalog_controls#destroy", **control_member_opts
  end

  resources :converters do
    member do
      get :export
      post :refresh_cci
      post :refresh_aws_config          # #494
      post :refresh_aws_security_hub    # #494
    end
    collection do
      get :import
      post :do_import
      get :stig_parser
      post :import_stig
    end
    resources :converter_entries, only: [ :create, :destroy ], as: :entries, path: "entries"
  end

  resources :control_mappings do
    member do
      patch :publish
      patch :deprecate
      get :download_oscal
    end
    # #945 — `update` added: an entry could be created and deleted but never corrected.
    resources :control_mapping_entries, only: [ :create, :update, :destroy ], as: :entries, path: "entries"
  end

  # ── Admin ───────────────────────────────────────────────────────────
  namespace :admin do
    # 1.18.0-rf #1303 — the settings page (Settings tab).
    get "/", to: "settings#index", as: :settings
    # #911 — instance-wide catalog-lineage report (read-only).
    resources :reconciliation, only: [ :index ]
    resources :users, only: [ :index, :show, :new, :create, :edit, :update ] do
      member do
        patch :suspend
        patch :reactivate
        patch :deactivate
        delete :reset_security_keys   # revoke all of a user's FIDO2 keys (#779 lockout recovery)
        # #841 lockout recovery, two routes because deployments differ:
        patch  :reset_password        # temporary password, handed over out of band
        patch  :email_password_reset  # emailed one-time link (requires SMTP)
      end
      # #1233 — edit/update change a token's endpoint and CIDR limits in place.
      resources :api_tokens, only: [ :create, :destroy, :edit, :update ], controller: "api_tokens" do
        # #1176 — renew overlaps the old token for a grace window; reissue
        # revokes it at once. Both keep its endpoint and CIDR limits.
        member do
          post :renew
          post :reissue
        end
      end
    end
    resources :service_accounts do
      member do
        patch :disable
        patch :enable
        post :regenerate_token
      end
    end
    resources :roles

    # #1354 — connections to other systems that speak FedRAMP, OSCAL, HDF or XCCDF.
    resources :exchange_connections do
      member do
        post :pull,            to: "exchange_connections#pull"
        post :discover,        to: "exchange_connections#discover"
        post :test_connection, to: "exchange_connections#test_connection"
      end
      resources :document_sources, controller: "exchange_document_sources", only: [ :create, :edit, :update, :destroy ]
      resources :certification_materials, controller: "exchange_certification_materials", only: [ :create ]
    end

    # #860 — unmatched IdP grants (read-only queue).
    resources :idp_grants, only: [ :index ] do
      collection { post :dismiss }
      member { delete :restore }
    end
    # #809 — remediation-timeline (SLA) grid: days to remediate by baseline × criticality.
    get   "remediation_timelines", to: "remediation_timelines#index", as: :remediation_timelines
    patch "remediation_timelines", to: "remediation_timelines#update"
    resources :audit_logs, only: [ :index, :show ]
    # v1.8.3 — deferred data migration status
    resources :data_migrations, only: [ :index ]
    resources :authorization_boundaries, except: :destroy do
      member do
        post :add_member
        delete :remove_member
      end
    end
    resources :organizations, except: :destroy do
      member do
        patch :deactivate
        patch :reactivate
        post :assign_boundary    # #770 bug 6 — associate a boundary with this org
        post :add_member
        delete :remove_member
      end
    end
  end

  # ── Authoritative back-matter library (#372) ───────────────────────────
  # #646 — any authenticated user can add a source (org/boundary-scoped by
  # default; instance-wide via the existing promotion approval).
  # #1039 — full lifecycle. `destroy` ARCHIVES rather than deleting: these are
  # back-matter resources that participate in federation
  # (federated_from_instance, original_uuid) and promotion, so a hard delete
  # strands a federated copy on a peer. `restore` is the way back, and it has to
  # be reachable or archive is a one-way door with extra steps.
  resources :authoritative_sources, only: %i[index show new create edit update destroy] do
    member do
      post :restore
      post :link_control
      delete :unlink_control
    end
  end

  resources :promotion_queue, only: %i[index] do
    member do
      post :approve
      post :reject
    end
  end

  # #630 — review queue for trust-store documents (Catalog/Profile/CDEF).
  resources :review_queue, only: %i[index]

  resources :federation_peers do
    member do
      post :sync
    end
  end

  namespace :api do
    namespace :v1 do
      # API discovery (#250)
      get "available", to: "discovery#available"

      # Federation identity (#1155) — the namespace URI and the federation
      # namespace UUID every peer derives object identity against. Served so a
      # peer reads or verifies them rather than embedding its own constant.
      get "federation/identity", to: "federation_identities#show"

      # In-app User Guides (#784) — read-only help content, versioned with
      # the deployment. Backs the Help Center; also lets integrators pull docs.
      resources :guides, only: [ :index, :show ], param: :slug

      # #573 — Bearer-token → Rails session cookie bridge. Lets a
      # test runner (Playwright/etc.) acquire a valid session cookie
      # from a SPARC API token so it can drive the UI without screen-
      # scraping the login form. Authenticated via the same Bearer
      # token path as every other /api/v1/* endpoint.
      post "sessions/from_token", to: "sessions#from_token", as: :sessions_from_token

      # Document CRUD + legacy actions (#229)
      resources :ssp_documents, only: [ :index, :show, :create, :update, :destroy ] do
        # #998 follow-up — SSP components had no Api::V1 surface at all: they
        # could be created, edited and deleted only through the enrichment
        # screen, making the web UI the only way to perform those mutations.
        resources :components, only: [ :index, :show, :create, :update, :destroy ],
                               controller: "ssp_components"
        # #1100 — per-statement implementation prose. Read-and-update only: the
        # statement tree is DERIVED from the catalog's parts, so a client
        # authors the prose and never the structure.
        resources :statements, only: [ :index ],
                               controller: "ssp_control_statements"
        # #1116 — the roles a document DECLARES. A role-id must resolve to one
        # of these, so they need a surface a pipeline can write; the UI is a
        # thin client over it. `:id` is the OSCAL role-id, not a database key.
        resources :roles, only: [ :index, :create, :update, :destroy ],
                          controller: "ssp_roles", id: /[^\/]+/
        collection do
          post :convert
        end
        member do
          put :update_fields
          get :export
          get "export/signature", action: :export_signature  # #1423 — detached Ed25519 signature
          # #628 — populate an existing empty SSP from a published profile.
          post :populate_from_profile
          # #1330 — what changing the baseline does (GET ?profile_document_id=),
          # then the change (POST), through the web page's service.
          get :change_baseline
          post :change_baseline, action: :apply_baseline_change
          # #1337 — what bringing the SSP up to its baseline adds (GET), then
          # the addition (POST), through the web page's service.
          get :bring_up_to_baseline, to: "ssp_documents#bring_up_to_baseline"
          post :bring_up_to_baseline, to: "ssp_documents#apply_bring_up_to_baseline"
          # #716 — bulk editable-field file import (preview → confirm).
          post field_import_preview, to: "ssp_documents#import_fields_preview", as: :import_fields_preview
          post field_import_confirm, to: "ssp_documents#import_fields_confirm", as: :import_fields_confirm
        end
      end

      resources :sar_documents, only: [ :index, :show, :create, :update, :destroy ] do
        collection do
          post :convert
        end
        # #1090 — SAR risks had no API at all: POA&M has eight sub-resource
        # controllers and SAR had none, so a risk was reachable only through the
        # HTML enrich form, which permitted title/description/status and nothing
        # else. The OSCAL rating (impact/likelihood) could not be set anywhere.
        resources :risks, only: [ :index, :create ], controller: "sar_risks"
        # Per-objective determinations (800-53A). Web-only before; a failure
        # keeps the control's risk, and so the POA&M, in step.
        # OSCAL objective ids carry dots (ac-1_obj.a-1), which Rails would read
        # as a format suffix.
        resources :objectives, only: [ :index, :update ], controller: "sar_objectives",
                               constraints: { id: %r{[^/]+} }
        member do
          put :update_fields
          get :export
          get "export/signature", action: :export_signature  # #1423 — detached Ed25519 signature
          # #716 — bulk editable-field file import (preview → confirm).
          post field_import_preview, to: "sar_documents#import_fields_preview", as: :import_fields_preview
          post field_import_confirm, to: "sar_documents#import_fields_confirm", as: :import_fields_confirm
        end
      end

      resources :sap_documents, only: [ :index, :show, :create, :update, :destroy ] do
        collection do
          # #1031 — ingest an assessment plan from an OSCAL file.
          post :import
          # #844 — generate a POPULATED SAP from an SSP or profile. Without
          # this the API could only create an empty shell, leaving SAP the one
          # document in the chain with no programmatic generation path.
          post :generate
        end
        member do
          # #716 — bulk editable-field file import (preview → confirm).
          post field_import_preview, to: "sap_documents#import_fields_preview", as: :import_fields_preview
          post field_import_confirm, to: "sap_documents#import_fields_confirm", as: :import_fields_confirm
          # #1026 — field import above WRITES control fields and, until this
          # route existed, nothing in the API read them back: `show` reports
          # `controls_count` and carries no `controls`. SSP and SAR have had
          # this since their controllers were written.
          get :export
          get "export/signature", action: :export_signature  # #1423 — detached Ed25519 signature
        end
      end
      # #832 — risks are addressable so an incomplete one is rejected with a 422
      # naming the missing fields at entry, rather than surfacing much later as
      # a POA&M that fails OSCAL schema validation at export.
      resources :poam_documents, only: [ :index, :show, :create, :update, :destroy ] do
        collection do
          # #1031 — ingest a POA&M from an OSCAL file.
          post :import
          # #843 — build a POPULATED POA&M from a SAR's open risks. Explicit
          # action mapping per rubydre:S7875.
          post "generate", to: "poam_documents#generate", as: :generate
        end
        resources :risks, only: [ :index, :create ], controller: "poam_risks"

        # --- #1181 — POA&M export over the API --------------------
        # POA&M was the one document in the chain with no API export at all:
        # neither SPARC's field JSON nor the OSCAL document the web downloads.
        member do
          get :export
          get "export/signature", action: :export_signature  # #1423 — detached Ed25519 signature
        end
        # --- end #1181 ---------------------------------------------

        # #1010 — #832 gave risks an API and left their six siblings behind.
        # These are the substance of a POA&M: what OSCAL exports.
        resources :items, only: [ :index, :show, :create, :update, :destroy ],
                  controller: "poam_items"
        resources :observations, only: [ :index, :show, :create, :update, :destroy ],
                  controller: "poam_observations"
        resources :findings, only: [ :index, :show, :create, :update, :destroy ],
                  controller: "poam_findings"
        resources :local_components, only: [ :index, :show, :create, :update, :destroy ],
                  controller: "poam_local_components"
        resources :remediations, only: [ :index, :show, :create, :update, :destroy ],
                  controller: "poam_remediations" do
          # v1.17.2 — the web's Mark completed (PoamResolutionService).
          member do
            post :complete, to: "poam_remediations#complete"
          end
          resources :milestones, only: [ :index, :show, :create, :update, :destroy ],
                    controller: "poam_milestones"
        end
      end
      resources :poam_risks, only: [ :show, :update, :destroy ] do
        # v1.17.2 — the web's Close and Reopen (PoamResolutionService).
        member do
          post :close, to: "poam_risks#close"
          post :reopen, to: "poam_risks#reopen"
        end
      end
      resources :sar_risks, only: [ :show, :update, :destroy ]
      # #1100 — a statement is addressed by its own id once a client has listed
      # it, the same shape the risk sub-resources use.
      resources :ssp_control_statements, only: [ :show, :update ] do
        # #1242 — what the SSP screen's Reset and Mark reviewed buttons do.
        member do
          post :reset_to_source
          post :mark_reviewed
        end
      end

      # Evidence CRUD (#756 — file upload + Control/CDEF association) plus
      # attestations (#440 — periodic-review records + CMS schema export).
      # API surface mirrors the UI nesting (`/evidences/:evidence_id/...`).
      resources :evidences, only: [ :index, :show, :create, :update, :destroy ] do
        resources :attestations, only: [ :index, :show, :create, :destroy ] do
          collection do
            get :export
          end
        end
        resources :control_links, only: [ :index, :create, :destroy ],
                  controller: "evidence_control_links"
      end

      # Durable artifact resolver (#680) — stable UUID → signed download URL;
      # versions/:uuid resolves a specific retained content version.
      get "artifacts/versions/:uuid", to: "artifacts#version", as: :artifact_version,
          constraints: { uuid: uuid_constraint }
      # #685 — artifact review-cadence enablement: version timeline + freshness
      # (last reviewed / next due / overdue) as DATA for external ODP validation.
      get "artifacts/:uuid/versions", to: "artifacts#versions", as: :artifact_version_history,
          constraints: { uuid: uuid_constraint }
      get "artifacts/:uuid/freshness", to: "artifacts#freshness", as: :artifact_freshness,
          constraints: { uuid: uuid_constraint }
      get "artifacts/:uuid", to: "artifacts#show", as: :artifact,
          constraints: { uuid: uuid_constraint }

      # Catalog, Profile, CDEF, and Mapping CRUD (#242)
      # #902 follow-up — cross-catalog control lookup. Every other control route
      # is catalog-scoped, which cannot answer "does this identifier name a real
      # control?" for a caller (evidence) that belongs to no catalog. Backs the
      # evidence control picker so a link can only name a control that exists.
      get "controls",         to: "control_lookups#index",   as: :control_lookups
      get "controls/resolve", to: "control_lookups#resolve", as: :resolve_control_lookup

      # #981 — who may attest on a boundary, and under which role. Backs the
      # evidence attester picker so it cannot offer a pair the server refuses.
      get "attestations/eligible", to: "attester_eligibility#index", as: :attester_eligibility

      resources :control_catalogs, only: [ :index, :show, :create, :update, :destroy ] do
        # #895 — catalog CONTENTS. The catalog container had a full API while
        # its families and controls had none. Families are addressed by code
        # (`ac`), scoped to the catalog, matching the web routes from #881.
        resources :control_families, only: [ :index, :show, :create, :update, :destroy ],
                  param: :id, constraints: { id: /[^\/]+/ } do
          # Creation is family-scoped — a control has to be put somewhere — and
          # so is the family listing. Reads and updates of an existing control
          # are catalog-scoped below, because `(catalog, canonical_id)` is
          # already unique.
          resources :catalog_controls, only: [ :index, :create ], path: "controls",
                    constraints: { id: /[^\/]+/ }, format: false
        end

        # #881 identity: `ac-2`, `ac-19.4.b.1`. The `id` constraint is the
        # load-bearing part — 1478 of 2447 canonical ids contain a dot, and the
        # default segment pattern stops at one, so without it every sub-part
        # 404s. (Verified by mutation: dropping the constraint reddens the
        # dotted-identifier spec; dropping `format: false` alone does not,
        # because the greedy constraint already swallows the dots. It stays as
        # an explicit statement that these paths have no format suffix.)
        resources :catalog_controls, only: [ :index, :show, :update, :destroy ], path: "controls",
                  param: :id, constraints: { id: /[^\/]+/ }, format: false
        member do
          # #630/#631 — review/approval workflow.
          post :submit_for_review, to: "control_catalogs#submit_for_review"
          post :approve, to: "control_catalogs#approve"
          post :reject, to: "control_catalogs#reject"
        end
      end
      resources :profile_documents, only: [ :index, :show, :create, :update, :destroy ] do
        collection do
          # #1031 — ingest a baseline profile from an OSCAL file. A profile is
          # normally published by NIST or FedRAMP rather than authored here, so
          # ingest was the primary path and had no API.
          post :import
        end
        member do
          # #630/#632/#633 — review/approval workflow.
          post :submit_for_review, to: "profile_documents#submit_for_review"
          post :approve, to: "profile_documents#approve"
          post :reject, to: "profile_documents#reject"
          # #633 — baseline diff (selected vs expected controls + ODP values).
          get :baseline_review, to: "profile_documents#baseline_review"
          # #757 — select/deselect baseline controls from the linked catalog.
          put :controls, to: "profile_documents#update_controls", as: :controls
          # #1270 — priority and back-matter links on many controls at once.
          put "controls/bulk", to: "profile_documents#bulk_edit_controls", as: :bulk_edit_controls
        end
        # Baseline parameter management (#240)
        resource :parameters, only: [ :show, :update ], controller: "baseline_parameters" do
          get :export, on: :member
          # #697 — bulk ODP file import (JSON/YAML/XML), preview → confirm.
          post "import/preview", to: "baseline_parameters#import_preview", on: :member, as: :import_preview
          post "import/confirm", to: "baseline_parameters#import_confirm", on: :member, as: :import_confirm
        end
      end
      # #904 — Terraform → CDEF coverage. `analyze` persists nothing, which is
      # why it is a POST that needs only read permission: it uploads files to
      # answer a question, and the answer is not saved unless a run is created.
      scope "cdef_coverage", as: "cdef_coverage" do
        post "analyze", to: "cdef_coverage#analyze"
        get "runs", to: "cdef_coverage#runs"
        post "runs", to: "cdef_coverage#create_run"
        get "runs/:id", to: "cdef_coverage#show_run", as: "run"
        delete "runs/:id", to: "cdef_coverage#destroy_run"
      end

      resources :cdef_documents, only: [ :index, :show, :create, :update, :destroy ] do
        collection do
          # #1031 — ingest a component definition FROM A FILE. `create` builds
          # an empty shell; this is how an authored CDEF (a DISA STIG benchmark,
          # an AWS Labs OSCAL file) enters SPARC, and it existed only in the
          # browser until now.
          post :import
          # #629 — admin-only bulk delete; ids[] body, partial-success result.
          delete "bulk", to: "cdef_documents#bulk_destroy"
        end
        member do
          # #499 slice 3 — bulk-apply Converter output to a CDEF clone.
          # Preview returns a signed token; confirm (slice 4) replays it.
          post "bulk_apply_converter/preview", action: :bulk_apply_converter_preview, as: :bulk_apply_converter_preview
          post "bulk_apply_converter/confirm", action: :bulk_apply_converter_confirm, as: :bulk_apply_converter_confirm
          # #628/#982 — source an empty CDEF's control-implementation from a
          # published profile. See the web routes for why this is not named
          # `populate_from_profile` the way the SSP endpoint is.
          post :source_from_profile
          # DEPRECATED (#982): the pre-rename path, kept so integrators are not
          # broken by a vocabulary correction. Honoured, undocumented, and
          # scheduled for removal in v1.18.0 alongside the SPARC_BANNER_* names
          # (#909 precedent).
          post :populate_from_profile, action: :source_from_profile
          # #929 — re-point a CDEF's scope after upload (web parity).
          patch :scope, action: :update_scope, as: :update_scope
          # #1089 — the baselines this CDEF is used under: add or remove one.
          post :profiles, to: "cdef_documents#link_profile", as: :link_profile
          delete "profiles/:profile_document_id", to: "cdef_documents#unlink_profile", as: :unlink_profile
          # #630/#634 — review/approval workflow.
          post :submit_for_review, to: "cdef_documents#submit_for_review"
          post :approve, to: "cdef_documents#approve"
          post :reject, to: "cdef_documents#reject"
          # #716 — bulk editable-field file import (preview → confirm).
          post field_import_preview, to: "cdef_documents#import_fields_preview", as: :import_fields_preview
          post field_import_confirm, to: "cdef_documents#import_fields_confirm", as: :import_fields_confirm
          # #1026 — as for SAP: the field import above WRITES control fields
          # and nothing in the API read them back, so a caller could bulk-modify
          # a component definition's implementations with no way to confirm
          # what landed.
          get :export
          get "export/signature", action: :export_signature  # #1423 — detached Ed25519 signature
        end
      end
      resources :control_mappings, only: [ :index, :show, :create, :update, :destroy ] do
        # #945 — the mapping shell had a full API; its entries had none, so the
        # web form was the only way to add or remove a control-to-control
        # relationship. `update` exists here and on the web for the same reason:
        # an entry could previously be created and deleted but never corrected.
        resources :control_mapping_entries,
                  only: [ :index, :create, :update, :destroy ],
                  as: :entries, path: "entries"

        # --- #1154 part 2 — the OSCAL mapping collection ------------
        # The crosswalk as a document Horizon can read, not only as rows.
        member do
          get :export
          get "export/signature", action: :export_signature  # #1423 — detached Ed25519 signature
        end
        # --- end #1154 part 2 ----------------------------------------
      end

      # Back-matter resource management (#375) + authoritative workflow (#372)
      resources :back_matter_resources, only: [ :index, :show, :create, :update, :destroy ] do
        member do
          post :link
          delete :unlink
          post :promote
          post :approve_promotion
          post :reject_promotion
          post :archive
          post :restore
          get  :changes
        end
        collection do
          get  :promotion_queue
          post :bulk
        end
      end

      # #646 — add a library source (POST /api/v1/authoritative_sources).
      # Federation: signed bundle export/import for cross-instance
      # authoritative source sharing (#372). The peer is identified by name
      # via the `peer` query/body param.
      # #1039 — was a SINGULAR `resource`, which is the mechanical reason this
      # path had no index and no show: Rails does not generate them for a
      # singular resource. Now plural with full CRUD, so the API matches every
      # other resource in the system rather than being create-only.
      #
      # DELETE archives rather than deleting, for the same federation reason as
      # the web path, and returns the archived record instead of a bare 204 so a
      # client can tell what happened. A DELETE that does not delete is exactly
      # the contract surprise the #995 sweep exists to catch, so it is
      # documented on the endpoint page.
      resources :authoritative_sources, only: [ :index, :show, :create, :update, :destroy ],
                                        controller: "authoritative_sources" do
        member do
          post :restore
        end
        collection do
          get  :export
          post :import
        end
      end

      resources :federation_peers, only: [ :index, :show, :create, :update, :destroy ] do
        member do
          post :sync
        end
      end

      # FedRAMP 20x KSI catalog (#107); import from FedRAMP/rules (#1172)
      resource :ksi_catalog, only: [], controller: "ksi_catalog" do
        post :import, on: :collection
        get :themes, on: :collection
        get :indicators, on: :collection
        get "indicators/:id", action: :show_indicator, on: :collection, as: :indicator
        get :mappings, on: :collection
      end

      # CRUD API endpoints (#95)
      # #841 — issuing a reset is a user-facing admin function, so it has an API
      # surface too. Returns the one-time link; the token is never persisted.
      # #1011 — converters ingest external framework mappings (CCI, AWS Config,
      # AWS Security Hub, STIG). Every refresh and import was browser-only.
      # The three web refresh actions collapse into one endpoint: they differ
      # only in the converter_type they accept, and a caller already knows it.
      resources :converters, only: [ :index, :show, :create, :update, :destroy ] do
        member do
          post :refresh
          get  :export
        end
        resources :entries, only: [ :index, :create, :destroy ],
                  controller: "converter_entries"
      end

      # #1012 — organizations scope boundaries and documents, and membership
      # decides who can see what. Never hard-deleted: deactivate/reactivate
      # preserve the UUID for audit traceability, so there is no destroy.
      resources :organizations, only: [ :index, :show, :create, :update ] do
        member do
          post :deactivate
          post :reactivate
          post "boundaries", to: "organizations#assign_boundary"
          get  "members",    to: "organizations#members"
          post "members",    to: "organizations#add_member"
          delete "members/:membership_id", to: "organizations#remove_member",
                 as: :remove_member
        end
      end

      # #1013 — every part of a service account's lifecycle was browser-only,
      # so provisioning automation could not provision the identity it runs as,
      # and rotating a compromised credential needed a human.
      resources :service_accounts, only: [ :index, :show, :create, :update, :destroy ] do
        member do
          post :disable
          post :enable
          post :regenerate_token
        end
      end

      # #1014 — roles carry the permission sets every authorization check reads,
      # and were editable only in a browser, so an instance's RBAC configuration
      # could not be reviewed or reproduced programmatically.
      resources :roles, only: [ :index, :show, :create, :update, :destroy ]

      # #860 — the unmatched-grant queue. A grant naming something SPARC does
      # not have is recorded and surfaced, never created; this is the surfacing.
      get "idp_grants/unmatched", to: "idp_grants#unmatched"

      # #860 — inspect the sync, and preview it before switching it on.
      get "entitlement_sync", to: "entitlement_sync#show"
      post "entitlement_sync/preview", to: "entitlement_sync#preview"

      resources :users, only: [ :index, :show, :create, :update, :destroy ] do
        member do
          post :password_reset
        end
        # #1016 — issuing and revoking the credential the API authenticates
        # with was browser-only, so rotation required a human session.
        # #1233 — update changes a token's endpoint and CIDR limits in place.
        resources :api_tokens, only: [ :index, :create, :update, :destroy ] do
          # #1176 — the same renew / reissue the admin user page offers.
          member do
            post :renew
            post :reissue
          end
        end
      end

      # #1176 — what a token's allowed_endpoints may name: the resource groups
      # and their Read/Write levels, from the one definition enforcement uses.
      get "api_endpoints", to: "api_endpoints#index"
      resources :authorization_boundaries, only: [ :index, :show, :create, :update, :destroy ] do
        # #1354 — documents received from other systems or by upload, and the
        # boundary's exchange index (what it serves back out).
        resources :received_documents, only: [ :index, :show, :create ] do
          member do
            get  :file,    to: "received_documents#file"
            get  :review_export, to: "received_documents#review_export"
            post :accept,  to: "received_documents#accept"
            post :respond, to: "received_documents#respond"
            post :reject,  to: "received_documents#reject"
          end
        end
        member do
          get "exchange_index", to: "exchange_indexes#show"
          # #1354 / #1384 — FedRAMP's Vulnerability Detail Report (VER-RPT-VDT) and
          # Accepted Vulnerability Info (VER-RPT-AVI) for the boundary.
          get "fedramp/vulnerability_detail_report", to: "fedramp_reports#vulnerability_detail_report"
          get "fedramp/accepted_vulnerability_info", to: "fedramp_reports#accepted_vulnerability_info"
          # #1390 — VER-TFR-MRH, the historical activity.
          get "fedramp/historical_ver_activity", to: "fedramp_reports#historical_ver_activity"
          # #1390 — FRC-CSO-PKG, the Certification Package Overview.
          get "fedramp/certification_package_overview", to: "fedramp_reports#certification_package_overview"
          # #1390 — SDR-CSO-FRR, the Security Decision Record.
          get "fedramp/security_decision_record", to: "fedramp_reports#security_decision_record"
          # sparc-8gw — the VDR/VER migration Progress Report (Mini-SDR), JSON or ?format=csv.
          get "fedramp/progress_report", to: "fedramp_reports#progress_report"
          # #1390 — the boundary's answer to each FedRAMP rule and KSI.
          get "fedramp_statements", to: "fedramp_statements#index"
          # No route constraints: a caller is authenticated before the kind and
          # rule are checked (an unknown one is 422), as the contract sweep requires.
          get "fedramp_statements/:kind/:rule_id", to: "fedramp_statements#show"
          put "fedramp_statements/:kind/:rule_id", to: "fedramp_statements#update"
          # #1390 — significant changes (SCN) and incidents (IEC).
          get  "fedramp_significant_changes", to: "fedramp_significant_changes#index"
          post "fedramp_significant_changes", to: "fedramp_significant_changes#create"
          get  "fedramp_significant_changes/:change_id", to: "fedramp_significant_changes#show"
          put  "fedramp_significant_changes/:change_id", to: "fedramp_significant_changes#update"
          get  "fedramp_significant_changes/:change_id/notification", to: "fedramp_significant_changes#notification"
          post "fedramp_significant_changes/:change_id/notices", to: "fedramp_significant_changes#record_notice"
          get  "fedramp_incidents", to: "fedramp_incidents#index"
          post "fedramp_incidents", to: "fedramp_incidents#create"
          get  "fedramp_incidents/:incident_id", to: "fedramp_incidents#show"
          put  "fedramp_incidents/:incident_id", to: "fedramp_incidents#update"
          get  "fedramp_incidents/:incident_id/report", to: "fedramp_incidents#report"
          post "fedramp_incidents/:incident_id/reports", to: "fedramp_incidents#record_report"
          get  "fedramp_ongoing_reports", to: "fedramp_ongoing_reports#index"
          get  "fedramp_ongoing_reports/draft", to: "fedramp_ongoing_reports#draft"
          post "fedramp_ongoing_reports", to: "fedramp_ongoing_reports#create"
          get  "fedramp_ongoing_reports/:report_id", to: "fedramp_ongoing_reports#show"
        end
        # #1015 — a leveraged authorization records the ATO a system inherits
        # from, and OSCAL exports it on every SSP for the boundary. It was
        # creatable only from a browser.
        resources :leveraged_authorizations, only: [ :index, :show, :create, :destroy ] do
          member do
            post :populate
          end
        end
        # #1249 — the boundary's own back-matter, the API side of the boundary
        # page's Back Matter section.
        resources :back_matter_resources, only: [ :index, :create, :update, :destroy ],
                  controller: "boundary_back_matter_resources"
        # #770 bug 6 — assign/move/clear the boundary's organization, enforcing
        # the org-admin authorization matrix (instance admin may move; org_admin
        # may attach an unassigned boundary only).
        member do
          patch "organization", to: "authorization_boundaries#assign_organization"
        end
        collection do
          # #629 — admin-only bulk delete; ids[] body, partial-success result.
          delete "bulk", to: "authorization_boundaries#bulk_destroy"
        end
        # Legacy personnel roster entries (#875). The UI could add, edit and
        # remove boundary members with no API equivalent — the one mutation
        # path that was UI-only. `roles` reports the configured vocabulary so a
        # client does not have to guess what the enum will accept.
        resources :memberships, only: [ :index, :show, :create, :update, :destroy ],
                  controller: "authorization_boundary_memberships" do
          collection do
            # Explicit path => controller#action rather than a bare `get :roles`
            # (Sonar rubydre:S7875): the inferred form relies on the enclosing
            # `controller:` override to resolve, which is exactly the kind of
            # action-at-a-distance that makes a route hard to follow.
            get "roles", to: "authorization_boundary_memberships#roles"
          end
        end
        # KSI validation tracking (#107)
        resources :ksi_validations, only: [ :index, :show, :create, :update, :destroy ] do
          collection do
            get :summary
            get :export
          end
        end
        # HDF Amendment triage (#447) — ingest scanner output + list findings,
        # and export the boundary's dispositions as an HDF Amendments artefact.
        # #940 — what SPARC knows about this boundary: a read-only completeness
        # report over the decisions in the wiki's "Adopting OSCAL" guide.
        resource :readiness, only: [ :show ], controller: "boundary_readiness"
        resources :scan_runs, only: [ :index, :show, :create ]
        resources :scanner_findings, only: [ :index ]
        resource :hdf_amendments, only: [ :show ], controller: "hdf_amendments"
        # #1368 — the dispositions as an OSCAL POA&M, in NIST's vocabulary.
        resource :disposition_poam, only: [ :show ], controller: "disposition_poams"
        # #809 — aggregate findings into SSP/SAP/SAR/POA&M (sync, or ?async=true).
        post :aggregate, to: "aggregations#create"
        # #809 — signed package (amendments + findings + dispositions) for the consumer.
        resource :hdf_package, only: [ :show ], controller: "hdf_packages"
        # #1179 — the boundary as an HDF `hdf-system` document (schema v3.7.0),
        # the document HDF results and amendments point at through systemRef.
        resource :hdf_system, only: [ :show ], controller: "hdf_systems"
        # #1354 / #1384 — the provider's FedRAMP evaluation of each vulnerability,
        # keyed by the finding's control_id. The constraint takes the whole
        # segment: control ids hold dots (XCCDF rule ids), and a slash arrives
        # percent-encoded.
        get "fedramp_evaluations", to: "fedramp_evaluations#index", as: :fedramp_evaluations
        get "fedramp_evaluations/:control_id", to: "fedramp_evaluations#show", as: :fedramp_evaluation,
                                                constraints: { control_id: %r{[^/]+} }, format: false
        put "fedramp_evaluations/:control_id", to: "fedramp_evaluations#update",
                                                constraints: { control_id: %r{[^/]+} }, format: false
      end

      # HDF Amendment triage (#447) — flat show of a single finding by uuid,
      # with its one disposition (create acts as upsert; keyed by boundary+control).
      resources :scanner_findings, only: [ :show ] do
        resource :disposition, only: [ :show, :create, :destroy ],
                 controller: "finding_dispositions" do
          # #809 — amendment approval flow. Mapped explicitly (rather than relying
          # on Rails inferring the action) so the target is unambiguous.
          post :approve, to: "finding_dispositions#approve"
          post :reject,  to: "finding_dispositions#reject"
        end
      end

      # HDF ↔ OSCAL translation bridge (#449). Stateless — does not persist
      # tenant state; SPARC is the translation engine, not the source of
      # truth. See `Api::V1::TranslationsController` for full surface.
      scope :oscal do
        post :sar_from_hdf,         to: "translations#sar_from_hdf"
        post :poam_from_hdf,        to: "translations#poam_from_hdf"
        post :poam_from_amendments, to: "translations#poam_from_amendments"
      end
      scope :hdf do
        post :amendments_from_oscal_poam, to: "translations#amendments_from_oscal_poam"
      end

      # #1354 — check a FedRAMP, OSCAL, HDF or XCCDF document against SPARC's
      # pinned schemas and for completeness. Stateless, like the translations.
      resources :document_validations, only: [ :create ]
      resources :exchange_connections, only: [ :index, :show, :create, :update, :destroy ] do
        member do
          post :pull,            to: "exchange_connections#pull"
          post :discover,        to: "exchange_connections#discover"
          post :test_connection, to: "exchange_connections#test_connection"
        end
        resources :document_sources, controller: "exchange_document_sources", only: [ :index, :create, :update, :destroy ] do
          # A provider's signed push (no token; ExchangePushesController).
          member { post :push, to: "exchange_pushes#create" }
        end
        get :push_receipts, on: :member, to: "exchange_connections#push_receipts"
        resources :certification_materials, controller: "exchange_certification_materials", only: [ :index, :create ]
      end

      # Admin credential rotation (#403) — receives a new admin password
      # from the sparc-iac rotation Lambda. See sparc-iac#197.
      namespace :admin do
        resources :reconciliation, only: [ :index ]
        post "refresh_credentials", to: "credentials#refresh"
        # #809 — remediation-timeline (SLA) table management.
        get "remediation_timelines", to: "remediation_timelines#index"
        put "remediation_timelines", to: "remediation_timelines#update"
      end
    end
  end
end
