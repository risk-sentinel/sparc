# frozen_string_literal: true

require "rails_helper"

# #1109 — the drawer runs under the opening page's CSP, which blocks Mermaid's
# inline <style>, so its diagrams become links to the full guide.
RSpec.describe HelpHelper, type: :helper do
  describe "#drawer_guide_html" do
    def guide(html)
      UserGuideLibrary::Guide.new(slug: "poam", title: "POA&M", html: html.html_safe)
    end

    it "replaces each Mermaid diagram with a link to the full guide" do
      out = helper.drawer_guide_html(guide(%(<p>Before</p><div class="mermaid">graph TD; A--&gt;B</div><p>After</p>)))
      doc = Nokogiri::HTML5.fragment(out)

      expect(doc.css("div.mermaid")).to be_empty
      link = doc.at_css("p.sparc-guide-diagram-link a")
      expect(link["href"]).to eq(helper.help_guide_path("poam"))
      expect(link["data-turbo-frame"]).to eq("_top")
      expect(link.text).to eq(HelpHelper::DRAWER_DIAGRAM_LINK_TEXT)
      expect(doc.css("p").map(&:text)).to include("Before", "After")
    end

    it "returns a guide with no diagram unchanged" do
      html = "<p>No diagrams here.</p>"
      expect(helper.drawer_guide_html(guide(html))).to eq(html)
    end
  end
end
