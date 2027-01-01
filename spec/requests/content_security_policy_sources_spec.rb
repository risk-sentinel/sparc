# frozen_string_literal: true

require "rails_helper"

# sparc-1iq (ADR-0001, on the card): the CSP allows SPARC's own origin and
# nothing else for the sources a page loads on its own. No CDN, and img-src no
# longer allows any https: origin. data: stays only where a measured need
# exists:
#   * img-src: Bootstrap's and cropper's stylesheets draw 24 images from data:
#     URIs (form-select chevrons, the close button, the crop grid), and the
#     avatar crop previews the chosen photo as a data: URL;
#   * font-src: no stylesheet declares an @font-face, so no data: font.
# NIST 800-53: SC-7 (boundary protection), SC-18, SR-11.
RSpec.describe "CSP source lists (sparc-1iq)", type: :request do
  def directive(name)
    response.headers["Content-Security-Policy"].to_s[/(?:\A|;\s*)#{name}\s([^;]*)/, 1].to_s.split
  end

  # The nonce is per request; the lists are compared with it masked.
  def sources(name) = directive(name).map { _1.sub(/\A'nonce-[^']+'\z/, "'nonce'") }

  shared_examples "allows SPARC's own origin only" do
    it "lists exactly the sources each directive needs" do
      expect(sources("default-src")).to eq([ "'self'" ])
      expect(sources("script-src")).to eq([ "'self'", "'nonce'" ])
      expect(sources("font-src")).to eq([ "'self'" ])
      expect(sources("img-src")).to eq([ "'self'", "data:" ])
      expect(sources("connect-src")).to eq([ "'self'" ])
      expect(sources("object-src")).to eq([ "'none'" ])
    end

    # The directives that govern what a page fetches. form-action is not one:
    # on the sign-in page it lists the operator's IdPs, where a sign-in form
    # the user submits is sent (SessionsController, #593).
    it "names no other origin in any fetch directive" do
      fetch = %w[default-src script-src style-src font-src img-src connect-src media-src frame-src worker-src manifest-src]
      origins = fetch.flat_map { directive(_1) }.grep(%r{\A(?:https?:|//)|\.[a-z]{2,}\z}i)
      expect(origins).to eq([])
    end
  end

  context "on the sign-in page" do
    before { get "/login" }

    include_examples "allows SPARC's own origin only"

    it "keeps a strict style-src" do
      expect(sources("style-src")).to eq([ "'self'", "'nonce'" ])
    end
  end

  context "signed in, on the home page" do
    before do
      sign_in_as(create(:user))
      get root_path
    end

    include_examples "allows SPARC's own origin only"

    it "keeps a strict style-src" do
      expect(sources("style-src")).to eq([ "'self'", "'nonce'" ])
    end
  end

  # InlineStyleException: the static help 404 styles itself, so its style-src
  # gains 'unsafe-inline' and loses the nonce, and still names no CDN.
  context "on the help 404" do
    before do
      sign_in_as(create(:user))
      get help_guide_path("no-such-guide")
    end

    include_examples "allows SPARC's own origin only"

    it "allows inline styles from SPARC alone" do
      expect(response).to have_http_status(:not_found)
      expect(sources("style-src")).to eq([ "'self'", "'unsafe-inline'" ])
    end
  end
end
