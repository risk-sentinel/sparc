# frozen_string_literal: true

require "rails_helper"

# sparc-2ud — one definition of a FedRAMP rules release's name, shared by the
# app (FedrampRules.version_of) and bin/ksi_upstream_diff.rb, which runs
# without Rails.
RSpec.describe FedrampReleaseName do
  it "joins the CR26 baseline and version as FedRAMP names the release" do
    expect(described_class.of({ "info" => { "version" => "33", "meta" => { "baseline" => "CR26" } } })).to eq("CR26.v33")
  end

  it "uses the version as the name in the 2026.11.02.01 format, which has no baseline" do
    expect(described_class.of({ "info" => { "version" => "2026.11.02.01" } })).to eq("2026.11.02.01")
  end

  it "treats a blank baseline as none" do
    expect(described_class.of({ "info" => { "version" => "33", "meta" => { "baseline" => " " } } })).to eq("33")
  end

  it "returns nil when the file names no version" do
    expect(described_class.of({ "info" => {} })).to be_nil
    expect(described_class.of({})).to be_nil
  end

  it "is the name the app reports for the vendored release" do
    expect(FedrampRules.version).to eq(described_class.of(FedrampRules.data))
  end
end
