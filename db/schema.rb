# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_27_120000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "api_tokens", force: :cascade do |t|
    t.jsonb "allowed_cidrs", default: []
    t.jsonb "allowed_endpoints", default: []
    t.datetime "created_at", null: false
    t.bigint "created_by_id"
    t.datetime "expires_at"
    t.datetime "last_used_at"
    t.string "last_used_ip"
    t.string "name", null: false
    t.jsonb "scopes", default: {}
    t.string "token_digest", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["created_by_id"], name: "index_api_tokens_on_created_by_id"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "artifact_versions", force: :cascade do |t|
    t.jsonb "attester_snapshot", default: [], null: false
    t.string "change_reason"
    t.datetime "created_at", null: false
    t.bigint "evidence_id", null: false
    t.string "evidence_status"
    t.string "file_hash"
    t.string "fingerprint", null: false
    t.datetime "reviewed_at"
    t.datetime "superseded_at"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["evidence_id", "fingerprint"], name: "index_artifact_versions_on_evidence_id_and_fingerprint"
    t.index ["evidence_id", "superseded_at"], name: "index_artifact_versions_on_evidence_id_and_superseded_at"
    t.index ["evidence_id"], name: "index_artifact_versions_on_evidence_id"
    t.index ["uuid"], name: "index_artifact_versions_on_uuid", unique: true
  end

  create_table "attestations", force: :cascade do |t|
    t.datetime "attested_at", null: false
    t.string "attester_email"
    t.string "attester_name", null: false
    t.bigint "attester_user_id"
    t.datetime "created_at", null: false
    t.bigint "evidence_id", null: false
    t.string "frequency"
    t.string "role"
    t.string "signature_hash"
    t.text "statement", null: false
    t.string "status", default: "passed", null: false
    t.datetime "updated_at", null: false
    t.index ["attested_at"], name: "index_attestations_on_attested_at"
    t.index ["attester_user_id"], name: "index_attestations_on_attester_user_id"
    t.index ["evidence_id"], name: "index_attestations_on_evidence_id"
    t.index ["status"], name: "index_attestations_on_status"
  end

  create_table "audit_events", force: :cascade do |t|
    t.string "action", null: false
    t.datetime "created_at", null: false
    t.string "ip_address"
    t.jsonb "metadata", default: {}, null: false
    t.string "provider"
    t.bigint "subject_id"
    t.string "subject_type"
    t.string "user_agent"
    t.bigint "user_id"
    t.index ["action"], name: "index_audit_events_on_action"
    t.index ["created_at"], name: "index_audit_events_on_created_at"
    t.index ["subject_type", "subject_id"], name: "index_audit_events_on_subject_type_and_subject_id"
    t.index ["subject_type"], name: "index_audit_events_on_subject_type"
    t.index ["user_id"], name: "index_audit_events_on_user_id"
  end

  create_table "authorization_boundaries", force: :cascade do |t|
    t.text "authorization_boundary_description"
    t.jsonb "boundary_metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.string "name", null: false
    t.bigint "organization_id"
    t.bigint "profile_document_id"
    t.string "security_objective_availability"
    t.string "security_objective_confidentiality"
    t.string "security_objective_integrity"
    t.string "slug"
    t.string "status", default: "draft", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "fedramp_package_overview_uri"
    t.jsonb "fedramp_package", default: {}, null: false
    t.jsonb "fedramp_contacts", default: [], null: false
    t.boolean "fedramp_overview_from_sparc", default: false, null: false
    t.boolean "fedramp_enabled", default: false, null: false
    t.integer "fedramp_sdr_version", default: 0, null: false
    t.jsonb "fedramp_active_agencies", default: [], null: false
    t.index ["organization_id"], name: "index_authorization_boundaries_on_organization_id"
    t.index ["profile_document_id"], name: "index_authorization_boundaries_on_profile_document_id"
    t.index ["slug"], name: "index_authorization_boundaries_on_slug", unique: true
    t.index ["status"], name: "index_authorization_boundaries_on_status"
    t.index ["uuid"], name: "idx_auth_boundaries_on_uuid", unique: true
  end

  create_table "authorization_boundary_memberships", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.datetime "created_at", null: false
    t.string "role", null: false
    t.datetime "updated_at", null: false
    t.string "user_email"
    t.bigint "user_id"
    t.string "user_name", null: false
    t.index ["authorization_boundary_id", "role"], name: "idx_on_authorization_boundary_id_role_d3bdd5cff4"
    t.index ["authorization_boundary_id"], name: "idx_on_authorization_boundary_id_4def66765a"
    t.index ["user_id"], name: "index_authorization_boundary_memberships_on_user_id"
  end

  create_table "back_matter_resource_changes", force: :cascade do |t|
    t.bigint "back_matter_resource_id", null: false
    t.string "batch_uuid"
    t.string "change_type", null: false
    t.datetime "changed_at", null: false
    t.bigint "changed_by_user_id"
    t.datetime "created_at", null: false
    t.string "field"
    t.text "from_value"
    t.text "to_value"
    t.datetime "updated_at", null: false
    t.index ["back_matter_resource_id", "changed_at"], name: "idx_bmr_changes_resource_chronological"
    t.index ["back_matter_resource_id"], name: "index_back_matter_resource_changes_on_back_matter_resource_id"
    t.index ["batch_uuid"], name: "index_back_matter_resource_changes_on_batch_uuid"
    t.index ["changed_by_user_id"], name: "index_back_matter_resource_changes_on_changed_by_user_id"
  end

  create_table "back_matter_resources", force: :cascade do |t|
    t.datetime "approved_at"
    t.bigint "approved_by_user_id"
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.string "crm_type"
    t.text "description"
    t.bigint "evidence_id"
    t.datetime "federated_at"
    t.string "federated_bundle_uuid"
    t.string "federated_from_instance"
    t.boolean "globally_available", default: false, null: false
    t.string "href"
    t.string "media_type"
    t.bigint "organization_id"
    t.string "original_uuid"
    t.bigint "promoted_from_authorization_boundary_id"
    t.bigint "promoted_from_organization_id"
    t.string "promotion_status", default: "none", null: false
    t.string "provided_by_contact"
    t.string "provided_by_team"
    t.text "rejection_reason"
    t.string "rel", default: "reference", null: false
    t.jsonb "resource_data", default: {}, null: false
    t.bigint "resourceable_id"
    t.string "resourceable_type"
    t.string "source", default: "managed", null: false
    t.bigint "superseded_by_id"
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["approved_by_user_id"], name: "index_back_matter_resources_on_approved_by_user_id"
    t.index ["archived_at"], name: "idx_back_matter_resources_active", where: "(archived_at IS NULL)"
    t.index ["crm_type"], name: "index_back_matter_resources_on_crm_type"
    t.index ["evidence_id"], name: "index_back_matter_resources_on_evidence_id"
    t.index ["federated_from_instance", "original_uuid"], name: "idx_back_matter_resources_federation_dedup"
    t.index ["globally_available"], name: "idx_back_matter_resources_global", where: "(globally_available = true)"
    t.index ["organization_id"], name: "index_back_matter_resources_on_organization_id"
    t.index ["promoted_from_authorization_boundary_id"], name: "idx_on_promoted_from_authorization_boundary_id_fac9ec5fb5"
    t.index ["promoted_from_organization_id"], name: "index_back_matter_resources_on_promoted_from_organization_id"
    t.index ["promotion_status"], name: "idx_back_matter_resources_pending_review", where: "((promotion_status)::text = 'pending_review'::text)"
    t.index ["resourceable_type", "resourceable_id"], name: "idx_back_matter_resources_on_resourceable"
    t.index ["superseded_by_id"], name: "index_back_matter_resources_on_superseded_by_id"
    t.index ["uuid"], name: "index_back_matter_resources_on_uuid", unique: true
  end

  create_table "boundaries", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.string "environment", default: "production", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["authorization_boundary_id"], name: "index_boundaries_on_authorization_boundary_id"
  end

  create_table "boundary_cdef_documents", force: :cascade do |t|
    t.bigint "boundary_id", null: false
    t.bigint "cdef_document_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["boundary_id", "cdef_document_id"], name: "idx_boundary_cdef_unique", unique: true
    t.index ["boundary_id"], name: "index_boundary_cdef_documents_on_boundary_id"
    t.index ["cdef_document_id"], name: "index_boundary_cdef_documents_on_cdef_document_id"
  end

  create_table "catalog_control_parts", force: :cascade do |t|
    t.bigint "catalog_control_id", null: false
    t.datetime "created_at", null: false
    t.string "label"
    t.string "parent_part_id"
    t.string "part_id", null: false
    t.string "part_name", null: false
    t.jsonb "props_data", default: []
    t.text "prose"
    t.integer "row_order", default: 0, null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["catalog_control_id", "part_id"], name: "idx_cat_parts_on_ctrl_pid", unique: true
    t.index ["catalog_control_id", "part_name"], name: "idx_cat_parts_on_ctrl_name"
    t.index ["catalog_control_id"], name: "index_catalog_control_parts_on_catalog_control_id"
  end

  create_table "catalog_controls", force: :cascade do |t|
    t.string "baseline_impact"
    t.string "canonical_id"
    t.bigint "control_family_id", null: false
    t.string "control_id", null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.jsonb "guidance_data", default: {}
    t.string "label"
    t.jsonb "links_data", default: []
    t.jsonb "params_data", default: []
    t.string "priority"
    t.datetime "retired_at"
    t.string "sort_id"
    t.jsonb "superseded_by", default: [], null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "parent_control_id"
    t.boolean "statement_item", default: false, null: false
    t.string "group_id"
    t.index ["control_family_id", "canonical_id"], name: "index_catalog_controls_on_family_and_canonical_id", unique: true
    t.index ["control_family_id", "control_id"], name: "index_catalog_controls_on_control_family_id_and_control_id", unique: true
    t.index ["control_family_id", "parent_control_id"], name: "idx_on_control_family_id_parent_control_id_d47f95e973"
    t.index ["control_family_id"], name: "index_catalog_controls_on_control_family_id"
    t.index ["control_id"], name: "index_catalog_controls_on_control_id"
    t.index ["retired_at"], name: "index_catalog_controls_on_retired_at"
    t.index ["uuid"], name: "index_catalog_controls_on_uuid", unique: true
  end

  create_table "cdef_components", force: :cascade do |t|
    t.string "availability"
    t.bigint "cdef_document_id", null: false
    t.integer "check_count", default: 0, null: false
    t.string "check_ids", default: [], null: false, array: true
    t.string "component_type"
    t.string "component_uuid", null: false
    t.string "content_hash"
    t.datetime "created_at", null: false
    t.string "declared_capabilities", default: [], null: false, array: true
    t.string "derived_capabilities", default: [], null: false, array: true
    t.text "description"
    t.string "enriched_control_ids", default: [], null: false, array: true
    t.boolean "has_checks", default: false, null: false
    t.string "lifecycle_stage"
    t.string "mapping_sources", default: [], null: false, array: true
    t.string "native_control_ids", default: [], null: false, array: true
    t.string "partitions", default: [], null: false, array: true
    t.text "purpose"
    t.string "region_ids", default: [], null: false, array: true
    t.text "search_blob"
    t.string "service_id"
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["cdef_document_id", "component_uuid"], name: "idx_cdef_components_doc_uuid", unique: true
    t.index ["cdef_document_id"], name: "index_cdef_components_on_cdef_document_id"
    t.index ["check_ids"], name: "index_cdef_components_on_check_ids", using: :gin
    t.index ["component_type"], name: "index_cdef_components_on_component_type"
    t.index ["declared_capabilities"], name: "index_cdef_components_on_declared_capabilities", using: :gin
    t.index ["derived_capabilities"], name: "index_cdef_components_on_derived_capabilities", using: :gin
    t.index ["enriched_control_ids"], name: "index_cdef_components_on_enriched_control_ids", using: :gin
    t.index ["has_checks"], name: "idx_cdef_components_with_checks", where: "(has_checks = true)"
    t.index ["native_control_ids"], name: "index_cdef_components_on_native_control_ids", using: :gin
    t.index ["partitions"], name: "index_cdef_components_on_partitions", using: :gin
    t.index ["region_ids"], name: "index_cdef_components_on_region_ids", using: :gin
    t.index ["search_blob"], name: "idx_cdef_components_search_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["service_id"], name: "index_cdef_components_on_service_id"
  end

  create_table "cdef_control_fields", force: :cascade do |t|
    t.bigint "cdef_control_id", null: false
    t.datetime "created_at", null: false
    t.boolean "editable", default: false
    t.string "field_name", null: false
    t.text "field_value"
    t.datetime "updated_at", null: false
    t.index ["cdef_control_id", "field_name"], name: "idx_cdef_fields_on_ctrl_name"
    t.index ["cdef_control_id"], name: "index_cdef_control_fields_on_cdef_control_id"
  end

  create_table "cdef_control_statements", force: :cascade do |t|
    t.bigint "cdef_control_id", null: false
    t.datetime "created_at", null: false
    t.text "implementation_prose"
    t.string "label"
    t.string "parent_statement_id"
    t.text "remarks"
    t.integer "row_order", default: 0, null: false
    t.jsonb "set_parameters_data", default: []
    t.string "statement_id", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["cdef_control_id", "statement_id"], name: "idx_cdef_stmt_on_ctrl_sid", unique: true
    t.index ["cdef_control_id"], name: "index_cdef_control_statements_on_cdef_control_id"
    t.index ["uuid"], name: "idx_cdef_stmt_on_uuid", unique: true
  end

  create_table "cdef_controls", force: :cascade do |t|
    t.string "cci_references"
    t.bigint "cdef_document_id", null: false
    t.string "component_uuid"
    t.string "control_family"
    t.string "control_id"
    t.datetime "created_at", null: false
    t.string "group_id"
    t.text "implementation_description"
    t.string "implementation_source"
    t.integer "row_order", default: 0, null: false
    t.string "rule_id"
    t.string "severity"
    t.string "source_control_id"
    t.string "source_vocabulary"
    t.string "stig_id"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["cdef_document_id", "component_uuid"], name: "index_cdef_controls_on_document_and_component"
    t.index ["cdef_document_id", "control_family"], name: "idx_cdef_controls_on_doc_family"
    t.index ["cdef_document_id", "implementation_source"], name: "index_cdef_controls_on_document_and_source"
    t.index ["cdef_document_id", "row_order"], name: "idx_cdef_controls_on_doc_row"
    t.index ["cdef_document_id", "source_control_id"], name: "index_cdef_controls_on_document_and_source_control_id"
    t.index ["cdef_document_id", "stig_id"], name: "index_cdef_controls_on_document_and_stig_id"
    t.index ["cdef_document_id"], name: "index_cdef_controls_on_cdef_document_id"
    t.index ["source_vocabulary"], name: "index_cdef_controls_on_source_vocabulary"
    t.index ["uuid"], name: "index_cdef_controls_on_uuid", unique: true
  end

  create_table "cdef_coverage_results", force: :cascade do |t|
    t.bigint "cdef_coverage_run_id", null: false
    t.jsonb "cdef_documents", default: [], null: false
    t.datetime "created_at", null: false
    t.boolean "inferred", default: false, null: false
    t.integer "resource_count", default: 0, null: false
    t.string "resource_types", default: [], null: false, array: true
    t.string "service_key", null: false
    t.datetime "updated_at", null: false
    t.string "verdict", null: false
    t.index ["cdef_coverage_run_id", "service_key"], name: "index_cdef_coverage_results_on_run_and_service", unique: true
    t.index ["cdef_coverage_run_id"], name: "index_cdef_coverage_results_on_cdef_coverage_run_id"
    t.index ["verdict"], name: "index_cdef_coverage_results_on_verdict"
  end

  create_table "cdef_coverage_runs", force: :cascade do |t|
    t.integer "adopt_count", default: 0, null: false
    t.datetime "analyzed_at", null: false
    t.bigint "authorization_boundary_id"
    t.datetime "created_at", null: false
    t.string "created_by"
    t.bigint "created_by_user_id"
    t.integer "keep_custom_count", default: 0, null: false
    t.integer "needs_custom_count", default: 0, null: false
    t.jsonb "source_files", default: [], null: false
    t.integer "stale_custom_count", default: 0, null: false
    t.jsonb "unmapped_resource_types", default: [], null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["analyzed_at"], name: "index_cdef_coverage_runs_on_analyzed_at"
    t.index ["authorization_boundary_id"], name: "index_cdef_coverage_runs_on_authorization_boundary_id"
    t.index ["created_by_user_id"], name: "index_cdef_coverage_runs_on_created_by_user_id"
    t.index ["uuid"], name: "index_cdef_coverage_runs_on_uuid", unique: true
  end

  create_table "cdef_document_profile_documents", force: :cascade do |t|
    t.bigint "cdef_document_id", null: false
    t.bigint "profile_document_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cdef_document_id", "profile_document_id"], name: "idx_cdef_profile_unique", unique: true
    t.index ["profile_document_id"], name: "idx_cdef_profile_on_profile"
  end

  create_table "cdef_documents", force: :cascade do |t|
    t.string "approval_status", default: "draft", null: false
    t.datetime "approved_at"
    t.bigint "approved_by_user_id"
    t.string "benchmark_id"
    t.string "cdef_type"
    t.string "cdef_version"
    t.bigint "cloned_from_id"
    t.text "component_description"
    t.jsonb "component_links_data", default: []
    t.jsonb "component_props_data", default: []
    t.string "component_title"
    t.string "component_type"
    t.text "control_implementation_description"
    t.string "control_implementation_source"
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.text "description"
    t.text "error_message"
    t.string "file_type"
    t.boolean "globally_available", default: false, null: false
    t.jsonb "import_metadata", default: {}
    t.string "lifecycle_status", default: "in_progress"
    t.jsonb "metadata_extra", default: {}, null: false
    t.string "name", null: false
    t.bigint "organization_id"
    t.string "original_filename"
    t.string "oscal_version"
    t.bigint "profile_document_id"
    t.string "published"
    t.text "rejection_reason"
    t.string "requested_scope"
    t.string "slug"
    t.string "status", default: "pending"
    t.datetime "submitted_at"
    t.bigint "submitted_by_user_id"
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_user_id"
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index "((import_metadata ->> 'source_url'::text)), ((import_metadata ->> 'source_sha'::text))", name: "idx_cdef_docs_aws_labs_source_unique", unique: true, where: "((import_metadata ->> 'source_type'::text) = 'aws_labs'::text)"
    t.index ["approval_status"], name: "index_cdef_documents_on_approval_status"
    t.index ["approved_by_user_id"], name: "index_cdef_documents_on_approved_by_user_id"
    t.index ["cdef_type"], name: "index_cdef_documents_on_cdef_type"
    t.index ["cloned_from_id"], name: "index_cdef_documents_on_cloned_from_id"
    t.index ["created_at"], name: "index_cdef_documents_on_created_at"
    t.index ["deleted_at"], name: "index_cdef_documents_on_deleted_at"
    t.index ["globally_available"], name: "idx_cdef_documents_global", where: "(globally_available = true)"
    t.index ["lifecycle_status"], name: "index_cdef_documents_on_lifecycle_status"
    t.index ["organization_id"], name: "index_cdef_documents_on_organization_id"
    t.index ["profile_document_id"], name: "index_cdef_documents_on_profile_document_id"
    t.index ["slug"], name: "index_cdef_documents_on_slug", unique: true
    t.index ["status"], name: "index_cdef_documents_on_status"
    t.index ["submitted_by_user_id"], name: "index_cdef_documents_on_submitted_by_user_id"
    t.index ["uploaded_by_user_id"], name: "index_cdef_documents_on_uploaded_by_user_id"
    t.index ["uuid"], name: "index_cdef_documents_on_uuid", unique: true
    t.check_constraint "requested_scope::text = ANY (ARRAY['global'::character varying::text, 'instance'::character varying::text])", name: "cdef_documents_requested_scope_values"
  end

  create_table "cdef_service_aliases", force: :cascade do |t|
    t.boolean "always_keep", default: false, null: false
    t.bigint "cdef_document_id"
    t.datetime "created_at", null: false
    t.text "note"
    t.string "service_key", null: false
    t.datetime "updated_at", null: false
    t.index ["cdef_document_id", "service_key"], name: "index_cdef_service_aliases_on_document_and_service", unique: true
    t.index ["cdef_document_id"], name: "index_cdef_service_aliases_on_cdef_document_id"
    t.index ["service_key"], name: "index_cdef_service_aliases_on_service_key"
  end

  create_table "control_back_matter_links", force: :cascade do |t|
    t.bigint "back_matter_resource_id", null: false
    t.datetime "created_at", null: false
    t.bigint "linkable_id", null: false
    t.string "linkable_type", null: false
    t.datetime "updated_at", null: false
    t.index ["back_matter_resource_id"], name: "index_control_back_matter_links_on_back_matter_resource_id"
    t.index ["linkable_type", "linkable_id", "back_matter_resource_id"], name: "idx_control_back_matter_links_unique", unique: true
    t.index ["linkable_type", "linkable_id"], name: "idx_control_back_matter_links_linkable"
  end

  create_table "control_catalogs", force: :cascade do |t|
    t.string "approval_status", default: "draft", null: false
    t.datetime "approved_at"
    t.bigint "approved_by_user_id"
    t.string "catalog_content_digest"
    t.datetime "created_at", null: false
    t.text "description"
    t.text "error_message"
    t.string "framework"
    t.string "lifecycle_status", default: "in_progress"
    t.jsonb "metadata_extra", default: {}, null: false
    t.string "name", null: false
    t.string "original_filename"
    t.string "oscal_uuid", null: false
    t.string "oscal_version"
    t.string "published"
    t.text "rejection_reason"
    t.string "slug"
    t.string "source"
    t.string "status", default: "completed", null: false
    t.datetime "submitted_at"
    t.bigint "submitted_by_user_id"
    t.datetime "updated_at", null: false
    t.string "version"
    t.index ["approval_status"], name: "index_control_catalogs_on_approval_status"
    t.index ["approved_by_user_id"], name: "index_control_catalogs_on_approved_by_user_id"
    t.index ["framework"], name: "index_control_catalogs_on_framework"
    t.index ["lifecycle_status"], name: "index_control_catalogs_on_lifecycle_status"
    t.index ["name"], name: "index_control_catalogs_on_name"
    t.index ["oscal_uuid"], name: "index_control_catalogs_on_oscal_uuid", unique: true
    t.index ["slug"], name: "index_control_catalogs_on_slug", unique: true
    t.index ["submitted_by_user_id"], name: "index_control_catalogs_on_submitted_by_user_id"
  end

  create_table "control_families", force: :cascade do |t|
    t.string "code", null: false
    t.bigint "control_catalog_id", null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.string "name", null: false
    t.datetime "retired_at"
    t.integer "sort_order", default: 0
    t.datetime "updated_at", null: false
    t.jsonb "group_data", default: {}, null: false
    t.index ["code"], name: "index_control_families_on_code"
    t.index ["control_catalog_id", "code"], name: "index_control_families_on_control_catalog_id_and_code", unique: true
    t.index ["control_catalog_id"], name: "index_control_families_on_control_catalog_id"
  end

  create_table "control_mapping_entries", force: :cascade do |t|
    t.bigint "control_mapping_id", null: false
    t.datetime "created_at", null: false
    t.string "matching_rationale"
    t.string "relationship", null: false
    t.text "remarks"
    t.integer "row_order", default: 0
    t.string "source_control_id", null: false
    t.string "source_type", default: "control"
    t.string "target_control_id", null: false
    t.string "target_type", default: "control"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["control_mapping_id", "row_order"], name: "idx_on_control_mapping_id_row_order_77f827c1b5"
    t.index ["control_mapping_id", "source_control_id", "target_control_id"], name: "idx_mapping_entries_unique_pair", unique: true
    t.index ["control_mapping_id"], name: "index_control_mapping_entries_on_control_mapping_id"
    t.index ["uuid"], name: "index_control_mapping_entries_on_uuid", unique: true
  end

  create_table "control_mappings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "mapping_version", default: "1.0.0"
    t.string "matching_rationale", default: "semantic"
    t.jsonb "metadata_extra", default: {}
    t.string "method_type", default: "human"
    t.string "name", null: false
    t.string "oscal_version", default: "1.2.1"
    t.string "slug"
    t.bigint "source_catalog_id", null: false
    t.string "status", default: "draft", null: false
    t.bigint "target_catalog_id", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["slug"], name: "index_control_mappings_on_slug", unique: true
    t.index ["source_catalog_id", "target_catalog_id"], name: "idx_on_source_catalog_id_target_catalog_id_6bb4f5897d"
    t.index ["source_catalog_id"], name: "index_control_mappings_on_source_catalog_id"
    t.index ["status"], name: "index_control_mappings_on_status"
    t.index ["target_catalog_id"], name: "index_control_mappings_on_target_catalog_id"
    t.index ["uuid"], name: "index_control_mappings_on_uuid", unique: true
  end

  create_table "conversion_jobs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "document_id"
    t.string "document_type"
    t.text "error_message"
    t.string "job_type"
    t.string "status"
    t.datetime "updated_at", null: false
  end

  create_table "converter_entries", force: :cascade do |t|
    t.string "category"
    t.bigint "converter_id", null: false
    t.datetime "created_at", null: false
    t.string "relationship", default: "intersects"
    t.text "remarks"
    t.integer "row_order", default: 0
    t.string "source_id", null: false
    t.string "target_id", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["converter_id", "row_order"], name: "index_converter_entries_on_converter_id_and_row_order"
    t.index ["converter_id", "source_id", "target_id"], name: "idx_converter_entries_unique_pair", unique: true
    t.index ["converter_id"], name: "index_converter_entries_on_converter_id"
    t.index ["uuid"], name: "index_converter_entries_on_uuid", unique: true
  end

  create_table "converters", force: :cascade do |t|
    t.string "converter_type", null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.text "error_message"
    t.jsonb "metadata_extra", default: {}
    t.string "name", null: false
    t.string "slug"
    t.string "source_framework"
    t.string "status", default: "draft", null: false
    t.string "target_framework", default: "NIST SP 800-53"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "version", default: "1.0"
    t.index ["converter_type"], name: "index_converters_on_converter_type"
    t.index ["slug"], name: "index_converters_on_slug", unique: true
    t.index ["status"], name: "index_converters_on_status"
    t.index ["uuid"], name: "index_converters_on_uuid", unique: true
  end

  create_table "data_migration_runs", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.text "error_message"
    t.string "name", null: false
    t.integer "records_processed", default: 0, null: false
    t.string "registered_release"
    t.datetime "started_at"
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.string "version", default: "1.0.0"
    t.index ["name"], name: "index_data_migration_runs_on_name", unique: true
    t.index ["status"], name: "index_data_migration_runs_on_status"
  end

  create_table "dismissed_idp_grants", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "dismissed_by_id"
    t.string "grant", null: false
    t.string "reason"
    t.datetime "updated_at", null: false
    t.index ["dismissed_by_id"], name: "index_dismissed_idp_grants_on_dismissed_by_id"
    t.index ["grant"], name: "index_dismissed_idp_grants_on_grant", unique: true
  end

  create_table "evidence_control_links", force: :cascade do |t|
    t.string "control_id", null: false
    t.string "control_type"
    t.datetime "created_at", null: false
    t.bigint "document_id"
    t.string "document_type"
    t.bigint "evidence_id", null: false
    t.datetime "updated_at", null: false
    t.index ["evidence_id", "control_id", "document_type", "document_id"], name: "idx_evidence_ctrl_link_unique", unique: true
    t.index ["evidence_id"], name: "index_evidence_control_links_on_evidence_id"
  end

  create_table "evidences", force: :cascade do |t|
    t.bigint "authorization_boundary_id"
    t.datetime "collected_at"
    t.string "collected_by"
    t.bigint "collected_by_user_id"
    t.datetime "created_at", null: false
    t.text "description"
    t.string "evidence_type", default: "artifact", null: false
    t.string "file_content_type"
    t.string "file_hash"
    t.integer "file_size"
    t.string "original_filename"
    t.string "slug"
    t.string "source"
    t.string "status", default: "draft", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id"], name: "index_evidences_on_authorization_boundary_id"
    t.index ["collected_at"], name: "index_evidences_on_collected_at"
    t.index ["collected_by_user_id"], name: "index_evidences_on_collected_by_user_id"
    t.index ["evidence_type"], name: "index_evidences_on_evidence_type"
    t.index ["slug"], name: "index_evidences_on_slug", unique: true
    t.index ["status"], name: "index_evidences_on_status"
    t.index ["uuid"], name: "index_evidences_on_uuid", unique: true
  end

  create_table "exchange_connections", force: :cascade do |t|
    t.string "name", null: false
    t.bigint "authorization_boundary_id", null: false
    t.string "fedramp_id"
    t.string "certification_class"
    t.string "certification_type"
    t.string "root_url"
    t.string "auth_scheme", default: "none", null: false
    t.string "auth_header_name"
    t.text "encrypted_credential"
    t.jsonb "allowed_hosts", default: [], null: false
    t.jsonb "spki_sha256", default: [], null: false
    t.jsonb "allowed_cidrs", default: [], null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "last_pulled_at"
    t.string "last_pull_status"
    t.text "last_error"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "push_public_keys", default: [], null: false
    t.datetime "last_pushed_at"
    t.string "last_push_status"
    t.string "class_a_framework"
    t.date "class_a_certified_on"
    t.date "class_a_expires_on"
    t.index ["authorization_boundary_id"], name: "index_exchange_connections_on_authorization_boundary_id"
    t.index ["created_by_id"], name: "index_exchange_connections_on_created_by_id"
    t.index ["name"], name: "index_exchange_connections_on_name", unique: true
  end

  create_table "exchange_document_sources", force: :cascade do |t|
    t.bigint "exchange_connection_id", null: false
    t.string "url", null: false
    t.string "format", null: false
    t.string "document_type"
    t.integer "pull_interval_hours", default: 24, null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "last_pulled_at"
    t.string "last_status"
    t.string "last_sha256"
    t.text "last_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["exchange_connection_id", "url"], name: "idx_on_exchange_connection_id_url_5193a90e65", unique: true
    t.index ["exchange_connection_id"], name: "index_exchange_document_sources_on_exchange_connection_id"
  end

  create_table "exchange_push_receipts", force: :cascade do |t|
    t.bigint "exchange_connection_id", null: false
    t.bigint "exchange_document_source_id"
    t.bigint "received_document_id"
    t.string "sha256", null: false
    t.bigint "byte_size", default: 0, null: false
    t.string "content_type"
    t.string "signature_sha256", null: false
    t.string "key_fingerprint", null: false
    t.datetime "signed_at", null: false
    t.string "remote_ip"
    t.string "status", default: "pending", null: false
    t.text "reason"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["exchange_connection_id"], name: "index_exchange_push_receipts_on_exchange_connection_id"
    t.index ["exchange_document_source_id"], name: "index_exchange_push_receipts_on_exchange_document_source_id"
    t.index ["received_document_id"], name: "index_exchange_push_receipts_on_received_document_id"
    t.index ["signature_sha256"], name: "index_exchange_push_receipts_on_signature_sha256", unique: true
  end

  create_table "federation_peers", force: :cascade do |t|
    t.string "base_url", null: false
    t.datetime "created_at", null: false
    t.boolean "enabled", default: true, null: false
    t.text "encrypted_service_token"
    t.text "encrypted_signing_secret"
    t.text "last_sync_status"
    t.datetime "last_synced_at"
    t.string "name", null: false
    t.jsonb "public_metadata", default: {}, null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_federation_peers_on_name", unique: true
  end

  create_table "fedramp_incidents", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "tracking_id", null: false
    t.boolean "reportable", default: true, null: false
    t.string "coordinator"
    t.text "description"
    t.datetime "started_at"
    t.datetime "detected_at"
    t.string "detection_source"
    t.datetime "evaluation_completed_at"
    t.jsonb "milestones", default: [], null: false
    t.jsonb "ratings", default: [], null: false
    t.text "evaluation_notes"
    t.text "functional_impact"
    t.text "recovery_plan"
    t.jsonb "affected_agencies", default: [], null: false
    t.text "observed_activity"
    t.jsonb "indicators", default: [], null: false
    t.jsonb "related_cve_ids", default: [], null: false
    t.text "root_cause"
    t.text "response_activities"
    t.datetime "resolved_at"
    t.jsonb "lessons_learned", default: [], null: false
    t.jsonb "reports", default: [], null: false
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "rules_version"
    t.index ["authorization_boundary_id", "tracking_id"], name: "idx_fedramp_incidents_tracking", unique: true
    t.index ["authorization_boundary_id"], name: "index_fedramp_incidents_on_authorization_boundary_id"
    t.index ["created_by_id"], name: "index_fedramp_incidents_on_created_by_id"
    t.index ["updated_by_id"], name: "index_fedramp_incidents_on_updated_by_id"
    t.index ["uuid"], name: "index_fedramp_incidents_on_uuid", unique: true
  end

  create_table "fedramp_ongoing_reports", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.date "period_from", null: false
    t.date "period_to", null: false
    t.jsonb "recommendations", default: [], null: false
    t.jsonb "document", null: false
    t.string "sha256", null: false
    t.bigint "issued_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "rules_version"
    t.index ["authorization_boundary_id"], name: "index_fedramp_ongoing_reports_on_authorization_boundary_id"
    t.index ["issued_by_id"], name: "index_fedramp_ongoing_reports_on_issued_by_id"
    t.index ["uuid"], name: "index_fedramp_ongoing_reports_on_uuid", unique: true
  end

  create_table "fedramp_significant_changes", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "change_type", null: false
    t.text "description", null: false
    t.text "type_explanation"
    t.text "reason"
    t.text "customer_impact"
    t.text "plan_summary"
    t.date "planned_start"
    t.date "planned_completion"
    t.jsonb "milestones", default: [], null: false
    t.jsonb "impacted_controls", default: [], null: false
    t.text "impact_analysis"
    t.string "assessor_name"
    t.string "related_vulnerability"
    t.string "approver_name"
    t.string "approver_title"
    t.text "new_risks"
    t.boolean "emergency", default: false, null: false
    t.date "started_on"
    t.date "finished_on"
    t.date "verified_on"
    t.jsonb "notices", default: [], null: false
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "rules_version"
    t.index ["authorization_boundary_id"], name: "index_fedramp_significant_changes_on_authorization_boundary_id"
    t.index ["created_by_id"], name: "index_fedramp_significant_changes_on_created_by_id"
    t.index ["updated_by_id"], name: "index_fedramp_significant_changes_on_updated_by_id"
    t.index ["uuid"], name: "index_fedramp_significant_changes_on_uuid", unique: true
  end

  create_table "fedramp_statements", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.string "kind", null: false
    t.string "rule_id", null: false
    t.string "status"
    t.text "implementation"
    t.text "validation"
    t.text "assessment"
    t.jsonb "tests", default: [], null: false
    t.jsonb "evidence", default: [], null: false
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "rules_version"
    t.jsonb "progress_report", default: {}, null: false
    t.index ["authorization_boundary_id", "kind", "rule_id"], name: "idx_fedramp_statements_unique", unique: true
    t.index ["authorization_boundary_id"], name: "index_fedramp_statements_on_authorization_boundary_id"
    t.index ["updated_by_id"], name: "index_fedramp_statements_on_updated_by_id"
  end

  create_table "fedramp_vulnerability_evaluations", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.string "control_id", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.datetime "evaluated_at"
    t.boolean "internet_reachable"
    t.boolean "likely_exploitable"
    t.integer "pain_rating"
    t.jsonb "pain_history", default: [], null: false
    t.datetime "next_reduction_at"
    t.integer "next_reduction_rating"
    t.text "supplementary_info"
    t.bigint "evaluated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "rules_version"
    t.index ["authorization_boundary_id", "control_id"], name: "index_fedramp_evaluations_on_boundary_and_control", unique: true
    t.index ["authorization_boundary_id"], name: "idx_on_authorization_boundary_id_3798169e5d"
    t.index ["evaluated_by_id"], name: "index_fedramp_vulnerability_evaluations_on_evaluated_by_id"
    t.index ["uuid"], name: "index_fedramp_vulnerability_evaluations_on_uuid", unique: true
  end

  create_table "finding_dispositions", force: :cascade do |t|
    t.string "approval_status", default: "draft", null: false
    t.datetime "approved_at"
    t.string "approved_by"
    t.bigint "approved_by_user_id"
    t.bigint "authorization_boundary_id", null: false
    t.string "control_id", null: false
    t.datetime "created_at", null: false
    t.datetime "decided_at", null: false
    t.string "decided_by", null: false
    t.bigint "decided_by_user_id"
    t.datetime "expiration"
    t.string "kind", null: false
    t.bigint "linked_subject_id"
    t.string "linked_subject_type"
    t.text "reason", null: false
    t.string "signature_hash"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.datetime "valid_until"
    t.decimal "adjusted_impact", precision: 3, scale: 2
    t.string "nist_risk_prop"
    t.string "nist_risk_status"
    t.string "nist_response_lifecycle"
    t.string "nist_facet_state"
    t.string "nist_likelihood"
    t.string "nist_impact"
    t.index ["approval_status"], name: "index_finding_dispositions_on_approval_status"
    t.index ["approved_by_user_id"], name: "index_finding_dispositions_on_approved_by_user_id"
    t.index ["authorization_boundary_id", "control_id"], name: "index_finding_dispositions_on_boundary_and_control", unique: true
    t.index ["authorization_boundary_id"], name: "index_finding_dispositions_on_authorization_boundary_id"
    t.index ["decided_by_user_id"], name: "index_finding_dispositions_on_decided_by_user_id"
    t.index ["linked_subject_type", "linked_subject_id"], name: "idx_on_linked_subject_type_linked_subject_id_8ff38b2546"
    t.index ["uuid"], name: "index_finding_dispositions_on_uuid", unique: true
  end

  create_table "identities", force: :cascade do |t|
    t.jsonb "auth_data", default: {}, null: false
    t.datetime "created_at", null: false
    t.string "email"
    t.datetime "last_used_at"
    t.jsonb "mfa_data", default: {}, null: false
    t.string "provider", null: false
    t.string "uid", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["provider", "uid"], name: "index_identities_on_provider_and_uid", unique: true
    t.index ["user_id"], name: "index_identities_on_user_id"
  end

  create_table "ksi_validations", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.bigint "catalog_control_id", null: false
    t.datetime "created_at", null: false
    t.string "evidence_format"
    t.bigint "evidence_id"
    t.datetime "last_validated_at"
    t.datetime "next_validation_due"
    t.text "notes"
    t.string "status", default: "not_assessed", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.jsonb "validation_metadata", default: {}
    t.string "validation_method"
    t.index ["authorization_boundary_id", "catalog_control_id"], name: "idx_ksi_validations_boundary_control", unique: true
    t.index ["authorization_boundary_id"], name: "index_ksi_validations_on_authorization_boundary_id"
    t.index ["catalog_control_id"], name: "index_ksi_validations_on_catalog_control_id"
    t.index ["evidence_id"], name: "index_ksi_validations_on_evidence_id"
    t.index ["next_validation_due"], name: "index_ksi_validations_on_next_validation_due"
    t.index ["status"], name: "index_ksi_validations_on_status"
    t.index ["uuid"], name: "index_ksi_validations_on_uuid", unique: true
  end

  create_table "leveraged_authorization_components", force: :cascade do |t|
    t.string "component_type", default: "this-system", null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.bigint "leveraged_authorization_id", null: false
    t.jsonb "props_data", default: []
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["leveraged_authorization_id"], name: "idx_on_leveraged_authorization_id_d2df0e99ba"
    t.index ["uuid"], name: "index_leveraged_authorization_components_on_uuid", unique: true
  end

  create_table "leveraged_authorizations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "crm_type", default: "oscal_with_access", null: false
    t.date "date_authorized"
    t.text "description"
    t.bigint "leveraged_boundary_id"
    t.bigint "leveraging_boundary_id", null: false
    t.jsonb "metadata", default: {}
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["leveraged_boundary_id"], name: "index_leveraged_authorizations_on_leveraged_boundary_id"
    t.index ["leveraging_boundary_id", "leveraged_boundary_id"], name: "idx_la_unique_pair"
    t.index ["leveraging_boundary_id"], name: "index_leveraged_authorizations_on_leveraging_boundary_id"
    t.index ["uuid"], name: "index_leveraged_authorizations_on_uuid", unique: true
  end

  create_table "organization_memberships", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "organization_id", null: false
    t.string "role", default: "member", null: false
    t.string "source", default: "manual", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["organization_id", "user_id"], name: "index_organization_memberships_on_organization_id_and_user_id", unique: true
    t.index ["organization_id"], name: "index_organization_memberships_on_organization_id"
    t.index ["source"], name: "index_organization_memberships_on_source"
    t.index ["user_id"], name: "index_organization_memberships_on_user_id"
  end

  create_table "organizations", force: :cascade do |t|
    t.text "address"
    t.string "contact_email"
    t.string "contact_person"
    t.datetime "created_at", null: false
    t.text "description"
    t.string "name", null: false
    t.string "slug"
    t.string "status", default: "active", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["name"], name: "index_organizations_on_name", unique: true
    t.index ["slug"], name: "index_organizations_on_slug", unique: true
    t.index ["status"], name: "index_organizations_on_status"
    t.index ["uuid"], name: "index_organizations_on_uuid", unique: true
  end

  create_table "oscal_schemas", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.string "document_type", null: false
    t.string "oscal_version", null: false
    t.jsonb "preprocessed_schema"
    t.jsonb "raw_schema", null: false
    t.string "root_key"
    t.string "schema_format", default: "json", null: false
    t.string "source_url"
    t.datetime "updated_at", null: false
    t.index ["oscal_version", "document_type", "schema_format"], name: "idx_oscal_schemas_version_type_format", unique: true
  end

  create_table "poam_documents", force: :cascade do |t|
    t.bigint "authorization_boundary_id"
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.text "description"
    t.text "error_message"
    t.string "file_type"
    t.jsonb "import_metadata", default: {}
    t.string "lifecycle_status", default: "in_progress"
    t.jsonb "local_definitions_extra", default: {}
    t.jsonb "metadata_extra", default: {}
    t.string "name", null: false
    t.string "original_filename"
    t.string "oscal_version"
    t.string "poam_version"
    t.string "published"
    t.string "slug"
    t.bigint "ssp_document_id"
    t.string "status", default: "pending"
    t.string "system_id"
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_user_id"
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id"], name: "index_poam_documents_on_authorization_boundary_id"
    t.index ["created_at"], name: "index_poam_documents_on_created_at"
    t.index ["deleted_at"], name: "index_poam_documents_on_deleted_at"
    t.index ["lifecycle_status"], name: "index_poam_documents_on_lifecycle_status"
    t.index ["slug"], name: "index_poam_documents_on_slug", unique: true
    t.index ["ssp_document_id"], name: "index_poam_documents_on_ssp_document_id"
    t.index ["status"], name: "index_poam_documents_on_status"
    t.index ["uploaded_by_user_id"], name: "index_poam_documents_on_uploaded_by_user_id"
    t.index ["uuid"], name: "index_poam_documents_on_uuid", unique: true
  end

  create_table "poam_finding_observations", force: :cascade do |t|
    t.bigint "poam_finding_id", null: false
    t.bigint "poam_observation_id", null: false
    t.index ["poam_finding_id", "poam_observation_id"], name: "idx_poam_finding_obs_unique", unique: true
    t.index ["poam_finding_id"], name: "index_poam_finding_observations_on_poam_finding_id"
    t.index ["poam_observation_id"], name: "index_poam_finding_observations_on_poam_observation_id"
  end

  create_table "poam_finding_risks", force: :cascade do |t|
    t.bigint "poam_finding_id", null: false
    t.bigint "poam_risk_id", null: false
    t.index ["poam_finding_id", "poam_risk_id"], name: "index_poam_finding_risks_on_poam_finding_id_and_poam_risk_id", unique: true
    t.index ["poam_finding_id"], name: "index_poam_finding_risks_on_poam_finding_id"
    t.index ["poam_risk_id"], name: "index_poam_finding_risks_on_poam_risk_id"
  end

  create_table "poam_findings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "implementation_statement_uuid"
    t.jsonb "links_data", default: []
    t.jsonb "origins_data", default: []
    t.bigint "poam_document_id", null: false
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "target_data", default: {}
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["poam_document_id", "uuid"], name: "index_poam_findings_on_poam_document_id_and_uuid", unique: true
    t.index ["poam_document_id"], name: "index_poam_findings_on_poam_document_id"
  end

  create_table "poam_item_findings", force: :cascade do |t|
    t.bigint "poam_finding_id", null: false
    t.bigint "poam_item_id", null: false
    t.index ["poam_finding_id"], name: "index_poam_item_findings_on_poam_finding_id"
    t.index ["poam_item_id", "poam_finding_id"], name: "index_poam_item_findings_on_poam_item_id_and_poam_finding_id", unique: true
    t.index ["poam_item_id"], name: "index_poam_item_findings_on_poam_item_id"
  end

  create_table "poam_item_observations", force: :cascade do |t|
    t.bigint "poam_item_id", null: false
    t.bigint "poam_observation_id", null: false
    t.index ["poam_item_id", "poam_observation_id"], name: "idx_poam_item_obs_unique", unique: true
    t.index ["poam_item_id"], name: "index_poam_item_observations_on_poam_item_id"
    t.index ["poam_observation_id"], name: "index_poam_item_observations_on_poam_observation_id"
  end

  create_table "poam_item_risks", force: :cascade do |t|
    t.bigint "poam_item_id", null: false
    t.bigint "poam_risk_id", null: false
    t.index ["poam_item_id", "poam_risk_id"], name: "index_poam_item_risks_on_poam_item_id_and_poam_risk_id", unique: true
    t.index ["poam_item_id"], name: "index_poam_item_risks_on_poam_item_id"
    t.index ["poam_risk_id"], name: "index_poam_item_risks_on_poam_risk_id"
  end

  create_table "poam_items", force: :cascade do |t|
    t.text "closure_evidence"
    t.datetime "created_at", null: false
    t.date "deadline"
    t.text "description"
    t.string "impact"
    t.text "internal_notes"
    t.string "likelihood"
    t.jsonb "links_data", default: []
    t.jsonb "origins_data", default: []
    t.bigint "poam_document_id", null: false
    t.string "poam_item_uuid"
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.string "risk_level"
    t.string "risk_status"
    t.integer "row_order", default: 0, null: false
    t.bigint "ssp_control_statement_id"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["poam_document_id", "risk_status"], name: "index_poam_items_on_poam_document_id_and_risk_status"
    t.index ["poam_document_id", "row_order"], name: "index_poam_items_on_poam_document_id_and_row_order"
    t.index ["poam_document_id"], name: "index_poam_items_on_poam_document_id"
    t.index ["ssp_control_statement_id"], name: "index_poam_items_on_ssp_control_statement_id"
    t.index ["uuid"], name: "index_poam_items_on_uuid", unique: true
  end

  create_table "poam_local_components", force: :cascade do |t|
    t.string "component_type"
    t.datetime "created_at", null: false
    t.text "description"
    t.jsonb "links_data", default: []
    t.bigint "poam_document_id", null: false
    t.jsonb "props_data", default: []
    t.jsonb "protocols_data", default: []
    t.string "purpose"
    t.text "remarks"
    t.jsonb "responsible_roles_data", default: []
    t.text "status_remarks"
    t.string "status_state"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["poam_document_id", "uuid"], name: "index_poam_local_components_on_poam_document_id_and_uuid", unique: true
    t.index ["poam_document_id"], name: "index_poam_local_components_on_poam_document_id"
  end

  create_table "poam_milestones", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.jsonb "dependencies_data", default: []
    t.text "description"
    t.date "due_date"
    t.jsonb "links_data", default: []
    t.string "milestone_type", default: "milestone"
    t.bigint "poam_remediation_id", null: false
    t.integer "position", default: 0
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "responsible_roles_data", default: []
    t.jsonb "subjects_data", default: []
    t.jsonb "timing_data", default: {}
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["poam_remediation_id", "uuid"], name: "index_poam_milestones_on_poam_remediation_id_and_uuid"
    t.index ["poam_remediation_id"], name: "index_poam_milestones_on_poam_remediation_id"
  end

  create_table "poam_observations", force: :cascade do |t|
    t.datetime "collected"
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "expires"
    t.jsonb "links_data", default: []
    t.jsonb "methods_data", default: []
    t.jsonb "origins_data", default: []
    t.bigint "poam_document_id", null: false
    t.jsonb "props_data", default: []
    t.jsonb "relevant_evidence_data", default: []
    t.text "remarks"
    t.jsonb "subjects_data", default: []
    t.string "title"
    t.jsonb "types_data", default: []
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["poam_document_id", "uuid"], name: "index_poam_observations_on_poam_document_id_and_uuid", unique: true
    t.index ["poam_document_id"], name: "index_poam_observations_on_poam_document_id"
  end

  create_table "poam_remediations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "lifecycle"
    t.jsonb "links_data", default: []
    t.jsonb "origins_data", default: []
    t.bigint "poam_risk_id", null: false
    t.integer "position", default: 0
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "required_assets_data", default: []
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["poam_risk_id", "uuid"], name: "index_poam_remediations_on_poam_risk_id_and_uuid"
    t.index ["poam_risk_id"], name: "index_poam_remediations_on_poam_risk_id"
  end

  create_table "poam_risk_observations", force: :cascade do |t|
    t.bigint "poam_observation_id", null: false
    t.bigint "poam_risk_id", null: false
    t.index ["poam_observation_id"], name: "index_poam_risk_observations_on_poam_observation_id"
    t.index ["poam_risk_id", "poam_observation_id"], name: "idx_poam_risk_obs_unique", unique: true
    t.index ["poam_risk_id"], name: "index_poam_risk_observations_on_poam_risk_id"
  end

  create_table "poam_risks", force: :cascade do |t|
    t.boolean "blocks_ato"
    t.jsonb "characterizations_data", default: []
    t.date "condition_expires"
    t.datetime "created_at", null: false
    t.datetime "deadline"
    t.text "description"
    t.string "impact"
    t.string "likelihood"
    t.jsonb "links_data", default: []
    t.jsonb "mitigating_factors_data", default: []
    t.jsonb "origins_data", default: []
    t.bigint "poam_document_id", null: false
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.string "reopen_trigger"
    t.jsonb "risk_log_data", default: {}
    t.text "statement"
    t.string "status"
    t.jsonb "threat_ids_data", default: []
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["poam_document_id", "status"], name: "index_poam_risks_on_poam_document_id_and_status"
    t.index ["poam_document_id", "uuid"], name: "index_poam_risks_on_poam_document_id_and_uuid", unique: true
    t.index ["poam_document_id"], name: "index_poam_risks_on_poam_document_id"
  end

  create_table "profile_control_fields", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "editable", default: false
    t.string "field_name", null: false
    t.text "field_value"
    t.bigint "profile_control_id", null: false
    t.datetime "updated_at", null: false
    t.index ["profile_control_id", "field_name"], name: "idx_profile_fields_on_ctrl_name"
    t.index ["profile_control_id"], name: "index_profile_control_fields_on_profile_control_id"
  end

  create_table "profile_controls", force: :cascade do |t|
    t.string "control_family"
    t.string "control_id"
    t.datetime "created_at", null: false
    t.string "priority"
    t.bigint "profile_document_id", null: false
    t.integer "row_order", default: 0, null: false
    t.bigint "source_catalog_id"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.jsonb "alters", default: [], null: false
    t.index ["profile_document_id", "control_family"], name: "idx_profile_controls_on_doc_family"
    t.index ["profile_document_id", "control_id"], name: "idx_profile_controls_on_doc_ctrl", unique: true
    t.index ["profile_document_id", "row_order"], name: "idx_profile_controls_on_doc_row"
    t.index ["profile_document_id"], name: "index_profile_controls_on_profile_document_id"
    t.index ["source_catalog_id"], name: "index_profile_controls_on_source_catalog_id"
    t.index ["uuid"], name: "index_profile_controls_on_uuid", unique: true
  end

  create_table "profile_documents", force: :cascade do |t|
    t.string "approval_status", default: "draft", null: false
    t.datetime "approved_at"
    t.bigint "approved_by_user_id"
    t.string "baseline_level"
    t.bigint "control_catalog_id"
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.text "description"
    t.text "error_message"
    t.string "file_type"
    t.string "framework"
    t.jsonb "import_metadata", default: {}
    t.string "lifecycle_status", default: "in_progress"
    t.jsonb "metadata_extra", default: {}, null: false
    t.string "name", null: false
    t.string "original_filename"
    t.string "oscal_version"
    t.string "profile_version"
    t.string "published"
    t.text "rejection_reason"
    t.jsonb "resolved_catalog_json", default: {}
    t.string "slug"
    t.bigint "source_profile_id"
    t.string "status", default: "pending"
    t.datetime "submitted_at"
    t.bigint "submitted_by_user_id"
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_user_id"
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["approval_status"], name: "index_profile_documents_on_approval_status"
    t.index ["approved_by_user_id"], name: "index_profile_documents_on_approved_by_user_id"
    t.index ["baseline_level"], name: "index_profile_documents_on_baseline_level"
    t.index ["created_at"], name: "index_profile_documents_on_created_at"
    t.index ["deleted_at"], name: "index_profile_documents_on_deleted_at"
    t.index ["framework"], name: "index_profile_documents_on_framework"
    t.index ["lifecycle_status"], name: "index_profile_documents_on_lifecycle_status"
    t.index ["slug"], name: "index_profile_documents_on_slug", unique: true
    t.index ["source_profile_id"], name: "index_profile_documents_on_source_profile_id"
    t.index ["status"], name: "index_profile_documents_on_status"
    t.index ["submitted_by_user_id"], name: "index_profile_documents_on_submitted_by_user_id"
    t.index ["uploaded_by_user_id"], name: "index_profile_documents_on_uploaded_by_user_id"
    t.index ["uuid"], name: "index_profile_documents_on_uuid", unique: true
  end

  create_table "received_documents", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.bigint "exchange_connection_id"
    t.bigint "exchange_document_source_id"
    t.string "source", null: false
    t.string "stream_key", null: false
    t.string "format", null: false
    t.string "document_type"
    t.string "fedramp_id"
    t.string "sha256", null: false
    t.bigint "byte_size", default: 0, null: false
    t.string "filename"
    t.string "content_type"
    t.string "state", default: "pending_review", null: false
    t.boolean "valid_document", default: false, null: false
    t.jsonb "validation", default: {}, null: false
    t.jsonb "delta", default: {}, null: false
    t.integer "regression_count", default: 0, null: false
    t.integer "improvement_count", default: 0, null: false
    t.integer "neutral_count", default: 0, null: false
    t.boolean "auto_accepted", default: false, null: false
    t.datetime "received_at", null: false
    t.bigint "received_by_id"
    t.string "review_action"
    t.text "review_note"
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_id"
    t.bigint "scan_run_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "push_confirmed"
    t.jsonb "review_questions", default: [], null: false
    t.bigint "compared_with_id"
    t.index ["authorization_boundary_id"], name: "index_received_documents_on_authorization_boundary_id"
    t.index ["compared_with_id"], name: "index_received_documents_on_compared_with_id"
    t.index ["exchange_connection_id"], name: "index_received_documents_on_exchange_connection_id"
    t.index ["exchange_document_source_id"], name: "index_received_documents_on_exchange_document_source_id"
    t.index ["received_by_id"], name: "index_received_documents_on_received_by_id"
    t.index ["reviewed_by_id"], name: "index_received_documents_on_reviewed_by_id"
    t.index ["scan_run_id"], name: "index_received_documents_on_scan_run_id"
    t.index ["stream_key", "sha256"], name: "index_received_documents_on_stream_key_and_sha256", unique: true
    t.index ["stream_key", "state"], name: "index_received_documents_on_stream_key_and_state"
  end

  create_table "remediation_timelines", force: :cascade do |t|
    t.string "baseline_level", null: false
    t.datetime "created_at", null: false
    t.string "criticality", null: false
    t.integer "days", null: false
    t.datetime "updated_at", null: false
    t.string "updated_by"
    t.index ["baseline_level", "criticality"], name: "index_remediation_timelines_on_baseline_level_and_criticality", unique: true
  end

  create_table "risk_assessments", force: :cascade do |t|
    t.string "adjusted_severity", null: false
    t.datetime "assessed_at", null: false
    t.string "assessed_by", null: false
    t.bigint "authorization_boundary_id", null: false
    t.datetime "created_at", null: false
    t.bigint "evidence_id"
    t.datetime "expiration"
    t.string "methodology"
    t.string "original_severity", null: false
    t.text "rationale", null: false
    t.string "slug"
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id"], name: "index_risk_assessments_on_authorization_boundary_id"
    t.index ["evidence_id"], name: "index_risk_assessments_on_evidence_id"
    t.index ["slug"], name: "index_risk_assessments_on_slug", unique: true
    t.index ["uuid"], name: "index_risk_assessments_on_uuid", unique: true
  end

  create_table "roles", force: :cascade do |t|
    t.jsonb "admin_overrides", default: {}, null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.string "display_name", null: false
    t.string "name", null: false
    t.jsonb "permissions", default: {}, null: false
    t.string "scope", default: "instance", null: false
    t.integer "sort_order", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_roles_on_name", unique: true
  end

  create_table "sap_control_fields", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "editable", default: false
    t.string "field_name", null: false
    t.text "field_value"
    t.bigint "sap_control_id", null: false
    t.datetime "updated_at", null: false
    t.index ["sap_control_id", "field_name"], name: "idx_sap_fields_on_ctrl_name"
    t.index ["sap_control_id"], name: "index_sap_control_fields_on_sap_control_id"
  end

  create_table "sap_control_objectives", force: :cascade do |t|
    t.datetime "assessed_at"
    t.string "assessor_name"
    t.text "assessor_notes"
    t.datetime "created_at", null: false
    t.string "label"
    t.string "objective_id", null: false
    t.string "parent_objective_id"
    t.text "prose"
    t.integer "row_order", default: 0, null: false
    t.bigint "sap_control_id", null: false
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["sap_control_id", "objective_id"], name: "idx_sap_obj_on_ctrl_oid", unique: true
    t.index ["sap_control_id", "status"], name: "idx_sap_obj_on_ctrl_status"
    t.index ["sap_control_id"], name: "index_sap_control_objectives_on_sap_control_id"
    t.index ["uuid"], name: "index_sap_control_objectives_on_uuid", unique: true
  end

  create_table "sap_controls", force: :cascade do |t|
    t.string "assessment_method"
    t.string "assessment_status", default: "planned"
    t.string "assessor_name"
    t.string "control_family"
    t.string "control_id"
    t.datetime "created_at", null: false
    t.text "objective"
    t.integer "row_order", default: 0, null: false
    t.bigint "sap_document_id", null: false
    t.text "test_case"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["sap_document_id", "assessment_method"], name: "idx_sap_controls_on_doc_method"
    t.index ["sap_document_id", "control_family"], name: "idx_sap_controls_on_doc_family"
    t.index ["sap_document_id", "row_order"], name: "idx_sap_controls_on_doc_row"
    t.index ["sap_document_id"], name: "index_sap_controls_on_sap_document_id"
    t.index ["uuid"], name: "index_sap_controls_on_uuid", unique: true
  end

  create_table "sap_documents", force: :cascade do |t|
    t.date "assessment_end"
    t.jsonb "assessment_scope", default: {}
    t.date "assessment_start"
    t.string "assessment_type", default: "initial"
    t.jsonb "assessors", default: []
    t.bigint "authorization_boundary_id"
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.text "description"
    t.text "error_message"
    t.string "file_type"
    t.jsonb "import_metadata", default: {}
    t.string "lifecycle_status", default: "in_progress"
    t.jsonb "metadata_extra", default: {}, null: false
    t.string "name", null: false
    t.string "original_filename"
    t.string "oscal_version"
    t.bigint "profile_document_id"
    t.string "published"
    t.string "sap_version"
    t.string "slug"
    t.bigint "ssp_document_id"
    t.string "status", default: "pending"
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_user_id"
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id"], name: "index_sap_documents_on_authorization_boundary_id"
    t.index ["created_at"], name: "index_sap_documents_on_created_at"
    t.index ["deleted_at"], name: "index_sap_documents_on_deleted_at"
    t.index ["lifecycle_status"], name: "index_sap_documents_on_lifecycle_status"
    t.index ["profile_document_id"], name: "index_sap_documents_on_profile_document_id"
    t.index ["slug"], name: "index_sap_documents_on_slug", unique: true
    t.index ["ssp_document_id"], name: "index_sap_documents_on_ssp_document_id"
    t.index ["status"], name: "index_sap_documents_on_status"
    t.index ["uploaded_by_user_id"], name: "index_sap_documents_on_uploaded_by_user_id"
    t.index ["uuid"], name: "index_sap_documents_on_uuid", unique: true
  end

  create_table "sar_control_fields", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "editable"
    t.string "field_name"
    t.text "field_value"
    t.bigint "sar_control_id", null: false
    t.datetime "updated_at", null: false
    t.index ["sar_control_id", "field_name"], name: "index_tpr_control_fields_on_control_id_and_field_name"
    t.index ["sar_control_id"], name: "index_sar_control_fields_on_sar_control_id"
  end

  create_table "sar_control_objectives", force: :cascade do |t|
    t.datetime "assessed_at"
    t.string "assessor_name"
    t.text "assessor_notes"
    t.datetime "created_at", null: false
    t.string "label"
    t.string "objective_id", null: false
    t.string "parent_objective_id"
    t.text "prose"
    t.integer "row_order", default: 0, null: false
    t.bigint "sar_control_id", null: false
    t.string "status", default: "pending", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["sar_control_id", "objective_id"], name: "idx_sar_obj_on_ctrl_oid", unique: true
    t.index ["sar_control_id", "status"], name: "idx_sar_obj_on_ctrl_status"
    t.index ["sar_control_id"], name: "index_sar_control_objectives_on_sar_control_id"
    t.index ["uuid"], name: "index_sar_control_objectives_on_uuid", unique: true
  end

  create_table "sar_controls", force: :cascade do |t|
    t.string "cached_result"
    t.string "control_family"
    t.string "control_id"
    t.datetime "created_at", null: false
    t.integer "row_order", default: 0, null: false
    t.bigint "sar_document_id", null: false
    t.string "section"
    t.string "subject_asset"
    t.string "subject_environment"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["sar_document_id", "cached_result"], name: "index_sar_controls_on_sar_document_id_and_cached_result"
    t.index ["sar_document_id", "control_family"], name: "index_sar_controls_on_sar_document_id_and_control_family"
    t.index ["sar_document_id", "row_order"], name: "index_sar_controls_on_sar_document_id_and_row_order"
    t.index ["sar_document_id"], name: "index_sar_controls_on_sar_document_id"
    t.index ["section"], name: "index_sar_controls_on_section"
    t.index ["uuid"], name: "index_sar_controls_on_uuid", unique: true
  end

  create_table "sar_documents", force: :cascade do |t|
    t.datetime "assessment_end"
    t.jsonb "assessment_log_data", default: []
    t.datetime "assessment_start"
    t.bigint "authorization_boundary_id"
    t.datetime "created_at", null: false
    t.string "creation_method"
    t.datetime "deleted_at"
    t.text "description"
    t.text "error_message"
    t.jsonb "excel_metadata", default: {}
    t.string "file_type"
    t.string "import_ap_href"
    t.jsonb "import_metadata", default: {}
    t.string "lifecycle_status", default: "in_progress"
    t.jsonb "local_definitions_extra", default: {}
    t.jsonb "metadata_extra", default: {}
    t.string "name"
    t.string "original_filename"
    t.string "oscal_version"
    t.bigint "profile_document_id"
    t.string "published"
    t.jsonb "reviewed_controls_data", default: {}
    t.bigint "sap_document_id"
    t.string "sar_version"
    t.string "slug"
    t.bigint "ssp_document_id"
    t.string "status", default: "pending"
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_user_id"
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id"], name: "index_sar_documents_on_authorization_boundary_id"
    t.index ["created_at"], name: "index_sar_documents_on_created_at"
    t.index ["deleted_at"], name: "index_sar_documents_on_deleted_at"
    t.index ["lifecycle_status"], name: "index_sar_documents_on_lifecycle_status"
    t.index ["profile_document_id"], name: "index_sar_documents_on_profile_document_id"
    t.index ["sap_document_id"], name: "index_sar_documents_on_sap_document_id"
    t.index ["slug"], name: "index_sar_documents_on_slug", unique: true
    t.index ["ssp_document_id"], name: "index_sar_documents_on_ssp_document_id"
    t.index ["status"], name: "index_sar_documents_on_status"
    t.index ["uploaded_by_user_id"], name: "index_sar_documents_on_uploaded_by_user_id"
    t.index ["uuid"], name: "index_sar_documents_on_uuid", unique: true
  end

  create_table "sar_finding_observations", force: :cascade do |t|
    t.bigint "sar_finding_id", null: false
    t.bigint "sar_observation_id", null: false
    t.index ["sar_finding_id", "sar_observation_id"], name: "idx_sar_finding_obs_unique", unique: true
    t.index ["sar_finding_id"], name: "index_sar_finding_observations_on_sar_finding_id"
    t.index ["sar_observation_id"], name: "index_sar_finding_observations_on_sar_observation_id"
  end

  create_table "sar_finding_risks", force: :cascade do |t|
    t.bigint "sar_finding_id", null: false
    t.bigint "sar_risk_id", null: false
    t.index ["sar_finding_id", "sar_risk_id"], name: "idx_sar_finding_risk_unique", unique: true
    t.index ["sar_finding_id"], name: "index_sar_finding_risks_on_sar_finding_id"
    t.index ["sar_risk_id"], name: "index_sar_finding_risks_on_sar_risk_id"
  end

  create_table "sar_findings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "implementation_statement_uuid"
    t.jsonb "links_data", default: []
    t.jsonb "origins_data", default: []
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.bigint "sar_control_objective_id"
    t.bigint "sar_result_id", null: false
    t.bigint "ssp_control_statement_id"
    t.jsonb "target_data", default: {}
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["sar_control_objective_id"], name: "index_sar_findings_on_sar_control_objective_id"
    t.index ["sar_result_id", "uuid"], name: "idx_sar_findings_result_uuid", unique: true
    t.index ["sar_result_id"], name: "index_sar_findings_on_sar_result_id"
    t.index ["ssp_control_statement_id"], name: "index_sar_findings_on_ssp_control_statement_id"
  end

  create_table "sar_local_components", force: :cascade do |t|
    t.string "component_type"
    t.datetime "created_at", null: false
    t.text "description"
    t.jsonb "links_data", default: []
    t.jsonb "props_data", default: []
    t.jsonb "protocols_data", default: []
    t.string "purpose"
    t.text "remarks"
    t.jsonb "responsible_roles_data", default: []
    t.bigint "sar_document_id", null: false
    t.text "status_remarks"
    t.string "status_state"
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["sar_document_id", "uuid"], name: "idx_sar_local_comp_doc_uuid", unique: true
    t.index ["sar_document_id"], name: "index_sar_local_components_on_sar_document_id"
  end

  create_table "sar_observations", force: :cascade do |t|
    t.datetime "collected"
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "expires"
    t.jsonb "links_data", default: []
    t.jsonb "methods_data", default: []
    t.jsonb "origins_data", default: []
    t.jsonb "props_data", default: []
    t.jsonb "relevant_evidence_data", default: []
    t.text "remarks"
    t.bigint "sar_result_id", null: false
    t.jsonb "subjects_data", default: []
    t.string "title"
    t.jsonb "types_data", default: []
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["sar_result_id", "uuid"], name: "idx_sar_obs_result_uuid", unique: true
    t.index ["sar_result_id"], name: "index_sar_observations_on_sar_result_id"
  end

  create_table "sar_results", force: :cascade do |t|
    t.jsonb "assessment_log_data", default: []
    t.jsonb "attestations_data", default: []
    t.datetime "created_at", null: false
    t.text "description"
    t.datetime "end_time"
    t.jsonb "links_data", default: []
    t.integer "position", default: 0
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "reviewed_controls_data", default: {}
    t.bigint "sar_document_id", null: false
    t.datetime "start_time", null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["sar_document_id", "uuid"], name: "idx_sar_results_doc_uuid", unique: true
    t.index ["sar_document_id"], name: "index_sar_results_on_sar_document_id"
  end

  create_table "sar_risk_observations", force: :cascade do |t|
    t.bigint "sar_observation_id", null: false
    t.bigint "sar_risk_id", null: false
    t.index ["sar_observation_id"], name: "index_sar_risk_observations_on_sar_observation_id"
    t.index ["sar_risk_id", "sar_observation_id"], name: "idx_sar_risk_obs_unique", unique: true
    t.index ["sar_risk_id"], name: "index_sar_risk_observations_on_sar_risk_id"
  end

  create_table "sar_risks", force: :cascade do |t|
    t.boolean "blocks_ato"
    t.jsonb "characterizations_data", default: []
    t.datetime "created_at", null: false
    t.datetime "deadline"
    t.text "description"
    t.string "impact"
    t.string "likelihood"
    t.jsonb "links_data", default: []
    t.jsonb "mitigating_factors_data", default: []
    t.jsonb "origins_data", default: []
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "remediations_data", default: []
    t.jsonb "risk_log_data", default: {}
    t.bigint "sar_result_id", null: false
    t.text "statement"
    t.string "status"
    t.jsonb "threat_ids_data", default: []
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["sar_result_id", "status"], name: "idx_sar_risks_result_status"
    t.index ["sar_result_id", "uuid"], name: "idx_sar_risks_result_uuid", unique: true
    t.index ["sar_result_id"], name: "index_sar_risks_on_sar_result_id"
  end

  create_table "scan_runs", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.bigint "cdef_document_id"
    t.datetime "created_at", null: false
    t.string "created_by"
    t.integer "failed_count", default: 0, null: false
    t.integer "finding_count", default: 0, null: false
    t.datetime "ingested_at", null: false
    t.integer "passed_count", default: 0, null: false
    t.string "raw_hdf_digest"
    t.string "scanner", null: false
    t.string "scanner_scope", default: "target", null: false
    t.string "scanner_version"
    t.integer "skipped_count", default: 0, null: false
    t.string "source_filename"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id"], name: "index_scan_runs_on_authorization_boundary_id"
    t.index ["cdef_document_id"], name: "index_scan_runs_on_cdef_document_id"
    t.index ["raw_hdf_digest"], name: "index_scan_runs_on_raw_hdf_digest"
    t.index ["uuid"], name: "index_scan_runs_on_uuid", unique: true
  end

  create_table "scanner_findings", force: :cascade do |t|
    t.bigint "authorization_boundary_id", null: false
    t.bigint "cdef_document_id"
    t.string "component_ref"
    t.string "control_id", null: false
    t.datetime "created_at", null: false
    t.boolean "current", default: true, null: false
    t.text "description"
    t.string "lifecycle_status", default: "new", null: false
    t.jsonb "raw_hdf", default: {}, null: false
    t.bigint "scan_run_id", null: false
    t.string "scanner"
    t.string "severity"
    t.string "source_location"
    t.string "status", null: false
    t.text "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id", "control_id"], name: "index_scanner_findings_current_boundary_control", unique: true, where: "current"
    t.index ["authorization_boundary_id", "current"], name: "idx_on_authorization_boundary_id_current_807d25a470"
    t.index ["authorization_boundary_id", "status"], name: "index_scanner_findings_on_authorization_boundary_id_and_status"
    t.index ["authorization_boundary_id"], name: "index_scanner_findings_on_authorization_boundary_id"
    t.index ["cdef_document_id"], name: "index_scanner_findings_on_cdef_document_id"
    t.index ["scan_run_id"], name: "index_scanner_findings_on_scan_run_id"
    t.index ["uuid"], name: "index_scanner_findings_on_uuid", unique: true
  end

  create_table "seed_sections", force: :cascade do |t|
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.text "error_message"
    t.string "name", null: false
    t.integer "records_created", default: 0
    t.string "status", default: "pending"
    t.datetime "updated_at", null: false
    t.string "version", default: "1.0.0"
    t.index ["name"], name: "index_seed_sections_on_name", unique: true
  end

  create_table "ssp_by_components", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.jsonb "export_data", default: {}
    t.string "implementation_status"
    t.jsonb "inherited_data", default: []
    t.jsonb "links_data", default: []
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "responsible_roles_data", default: []
    t.jsonb "satisfied_data", default: []
    t.jsonb "set_parameters_data", default: []
    t.bigint "ssp_component_id", null: false
    t.bigint "ssp_control_id", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["ssp_component_id"], name: "index_ssp_by_components_on_ssp_component_id"
    t.index ["ssp_control_id", "ssp_component_id"], name: "idx_ssp_by_comp_ctrl_comp", unique: true
    t.index ["ssp_control_id"], name: "index_ssp_by_components_on_ssp_control_id"
  end

  create_table "ssp_components", force: :cascade do |t|
    t.bigint "cdef_document_id"
    t.string "component_type", null: false
    t.datetime "created_at", null: false
    t.text "description", null: false
    t.jsonb "links_data", default: []
    t.jsonb "props_data", default: []
    t.jsonb "protocols_data", default: []
    t.string "purpose"
    t.text "remarks"
    t.jsonb "responsible_roles_data", default: []
    t.bigint "ssp_document_id", null: false
    t.text "status_remarks"
    t.string "status_state", default: "operational"
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.bigint "validates_component_id"
    t.string "validation_details_href"
    t.string "validation_reference"
    t.string "validation_type"
    t.index ["cdef_document_id"], name: "index_ssp_components_on_cdef_document_id"
    t.index ["ssp_document_id", "component_type"], name: "idx_ssp_components_doc_type"
    t.index ["ssp_document_id", "uuid"], name: "idx_ssp_components_doc_uuid", unique: true
    t.index ["ssp_document_id"], name: "index_ssp_components_on_ssp_document_id"
    t.index ["validates_component_id"], name: "index_ssp_components_on_validates_component_id"
  end

  create_table "ssp_control_fields", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "editable"
    t.string "field_name"
    t.text "field_value"
    t.bigint "ssp_control_id", null: false
    t.datetime "updated_at", null: false
    t.index ["ssp_control_id"], name: "index_ssp_control_fields_on_ssp_control_id"
  end

  create_table "ssp_control_statement_inheritances", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "overridden", default: false, null: false
    t.text "overridden_prose"
    t.bigint "source_id", null: false
    t.string "source_type", null: false
    t.string "source_uuid", null: false
    t.bigint "ssp_control_statement_id", null: false
    t.datetime "updated_at", null: false
    t.datetime "reviewed_at"
    t.bigint "reviewed_by_user_id"
    t.index ["reviewed_by_user_id"], name: "idx_inh_on_reviewed_by"
    t.index ["source_type", "source_id"], name: "idx_inh_on_source"
    t.index ["source_uuid"], name: "idx_inh_on_source_uuid"
    t.index ["ssp_control_statement_id", "source_type", "source_id"], name: "idx_inh_unique_target_source", unique: true
    t.index ["ssp_control_statement_id"], name: "idx_inh_on_target_stmt"
  end

  create_table "ssp_control_statements", force: :cascade do |t|
    t.jsonb "control_origination", default: [], null: false
    t.datetime "created_at", null: false
    t.date "expected_completion"
    t.text "implementation_prose"
    t.string "implementation_status"
    t.string "label"
    t.string "parent_statement_id"
    t.text "remarks"
    t.jsonb "responsible_roles_data", default: []
    t.integer "row_order", default: 0, null: false
    t.jsonb "set_parameters_data", default: []
    t.bigint "ssp_control_id", null: false
    t.string "statement_id", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["ssp_control_id", "statement_id"], name: "idx_ssp_stmt_on_ctrl_sid", unique: true
    t.index ["ssp_control_id"], name: "index_ssp_control_statements_on_ssp_control_id"
    t.index ["uuid"], name: "idx_ssp_stmt_on_uuid", unique: true
  end

  create_table "ssp_controls", force: :cascade do |t|
    t.string "control_id"
    t.datetime "created_at", null: false
    t.bigint "parent_id"
    t.integer "row_order", default: 0, null: false
    t.bigint "ssp_document_id", null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.boolean "kept_outside_baseline", default: false, null: false
    t.index ["parent_id"], name: "index_ssp_controls_on_parent_id"
    t.index ["ssp_document_id", "row_order"], name: "index_ssp_controls_on_ssp_document_id_and_row_order"
    t.index ["ssp_document_id"], name: "index_ssp_controls_on_ssp_document_id"
    t.index ["uuid"], name: "index_ssp_controls_on_uuid", unique: true
  end

  create_table "ssp_document_cdef_documents", force: :cascade do |t|
    t.bigint "cdef_document_id", null: false
    t.bigint "ssp_document_id", null: false
    t.index ["cdef_document_id"], name: "index_ssp_document_cdef_documents_on_cdef_document_id"
    t.index ["ssp_document_id", "cdef_document_id"], name: "idx_ssp_cdef_unique", unique: true
    t.index ["ssp_document_id"], name: "index_ssp_document_cdef_documents_on_ssp_document_id"
  end

  create_table "ssp_documents", force: :cascade do |t|
    t.text "authorization_boundary_description"
    t.bigint "authorization_boundary_id"
    t.datetime "created_at", null: false
    t.string "creation_method"
    t.text "data_flow_description"
    t.date "date_authorized"
    t.datetime "deleted_at"
    t.text "description"
    t.text "error_message"
    t.string "file_type"
    t.jsonb "import_metadata", default: {}
    t.string "import_profile_href"
    t.string "lifecycle_status", default: "in_progress"
    t.jsonb "metadata_extra", default: {}
    t.string "name"
    t.text "network_architecture_description"
    t.string "original_filename"
    t.string "oscal_version"
    t.bigint "profile_document_id"
    t.string "published"
    t.string "security_objective_availability"
    t.string "security_objective_confidentiality"
    t.string "security_objective_integrity"
    t.string "security_sensitivity_level"
    t.string "slug"
    t.string "ssp_version"
    t.string "status", default: "pending"
    t.string "system_id"
    t.string "system_name_short"
    t.string "system_status", default: "operational"
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_user_id"
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.index ["authorization_boundary_id"], name: "index_ssp_documents_on_authorization_boundary_id"
    t.index ["deleted_at"], name: "index_ssp_documents_on_deleted_at"
    t.index ["lifecycle_status"], name: "index_ssp_documents_on_lifecycle_status"
    t.index ["profile_document_id"], name: "index_ssp_documents_on_profile_document_id"
    t.index ["slug"], name: "index_ssp_documents_on_slug", unique: true
    t.index ["uploaded_by_user_id"], name: "index_ssp_documents_on_uploaded_by_user_id"
    t.index ["uuid"], name: "index_ssp_documents_on_uuid", unique: true
  end

  create_table "ssp_information_types", force: :cascade do |t|
    t.bigint "authorization_boundary_id"
    t.text "availability_impact_adjustment"
    t.string "availability_impact_base"
    t.string "availability_impact_selected"
    t.jsonb "categorizations_data", default: []
    t.text "confidentiality_impact_adjustment"
    t.string "confidentiality_impact_base"
    t.string "confidentiality_impact_selected"
    t.datetime "created_at", null: false
    t.text "description", null: false
    t.text "integrity_impact_adjustment"
    t.string "integrity_impact_base"
    t.string "integrity_impact_selected"
    t.jsonb "links_data", default: []
    t.jsonb "props_data", default: []
    t.bigint "ssp_document_id", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["authorization_boundary_id"], name: "index_ssp_information_types_on_authorization_boundary_id"
    t.index ["ssp_document_id", "uuid"], name: "idx_ssp_info_types_doc_uuid", unique: true
    t.index ["ssp_document_id"], name: "index_ssp_information_types_on_ssp_document_id"
  end

  create_table "ssp_inventory_items", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description", null: false
    t.jsonb "implemented_components_data", default: []
    t.jsonb "links_data", default: []
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "responsible_parties_data", default: []
    t.bigint "ssp_document_id", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["ssp_document_id", "uuid"], name: "idx_ssp_inv_items_doc_uuid", unique: true
    t.index ["ssp_document_id"], name: "index_ssp_inventory_items_on_ssp_document_id"
  end

  create_table "ssp_leveraged_authorizations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.date "date_authorized", null: false
    t.jsonb "links_data", default: []
    t.string "party_uuid", null: false
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.bigint "ssp_document_id", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["ssp_document_id", "uuid"], name: "idx_ssp_lev_auths_doc_uuid", unique: true
    t.index ["ssp_document_id"], name: "index_ssp_leveraged_authorizations_on_ssp_document_id"
  end

  create_table "ssp_users", force: :cascade do |t|
    t.jsonb "authorized_privileges_data", default: []
    t.datetime "created_at", null: false
    t.text "description"
    t.jsonb "links_data", default: []
    t.jsonb "props_data", default: []
    t.text "remarks"
    t.jsonb "role_ids_data", default: []
    t.string "short_name"
    t.bigint "ssp_document_id", null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.string "uuid", null: false
    t.index ["ssp_document_id", "uuid"], name: "idx_ssp_users_doc_uuid", unique: true
    t.index ["ssp_document_id"], name: "index_ssp_users_on_ssp_document_id"
  end

  create_table "user_roles", force: :cascade do |t|
    t.bigint "authorization_boundary_id"
    t.datetime "created_at", null: false
    t.bigint "role_id", null: false
    t.string "source", default: "manual", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["authorization_boundary_id"], name: "index_user_roles_on_authorization_boundary_id"
    t.index ["role_id"], name: "index_user_roles_on_role_id"
    t.index ["source"], name: "index_user_roles_on_source"
    t.index ["user_id", "role_id", "authorization_boundary_id"], name: "idx_user_roles_unique", unique: true
    t.index ["user_id"], name: "index_user_roles_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.boolean "admin", default: false, null: false
    t.string "avatar_url"
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.datetime "disabled_at"
    t.string "disabled_reason"
    t.string "display_name"
    t.string "email", null: false
    t.string "first_name"
    t.string "inactive_reason"
    t.string "last_name"
    t.datetime "last_sign_in_at"
    t.string "last_sign_in_ip"
    t.boolean "must_reset_password", default: false, null: false
    t.bigint "owner_id"
    t.datetime "password_changed_at"
    t.string "password_digest"
    t.string "password_reset_digest"
    t.datetime "password_reset_expires_at"
    t.boolean "service_account", default: false, null: false
    t.integer "sign_in_count", default: 0, null: false
    t.string "status", default: "active", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "webauthn_id"
    t.index "lower((email)::text)", name: "index_users_on_lower_email_human", unique: true, where: "(service_account = false)"
    t.index ["deleted_at"], name: "index_users_on_deleted_at"
    t.index ["owner_id"], name: "index_users_on_owner_id"
    t.index ["password_reset_digest"], name: "index_users_on_password_reset_digest", unique: true, where: "(password_reset_digest IS NOT NULL)"
    t.index ["service_account"], name: "index_users_on_service_account"
    t.index ["status"], name: "index_users_on_status"
    t.index ["uuid"], name: "index_users_on_uuid", unique: true
    t.index ["webauthn_id"], name: "index_users_on_webauthn_id", unique: true
  end

  create_table "webauthn_credentials", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "external_id", null: false
    t.datetime "last_used_at"
    t.string "nickname"
    t.string "public_key", null: false
    t.bigint "sign_count", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["external_id"], name: "index_webauthn_credentials_on_external_id", unique: true
    t.index ["user_id"], name: "index_webauthn_credentials_on_user_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "api_tokens", "users"
  add_foreign_key "api_tokens", "users", column: "created_by_id"
  add_foreign_key "artifact_versions", "evidences", on_delete: :cascade
  add_foreign_key "attestations", "evidences", on_delete: :cascade
  add_foreign_key "attestations", "users", column: "attester_user_id", on_delete: :nullify
  add_foreign_key "audit_events", "users", on_delete: :nullify
  add_foreign_key "authorization_boundaries", "organizations", on_delete: :nullify
  add_foreign_key "authorization_boundaries", "profile_documents", on_delete: :nullify
  add_foreign_key "authorization_boundary_memberships", "authorization_boundaries", on_delete: :cascade
  add_foreign_key "authorization_boundary_memberships", "users", on_delete: :nullify
  add_foreign_key "back_matter_resource_changes", "back_matter_resources"
  add_foreign_key "back_matter_resource_changes", "users", column: "changed_by_user_id"
  add_foreign_key "back_matter_resources", "authorization_boundaries", column: "promoted_from_authorization_boundary_id"
  add_foreign_key "back_matter_resources", "back_matter_resources", column: "superseded_by_id", on_delete: :nullify
  add_foreign_key "back_matter_resources", "evidences", on_delete: :nullify
  add_foreign_key "back_matter_resources", "organizations"
  add_foreign_key "back_matter_resources", "organizations", column: "promoted_from_organization_id"
  add_foreign_key "back_matter_resources", "users", column: "approved_by_user_id"
  add_foreign_key "boundaries", "authorization_boundaries", on_delete: :cascade
  add_foreign_key "boundary_cdef_documents", "boundaries", on_delete: :cascade
  add_foreign_key "boundary_cdef_documents", "cdef_documents", on_delete: :cascade
  add_foreign_key "catalog_control_parts", "catalog_controls", on_delete: :cascade
  add_foreign_key "catalog_controls", "control_families"
  add_foreign_key "cdef_components", "cdef_documents"
  add_foreign_key "cdef_control_fields", "cdef_controls", on_delete: :cascade
  add_foreign_key "cdef_control_statements", "cdef_controls", on_delete: :cascade
  add_foreign_key "cdef_controls", "cdef_documents", on_delete: :cascade
  add_foreign_key "cdef_coverage_results", "cdef_coverage_runs", on_delete: :cascade
  add_foreign_key "cdef_coverage_runs", "authorization_boundaries", on_delete: :nullify
  add_foreign_key "cdef_coverage_runs", "users", column: "created_by_user_id", on_delete: :nullify
  add_foreign_key "cdef_document_profile_documents", "cdef_documents", on_delete: :cascade
  add_foreign_key "cdef_document_profile_documents", "profile_documents", on_delete: :cascade
  add_foreign_key "cdef_documents", "cdef_documents", column: "cloned_from_id"
  add_foreign_key "cdef_documents", "organizations", on_delete: :nullify
  add_foreign_key "cdef_documents", "profile_documents", on_delete: :nullify
  add_foreign_key "cdef_documents", "users", column: "uploaded_by_user_id", on_delete: :nullify
  add_foreign_key "cdef_service_aliases", "cdef_documents", on_delete: :cascade
  add_foreign_key "control_back_matter_links", "back_matter_resources"
  add_foreign_key "control_families", "control_catalogs"
  add_foreign_key "control_mapping_entries", "control_mappings"
  add_foreign_key "control_mappings", "control_catalogs", column: "source_catalog_id"
  add_foreign_key "control_mappings", "control_catalogs", column: "target_catalog_id"
  add_foreign_key "converter_entries", "converters"
  add_foreign_key "dismissed_idp_grants", "users", column: "dismissed_by_id"
  add_foreign_key "evidence_control_links", "evidences", on_delete: :cascade
  add_foreign_key "evidences", "authorization_boundaries", on_delete: :nullify
  add_foreign_key "evidences", "users", column: "collected_by_user_id", on_delete: :nullify
  add_foreign_key "exchange_connections", "authorization_boundaries"
  add_foreign_key "exchange_connections", "users", column: "created_by_id"
  add_foreign_key "exchange_document_sources", "exchange_connections"
  add_foreign_key "exchange_push_receipts", "exchange_connections"
  add_foreign_key "exchange_push_receipts", "exchange_document_sources", on_delete: :nullify
  add_foreign_key "exchange_push_receipts", "received_documents", on_delete: :nullify
  add_foreign_key "fedramp_incidents", "authorization_boundaries"
  add_foreign_key "fedramp_incidents", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "fedramp_incidents", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "fedramp_ongoing_reports", "authorization_boundaries"
  add_foreign_key "fedramp_ongoing_reports", "users", column: "issued_by_id", on_delete: :nullify
  add_foreign_key "fedramp_significant_changes", "authorization_boundaries"
  add_foreign_key "fedramp_significant_changes", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "fedramp_significant_changes", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "fedramp_statements", "authorization_boundaries"
  add_foreign_key "fedramp_statements", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "fedramp_vulnerability_evaluations", "authorization_boundaries"
  add_foreign_key "fedramp_vulnerability_evaluations", "users", column: "evaluated_by_id"
  add_foreign_key "finding_dispositions", "authorization_boundaries"
  add_foreign_key "finding_dispositions", "users", column: "approved_by_user_id"
  add_foreign_key "finding_dispositions", "users", column: "decided_by_user_id"
  add_foreign_key "identities", "users", on_delete: :cascade
  add_foreign_key "ksi_validations", "authorization_boundaries"
  add_foreign_key "ksi_validations", "catalog_controls"
  add_foreign_key "ksi_validations", "evidences"
  add_foreign_key "leveraged_authorization_components", "leveraged_authorizations", on_delete: :cascade
  add_foreign_key "leveraged_authorizations", "authorization_boundaries", column: "leveraged_boundary_id", on_delete: :nullify
  add_foreign_key "leveraged_authorizations", "authorization_boundaries", column: "leveraging_boundary_id", on_delete: :cascade
  add_foreign_key "organization_memberships", "organizations", on_delete: :cascade
  add_foreign_key "organization_memberships", "users", on_delete: :cascade
  add_foreign_key "poam_documents", "authorization_boundaries", on_delete: :nullify
  add_foreign_key "poam_documents", "ssp_documents", on_delete: :nullify
  add_foreign_key "poam_documents", "users", column: "uploaded_by_user_id", on_delete: :nullify
  add_foreign_key "poam_finding_observations", "poam_findings", on_delete: :cascade
  add_foreign_key "poam_finding_observations", "poam_observations", on_delete: :cascade
  add_foreign_key "poam_finding_risks", "poam_findings", on_delete: :cascade
  add_foreign_key "poam_finding_risks", "poam_risks", on_delete: :cascade
  add_foreign_key "poam_findings", "poam_documents", on_delete: :cascade
  add_foreign_key "poam_item_findings", "poam_findings", on_delete: :cascade
  add_foreign_key "poam_item_findings", "poam_items", on_delete: :cascade
  add_foreign_key "poam_item_observations", "poam_items", on_delete: :cascade
  add_foreign_key "poam_item_observations", "poam_observations", on_delete: :cascade
  add_foreign_key "poam_item_risks", "poam_items", on_delete: :cascade
  add_foreign_key "poam_item_risks", "poam_risks", on_delete: :cascade
  add_foreign_key "poam_items", "poam_documents", on_delete: :cascade
  add_foreign_key "poam_items", "ssp_control_statements", on_delete: :nullify
  add_foreign_key "poam_local_components", "poam_documents", on_delete: :cascade
  add_foreign_key "poam_milestones", "poam_remediations", on_delete: :cascade
  add_foreign_key "poam_observations", "poam_documents", on_delete: :cascade
  add_foreign_key "poam_remediations", "poam_risks", on_delete: :cascade
  add_foreign_key "poam_risk_observations", "poam_observations", on_delete: :cascade
  add_foreign_key "poam_risk_observations", "poam_risks", on_delete: :cascade
  add_foreign_key "poam_risks", "poam_documents", on_delete: :cascade
  add_foreign_key "profile_control_fields", "profile_controls", on_delete: :cascade
  add_foreign_key "profile_controls", "control_catalogs", column: "source_catalog_id", on_delete: :nullify
  add_foreign_key "profile_controls", "profile_documents", on_delete: :cascade
  add_foreign_key "profile_documents", "control_catalogs", on_delete: :nullify
  add_foreign_key "profile_documents", "profile_documents", column: "source_profile_id"
  add_foreign_key "profile_documents", "users", column: "uploaded_by_user_id", on_delete: :nullify
  add_foreign_key "received_documents", "authorization_boundaries"
  add_foreign_key "received_documents", "exchange_connections"
  add_foreign_key "received_documents", "exchange_document_sources"
  add_foreign_key "received_documents", "received_documents", column: "compared_with_id", on_delete: :nullify
  add_foreign_key "received_documents", "scan_runs"
  add_foreign_key "received_documents", "users", column: "received_by_id"
  add_foreign_key "received_documents", "users", column: "reviewed_by_id"
  add_foreign_key "risk_assessments", "authorization_boundaries"
  add_foreign_key "risk_assessments", "evidences"
  add_foreign_key "sap_control_fields", "sap_controls", on_delete: :cascade
  add_foreign_key "sap_control_objectives", "sap_controls", on_delete: :cascade
  add_foreign_key "sap_controls", "sap_documents", on_delete: :cascade
  add_foreign_key "sap_documents", "authorization_boundaries", on_delete: :nullify
  add_foreign_key "sap_documents", "profile_documents", on_delete: :nullify
  add_foreign_key "sap_documents", "ssp_documents", on_delete: :nullify
  add_foreign_key "sap_documents", "users", column: "uploaded_by_user_id", on_delete: :nullify
  add_foreign_key "sar_control_fields", "sar_controls", on_delete: :cascade
  add_foreign_key "sar_control_objectives", "sar_controls", on_delete: :cascade
  add_foreign_key "sar_controls", "sar_documents", on_delete: :cascade
  add_foreign_key "sar_documents", "authorization_boundaries", on_delete: :nullify
  add_foreign_key "sar_documents", "profile_documents"
  add_foreign_key "sar_documents", "sap_documents", on_delete: :nullify
  add_foreign_key "sar_documents", "ssp_documents"
  add_foreign_key "sar_documents", "users", column: "uploaded_by_user_id", on_delete: :nullify
  add_foreign_key "sar_finding_observations", "sar_findings", on_delete: :cascade
  add_foreign_key "sar_finding_observations", "sar_observations", on_delete: :cascade
  add_foreign_key "sar_finding_risks", "sar_findings", on_delete: :cascade
  add_foreign_key "sar_finding_risks", "sar_risks", on_delete: :cascade
  add_foreign_key "sar_findings", "sar_control_objectives", on_delete: :nullify
  add_foreign_key "sar_findings", "sar_results", on_delete: :cascade
  add_foreign_key "sar_findings", "ssp_control_statements", on_delete: :nullify
  add_foreign_key "sar_local_components", "sar_documents", on_delete: :cascade
  add_foreign_key "sar_observations", "sar_results", on_delete: :cascade
  add_foreign_key "sar_results", "sar_documents", on_delete: :cascade
  add_foreign_key "sar_risk_observations", "sar_observations", on_delete: :cascade
  add_foreign_key "sar_risk_observations", "sar_risks", on_delete: :cascade
  add_foreign_key "sar_risks", "sar_results", on_delete: :cascade
  add_foreign_key "scan_runs", "authorization_boundaries"
  add_foreign_key "scan_runs", "cdef_documents", on_delete: :nullify
  add_foreign_key "scanner_findings", "authorization_boundaries"
  add_foreign_key "scanner_findings", "cdef_documents", on_delete: :nullify
  add_foreign_key "scanner_findings", "scan_runs"
  add_foreign_key "ssp_by_components", "ssp_components", on_delete: :cascade
  add_foreign_key "ssp_by_components", "ssp_controls", on_delete: :cascade
  add_foreign_key "ssp_components", "cdef_documents", on_delete: :nullify
  add_foreign_key "ssp_components", "ssp_documents", on_delete: :cascade
  add_foreign_key "ssp_control_fields", "ssp_controls"
  add_foreign_key "ssp_control_statement_inheritances", "ssp_control_statements", on_delete: :cascade
  add_foreign_key "ssp_control_statement_inheritances", "users", column: "reviewed_by_user_id", on_delete: :nullify
  add_foreign_key "ssp_control_statements", "ssp_controls", on_delete: :cascade
  add_foreign_key "ssp_controls", "ssp_controls", column: "parent_id"
  add_foreign_key "ssp_controls", "ssp_documents"
  add_foreign_key "ssp_document_cdef_documents", "cdef_documents", on_delete: :cascade
  add_foreign_key "ssp_document_cdef_documents", "ssp_documents", on_delete: :cascade
  add_foreign_key "ssp_documents", "authorization_boundaries", on_delete: :nullify
  add_foreign_key "ssp_documents", "profile_documents", on_delete: :nullify
  add_foreign_key "ssp_documents", "users", column: "uploaded_by_user_id", on_delete: :nullify
  add_foreign_key "ssp_information_types", "authorization_boundaries"
  add_foreign_key "ssp_information_types", "ssp_documents", on_delete: :cascade
  add_foreign_key "ssp_inventory_items", "ssp_documents", on_delete: :cascade
  add_foreign_key "ssp_leveraged_authorizations", "ssp_documents", on_delete: :cascade
  add_foreign_key "ssp_users", "ssp_documents", on_delete: :cascade
  add_foreign_key "user_roles", "authorization_boundaries", on_delete: :cascade
  add_foreign_key "user_roles", "roles", on_delete: :cascade
  add_foreign_key "user_roles", "users", on_delete: :cascade
  add_foreign_key "users", "users", column: "owner_id"
  add_foreign_key "webauthn_credentials", "users", on_delete: :cascade
end
