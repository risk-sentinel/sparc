# frozen_string_literal: true

require "rails_helper"
require "csv"

# sparc-8gw — the "Progress Report (Mini-SDR)" card on the boundary's FedRAMP
# page, beside the Security Decision Record (owner decision 4): what is
# missing, the answers to review, and the JSON and CSV downloads once it can
# be filed.
RSpec.describe "Boundary FedRAMP Progress Report (Mini-SDR)", type: :request do
  let(:boundary) do
    create(:authorization_boundary, :fedramp_overview_ready).tap do |b|
      b.update!(fedramp_package: { certification_type: "20x", certification_path: "Program", certification_class: "B" })
    end
  end
  let(:page_path) { fedramp_authorization_boundary_path(boundary) }
  let(:download_path) { fedramp_progress_report_authorization_boundary_path(boundary) }
  let(:action) { "fedramp_vdr_progress_report_exported" }

  def html = Nokogiri::HTML(response.body)

  def reader
    user = create(:user)
    role = create(:role, :authorization_boundary_scoped, permissions: { "evidence.read" => true })
    create(:user_role, user: user, role: role, authorization_boundary_id: boundary.id)
    user
  end

  before { sign_in_as(reader) }

  it "lists what is missing and offers no download until the report can be filed" do
    get page_path
    card = html.at_css("[data-testid='fedramp-progress']")
    expect(card.at_css(".card-header").text.strip).to eq("Progress Report (Mini-SDR)")
    expect(card.css("[data-testid='fedramp-progress-gaps'] li").map { |li| li.text.strip })
      .to eq([ "36 VDR/VER rules not answered: VDR-CSO-DET, VDR-CSO-RES, VDR-CSO-FAV, VDR-CSO-DFR, VDR-CSO-ADT, " \
               "VDR-CSO-DAC, VDR-CSO-MSP, VDR-CSO-AKE, VDR-CSO-SIR, VDR-TFR-NMV, and 26 more" ])
    expect(card.css("[data-testid^='fedramp-download-progress']")).to be_empty

    get download_path
    expect(response).to redirect_to(page_path)
    expect(flash[:error]).to start_with("FedRAMP report not produced: The VDR/VER migration Progress Report is not complete")
    expect(AuditEvent.where(action: action)).to be_empty
  end

  context "with every rule answered" do
    before { answer_vdr_rules(boundary) }

    it "offers the JSON and CSV downloads, named with the release, and audits each" do
      get page_path
      card = html.at_css("[data-testid='fedramp-progress']")
      expect(card.at_css("[data-testid='fedramp-progress-complete']").text.strip)
        .to eq("Nothing FedRAMP requires of the report is missing.")
      json_link = card.at_css("[data-testid='fedramp-download-progress-json']")
      csv_link = card.at_css("[data-testid='fedramp-download-progress-csv']")
      expect(json_link["href"]).to eq(download_path)
      expect(csv_link["href"]).to eq(fedramp_progress_report_authorization_boundary_path(boundary, format: "csv"))

      get json_link["href"]
      expect(response.headers["Content-Disposition"]).to include("attachment", "#{boundary.slug}-fedramp-vdr-progress-CR26.v33.json")
      expect(FedrampVdrMigrationSchema.errors(JSON.parse(response.body))).to eq([])

      get csv_link["href"]
      expect(response.media_type).to eq("text/csv")
      expect(response.headers["Content-Disposition"]).to include("attachment", "#{boundary.slug}-fedramp-vdr-progress-CR26.v33.csv")
      expect(CSV.parse(response.body, headers: true).map { |r| r["ruleId"] }).to eq(FedrampVdrMigrationSchema.rule_ids)
      expect(AuditEvent.where(action: action).map { |e| e.metadata["format"] }).to eq(%w[json csv])
    end

    # sparc-k26.1 — warn, not block.
    it "lists the answers to review, and still offers the downloads" do
      boundary.fedramp_statements.where(rule_id: "VDR-CSO-DET").update_all(rules_version: nil)
      get page_path
      card = html.at_css("[data-testid='fedramp-progress']")
      expect(card.css("[data-testid='fedramp-progress-review'] li").map { |li| li.text.strip })
        .to eq([ "1 answer with no release recorded: VDR-CSO-DET" ])
      expect(card.at_css("[data-testid='fedramp-download-progress-json']")).to be_present
    end
  end

  it "refuses a format it does not write" do
    answer_vdr_rules(boundary)
    get fedramp_progress_report_authorization_boundary_path(boundary, format: "xml")
    expect(response).to redirect_to(page_path)
    expect(flash[:error]).to eq("FedRAMP report not produced: format must be json or csv")
  end
end
