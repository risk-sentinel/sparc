# frozen_string_literal: true

# NistOscalContent — the one definition of SPARC's vendored NIST SP 800-53
# baselines and Rev 4 artifacts (sparc-jux): Rev 5 LOW, MODERATE, HIGH and
# PRIVACY (profiles and resolved catalogs, plus the two seed copies) and the
# Rev 4 catalog, baselines and resolved MODERATE catalog.
#
# Every file is a byte-for-byte copy of usnistgov/oscal-content release
# v1.6.0. NIST's metadata is left as NIST wrote it; the sidecar
# lib/data/nist_oscal_content.provenance.json records where each file came from
# and its sha256, and spec/lib/nist_oscal_content_spec.rb fails when a file, the
# sidecar or a baseline's control selection drifts. The Rev 5 catalog has its
# own definition (NistCatalogSource).
#
# NIST 800-53: SI-7 (information integrity — pinned sha256), CM-3 (change
# control of the bundled content). See: docs/compliance/nist-sp800-53-rev5-mapping.md
module NistOscalContent
  PROVENANCE = "lib/data/nist_oscal_content.provenance.json"
  REV4_CATALOG = "lib/data/catalogs/NIST_SP-800-53_rev4_catalog.json"
  # The name the seed gives a Rev 4 catalog it has to create. The import then
  # renames it to NIST's full title, so this finds only a pre-import record.
  REV4_SEED_NAME = "NIST SP 800-53 Rev 4"

  # Every document uuid NIST has given the Rev 4 catalog that SPARC has
  # bundled. NIST mints a new one per release, so an install seeded before
  # v1.6.0 carries the first and a fresh install the second; both are the same
  # NIST catalog, and the seed must find either (a lookup by name cannot: the
  # import renames the catalog to NIST's full title).
  REV4_LEGACY_UUID = "b954d3b7-d2c7-453b-8eb2-459e8d3b8462"
  REV4_V1_6_0_UUID = "e3acde41-75d5-49d7-b8f8-236d87861dd7"
  REV4_CATALOG_UUIDS = [ REV4_LEGACY_UUID, REV4_V1_6_0_UUID ].freeze

  extend self

  def root = defined?(Rails) ? Rails.root : Pathname(__dir__).parent

  def provenance_path = root.join(PROVENANCE)

  def provenance
    @provenance ||= JSON.parse(provenance_path.read).freeze
  end

  # { "<repo-relative path>" => { "source_path", "source_url", "sha256", "bytes" } }
  def files = provenance.fetch("files")

  def rev4_catalog_path = root.join(REV4_CATALOG)

  # The install's bundled Rev 4 catalog, by either document uuid (the column
  # or the uuid the import recorded in metadata_extra), or nil.
  def rev4_catalog_record
    ControlCatalog.where(oscal_uuid: REV4_CATALOG_UUIDS)
                  .or(ControlCatalog.where("metadata_extra->>'catalog_uuid' IN (?)", REV4_CATALOG_UUIDS))
                  .order(:id).first
  end
end
