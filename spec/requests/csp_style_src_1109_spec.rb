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

  # Mermaid pages: the help guides draw their diagrams with Mermaid too.
  describe "a help guide page (Mermaid)" do
    before do
      sign_in_as(admin)
      get help_guide_path("system-security-plans")
    end

    it "keeps 'unsafe-inline' in style-src, drops the style-src nonce, keeps the script-src nonce" do
      expect(response).to have_http_status(:ok)
      expect(directive("style-src")).to include("'unsafe-inline'")
      expect(nonce_in(directive("style-src"))).to be_nil
      expect(nonce_in(directive("script-src"))).to be_present
    end
  end

  # The drawer is inserted into the page that opened it and runs under THAT
  # page's CSP, so its own response carries no exception, and its diagrams are
  # links to the full guide instead (HelpHelper#drawer_guide_html).
  describe "the help drawer variant" do
    before do
      sign_in_as(admin)
      get help_guide_path("system-security-plans", drawer: "1")
    end

    # A bare Turbo Frame, no layout, so there is no csp-nonce meta to compare;
    # the header itself must still be strict.
    it "carries no style-src exception of its own" do
      expect(directive("style-src")).not_to include("'unsafe-inline'")
      expect(nonce_in(directive("style-src"))).to be_present
    end

    it "replaces each Mermaid diagram with a link to the full guide" do
      expect(response.body).not_to include('class="mermaid"')
      expect(response.body).to include(HelpHelper::DRAWER_DIAGRAM_LINK_TEXT)
    end
  end

  describe "the help index" do
    before do
      sign_in_as(admin)
      get help_path
    end

    it_behaves_like "a strict style-src"
  end

  # A Turbo Drive visit swaps the body but keeps the previous document's CSP,
  # so an exception page is reached, and left, by a full page load.
  describe "Turbo Drive around an exception page" do
    before { sign_in_as(admin) }

    def reload_meta? = response.body.include?('<meta name="turbo-visit-control" content="reload">')
    def drive_off?   = response.body.match?(/<body[^>]*data-turbo="false"/)

    it "loads the OSCAL overview and the guide pages in full, and leaves them in full" do
      [ oscal_overview_path, help_guide_path("system-security-plans") ].each do |path|
        get path
        expect(reload_meta?).to be(true), "#{path} lacks the turbo-visit-control reload meta"
        expect(drive_off?).to be(true), "#{path} lacks data-turbo=\"false\" on <body>"
      end
    end

    it "leaves Turbo Drive on for a strict page" do
      get root_path
      expect(reload_meta?).to be(false)
      expect(drive_off?).to be(false)
    end

    it "reloads the static 404 page in full when Turbo renders it" do
      expect(Rails.public_path.join("404.html").read).to include('<meta name="turbo-visit-control" content="reload">')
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
