# frozen_string_literal: true

require "rails_helper"

# #1109 — markup built in JavaScript carries no style= attribute.
#
# style-src has no 'unsafe-inline', so a style= attribute is blocked wherever it
# comes from: a view, or a string a Stimulus controller assigns to innerHTML. The
# view half is held by spec/views/inline_style_ratchet_spec.rb; this is the
# JavaScript half, which that ratchet never scanned. A blocked attribute fails
# silently (the element just renders unstyled), so it is caught here instead.
#
# Writes through the CSSOM (element.style.x = ..., style.cssText = ...) are NOT
# governed by style-src and are allowed. setAttribute("style", ...) is
# governed, and is caught.
#
# NIST 800-53: SC-18, SI-10.
RSpec.describe "inline style in JavaScript-built markup (#1109)" do
  let(:js_root) { Rails.root.join("app/javascript") }

  # Comments are stripped first: several controllers explain, in prose, the
  # `style="display: none;"` attributes the sweep removed.
  def code_without_comments(src)
    src.gsub(%r{/\*.*?\*/}m, "").gsub(%r{(^|[^:\\])//[^\n]*}, '\1')
  end

  def offenders
    Dir.glob(js_root.join("**/*.js")).flat_map do |path|
      code = code_without_comments(File.read(path))
      rel = path.sub("#{Rails.root}/", "")
      code.each_line.with_index(1).filter_map do |line, n|
        next unless line.match?(/\bstyle\s*=\s*\\?["'`]/) || line.match?(/setAttribute\(\s*["'`]style["'`]/)

        "#{rel}:#{n}: #{line.strip[0, 120]}"
      end
    end
  end

  it "finds no style= attribute or setAttribute('style') in app/javascript" do
    expect(offenders).to be_empty, lambda {
      "#{offenders.size} style attribute(s) in JavaScript-built markup; CSP blocks them " \
        "silently. Use a class from sparc-theme.css:\n  " + offenders.join("\n  ")
    }
  end

  # The guard must be able to fail, or it proves nothing.
  it "detects a style= attribute in a template literal" do
    sample = "el.innerHTML = `<div style=\"color: red\">x</div>`"
    expect(code_without_comments(sample)).to match(/\bstyle\s*=\s*\\?["'`]/)
  end

  it "ignores one mentioned in a comment" do
    sample = "// the panel started as `style=\"display: none;\"`\nconst a = 1"
    expect(code_without_comments(sample)).not_to match(/\bstyle\s*=\s*\\?["'`]/)
  end
end
