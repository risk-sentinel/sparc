# frozen_string_literal: true

require "rails_helper"
require "open3"

# #1447 — bin/wcag_contrast_check.rb checks the theme's colour pairs, and since
# #1447 the SAR enrich reference chip, but nothing ran it: no workflow and no
# spec. This runs it in the suite, so a colour that drops below AA fails CI.
#
# It also pins that the script reads each theme from its OWN block. The light
# token block's selector list now names a dark-theme selector (header buttons
# take the light tokens in both themes), and a plain text search for
# `[data-bs-theme="dark"]` found that first: the "dark" report then showed the
# light page colours and passed. The dark body background is the tell.
RSpec.describe "bin/wcag_contrast_check.rb (#1447)" do
  def run_check(*args)
    Open3.capture2e(RbConfig.ruby, Rails.root.join("bin/wcag_contrast_check.rb").to_s, *args)
  end

  def report
    @report ||= run_check("--report").first
  end

  def section(title)
    report[/^## #{title}\n(.*?)(?=^## |\z)/m, 1] or raise "no '#{title}' section in the report"
  end

  it "passes AA in both themes" do
    output, status = run_check
    expect(status).to be_success, output
    expect(output).to include("All AA contrast checks pass (light + dark)")
  end

  def body_row(title)
    section(title).lines.grep(/^\| body text on body bg \|/).first or raise "no body row in #{title}"
  end

  def chip_rows(title)
    section(title).lines.grep(/reference chip text on its tint/)
  end

  it "reads the dark theme from the dark block, not the light one" do
    css = Rails.root.join("app/assets/stylesheets/sparc-theme.css").read.gsub(%r{/\*.*?\*/}m, "")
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
end
