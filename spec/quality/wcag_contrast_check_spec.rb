# frozen_string_literal: true

require "rails_helper"
require "open3"
require "stringio"
require Rails.root.join("bin/wcag_contrast_check.rb")

# #1447 — bin/wcag_contrast_check.rb checks the theme's colour pairs, and since
# #1447 the SAR enrich reference chip, but nothing ran it: no workflow and no
# spec. This runs it in the suite, so a colour that drops below AA fails CI.
#
# It also pins that the script reads each theme from its OWN block. The light
# token block's selector list now names a dark-theme selector (header buttons
# take the light tokens in both themes), and a plain text search for
# `[data-bs-theme="dark"]` found that first: the "dark" report then showed the
# light page colours and passed. The dark body background is the tell.
RSpec.describe WcagContrastCheck do
  let(:theme_css) { Rails.root.join("app/assets/stylesheets/sparc-theme.css").read }

  def run_check(*args, theme_file: described_class::THEME_FILE)
    out = StringIO.new
    status = described_class.main(args, out: out, theme_file: theme_file)
    [ out.string, status ]
  end

  # Runs the check against a copy of the theme edited by the block.
  def run_on_edited_theme(*args)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sparc-theme.css")
      File.write(path, yield(theme_css.dup))
      run_check(*args, theme_file: path)
    end
  end

  def report
    @report ||= run_check("--report").first
  end

  def section(title, text = report)
    text[/^## #{title}\n(.*?)(?=^## |\z)/m, 1] || raise("no '#{title}' section in the report")
  end

  def body_row(title)
    section(title).lines.grep(/^\| body text on body bg \|/).first || raise("no body row in #{title}")
  end

  def chip_rows(title, text = report)
    section(title, text).lines.grep(/reference chip text on its tint/)
  end

  it "passes AA in both themes" do
    output, status = run_check
    expect(status).to eq(0), output
    expect(output).to include("All AA contrast checks pass (light + dark)")
  end

  it "exits with the check's status when run as a script" do
    output, status = Open3.capture2e(RbConfig.ruby, Rails.root.join("bin/wcag_contrast_check.rb").to_s)
    expect(status.exitstatus).to eq(0), output
    expect(output).to include("All AA contrast checks pass (light + dark)")
  end

  it "reads the dark theme from the dark block, not the light one" do
    css = theme_css.gsub(%r{/\*.*?\*/}m, "")
    dark_bg = css[/^\[data-bs-theme="dark"\]\s*\{[^}]*?--bs-body-bg:\s*(#\h{6})/m, 1]
    expect(dark_bg).to be_present
    expect(body_row("Dark mode")).to include("`#{dark_bg}`")
    expect(body_row("Dark mode")).not_to eq(body_row("Light mode"))
  end

  it "measures the reference chip on both card surfaces, with its own colour in dark mode" do
    %w[Light Dark].each do |theme|
      rows = chip_rows("#{theme} mode")
      expect(rows.size).to eq(2), "#{theme}: #{rows.inspect}"
      rows.each { |row| expect(row).to match(/\|\s*\d+\.\d+\s+AA \|/) }
    end
    ink = ->(row) { row[/\| reference chip[^|]*\| `(#\h{6})`/, 1] }
    expect(ink.call(chip_rows("Dark mode").first)).not_to eq(ink.call(chip_rows("Light mode").first))
  end

  it "fails when the dark chip override is missing, so the light ink lands on dark cards" do
    output, status = run_on_edited_theme("--report") do |css|
      css.sub(/^\[data-bs-theme="dark"\] \.sparc-enrich-ref-chip \{[^}]*\}\n?/, "")
    end
    expect(status).to eq(1), output
    expect(output).to include("[dark] FAIL: reference chip text on its tint over sparc-surface")
    expect(output).not_to include("[light] FAIL")
  end

  it "fails when a dark-theme colour drops below AA" do
    output, status = run_on_edited_theme do |css|
      dark = css.index(/^\[data-bs-theme="dark"\]\s*\{/)
      css[0...dark] + css[dark..].sub(/--bs-body-color:\s*[^;]+;/, "--bs-body-color: #333333;")
    end
    expect(status).to eq(1), output
    expect(output).to include("[dark] FAIL: body text on body bg")
    expect(output).not_to include("[light] FAIL")
  end

  it "fails when the chip rule is gone rather than passing silently" do
    output, status = run_on_edited_theme do |css|
      css.gsub(/^(\[data-bs-theme="dark"\] )?\.sparc-enrich-ref-chip \{[^}]*\}/, "")
    end
    expect(status).to eq(1), output
    expect(output).to include("[light] FAIL: reference chip = RULE NOT FOUND")
    expect(output).to include("[dark] FAIL: reference chip = RULE NOT FOUND")
  end

  it "refuses a theme file with no dark block" do
    expect do
      run_on_edited_theme { |css| css.gsub(/^\[data-bs-theme="dark"\]\s*\{/, ".not-a-theme {") }
    end.to raise_error(described_class::ThemeParseError, /selector not found: \[data-bs-theme="dark"\]/)
  end
end
