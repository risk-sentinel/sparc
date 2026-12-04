# frozen_string_literal: true

require "rails_helper"

# #1109 — style-src carries no 'unsafe-inline', with one page excepted.
#
# The inline-style sweep (#1047, #1109) moved every style= attribute into a
# class so this directive could lose 'unsafe-inline'. Two halves are checked,
# in both directions:
#
#   * every ordinary page: no 'unsafe-inline' in style-src, and a nonce there
#     that matches script-src's (Turbo's progress-bar <style> reads it from
#     csp_meta_tag);
#   * the OSCAL overview, whose Mermaid diagram writes a <style> into its SVG:
#     'unsafe-inline' and NO style-src nonce, because a browser ignores
#     'unsafe-inline' whenever the directive also carries a nonce.
#
# NIST 800-53: SC-18 (Mobile Code), SI-10.
RSpec.describe "CSP style-src without 'unsafe-inline' (#1109)", type: :request do
  let(:admin) { create(:user, :admin) }

  def directive(name)
    response.headers["Content-Security-Policy"].to_s[/(?:\A|;\s*)#{name}\s[^;]*/].to_s
  end

  def nonce_in(dir)
    dir[/'nonce-([^']+)'/, 1]
  end

  shared_examples "a strict style-src" do
    it "has no 'unsafe-inline' and carries the request nonce" do
      style = directive("style-src")
      expect(style).to be_present
      expect(style).not_to include("'unsafe-inline'")
      expect(nonce_in(style)).to be_present
      expect(nonce_in(style)).to eq(nonce_in(directive("script-src")))
    end

    it "publishes the same nonce to the page for Turbo's injected <style>" do
      meta = response.body[/<meta name="csp-nonce" content="([^"]+)"/, 1]
      expect(meta).to eq(nonce_in(directive("style-src")))
    end
  end

  describe "the sign-in page" do
    before { get "/login" }

    it_behaves_like "a strict style-src"
  end

  describe "the home page" do
    before do
      sign_in_as(admin)
      get root_path
    end

    it_behaves_like "a strict style-src"
  end

  describe "the OSCAL overview (Mermaid)" do
    before do
      sign_in_as(admin)
      get oscal_overview_path
    end

    it "keeps 'unsafe-inline' in style-src and drops the style-src nonce" do
      style = directive("style-src")
      expect(style).to include("'unsafe-inline'")
      expect(nonce_in(style)).to be_nil
    end

    it "keeps the script-src nonce" do
      expect(nonce_in(directive("script-src"))).to be_present
    end
  end

  describe "the overview's exception does not leak" do
    it "leaves the next request's style-src strict" do
      sign_in_as(admin)
      get oscal_overview_path
      get root_path
      expect(directive("style-src")).not_to include("'unsafe-inline'")
    end
  end
end
