# frozen_string_literal: true

require "rails_helper"

# #1370 — the demo SAP carries its 800-53A assessment objectives, so the #1312
# objective-planning screen has something to show on a freshly seeded instance
# (and its ui-smoke check runs at the release gate instead of skipping).
RSpec.describe "db/seeds/sample_artifacts.rb assessment objectives (#1370)" do
  let(:seed_path) { Rails.root.join("db/seeds/sample_artifacts.rb") }

  # The catalog the ACME SSP's profile resolves to: one objective for AC-2,
  # one for AC-3. Enough to prove the seed takes the extractor's path.
  let(:catalog_json) do
    {
      "catalog" => {
        "controls" => %w[ac-2 ac-3].map do |id|
          { "id" => id,
            "parts" => [ { "id" => "#{id}_obj.a", "name" => "assessment-objective",
                           "props" => [ { "name" => "label", "value" => "#{id.upcase}a" } ],
                           "prose" => "objective for #{id}" } ] }
        end
      }
    }
  end

  let!(:boundary) { create(:authorization_boundary, name: "Cloud Web Application ATO") }
  let!(:profile) { create(:profile_document, resolved_catalog_json: catalog_json) }
  let!(:ssp) do
    create(:ssp_document, name: "ACME Cloud Platform — SSP", authorization_boundary: boundary,
                          profile_document: profile)
  end

  def run_seed
    original_mode = ENV["SPARC_SEED_MODE"]
    ENV["SPARC_SEED_MODE"] = "traditional"
    original_stdout = $stdout
    $stdout = StringIO.new
    # The seed defines its fixture lists as constants; reloading it in one
    # process redefines them, which is expected here.
    silence_warnings { load seed_path }
    $stdout.string
  ensure
    $stdout = original_stdout
    ENV["SPARC_SEED_MODE"] = original_mode
  end

  def acme_sap
    SapDocument.find_by!(name: "ACME Cloud Platform — Annual Assessment Plan (Rev 5)")
  end

  it "gives the ACME SAP's controls their objectives from the catalog" do
    run_seed

    objectives = SapControlObjective.joins(:sap_control).where(sap_controls: { sap_document_id: acme_sap.id })
    expect(objectives.pluck(:objective_id)).to contain_exactly("ac-2_obj.a", "ac-3_obj.a")
  end

  it "adds no duplicate objectives when the seed runs again" do
    run_seed

    expect { run_seed }.not_to change(SapControlObjective, :count)
  end

  it "adds nothing, and does not fail, when the SSP's catalog cannot be resolved" do
    profile.update!(resolved_catalog_json: nil)

    expect { run_seed }.not_to change(SapControlObjective, :count)
    expect(acme_sap.sap_controls).not_to be_empty
  end

  it "is re-run on an instance seeded before #1370" do
    expect(SeedRunner::CURRENT_VERSIONS).to include("demo_sample_artifacts" => "1.3.0")
  end
end
