# frozen_string_literal: true

# REQUIRED: NIST SP 800-53 Rev 4 catalog, vendored from oscal-content v1.6.0
# (NistOscalContent). Loaded by db/seeds.rb inside SeedRunner's
# "nist_rev4_catalog" section; spec/seeds/nist_rev4_catalog_seed_spec.rb.
puts "\nSeeding NIST SP 800-53 Rev 4 catalog from OSCAL fixture..."

oscal_rev4_path = NistOscalContent.rev4_catalog_path
if File.exist?(oscal_rev4_path)
  # By either document uuid NIST has given the bundled file (sparc-jux): the
  # import renames the catalog to NIST's full title, so the name below only
  # finds a catalog created before any import.
  catalog_r4 = NistOscalContent.rev4_catalog_record
  catalog_r4 ||= ControlCatalog.find_by(name: NistOscalContent::REV4_SEED_NAME)

  # No "already seeded, skipping" guard — see the Rev 5 section in db/seeds.rb
  # (#1003). SeedRunner's version gate is the idempotency; this body's own
  # guard only ever prevented the catch-up a version bump exists to perform.
  catalog_r4 ||= ControlCatalog.create!(name: NistOscalContent::REV4_SEED_NAME, version: "4.0", source: "NIST")
  result = File.open(oscal_rev4_path) do |file_io|
    CatalogImportService.call(file_io, File.basename(oscal_rev4_path), existing_catalog: catalog_r4)
  end
  # #1235 — published here; the import service no longer does it.
  result[:catalog].update!(lifecycle_status: "published") unless result[:catalog].published_lifecycle?
  puts "  Imported #{result[:families]} families, #{result[:catalog].catalog_controls.count} controls (with enhancements and sub-parts)"
else
  puts "  ⚠ OSCAL fixture not found at #{oscal_rev4_path}"
  # Fallback: create an empty catalog record so downstream seeds don't break
  ControlCatalog.find_or_create_by!(name: NistOscalContent::REV4_SEED_NAME) do |c|
    c.version     = "4.0"
    c.source      = "NIST"
    c.description = "Security and Privacy Controls for Federal Information Systems and Organizations. " \
                    "Published by the National Institute of Standards and Technology (superseded by Rev 5)."
  end
end
puts "Done! NIST SP 800-53 Rev 4 catalog is ready."
