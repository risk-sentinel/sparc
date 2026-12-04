# frozen_string_literal: true

# #1109 — the help drawer's copy of a guide.
module HelpHelper
  DRAWER_DIAGRAM_LINK_TEXT = "View this diagram in the full guide"

  # The drawer shows a guide INSIDE whatever page opened it, under that page's
  # CSP, whose style-src has no 'unsafe-inline'. Mermaid styles each diagram's
  # SVG with an inline <style>, which that CSP blocks, so a diagram would draw as
  # black boxes. The full guide page carries the inline-style exception
  # (HelpController, InlineStyleException); the drawer links to it instead.
  #
  # `guide.html` is already sanitised by UserGuideLibrary. The only markup added
  # here is a paragraph and a link whose href is a route helper's output and
  # whose text is a constant, so the result is still safe to render.
  def drawer_guide_html(guide)
    frag = Nokogiri::HTML5.fragment(guide.html.to_s)
    diagrams = frag.css("div.mermaid")
    return guide.html if diagrams.empty?

    diagrams.each do |div|
      p = frag.document.create_element("p", class: "sparc-guide-diagram-link")
      a = frag.document.create_element("a", href: help_guide_path(guide.slug), "data-turbo-frame": "_top")
      a.content = DRAWER_DIAGRAM_LINK_TEXT
      p.add_child(a)
      div.replace(p)
    end
    frag.to_html.html_safe # sanitised input; the added markup is constant (see above)
  end
end
