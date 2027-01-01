# frozen_string_literal: true

require "rails_helper"

# #1109 — style-src carries no 'unsafe-inline', with one static file excepted.
#
# The inline-style sweep (#1047, #1109) moved every style= attribute into a
# class so this directive could lose 'unsafe-inline'. Two halves are checked,
# in both directions:
#
#   * every page: no 'unsafe-inline' in style-src, and a nonce there that
#     matches script-src's (Turbo's progress-bar <style> reads it from
#     csp_meta_tag). This includes the pages that show diagrams (the OSCAL
#     overview, the help guides, the help drawer) since sparc-1iq: their
#     diagrams are pre-drawn SVG images, so no Mermaid <style> reaches the page;
#   * the static help 404 alone keeps the exception (InlineStyleException):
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

  # sparc-1iq — its relationship map is a pre-drawn SVG image.
  describe "the OSCAL overview" do
    before do
      sign_in_as(admin)
      get oscal_overview_path
    end

    it "answers and shows its diagram as an image" do
      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML(response.body).css("img.sparc-diagram").size).to eq(1)
    end

    it_behaves_like "a strict style-src"
  end

  # sparc-1iq — the help guides show their diagrams as images too.
  describe "a help guide page" do
    before do
      sign_in_as(admin)
      get help_guide_path("system-security-plans")
    end

    it "answers and shows its diagram as an image" do
      expect(response).to have_http_status(:ok)
      expect(Nokogiri::HTML(response.body).css("img.sparc-diagram").size).to eq(1)
    end

    it_behaves_like "a strict style-src"
  end

  # The drawer is inserted into the page that opened it and runs under THAT
  # page's CSP. Its diagrams are images, which img-src allows, so the drawer
  # shows them as the full guide does.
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

    it "shows each diagram as its image" do
      expect(response.body).not_to include("mermaid")
      expect(Nokogiri::HTML(response.body).css("img.sparc-diagram").size).to eq(1)
    end
  end

  describe "the help index" do
    before do
      sign_in_as(admin)
      get help_path
    end

    it_behaves_like "a strict style-src"
  end

  # The static help 404 is the one response that keeps the exception.
  describe "the help 404" do
    before do
      sign_in_as(admin)
      get help_guide_path("no-such-guide")
    end

    it "keeps 'unsafe-inline' in style-src, drops the style-src nonce, keeps the script-src nonce" do
      expect(response).to have_http_status(:not_found)
      expect(directive("style-src")).to include("'unsafe-inline'")
      expect(nonce_in(directive("style-src"))).to be_nil
      expect(nonce_in(directive("script-src"))).to be_present
    end
  end

  # A Turbo Drive visit swaps the body but keeps the previous document's CSP,
  # so a page with an exception would have to be reached, and left, by a full
  # page load. Since sparc-1iq no layout-rendered page has one.
  describe "Turbo Drive" do
    before { sign_in_as(admin) }

    def reload_meta? = response.body.include?('<meta name="turbo-visit-control" content="reload">')
    def drive_off?   = response.body.match?(/<body[^>]*data-turbo="false"/)

    it "stays on for the OSCAL overview, the guide pages and the home page" do
      [ oscal_overview_path, help_guide_path("system-security-plans"), root_path ].each do |path|
        get path
        expect(reload_meta?).to be(false), "#{path} forces a full reload"
        expect(drive_off?).to be(false), "#{path} turns Turbo Drive off"
      end
    end

    it "reloads the static 404 page in full when Turbo renders it" do
      expect(Rails.public_path.join("404.html").read).to include('<meta name="turbo-visit-control" content="reload">')
    end
  end
end
