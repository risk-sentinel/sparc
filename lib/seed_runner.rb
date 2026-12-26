# SeedRunner — resilient, version-tracked seed orchestration.
#
# Wraps each seed section in error isolation so one failure does not stop
# the entire seed process. Tracks completion via the seed_sections table
# and skips already-completed sections at the current version.
#
# Bump a version in CURRENT_VERSIONS to force a section to re-run on the
# next deployment (passive catch-up for existing databases).
#
# NIST SA-10: Developer Configuration Management
module SeedRunner
  CURRENT_VERSIONS = {
    # #999 — 3.0.0 re-imports both catalogs so control-level OSCAL `links` are
    # stored (they were discarded, and the source file is not retained, so there
    # is nothing to backfill from) and the catalog's back-matter resources are
    # promoted to rows the emitted `#uuid` hrefs can resolve to. It also repairs
    # `related_controls`, which the Rev 5 import left blank on 2311 of 2318
    # controls by reading only the guidance part's links.
    # #1003 — 3.1.0 re-imports both catalogs because the importer no longer
    # truncates statement prose to 200 characters. The stored rows carry the
    # truncation, including 44 severed `{{ insert: param, …` references that
    # nothing can resolve, and it reaches the OSCAL export as the control's
    # title. There is nothing to backfill from but the source files, so this
    # is a re-import for the same reason 3.0.0 was.
    "nist_rev5_catalog"    => "3.1.0",
    # sparc-jux — 3.2.0 re-imports the Rev 4 catalog from oscal-content v1.6.0:
    # the same controls, with NIST's corrected oscal-version (1.0.0) and its new
    # document uuid. The seed finds the catalog by either uuid, so the install's
    # catalog is updated in place. It is published, so read-only: nothing an
    # administrator made is overwritten (edits live in copies).
    "nist_rev4_catalog"    => "3.2.0",
    # #1044 — 1.4.0: the instance_admin role carrying admin.administer.
    # #1257 — 1.5.0: Policy Manager gains cdef.write. Since #1259 a bump applies
    # shipped defaults only to values no administrator has set
    # (BuiltInRoleSeeder), so it no longer discards local role amendments.
    # #1354 — 1.6.0: exchange.upload (roles holding evidence.write) and
    # exchange.review (roles holding amendment.approve) for received documents.
    # #1390 — 1.7.0: incident.read and incident.write (BuiltInRoles
    # INCIDENT_READER_ROLES / INCIDENT_WRITER_ROLES).
    "roles"                => "1.7.0",
    "admin_user"           => "1.1.0",
    # #1115 — built from the vendored FedRAMP/rules snapshot by
    # FedrampKsiImportService instead of the hand-written seed; re-keys an
    # existing catalog in place.
    # #1354 — 2.1.0: the snapshot is re-vendored at FedRAMP 2026.11.02.01, which
    # changes the NIST controls[] of 40 indicators (six links removed). Nothing
    # else re-runs the import on a deployment already at 2.0.0: re-run it so the
    # crosswalk follows. The section body is the importer, whose only guard is the
    # snapshot digest, so the bump is not inert, and it is a no-op where the new
    # snapshot is already imported.
    # sparc-2ud — 2.2.0: the snapshot is re-vendored at FedRAMP CR26.v33, which
    # rewrites five indicators' statements (the "Class B: Optional" wording moves
    # into a per-class force) and names the release CR26.v33. Same reasoning as
    # 2.1.0: the importer's only guard is the snapshot digest, which changes.
    # sparc-8rw — 2.3.0: each indicator stores the force FedRAMP gives it per
    # class (guidance_data fedramp.force_by_class). The snapshot is unchanged,
    # so its digest alone would leave a catalog already at CR26.v33 as it is;
    # the importer also compares its IMPORT_FORMAT, which moved to 2, so the
    # re-run imports once, and is a no-op where the format is current.
    "fedramp_20x_ksi"      => "2.3.0",
    "nist_rev4_rev5_mapping" => "1.0.0",
    "remediation_timelines"  => "1.0.0",
    "converters"           => "1.4.0",
    "demo_organization"    => "1.0.0",
    # #952 — the section linked only the FIRST SSP and SAR, leaving the rest
    # boundary-less and therefore visible to every signed-in user (and, once a
    # boundary became mandatory, unsaveable). Re-run to attach them all.
    "demo_auth_boundary"   => "1.1.0",
    # #946 — the demo SSPs are now imported from committed OSCAL instead of
    # fabricated with a spreadsheet provenance they never had.
    # #984 — the section built SSPs with no authorization_boundary, which
    # #929/#952 made mandatory. On a fresh database the first create! raised and
    # took the second SSP and BOTH SARs with it. Re-run so any database that
    # failed this section, or holds a boundary-less SSP, is healed.
    "demo_ssp_sar"         => "2.1.0",
    # #1100 — a freshly seeded demo SSP had one statement per control, because
    # the backfill that adds the catalog's sub-parts is a one-time migration and
    # a fresh install never runs it. `demo_ssp_sar`'s version is appended to
    # this at run time, so re-importing the demo SSPs re-runs it. Bump the base
    # to force it on its own.
    "demo_ssp_statement_parts" => "1.0.0",
    # #946 — pinned UUID so the SSP fixtures' import-profile href resolves.
    "demo_published_profile" => "1.1.0",
    "demo_catalog_guidance" => "1.0.0",
    "demo_evidence"        => "1.2.0",  # #947 evidence completeness: control links, artefacts, verified attesters
    # 1.2.0 — #832: POA&M risks carry a deadline.
    # 1.3.0 — #1370: the ACME SAP gets its 800-53A assessment objectives, so an
    # instance seeded before it picks them up. The section body has no guard of
    # its own (it upserts), so the bump reaches existing databases.
    "demo_sample_artifacts" => "1.3.0",
    # #1354 — samples/fedramp-package-demo/ as the demo boundary's received
    # documents. A new section, so an existing demo install runs it once.
    "demo_fedramp_package_samples" => "1.1.0",
    # #984 — review_queue, promotion_queue, leveraged_poams and federation_peers
    # rendered nothing on a demo instance, so 12 collection-view checks skipped.
    # 1.1.0 — the #984 leveraged-authorization fixture was created without
    # `date_authorized`, which OSCAL REQUIRES, so every SSP on the leveraging
    # boundary failed export validation. Re-run to heal existing rows.
    # 1.2.0 — the review-queue profile was left at the import default `pending`,
    # so its page rendered only the "processing" banner on a fresh instance.
    # Re-run to mark it completed; the section heals an existing row.
    "demo_collection_screens" => "1.2.0",
    # OSCAL 1.2.3 became supported + the default (owner, 2026-09-29): re-run so
    # an existing instance loads the 1.2.3 schema rows it validates against.
    "oscal_schemas"         => "1.1.0",
    "cdef_service_aliases"  => "1.0.0",  # #904 coverage analysis escape hatches
    # #845 — the requested tier is appended to this at run time, so a tier
    # change re-runs the section. Bump the base to force a rebuild.
    "reference_leveraged_boundaries" => "1.0.0"
  }.freeze

  # Ensure the seed_sections table exists (handles first-ever run before migrations).
  def self.ensure_tracking_table!
    return if ActiveRecord::Base.connection.table_exists?(:seed_sections)

    puts "[SeedRunner] Creating seed_sections tracking table..."
    ActiveRecord::Base.connection.create_table :seed_sections do |t|
      t.string :name, null: false
      t.string :version, default: "1.0.0"
      t.string :status, default: "pending"
      t.text :error_message
      t.integer :records_created, default: 0
      t.datetime :completed_at
      t.timestamps
    end
    ActiveRecord::Base.connection.add_index :seed_sections, :name, unique: true
  end

  # Run a named seed section with error isolation and version tracking.
  #
  #   SeedRunner.run_section("nist_rev5_catalog") do
  #     # ... seed logic ...
  #   end
  #
  # Skips if already completed at the current version.
  # On error: logs the failure but does NOT re-raise — seeding continues.
  def self.run_section(name, version: nil, &block)
    ensure_tracking_table!
    version ||= CURRENT_VERSIONS[name] || "1.0.0"

    record = SeedSection.find_or_initialize_by(name: name)

    # Skip if already completed at current version
    if record.persisted? && record.status == "completed" && record.version == version
      puts "[SeedRunner] ✓ #{name} v#{version} — already completed, skipping."
      return
    end

    puts "[SeedRunner] Running: #{name} v#{version}..."
    record.update!(status: "pending", version: version, error_message: nil, records_created: 0)

    begin
      block.call
      record.update!(status: "completed", completed_at: Time.current)
      puts "[SeedRunner] ✓ #{name} v#{version} — completed."
    rescue => e
      error_detail = "#{e.class}: #{e.message}\n#{e.backtrace&.first(10)&.join("\n")}"
      record.update!(status: "failed", error_message: error_detail)

      puts ""
      puts "[SeedRunner] ✗ ERROR in #{name}: #{e.class} — #{e.message}"
      puts "[SeedRunner]   Seed will continue. This section can be retried by re-running db:seed."
      puts "[SeedRunner]   To report this issue, include the error above and your SPARC version."
      puts ""

      Rails.logger.error("[SeedRunner] #{name} v#{version} failed: #{error_detail}")
    end
  end

  # Print a summary table of all seed sections.
  def self.summary
    ensure_tracking_table!

    puts ""
    puts "=" * 70
    puts "  SEED COMPLETENESS REPORT"
    puts "=" * 70

    SeedSection.order(:name).each do |s|
      icon = case s.status
      when "completed" then "✓ OK  "
      when "failed"    then "✗ FAIL"
      when "skipped"   then "- SKIP"
      else                  "? PEND"
      end
      puts "  [#{icon}] #{s.name} v#{s.version}"
      if s.error_message.present?
        puts "           Error: #{s.error_message.lines.first&.strip}"
      end
    end

    failed = SeedSection.where(status: "failed")
    if failed.any?
      puts ""
      puts "  ⚠ WARNING: #{failed.count} seed section(s) failed."
      puts "  The application will function, but some reference data may be missing."
      puts "  Re-run: bundle exec rails db:seed"
      puts "  To report: include the errors above and your SPARC version."
    else
      puts ""
      puts "  All seed sections completed successfully."
    end
    puts "=" * 70
    puts ""
  end

  # Verify expected data exists and log a completeness report.
  # Never raises — only reports.
  def self.verify_completeness
    ensure_tracking_table!

    catalog_named = ->(pattern) { ControlCatalog.where("name LIKE ?", pattern).exists? }
    checks = {
      "NIST SP 800-53 Rev 5 catalog" => -> { ControlCatalog.exists?(name: "NIST SP 800-53 Revision 5") || catalog_named.("%Rev 5%") },
      "NIST SP 800-53 Rev 4 catalog" => -> { catalog_named.("%Rev%4%") || catalog_named.("%Revision 4%") },
      "Converter: DISA CCI"          => -> { Converter.exists?(converter_type: "cci_to_nist") },
      "Converter: CIS Controls"      => -> { Converter.exists?(converter_type: "cis_to_nist") },
      "Converter: SCAP/OVAL"         => -> { Converter.exists?(converter_type: "scap_oval_to_nist") },
      "FedRAMP 20x KSI catalog"      => -> { ControlCatalog.exists?(source: "FedRAMP 20x") },
      "Roles"                        => -> { Role.any? },
      "Admin user"                   => -> { User.exists?(admin: true) }
    }

    # Sample files on disk
    sample_files = %w[
      samples/nist-traditional-demo/ssp-acme-cloud.json
      samples/nist-traditional-demo/sar-acme-cloud.json
      samples/nist-traditional-demo/sap-acme-cloud.json
      samples/nist-traditional-demo/poam-acme-cloud.json
      samples/nist-traditional-demo/cdef-web-server.json
      samples/fedramp-20x-demo/ksi-compliance-report.json
      samples/fedramp-20x-demo/ksi-compliance-report.yaml
      samples/fedramp-20x-demo/ksi-validation-evidence.json
    ]

    puts ""
    puts "-" * 70
    puts "  DATA COMPLETENESS CHECK"
    puts "-" * 70

    missing = []
    checks.each do |label, check|
      begin
        present = check.call
        icon = present ? "✓" : "✗"
        puts "  [#{icon}] #{label}"
        missing << label unless present
      rescue => e
        puts "  [?] #{label} — check failed: #{e.message}"
        missing << label
      end
    end

    puts ""
    puts "  Sample files on disk:"
    sample_files.each do |path|
      full_path = Rails.root.join(path)
      icon = File.exist?(full_path) ? "✓" : "✗"
      puts "  [#{icon}] #{path}"
      missing << path unless File.exist?(full_path)
    end

    if missing.any?
      puts ""
      puts "  ⚠ #{missing.count} item(s) missing. Re-run: bundle exec rails db:seed"
    else
      puts ""
      puts "  All required data present."
    end
    puts "-" * 70
    puts ""
  end
end
