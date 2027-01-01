# frozen_string_literal: true

require "rails_helper"

# The front-end libraries' integrity, as the page renders them.
#
# Until sparc-1iq, Bootstrap, cropperjs and Mermaid came from cdn.jsdelivr.net
# with an integrity hash on each tag, so the browser refused a file that a
# compromised CDN served. SPARC now serves its own vendored copies of those
# files (lib/data/vendor/provenance.json; spec/lib/vendored_libraries_spec.rb
# checks each sha256, and what is served), so integrity is checked before the
# file ships rather than in the browser. What this spec pins is that the page actually uses those copies:
# no tag and no importmap entry points off-site, and each library resolves to
# SPARC's own fingerprinted asset. Read from the page as rendered, on the
# sign-in layout and the signed-in one. NIST SI-7, SR-11.
RSpec.describe "Front-end library delivery", type: :request do
  def page
    Nokogiri::HTML(response.body)
  end

  def importmap
    JSON.parse(page.at_css("script[type='importmap']").text)
  end

  def asset(name) = ActionController::Base.helpers.asset_path(name)

  shared_examples "serves its libraries from SPARC" do
    it "loads Bootstrap's stylesheet and script bundle from SPARC" do
      expect(page.css("link[rel='stylesheet']").map { _1["href"] }).to include(asset("bootstrap.min.css"))
      script = page.at_css("script[src='#{asset('bootstrap.bundle.min.js')}']")
      expect(script&.[]("defer")).not_to be_nil
    end

    it "has no off-site script, stylesheet or module tag" do
      tags = page.css("script[src^='http'], script[src^='//'], link[href^='http'], link[href^='//']")
                 .reject { _1["rel"].to_s.split.intersect?(%w[canonical alternate]) }
      expect(tags.map { _1["src"] || _1["href"] }).to eq([])
    end

    it "has no off-site module in the importmap" do
      expect(importmap["imports"].values.grep(%r{\A(?:https?:)?//})).to eq([])
    end
  end

  context "on the sign-in page" do
    before { get "/login" }

    include_examples "serves its libraries from SPARC"
  end

  context "signed in" do
    before do
      sign_in_as(create(:user))
      get "/"
    end

    include_examples "serves its libraries from SPARC"

    it "maps the cropperjs module to SPARC's copy" do
      expect(importmap.dig("imports", "cropperjs")).to eq(asset("cropperjs.js"))
    end

    it "loads cropperjs's stylesheet from SPARC" do
      expect(page.css("link[rel='stylesheet']").map { _1["href"] }).to include(asset("cropper.min.css"))
    end
  end
end
