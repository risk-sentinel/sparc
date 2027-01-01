# frozen_string_literal: true

require "rails_helper"

# sparc-1iq (ADR-0001, on the card): SPARC serves Bootstrap and cropperjs
# itself instead of loading them from a CDN. Each file is a byte-for-byte copy
# from the npm package at the version the layouts loaded before, recorded with
# its sha256 in lib/data/vendor/provenance.json (the lib/data/lucide pattern).
# This is the same guarantee the CDN tags' integrity hashes gave: a changed
# file fails here, before it ships. NIST 800-53 SI-7, SR-11.
RSpec.describe "Vendored front-end libraries (sparc-1iq)" do
  let(:provenance) { JSON.parse(Rails.root.join("lib/data/vendor/provenance.json").read) }
  let(:files) { provenance.fetch("packages").flat_map { _1.fetch("files") } }

  # Everything under the two vendored directories, apart from importmap's .keep.
  def vendored_files
    Dir.glob(Rails.root.join("vendor/{assets,javascript}/**/*")).select { File.file?(_1) }
       .map { Pathname.new(_1).relative_path_from(Rails.root).to_s }.reject { _1.end_with?("/.keep") }
  end

  it "records the packages and versions the layouts used before" do
    expect(provenance.fetch("packages").map { _1.slice("package", "version", "license") }).to eq(
      [
        { "package" => "bootstrap", "version" => "5.3.3", "license" => "MIT" },
        { "package" => "cropperjs", "version" => "1.6.2", "license" => "MIT" }
      ]
    )
  end

  it "keeps each vendored file byte-identical to the one recorded" do
    mismatched = files.reject { Digest::SHA256.file(Rails.root.join(_1["path"])).hexdigest == _1["sha256"] }
    expect(mismatched.map { _1["path"] }).to eq([])
  end

  it "vendors nothing that is not recorded" do
    expect(vendored_files.sort).to eq(files.map { _1["path"] }.sort)
  end

  # MIT: the one condition is that the notice travels with the copies.
  it "keeps each package's licence beside its files, byte-identical to the one recorded" do
    provenance.fetch("packages").each do |pkg|
      path = Rails.root.join(pkg.fetch("license_file"))
      expect(Digest::SHA256.file(path).hexdigest).to eq(pkg.fetch("license_sha256")), path.to_s
      expect(path.read).to start_with("The MIT License (MIT)")
    end
  end

  it "lists each package in the third-party notices" do
    notices = Rails.root.join("docs/compliance/THIRD_PARTY_NOTICES.md").read
    provenance.fetch("packages").each do |pkg|
      expect(notices).to include("`#{pkg['package']}`](https://www.npmjs.com/package/#{pkg['package']}) #{pkg['version']}")
      expect(notices).to include("`#{pkg['license_file']}`")
    end
  end

  it "names each file's tarball, its integrity and the file it was copied from" do
    provenance.fetch("packages").each do |pkg|
      expect(pkg["tarball"]).to eq("https://registry.npmjs.org/#{pkg['package']}/-/#{pkg['package']}-#{pkg['version']}.tgz")
      expect(pkg["integrity"]).to match(%r{\Asha512-[A-Za-z0-9+/]{86}==\z})
      expect(pkg["license_sha256"]).to match(/\A\h{64}\z/)
      expect(pkg["files"].map { _1["from"] }).to all(start_with("package/dist/"))
    end
  end

  # What the browser receives. The files are npm's bytes; Propshaft serves
  # them unchanged except one thing: Bootstrap's two files end with a
  # sourceMappingURL comment naming a .map that is not vendored, and Propshaft
  # drops the dangling reference (leaving the empty comment), so no browser
  # asks for a map that is not there. Nothing else may differ.
  it "serves each file as vendored, less only a dangling source-map reference" do
    assets = Rails.application.assets.load_path
    files.each do |f|
      vendored = Rails.root.join(f["path"]).binread
      served = assets.find(File.basename(f["path"])).compiled_content.b
      expect(served).to eq(vendored.sub(/#\s?sourceMappingURL=\S+/, "")), f["path"]
    end
    changed = files.reject { assets.find(File.basename(_1["path"])).compiled_content.b == Rails.root.join(_1["path"]).binread }
    expect(changed.map { _1["path"] }).to eq(%w[vendor/assets/stylesheets/bootstrap.min.css vendor/assets/javascripts/bootstrap.bundle.min.js])
  end

  # The CDN tags carried these sha384s as their integrity attributes; the
  # vendored files are the very bytes those tags accepted.
  it "vendors the bytes the CDN tags' integrity hashes accepted" do
    sri = {
      "vendor/assets/stylesheets/bootstrap.min.css" => "QWTKZyjpPEjISv5WaRU9OFeRpok6YctnYmDr5pNlyT2bRjXh0JMhjY6hW+ALEwIH",
      "vendor/assets/javascripts/bootstrap.bundle.min.js" => "YvpcrYf0tY3lHB60NNkmXc5s9fDVZLESaAA55NDzOxhy9GkcIdslK1eN7N6jIeHz",
      "vendor/assets/stylesheets/cropper.min.css" => "6LFfkTKLRlzFtgx8xsWyBdKGpcMMQTkv+dB7rAbugeJAu1Ym2q1Aji1cjHBG12Xh",
      "vendor/javascript/cropperjs.js" => "wGjZOvKnL9JWxMY59NPk+NqPOzE99IQINJQ/BMG3eKO5/fHvWf0+nfyTSUnaKuKm"
    }
    sri.each do |path, hash|
      expect(Digest::SHA384.base64digest(Rails.root.join(path).binread)).to eq(hash), path
    end
    expect(sri.keys.sort).to eq(files.map { _1["path"] }.sort)
  end
end
