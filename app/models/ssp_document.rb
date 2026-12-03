class SspDocument < ApplicationRecord
  include OscalMetadata
  include Searchable
  include SafeDestroyable
  include Sluggable
  include Lifecycle
  include SoftDeletable
  include UploadTrackable
  include BoundaryLinkInheritance
  include ContentCompleteness

  # #557 — belt-and-suspenders for the API-create path. The DB default
  # now backstops this, but the after_initialize ensures Rails console
  # / jobs / direct `SspDocument.new` get the same default behavior.
  after_initialize { self.status ||= "pending" }

  belongs_to :authorization_boundary, optional: true
  # #952 — a system security plan, assessment plan, assessment result and POA&M
  # are per-system by definition: they carry the implementation detail and the
  # open weaknesses for ONE boundary. The association stays `optional: true` at
  # the belongs_to so legacy rows load, and the rule is a validation so a row
  # written before it can still be READ (and repaired via #929's attach flow)
  # while no new one can be created. Evidence is deliberately exempt — it is
  # leveraged and inherited across boundaries, so a boundary-less evidence
  # record is a legitimate state.
  validates :authorization_boundary, presence: true

  include BoundaryReferenceValidation

  # #395 P2: inherit profile_document_id from the boundary's profile when
  # not user-provided. Runs before_validation; nil-result is a no-op.
  inherits_from_boundary(
    profile_document_id: ->(b) { b.profile_document_id }
  )

  include AttachmentSizeLimit

  # #1412 — the facts this SSP shares with its boundary are mirrored both ways
  # (BoundarySspSync). An import sets `boundary_sync_mode = :fill_blank` so it
  # fills the boundary's blanks without overwriting what someone recorded.
  attr_accessor :boundary_sync_mode
  after_save { BoundarySspSync.from_ssp(self) }

  has_many :ssp_controls, dependent: :destroy
  has_one_attached :file
  limit_attachment_size :file, max: -> { SparcConfig.max_upload_bytes }

  # OSCAL entity associations
  has_many :ssp_information_types, dependent: :delete_all
  has_many :ssp_components, dependent: :delete_all
  has_many :ssp_users, dependent: :delete_all
  has_many :ssp_leveraged_authorizations, dependent: :delete_all
  has_many :ssp_inventory_items, dependent: :delete_all
  has_many :ssp_by_components, through: :ssp_controls

  # Source linkages
  belongs_to :profile_document, optional: true

  # #911 layer 2 — OSCAL requires `import-profile` on every SSP. Both seeded
  # SSPs came from `demo_acme_*.xlsx`, which carries no lineage, so this is
  # unresolved for exactly the documents SPARC authored rather than imported.
  include CatalogLineage
  lineage_via :profile_document,
              key:      :profile,
              href:     :import_profile_href,
              controls: :ssp_controls,
              message:  { label:   "profile",
                          remedy:  "Choose the profile whose baseline these controls were selected from.",
                          options: "/api/v1/profile_documents" }
  has_many :sar_documents, dependent: :nullify
  has_many :ssp_document_cdef_documents, dependent: :delete_all
  has_many :cdef_documents, through: :ssp_document_cdef_documents
  include ControlMembership
  membership_within controls: :ssp_controls, baseline: :profile_document,
                    baseline_controls: :profile_controls,
                    label: "profile's selection"

  enum :status, { pending: "pending", processing: "processing", completed: "completed", failed: "failed" }

  validates :name, presence: true
  validates :file_type, inclusion: { in: %w[excel json xml yaml] }, allow_nil: true
  validates :creation_method, inclusion: { in: %w[excel wizard oscal_import profile] }, allow_nil: true

  CREATION_METHODS = %w[excel wizard oscal_import profile].freeze
  SYSTEM_STATUSES = %w[operational under-development under-major-modification disposition other].freeze
  SENSITIVITY_LEVELS = %w[fips-199-low fips-199-moderate fips-199-high].freeze

  # #627 — content-completeness, independent of the parse `status`. An SSP
  # needs system characteristics (at minimum) and at least one control before
  # it can be published; a metadata-only API create satisfies neither.
  requires_content("System characteristics") do
    system_id.present? || system_name_short.present? || security_sensitivity_level.present?
  end
  requires_content("At least one control") { ssp_controls.exists? }

  # #1421 — the FIPS-199 level the SSP's own C/I/A objectives imply: the high
  # water mark, so one HIGH objective makes the system HIGH. Used by the OSCAL
  # export when no level is recorded; a recorded level is never overridden.
  # Reads only this SSP (owner rule, 2026-12-02: the SSP's export reads itself).
  # NIST 800-53: RA-2 (security categorization), PL-2 (the SSP states it).
  def derived_security_sensitivity_level
    order = SspInformationType::IMPACT_LEVELS
    [ security_objective_confidentiality, security_objective_integrity, security_objective_availability ]
      .select { |level| order.include?(level) }
      .max_by { |level| order.index(level) }
  end

  # #1116 — kept in step with OscalSspExportService's `default_roles`, which
  # builds from the same constant. If these diverged, the picker would offer a
  # role the export never declares, and the reference would dangle.
  def default_declared_roles
    OscalRole::SSP_DEFAULT_IDS.map { |id| { "id" => id, "title" => OscalRole.humanize(id) } }
  end

  def wizard_created?
    creation_method == "wizard"
  end

  def oscal_imported?
    creation_method == "oscal_import"
  end

  def profile_created?
    creation_method == "profile"
  end

  def enriched?
    description.present? ||
      ssp_components.exists? ||
      ssp_information_types.exists? ||
      ssp_users.exists? ||
      security_sensitivity_level.present?
  end

  def to_json_data
    {
      document_name: name,
      controls: ssp_controls.includes(:ssp_control_fields).map(&:to_hash)
    }
  end

  # #952 — an SSP must belong to an authorization boundary, so the caller has
  # to say which. Keyword-with-default keeps the signature compatible; a call
  # that omits it now fails validation rather than producing a document visible
  # to everyone.
  def self.from_excel(file_path, original_filename, authorization_boundary: nil)
    document = create!(
      name: File.basename(original_filename, ".*"),
      file_type: "excel",
      original_filename: original_filename,
      authorization_boundary: authorization_boundary,
      status: "processing"
    )

    SspExcelParserService.new(document, file_path).parse
    document.update!(status: "completed")
    document
  rescue StandardError => e
    document&.update!(status: "failed")
    raise e
  end

  private

  def deletion_dependencies
    deps = []
    sap_count = SapDocument.where(ssp_document_id: id).count
    deps << "#{sap_count} Assessment Plan(s)" if sap_count > 0
    sar_count = SarDocument.where(ssp_document_id: id).count
    deps << "#{sar_count} Assessment Result(s)" if sar_count > 0
    deps
  end
end
