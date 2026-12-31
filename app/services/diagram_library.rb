# frozen_string_literal: true

# sparc-1iq (ADR-0001, on the card): SPARC's pages make no automatic
# third-party requests, and ship no Mermaid runtime. Each diagram a page shows
# is drawn ahead of time by bin/render_diagrams into an SVG committed under
# app/assets/images/diagrams/, and shown with <img>.
#
# This is the ONE place that maps a diagram's Mermaid source to its SVG. The
# manifest (lib/data/diagrams/manifest.json) keys each SVG by the sha256 of its
# source, so a diagram edited and not redrawn has no entry:
# spec/lib/diagram_manifest_spec.rb fails and names it.
#
# Where the sources live:
#   * the help guides' ```mermaid blocks, in wiki/User-Guide-*.md, which the
#     GitHub wiki also renders;
#   * the app's own diagrams, as lib/data/diagrams/sources/<name>.mmd.
#
# NIST 800-53: SC-7 (no third-party origin), SC-18 (no mobile code for diagrams),
# SI-7 (each SVG matches its recorded sha256).
class DiagramLibrary
  MANIFEST_PATH = Rails.root.join("lib/data/diagrams/manifest.json")
  SOURCE_DIR    = Rails.root.join("lib/data/diagrams/sources")
  IMAGE_DIR     = Rails.root.join("app/assets/images/diagrams")

  # One drawn diagram. `svg` is the file name under IMAGE_DIR.
  Diagram = Data.define(:name, :svg, :alt)
  # One diagram source. `location` is the repository path it came from.
  Source = Data.define(:name, :location, :text)

  class << self
    # The hash a diagram is recorded under. Line endings and surrounding blank
    # lines do not change a diagram, so they do not change its hash.
    def digest(text)
      Digest::SHA256.hexdigest(normalize(text))
    end

    def normalize(text)
      "#{text.to_s.gsub(/\r\n?/, "\n").strip}\n"
    end

    # The drawn diagram for this source, or nil if it was never drawn.
    def find(text)
      entries[digest(text)]
    end

    # The ONE definition of how a drawn diagram is shown: the attributes of its
    # <img>. UserGuideLibrary and DiagramHelper both build from it. The SVG
    # carries its own size; the page's CSS shrinks it to fit.
    def image_attributes(diagram)
      {
        src: ActionController::Base.helpers.image_path("diagrams/#{diagram.svg}"),
        alt: diagram.alt,
        class: "sparc-diagram",
        loading: "lazy"
      }
    end

    # The Mermaid source of one of the app's own diagrams, by name. Names are
    # constants in the code that shows them, never user input.
    def source_text(name)
      File.read(SOURCE_DIR.join("#{name}.mmd"))
    end

    # Every diagram the app renders.
    def sources
      UserGuideLibrary.diagram_sources + app_sources
    end

    # Mermaid's own accessibility fields, `accTitle:` and `accDescr:`, joined
    # into the <img> alt text. nil when either is missing.
    def alt_text(text)
      title = text.to_s[/^\s*accTitle:\s*(.+)$/, 1]&.strip
      descr = text.to_s[/^\s*accDescr:\s*(.+)$/, 1]&.strip
      return nil if title.blank? || descr.blank?

      "#{title.delete_suffix('.')}. #{descr}"
    end

    private

    def app_sources
      Dir.glob(SOURCE_DIR.join("*.mmd")).sort.map do |path|
        Source.new(name: File.basename(path, ".mmd"),
                   location: Pathname.new(path).relative_path_from(Rails.root).to_s,
                   text: File.read(path))
      end
    end

    # source sha256 => Diagram. Read once per process outside development,
    # because the set is fixed at build time.
    def entries
      return build_entries if Rails.env.development?

      @entries ||= build_entries
    end

    def build_entries
      JSON.parse(File.read(MANIFEST_PATH)).fetch("diagrams").to_h do |e|
        [ e.fetch("source_sha256"), Diagram.new(name: e.fetch("name"), svg: e.fetch("svg"), alt: e.fetch("alt")) ]
      end
    end
  end
end
