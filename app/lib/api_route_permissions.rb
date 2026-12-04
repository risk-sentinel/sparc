# frozen_string_literal: true

# #1233 — what a caller needs to reach each /api/v1 route, for discovery.
#
# Discovery (`GET /api/v1/available`) used to list 45 hand-kept paths of the
# 202 the API serves. It now lists every route in ApiEndpointCatalog (the
# inventory the token picker and enforcement read), filtered by the token's
# limits and by this table. Each entry restates the check the controller
# itself makes; the controller stays the authority, and this table only
# decides what discovery advertises.
#
# A rule is one of:
#   :admin          instance administrators only
#   :authenticated  any authenticated caller (records may still be scoped)
#   [keys]          the caller holds ANY of these permissions, at any boundary
#                   ("role:<name>" means the caller holds that role)
#   { all: [keys] } the caller holds ALL of them
#   :signed         no token: the request's own signature is the credential
#                   (a provider's push, #1354). Never advertised to a token,
#                   an administrator's included, since no token can use it
#
# Each controller sets `read` and `write` (for ApiEndpointCatalog's access
# level of the route) and may override single actions. A route whose
# controller has no entry FAILS spec/lib/api_route_permissions_spec.rb, so a
# new API controller cannot go unlisted.
#
#   AC-3 / AC-6 (discovery shows only what the caller may use), PM-5 (inventory)
module ApiRoutePermissions
  # #1354 — named once, used by several rules below (ruby:S1192).
  CONNECTIONS_MANAGE = [ "connections.manage" ].freeze
  EXCHANGE_REVIEW = [ "exchange.review" ].freeze

  # #1401 — permission keys the rules below name three or more times (ruby:S1192).
  AUTHORIZATION_BOUNDARIES_READ = "authorization_boundaries.read"
  BACK_MATTER_APPROVE_PROMOTION = "back_matter.approve_promotion"
  BACK_MATTER_FEDERATE = "back_matter.federate"
  BACK_MATTER_WRITE = "back_matter.write"
  CATALOGS_WRITE = "catalogs.write"
  CONVERTERS_WRITE = "converters.write"
  EVIDENCE_READ = "evidence.read"
  EVIDENCE_WRITE = "evidence.write"
  POAM_READ = "poam.read"
  POAM_WRITE = "poam.write"
  PROFILES_WRITE = "profiles.write"
  ROLE_POLICY_MANAGER = "role:policy_manager"
  SAR_READ = "sar.read"
  SAR_WRITE = "sar.write"
  SSP_READ = "ssp.read"
  SSP_WRITE = "ssp.write"

  RULES = {
    # ── Discovery, sessions, reference ───────────────────────────────────
    "discovery"              => { read: :authenticated },
    "sessions"               => { write: :authenticated },
    "guides"                 => { read: :authenticated },
    "federation_identities"  => { read: :authenticated },
    "control_lookups"        => { read: :authenticated },
    "artifacts"              => { read: :authenticated },
    "translations"           => { read: :authenticated },
    "document_validations"   => { read: :authenticated },

    # ── Catalogs, profiles, CDEFs, mappings: the shared library ─────────
    # Reads follow the control-library model (owner, 2026-10-22): any signed-in
    # caller, as on the web, where SPARC_PUBLIC_CATALOGS can also open them to
    # the public. Through the API that means any valid token; the API stays
    # token-only even when the library is public. There is no per-type read
    # key: `catalogs.read`, `profiles.read` and `mappings.read` were removed
    # (see Role::PERMISSION_KEYS), and `cdef.read` gates the coverage analysis,
    # not reading a CDEF.
    "control_catalogs"        => { read: :authenticated, write: [ CATALOGS_WRITE ],
                                   actions: { "approve" => [ "catalogs.approve", ROLE_POLICY_MANAGER ],
                                              "reject"  => [ "catalogs.approve", ROLE_POLICY_MANAGER ] } },
    "control_families"        => { read: :authenticated, write: [ CATALOGS_WRITE ] },
    "catalog_controls"        => { read: :authenticated, write: [ CATALOGS_WRITE ] },
    "ksi_catalog"             => { read: :authenticated, write: [ CATALOGS_WRITE ] },
    "profile_documents"       => { read: :authenticated, write: [ PROFILES_WRITE ],
                                   actions: { "approve" => [ "profiles.approve", ROLE_POLICY_MANAGER ],
                                              "reject"  => [ "profiles.approve", ROLE_POLICY_MANAGER ] } },
    "baseline_parameters"     => { read: :authenticated, write: [ PROFILES_WRITE ],
                                   actions: { "import_preview" => [ PROFILES_WRITE ] } },
    # #1258 — a grant on any boundary passes here; which CDEFs it writes is
    # CdefWriteAccess, in the controllers.
    "cdef_documents"          => { read: :authenticated, write: [ "cdef.write" ],
                                   actions: { "approve"      => [ "cdef.approve", ROLE_POLICY_MANAGER ],
                                              "reject"       => [ "cdef.approve", ROLE_POLICY_MANAGER ],
                                              "bulk_destroy" => :admin,
                                              "import_fields_preview" => [ CONVERTERS_WRITE ],
                                              "import_fields_confirm" => [ CONVERTERS_WRITE ],
                                              "bulk_apply_converter_preview" => [ CONVERTERS_WRITE ],
                                              "bulk_apply_converter_confirm" => [ CONVERTERS_WRITE ] } },
    "cdef_coverage"           => { read: [ "cdef.read" ], write: [ "cdef.write" ],
                                   # Deletes any run the caller can see (scoped), with no permission check.
                                   actions: { "destroy_run" => :authenticated } },
    "control_mappings"        => { read: :authenticated, write: [ "mappings.write" ] },
    "control_mapping_entries" => { read: :authenticated, write: [ "mappings.write" ] },
    "converters"              => { read: :authenticated, write: [ CONVERTERS_WRITE ] },
    "converter_entries"       => { read: :authenticated, write: [ CONVERTERS_WRITE ] },

    # ── Boundary-scoped documents ───────────────────────────────────────
    # A collection read follows the read key. The index itself admits any
    # caller but lists only records they may read, so without the key it is
    # an empty list, which discovery does not advertise as usable.
    "ssp_documents"          => { read: [ SSP_READ ], write: [ SSP_WRITE ] },
    "ssp_components"         => { read: [ SSP_READ ], write: [ SSP_WRITE ] },
    "ssp_control_statements" => { read: [ SSP_READ ], write: [ SSP_WRITE ] },
    "ssp_roles"              => { read: [ SSP_READ ], write: [ SSP_WRITE ] },
    "sap_documents"          => { read: [ "sap.read" ], write: [ "sap.write" ] },
    "sar_documents"          => { read: [ SAR_READ ], write: [ SAR_WRITE ] },
    "sar_objectives"         => { read: [ SAR_READ ], write: [ SAR_WRITE ] },
    "sar_risks"              => { read: [ SAR_READ ], write: [ SAR_WRITE ] },
    "poam_documents"         => { read: [ POAM_READ ], write: [ POAM_WRITE ] },
    "poam_risks"             => { read: [ POAM_READ ], write: [ POAM_WRITE ] },
    "poam_items"             => { read: [ POAM_READ ], write: [ POAM_WRITE ] },
    "poam_findings"          => { read: [ POAM_READ ], write: [ POAM_WRITE ] },
    "poam_observations"      => { read: [ POAM_READ ], write: [ POAM_WRITE ] },
    "poam_local_components"  => { read: [ POAM_READ ], write: [ POAM_WRITE ] },
    "poam_milestones"        => { read: [ POAM_READ ], write: [ POAM_WRITE ] },
    "poam_remediations"      => { read: [ POAM_READ ], write: [ POAM_WRITE ] },

    # ── Authorization boundaries ─────────────────────────────────────────
    "authorization_boundaries" => { read: [ AUTHORIZATION_BOUNDARIES_READ ],
                                    write: [ "authorization_boundaries.write" ],
                                    actions: { "destroy" => :admin, "bulk_destroy" => :admin,
                                               # BoundaryOrganizationAssigner: an org admin may assign an unassigned boundary.
                                               "assign_organization" => :authenticated } },
    "authorization_boundary_memberships" => { read: [ AUTHORIZATION_BOUNDARIES_READ ],
                                              write: [ "authorization_boundaries.manage_members" ] },
    "boundary_readiness"       => { read: [ AUTHORIZATION_BOUNDARIES_READ ] },
    "hdf_systems"              => { read: { all: [ AUTHORIZATION_BOUNDARIES_READ, SSP_READ ] } },
    # Membership of the leveraging boundary, checked by the controller.
    "leveraged_authorizations" => { read: :authenticated, write: :authenticated },
    # #1249 — a boundary's own back-matter, checked against that boundary.
    "boundary_back_matter_resources" => { read: { all: [ AUTHORIZATION_BOUNDARIES_READ, "back_matter.read" ] },
                                          write: [ BACK_MATTER_WRITE ] },

    # ── Evidence, scans, KSI validations, findings ──────────────────────
    "evidences"              => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    "evidence_control_links" => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    "attestations"           => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    "attester_eligibility"   => { read: [ EVIDENCE_WRITE ] },
    "aggregations"           => { write: [ EVIDENCE_WRITE ] },
    "scan_runs"              => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    "scanner_findings"       => { read: [ EVIDENCE_READ ] },
    "finding_dispositions"   => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ],
                                  actions: { "approve" => [ "amendment.approve" ],
                                             "reject"  => [ "amendment.approve" ] } },
    "hdf_amendments"         => { read: [ EVIDENCE_READ ] },
    # #1354 / #1384 — the FedRAMP evaluation of each vulnerability, checked
    # against the boundary in the path, as the dispositions beside it are.
    "fedramp_evaluations"    => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    # #1390 — the boundary's answer to each FedRAMP rule and KSI (the SDR),
    # checked against the boundary in the path, as its FedRAMP evaluations are.
    "fedramp_statements"     => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    # #1390 — significant changes (SCN) follow evidence.*; incidents are
    # sensitive and have permissions of their own.
    "fedramp_significant_changes" => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    "fedramp_incidents"      => { read: [ "incident.read" ], write: [ "incident.write" ] },
    # The Ongoing Certification Report summarizes incidents: the controller
    # also requires incident.read.
    "fedramp_ongoing_reports" => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ] },
    "disposition_poams"      => { read: [ EVIDENCE_READ ] }, # #1368
    "hdf_packages"           => { read: [ EVIDENCE_READ ] },
    "ksi_validations"        => { read: [ EVIDENCE_READ ], write: [ EVIDENCE_WRITE ],
                                  actions: { "destroy" => :admin } },

    # ── Back matter, authoritative sources, federation ──────────────────
    "back_matter_resources" => { read: [ "back_matter.read" ], write: [ BACK_MATTER_WRITE ],
                                 actions: {
                                   "promote"           => [ "back_matter.promote", BACK_MATTER_WRITE ],
                                   "approve_promotion" => [ BACK_MATTER_APPROVE_PROMOTION ],
                                   "reject_promotion"  => [ BACK_MATTER_APPROVE_PROMOTION ],
                                   "promotion_queue"   => [ BACK_MATTER_APPROVE_PROMOTION ],
                                   "bulk"              => [ "back_matter.bulk_import", BACK_MATTER_WRITE ],
                                   "archive"           => [ "back_matter.archive", BACK_MATTER_WRITE ],
                                   "restore"           => [ "back_matter.archive", BACK_MATTER_WRITE ]
                                 } },
    # Reads and create are scoped to the caller's organization, with no permission check.
    "authoritative_sources" => { read: :authenticated, write: [ BACK_MATTER_WRITE ],
                                 actions: { "create" => :authenticated,
                                            "export" => [ BACK_MATTER_FEDERATE ],
                                            "import" => [ BACK_MATTER_FEDERATE ] } },
    "federation_peers"      => { read: [ BACK_MATTER_FEDERATE ], write: [ BACK_MATTER_FEDERATE ] },

    # ── Exchange: connections, received documents, the exchange index (#1354)
    # Connections are instance-level: the controllers check connections.manage
    # without a boundary, so only an instance-wide grant (or an administrator)
    # passes. Discover and test fetch and store nothing, but still need it.
    "exchange_connections"      => { read: CONNECTIONS_MANAGE, write: CONNECTIONS_MANAGE },
    "exchange_document_sources" => { read: CONNECTIONS_MANAGE, write: CONNECTIONS_MANAGE },
    # A connection's Class A materials; each is then reviewed on the boundary.
    "exchange_certification_materials" => { read: CONNECTIONS_MANAGE, write: CONNECTIONS_MANAGE },
    # A provider's push: signed with a key pinned on the connection, no token.
    "exchange_pushes"           => { write: :signed },
    # Received documents are checked against the boundary in the path.
    "received_documents"        => { read: [ EVIDENCE_READ ], write: [ "exchange.upload" ],
                                     actions: { "accept"  => EXCHANGE_REVIEW,
                                                "respond" => EXCHANGE_REVIEW,
                                                "reject"  => EXCHANGE_REVIEW } },
    "exchange_indexes"          => { read: [ EVIDENCE_READ ] },
    # FedRAMP's vulnerability reports for the boundary in the path (VER-RPT-VDT / -AVI).
    "fedramp_reports"           => { read: [ EVIDENCE_READ ] },

    # ── Administration ──────────────────────────────────────────────────
    "users"                  => { read: :admin, write: :admin,
                                  # A caller may read and update their own record.
                                  actions: { "show" => :authenticated, "update" => :authenticated } },
    "api_tokens"             => { read: :admin, write: :admin },
    "service_accounts"       => { read: :admin, write: :admin },
    "organizations"          => { read: :admin, write: :admin },
    "roles"                  => { read: :admin, write: :admin },
    "idp_grants"             => { read: :admin },
    "entitlement_sync"       => { read: :admin },
    "api_endpoints"          => { read: :admin },
    "admin/credentials"      => { write: [ "admin.rotate_credentials" ] },
    "admin/reconciliation"   => { read: :admin },
    "admin/remediation_timelines" => { read: :admin, write: :admin }
  }.freeze

  extend self

  # The controller's name under api/v1, e.g. "ssp_documents".
  def controller_of(route) = route.key.split("#").first.delete_prefix("api/v1/")

  def action_of(route) = route.key.split("#").last

  # The rule for a route, or nil when its controller has no entry (or no rule
  # for that access level).
  def rule_for(route)
    entry = RULES[controller_of(route)]
    return nil unless entry

    entry.dig(:actions, action_of(route)) || entry[route.access.to_sym]
  end

  # Does `user` meet `rule`? Instance administrators meet every rule.
  def satisfied?(user, rule)
    return false if user.nil? || rule.nil? || rule == :signed
    return true if user.instance_administrator?

    case rule
    when :admin         then false
    when :authenticated then true
    when Hash           then rule.fetch(:all).all? { |key| holds?(user, key) }
    when Array          then rule.any? { |key| holds?(user, key) }
    else false
    end
  end

  def holds?(user, key)
    role = key.to_s.delete_prefix("role:")
    return user.has_role?(role) if role != key.to_s

    user.has_any_permission?(key)
  end
end
