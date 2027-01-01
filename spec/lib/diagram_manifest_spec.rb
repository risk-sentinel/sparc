# frozen_string_literal: true

require "rails_helper"

# sparc-1iq (ADR-0001, on the card): SPARC ships no Mermaid runtime. Every
# diagram a page shows is drawn ahead of time by bin/render_diagrams into a
# committed SVG, recorded in lib/data/diagrams/manifest.json against the sha256
# of its Mermaid source. These examples are the check that the two never drift:
# an edited diagram that was not redrawn has no entry and fails here, naming
# the source to redraw. The check compares hashes, never a fresh render, so it
# gives the same answer on every machine.
RSpec.describe DiagramLibrary do
  let(:manifest) { JSON.parse(File.read(described_class::MANIFEST_PATH)) }
  let(:entries) { manifest.fetch("diagrams") }
  let(:sources) { described_class.sources }

  def sha256(path) = Digest::SHA256.file(path).hexdigest

  it "finds every diagram the app renders: 14 guides and the OSCAL overview" do
    expect(sources.map(&:name)).to match_array(
      %w[
        guide-administration-1 guide-assessment-plans-1 guide-assessment-results-1
        guide-authorization-boundaries-1 guide-compliance-library-1 guide-component-definitions-1
        guide-connections-and-received-documents-1 guide-control-catalogs-and-baselines-1
        guide-converters-and-imports-1 guide-evidence-and-attestations-1 guide-getting-oriented-1
        guide-poam-1 guide-security-keys-1 guide-system-security-plans-1 oscal-overview
      ]
    )
  end

  it "has an entry for each source's current text (run bin/render_diagrams after editing one)" do
    recorded = entries.to_h { [ _1["name"], _1["source_sha256"] ] }
    stale = sources.reject { recorded[_1.name] == described_class.digest(_1.text) }.map(&:location)
    expect(stale).to eq([])
  end

  it "records no diagram that no longer has a source" do
    expect(entries.map { _1["name"] } - sources.map(&:name)).to eq([])
  end

  it "keeps each committed SVG byte-identical to the one recorded" do
    mismatched = entries.reject do |e|
      path = described_class::IMAGE_DIR.join(e["svg"])
      path.file? && sha256(path) == e["svg_sha256"]
    end
    expect(mismatched.map { _1["svg"] }).to eq([])
    expect(Dir.children(described_class::IMAGE_DIR).sort).to eq(entries.map { _1["svg"] }.sort)
  end

  it "gives each diagram alt text from its source's accTitle and accDescr" do
    sources.each do |source|
      alt = described_class.alt_text(source.text)
      expect(alt).to be_present, "#{source.location} needs accTitle: and accDescr: lines"
      expect(entries.find { _1["name"] == source.name }&.fetch("alt")).to eq(alt)
    end
  end

  it "draws SVGs that load nothing and run nothing" do
    entries.each do |e|
      svg = File.read(described_class::IMAGE_DIR.join(e["svg"]))
      # Namespace URIs (xmlns="http://www.w3.org/2000/svg") are names, not fetches.
      fetches = svg.scan(/(?:href|src)\s*=\s*["']([^"']+)["']/).flatten + svg.scan(/url\(\s*["']?([^"')]+)/).flatten +
                svg.scan(/@import\s+["']?([^"';]+)/).flatten
      expect(fetches.reject { _1.start_with?("#") }).to eq([]), "#{e['svg']} references #{fetches.inspect}"
      expect(svg).not_to match(/<script|<foreignObject|\son\w+\s*=/i)
    end
  end

  it "pins the renderer it was drawn with" do
    renderer = manifest.fetch("renderer")
    expect(renderer.slice("package", "version")).to eq("package" => "mermaid", "version" => "11.16.0")
    expect(renderer.fetch("integrity")).to start_with("sha512-")
    expect(entries.map { _1["mermaid_version"] }.uniq).to eq([ "11.16.0" ])
  end

  describe ".find" do
    it "returns the drawn diagram for a source, whatever its line endings or surrounding blank lines" do
      source = sources.first
      found = described_class.find("\n#{source.text.gsub("\n", "\r\n")}\n\n")
      expect(found&.name).to eq(source.name)
    end

    it "returns nil for text that was never drawn" do
      expect(described_class.find("flowchart LR\n  A --> B")).to be_nil
    end
  end

  describe ".alt_text" do
    it "joins accTitle and accDescr" do
      text = "flowchart LR\n  accTitle: Sign-in flow.\n  accDescr: You enroll a key, then tap it to sign in.\n  A --> B"
      expect(described_class.alt_text(text)).to eq("Sign-in flow. You enroll a key, then tap it to sign in.")
    end

    it "is nil when either line is missing" do
      expect(described_class.alt_text("flowchart LR\n  accTitle: Only a title\n  A --> B")).to be_nil
    end
  end
end
