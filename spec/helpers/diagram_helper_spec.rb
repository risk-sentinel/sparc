# frozen_string_literal: true

require "rails_helper"

# sparc-1iq — the app's own diagrams, shown as their pre-drawn SVG image.
RSpec.describe DiagramHelper, type: :helper do
  describe "#diagram_image" do
    it "shows the drawn SVG with its alt text" do
      img = Nokogiri::HTML5.fragment(helper.diagram_image("oscal-overview")).at_css("img")
      text = DiagramLibrary.source_text("oscal-overview")

      expect(img["src"]).to eq(helper.image_path("diagrams/oscal-overview.svg"))
      expect(img["alt"]).to eq(DiagramLibrary.alt_text(text))
      expect(img["class"]).to eq("sparc-diagram")
    end

    it "shows a source that was never drawn as its text, and logs it" do
      allow(DiagramLibrary).to receive(:source_text).with("undrawn").and_return("flowchart LR\n  A --> B\n")
      allow(Rails.logger).to receive(:error)

      html = Nokogiri::HTML5.fragment(helper.diagram_image("undrawn"))

      expect(html.css("img")).to be_empty
      expect(html.at_css("pre.sparc-diagram-undrawn").text).to eq("flowchart LR\n  A --> B")
      expect(Rails.logger).to have_received(:error).with(/undrawn has no drawn SVG/)
    end
  end
end
