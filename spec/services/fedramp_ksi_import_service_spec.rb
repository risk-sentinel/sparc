# frozen_string_literal: true

require "rails_helper"
require "fileutils"

# #1115 / #1172 — the importer is proved against a catalog populated the OLD
# way (numbered ids, old themes, validations attached), not only against an
# empty database: re-keying real data is the part that can lose an assessment.
RSpec.describe FedrampKsiImportService do
  let(:legacy_map) { YAML.safe_load_file(Rails.root.join("lib/data/fedramp/ksi_legacy_map.yml")).fetch("indicators") }
  let(:boundary) { create(:authorization_boundary) }

  def ksi_catalog = ControlCatalog.find_by(source: "FedRAMP 20x")
  def control(id) = CatalogControl.joins(:control_family).find_by(control_families: { control_catalog_id: ksi_catalog.id }, control_id: id)

  # The catalog as db/seeds/fedramp_20x_ksi.rb built it before #1115: 11 themes,
  # the 54 numbered ids of the approved map.
  def seed_old_catalog!
    catalog = ControlCatalog.create!(name: "FedRAMP 20x Key Security Indicators", source: "FedRAMP 20x", version: "1.0.0")
    legacy_map.each do |old_id, row|
      code = old_id.split("-")[1].upcase
      fam = catalog.control_families.find_or_create_by!(code: code) { |f| f.name = "#{code} theme" }
      fam.catalog_controls.create!(control_id: old_id, label: old_id.upcase, sort_id: old_id, title: row["title"])
    end
    catalog
  end

  def validate!(id, status) = KsiValidation.create!(authorization_boundary: boundary, catalog_control: control(id), status: status)

  def rev5_catalog!(controls = %w[ac-2 ac-2.2 ia-12])
    catalog = ControlCatalog.create!(name: "Electronic (OSCAL) Version of NIST SP 800-53 Rev 5.2.0", source: "OSCAL",
                                     version: "5.2.0", framework: "NIST SP 800-53")
    controls.each do |id|
      fam = catalog.control_families.find_or_create_by!(code: id.split("-").first.upcase) { |f| f.name = id }
      fam.catalog_controls.create!(control_id: id, sort_id: id, title: id)
    end
    catalog
  end

  # A scratch copy of lib/data/fedramp, so a test can damage one file. Files
  # only: the importer reads none of the folders beside them (schemas/, #1354).
  def data_dir_with
    dir = Dir.mktmpdir("ksi-import-")
    FileUtils.cp(Dir[Rails.root.join("lib/data/fedramp/*")].select { |p| File.file?(p) }, dir)
    yield Pathname(dir)
    dir
  end

  describe "a fresh database" do
    it "builds the catalog FedRAMP publishes: 10 themes, 46 indicators, its version and digest" do
      result = described_class.new.call

      expect(result).to be_imported
      expect(ksi_catalog.version).to eq("CR26.v33")
      expect(ksi_catalog.control_families.not_retired.pluck(:code)).to match_array(%w[CED CMT CNA IAM INR MLA PIY RPL SCR SVC])
      current = CatalogControl.joins(:control_family).where(control_families: { control_catalog_id: ksi_catalog.id }).not_retired
      expect(current.count).to eq(46)
      expect(control("ksi-iam-elp").label).to eq("KSI-IAM-ELP")
    end

    it "is a no-op the second time — the same snapshot imports as unchanged" do
      described_class.new.call
      before = CatalogControl.maximum(:updated_at)

      expect(described_class.new.call).to be_unchanged
      expect(CatalogControl.maximum(:updated_at)).to eq(before)
    end

    # sparc-2ud: CR26 states each indicator once, in common, and varies only
    # its force by class (sparc-8rw shows the force).
    it "gives an indicator the statement FedRAMP states for it in common" do
      described_class.new.call

      statement = FedrampRules.find_ksi("KSI-CNA-EIS").statement
      expect(statement).to be_present
      expect(control("ksi-cna-eis").description).to eq(statement)
    end

    # sparc-8rw — the force each class gives the indicator, resolved as
    # FedrampRules resolves it (a common force inherited), by class letter.
    it "imports the per-class force for KSI indicators — Class B optional indicators import as optional" do
      described_class.new.call

      expect(control("ksi-svc-vcm").guidance_data.dig("fedramp", "force_by_class"))
        .to eq("A" => "MAY", "B" => "MAY", "C" => "MUST", "D" => "MUST")
      expect(control("ksi-ced-rat").guidance_data.dig("fedramp", "force_by_class"))
        .to eq("A" => "MAY", "B" => "MUST", "C" => "MUST", "D" => "MUST")
      expect(control("ksi-cmt-lmc").guidance_data.dig("fedramp", "force_by_class"))
        .to eq("A" => "MUST", "B" => "MUST", "C" => "MUST", "D" => "MUST")
      FedrampRules.ksis.each do |ksi|
        expect(control(ksi.id.downcase).guidance_data.dig("fedramp", "force_by_class")).to eq(ksi.force_by_class), ksi.id
      end
    end

    # A catalog already at this snapshot, imported before force_by_class was
    # stored, has the same digest: the import format, not the digest, says it
    # must be imported again — once.
    it "re-imports, once, a catalog of this snapshot imported before the force by class was stored" do
      described_class.new.call
      ksi_catalog.update!(metadata_extra: ksi_catalog.metadata_extra.except("ksi_import_format"))
      CatalogControl.joins(:control_family).where(control_families: { control_catalog_id: ksi_catalog.id }).find_each do |c|
        c.update!(guidance_data: c.guidance_data.merge("fedramp" => c.guidance_data["fedramp"].except("force_by_class")))
      end

      expect(described_class.new.call).to be_imported
      expect(control("ksi-svc-vcm").guidance_data.dig("fedramp", "force_by_class", "B")).to eq("MAY")
      expect(ksi_catalog.reload.metadata_extra["ksi_import_format"]).to eq(described_class::IMPORT_FORMAT)
      expect(described_class.new.call).to be_unchanged
    end
  end

  # CR26's schema lets an indicator state no common statement only when every
  # class entry states one (a force-only entry is refused), so the classes are
  # joined, in FedRAMP's order. The vendored CR26.v33 file has no such indicator.
  describe "an indicator with no common statement" do
    it "joins each class's statement" do
      dir = data_dir_with do |d|
        rules = JSON.parse(d.join("fedramp-consolidated-rules.json").read)
        eis = rules["KSI"]["CNA"]["indicators"]["KSI-CNA-EIS"]
        eis.delete("statement")
        eis["varies_by_class"] = %w[a b c d].to_h { |k| [ k, { "statement" => "Class #{k.upcase} wording.", "force" => "MUST" } ] }
        rules["info"]["version"] = "34"
        d.join("fedramp-consolidated-rules.json").write(JSON.pretty_generate(rules))
      end

      expect(described_class.new(data_dir: dir).call).to be_imported
      expect(control("ksi-cna-eis").description)
        .to eq("Class A: Class A wording.\nClass B: Class B wording.\nClass C: Class C wording.\nClass D: Class D wording.")
    ensure
      FileUtils.rm_rf(dir) if dir
    end
  end

  describe "re-keying a catalog populated the old way" do
    before { seed_old_catalog! }

    it "renames the ten approved indicators IN PLACE, so their validations move with them" do
      row_id = control("ksi-iam-02").id
      validation = validate!("ksi-iam-02", "passed")

      expect(described_class.new.call).to be_imported

      renamed = control("ksi-iam-elp")
      expect(renamed.id).to eq(row_id)
      expect(validation.reload.catalog_control_id).to eq(row_id)
      expect(validation.status).to eq("passed")
      expect(renamed).not_to be_retired
    end

    it "retires every other old indicator and keeps its validation — nothing is deleted" do
      validation = validate!("ksi-edu-01", "not_assessed")
      auth = validate!("ksi-auth-01", "passed")
      before = CatalogControl.count

      described_class.new.call

      old = CatalogControl.find(validation.catalog_control_id)
      expect(old).to be_retired
      expect(old.superseded_by).to eq(legacy_map.dig("ksi-edu-01", "superseded_by"))
      expect(auth.reload.status).to eq("passed")
      expect(KsiValidation.count).to eq(2)
      expect(CatalogControl.count).to eq(before + 36) # 46 current - 10 renamed in place
    end

    it "renames themes in place and retires AUTH, which FedRAMP no longer has" do
      edu = ksi_catalog.control_families.find_by(code: "EDU").id

      described_class.new.call

      expect(ksi_catalog.control_families.find_by(code: "CED").id).to eq(edu)
      expect(ksi_catalog.control_families.find_by(code: "AUTH")).to be_retired
    end

    it "moves a renamed indicator into its new theme (svc-06 -> CNA)" do
      described_class.new.call

      expect(control("ksi-cna-rnt").control_family.code).to eq("CNA")
    end
  end

  describe ".renamed_to" do
    it "answers the current id for each of the ten approved renames, in either case, and nil otherwise" do
      renames = legacy_map.select { |_, row| row["rename_to"] }
      expect(renames.size).to eq(10)
      renames.each { |old, row| expect(described_class.renamed_to(old.upcase)).to eq(row["rename_to"].downcase) }
      expect(described_class.renamed_to("ksi-auth-01")).to be_nil
      expect(described_class.renamed_to("nope")).to be_nil
    end
  end

  describe "a later FedRAMP release" do
    it "retires an indicator the new snapshot no longer publishes, keeping its validation, with no successor claimed" do
      described_class.new.call
      validation = validate!("ksi-iam-jit", "passed")
      dir = data_dir_with do |d|
        rules = JSON.parse(d.join("fedramp-consolidated-rules.json").read)
        rules["KSI"]["IAM"]["indicators"].delete("KSI-IAM-JIT")
        rules["info"]["version"] = "34"
        d.join("fedramp-consolidated-rules.json").write(JSON.pretty_generate(rules))
      end

      result = described_class.new(data_dir: dir).call

      expect(result).to be_imported
      jit = CatalogControl.find(validation.catalog_control_id)
      expect(jit).to be_retired
      expect(jit.superseded_by).to eq([])
      expect(validation.reload.status).to eq("passed")
      expect(ksi_catalog.reload.version).to eq("CR26.v34")
    ensure
      FileUtils.rm_rf(dir) if dir
    end
  end

  describe "the crosswalk" do
    it "is rebuilt from FedRAMP's controls[] against the Rev 5 catalog found by framework, not by name" do
      rev5 = rev5_catalog!

      result = described_class.new.call

      mapping = ControlMapping.find_by(name: described_class::MAPPING_NAME)
      expect(mapping.target_catalog).to eq(rev5)
      targets = mapping.control_mapping_entries.where(source_control_id: "ksi-iam-aam").pluck(:target_control_id)
      expect(targets).to include("ac-2.2", "ia-12")
      expect(result.changes[:crosswalk_targets_not_in_rev5]).to be > 0
    end

    it "is built on the next import when Rev 5 arrives after the KSI catalog — an unchanged snapshot is not enough" do
      described_class.new.call
      rev5_catalog!

      expect(described_class.new.call).to be_imported
      expect(ControlMapping.find_by(name: described_class::MAPPING_NAME).control_mapping_entries).to exist
    end

    # #1354 — a re-vendored snapshot changes the controls[] of indicators that
    # already exist (2026.11.02.01 changed 40 and removed six links). A deployment
    # already on the previous snapshot must lose the dropped links and gain the
    # new ones, on the same indicator rows, so validations stay attached.
    it "follows a later release that removes one link and adds another, keeping the indicator row" do
      rev5_catalog!
      described_class.new.call
      validation = validate!("ksi-iam-aam", "passed")
      dir = data_dir_with do |d|
        rules = JSON.parse(d.join("fedramp-consolidated-rules.json").read)
        aam = rules["KSI"]["IAM"]["indicators"]["KSI-IAM-AAM"]
        aam["controls"] = aam["controls"] - [ "ia-12" ] + [ "ac-2" ]
        rules["info"]["version"] = "34"
        d.join("fedramp-consolidated-rules.json").write(JSON.pretty_generate(rules))
      end

      expect(described_class.new(data_dir: dir).call).to be_imported

      targets = ControlMapping.find_by(name: described_class::MAPPING_NAME)
                              .control_mapping_entries.where(source_control_id: "ksi-iam-aam").pluck(:target_control_id)
      expect(targets).to contain_exactly("ac-2", "ac-2.2")
      expect(validation.reload.catalog_control_id).to eq(control("ksi-iam-aam").id)
      expect(validation.status).to eq("passed")
    ensure
      FileUtils.rm_rf(dir) if dir
    end

    it "is skipped, and says so, when no Rev 5 catalog is loaded" do
      expect(described_class.new.call.changes[:crosswalk]).to match(/skipped/)
    end
  end

  describe "refusal — nothing is written" do
    it "refuses data that does not validate against FedRAMP's schema" do
      dir = data_dir_with { |d| d.join("fedramp-consolidated-rules.json").write({ "info" => {} }.to_json) }

      result = described_class.new(data_dir: dir).call

      expect(result).to be_refused
      expect(ksi_catalog).to be_nil
    ensure
      FileUtils.rm_rf(dir) if dir
    end

    it "refuses a map that renames onto an id FedRAMP does not publish, rolling back everything" do
      seed_old_catalog!
      dir = data_dir_with do |d|
        map = YAML.safe_load_file(d.join("ksi_legacy_map.yml"))
        map["indicators"]["ksi-iam-02"]["rename_to"] = "KSI-IAM-XYZ"
        d.join("ksi_legacy_map.yml").write(map.to_yaml)
      end

      result = described_class.new(data_dir: dir).call

      expect(result).to be_refused
      expect(result.errors.join).to match(/KSI-IAM-XYZ is not in FedRAMP/)
      expect(ksi_catalog.version).to eq("1.0.0")
      expect(control("ksi-iam-02")).to be_present
    ensure
      FileUtils.rm_rf(dir) if dir
    end

    it "records the refusal" do
      dir = data_dir_with { |d| d.join("fedramp-consolidated-rules.json").write({ "info" => {} }.to_json) }

      expect { described_class.new(data_dir: dir).call }
        .to change { AuditEvent.where(action: "ksi_catalog_import_refused").count }.by(1)
    ensure
      FileUtils.rm_rf(dir) if dir
    end
  end

  it "dry run reports the import, then rolls every change back" do
    seed_old_catalog!

    result = described_class.new(dry_run: true).call

    expect(result).to be_planned
    expect(result.changes[:renamed]).to eq(10)
    expect(ksi_catalog.version).to eq("1.0.0")
    expect(control("ksi-iam-02")).to be_present
  end
end
