# frozen_string_literal: true

require "rails_helper"

# sparc-k26.1 — the line each FedRAMP record's screen shows to say which
# FedRAMP rules release it was saved under (owner 2026-12-26).
RSpec.describe FedrampReleaseHelper, type: :helper do
  before { allow(FedrampRules).to receive(:version).and_return("CR26.v33") }

  {
    FedrampStatement => "Answered under CR26.v33",
    FedrampIncident => "Recorded under CR26.v33",
    FedrampSignificantChange => "Recorded under CR26.v33",
    FedrampOngoingReport => "Issued under CR26.v33",
    FedrampVulnerabilityEvaluation => "Evaluated under CR26.v33"
  }.each do |model, line|
    it "says '#{line}' for a #{model.name} saved under the release in force" do
      expect(helper.fedramp_release_text(model.new(rules_version: "CR26.v33"))).to eq(line)
    end
  end

  it "names the release in force too when the record's release is an older one" do
    expect(helper.fedramp_release_text(FedrampStatement.new(rules_version: "CR26.v32")))
      .to eq("Answered under CR26.v32 · the rules are now CR26.v33")
  end

  it "says the release was not recorded for a record saved before SPARC stored it, naming no release" do
    expect(helper.fedramp_release_text(FedrampIncident.new(rules_version: nil))).to eq("Release not recorded")
  end

  it "renders the line with a test id, escaping the stored value" do
    html = Nokogiri::HTML.fragment(helper.fedramp_release_line(FedrampStatement.new(rules_version: "<b>x</b>")))
    line = html.at_css("[data-testid='fedramp-release']")
    expect(line.text).to eq("Answered under <b>x</b> · the rules are now CR26.v33")
    expect(line.at_css("b")).to be_nil
  end

  it "refuses a record that is not one of the five FedRAMP record types" do
    expect { helper.fedramp_release_text(User.new) }.to raise_error(KeyError)
  end
end
