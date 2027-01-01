# frozen_string_literal: true

# sparc-1iq — shows one of the app's own diagrams (lib/data/diagrams/sources)
# as the SVG image bin/render_diagrams drew from it. SPARC ships no Mermaid
# runtime; see DiagramLibrary.
module DiagramHelper
  # `name` is a constant in the view that calls this, never user input.
  # A source that was never drawn stays readable as its text, and is logged:
  # spec/lib/diagram_manifest_spec.rb fails on it first.
  def diagram_image(name)
    text = DiagramLibrary.source_text(name)
    diagram = DiagramLibrary.find(text)
    return tag.img(**DiagramLibrary.image_attributes(diagram)) if diagram

    Rails.logger.error("[DiagramHelper] #{name} has no drawn SVG; run bin/render_diagrams")
    tag.pre(text.strip, class: "sparc-diagram-undrawn")
  end
end
