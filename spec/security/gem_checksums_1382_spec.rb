# frozen_string_literal: true

require "rails_helper"

# #1382 — every gem is verified against a recorded SHA-256 at install.
#
# Bundler (2.6+) refuses a gem whose hash differs from the lockfile's
# CHECKSUMS entry. The protection exists only while the section does: a
# lockfile regenerated without it (an older Bundler, a hand-merge, a tool that
# drops unknown sections) installs every gem unverified again, and nothing
# else would notice. This spec is that notice.
#
# NIST SP 800-53 Rev 5: SI-7 (software integrity), SR-11 (component
# authenticity), CM-14 (signed/verified components).
RSpec.describe "Gemfile.lock gem checksums (#1382)" do
  let(:lockfile) { Rails.root.join("Gemfile.lock").read }
  let(:locked_specs) do
    lockfile.scan(/^    ([\w.-]+) \(([^)]+)\)$/).map { |name, version| "#{name} (#{version})" }
  end
  let(:checksum_lines) do
    section = lockfile[/^CHECKSUMS\n(.*?)(?:\n\n|\z)/m, 1]
    section ? section.lines.map(&:strip) : []
  end

  it "has a CHECKSUMS section" do
    expect(lockfile).to match(/^CHECKSUMS$/)
  end

  it "records a SHA-256 for every locked gem, platform variants included" do
    expect(locked_specs).not_to be_empty
    recorded = checksum_lines.map { |line| line.sub(/ sha256=.*\z/, "") }
    expect(locked_specs - recorded).to eq([])
  end

  it "records only well-formed SHA-256 values" do
    malformed = checksum_lines.reject { |line| line.match?(/\A[\w.-]+ \([^)]+\) sha256=[0-9a-f]{64}\z/) }
    expect(malformed).to eq([])
  end

  it "is locked by a Bundler that enforces checksums (2.6 or later)" do
    bundled_with = lockfile[/^BUNDLED WITH\n\s+(\S+)/, 1]
    expect(Gem::Version.new(bundled_with)).to be >= Gem::Version.new("2.6")
  end
end
