# frozen_string_literal: true

require "rails_helper"
require "tmpdir"
require Rails.root.join("bin/prune-shadowed-gems.rb").to_s

# bin/prune-shadowed-gems.rb runs once, in the image build, on /usr/local. Here it
# runs on a small tree laid out the same way.
RSpec.describe PruneShadowedGems do
  around { |example| Dir.mktmpdir { |dir| @prefix = dir and example.run } }

  before do
    ship "debug", "1.11.0", executables: %w[rdbg]
    write "lib/ruby/gems/3.4.0/extensions/x86_64-linux/3.4.0/debug-1.11.0/debug/debug.so"
    write "bin/rdbg"
    write "bin/irb"
    bundle "rack", "3.2.0"
  end

  def write(path, text = "")
    target = File.join(@prefix, path)
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target, text)
  end

  def gemspec(name, version, attributes = {})
    { name: name, version: version, summary: "x", authors: %w[x] }.merge(attributes)
      .map { |key, value| "s.#{key} = #{value.inspect}" }
      .then { |lines| "Gem::Specification.new { |s| #{lines.join('; ')} }\n" }
  end

  def ship(name, version, attributes = {})
    write "lib/ruby/gems/3.4.0/specifications/#{name}-#{version}.gemspec", gemspec(name, version, attributes)
    write "lib/ruby/gems/3.4.0/gems/#{name}-#{version}/lib/#{name}.rb"
    write "lib/ruby/gems/3.4.0/cache/#{name}-#{version}.gem"
  end

  def ship_default(name, version, files)
    write "lib/ruby/gems/3.4.0/specifications/default/#{name}-#{version}.gemspec", gemspec(name, version, files: files)
  end

  def bundle(name, version)
    write "bundle/ruby/3.4.0/specifications/#{name}-#{version}.gemspec", gemspec(name, version)
  end

  # A SystemExit nothing expects would end the whole RSpec run, not fail an example.
  def prune
    described_class.run(@prefix)
  rescue SystemExit => e
    raise "build failed: #{e.message}"
  end

  # Files left under lib/ and bin/, as paths below the prefix.
  def left(name)
    Dir.glob("{lib,bin}/**/*", base: @prefix)
       .select { |path| path.include?(name) && File.file?(File.join(@prefix, path)) }
  end

  describe "a gem nothing at runtime loads (debug)" do
    it "removes every file of it, though the bundle has no copy" do
      expect { prune }.to output(/debug-1\.11\.0 \(not used at runtime\)/).to_stdout
      expect(left("debug") + left("rdbg")).to eq([])
    end

    it "leaves other commands alone" do
      expect { prune }.to output.to_stdout
      expect(left("irb")).to eq(%w[bin/irb])
    end

    it "removes nothing when Ruby no longer ships it" do
      FileUtils.rm_rf(Dir.glob("#{@prefix}/lib/ruby/gems/3.4.0/**/debug-1.11.0*"))
      expect { prune }.to output(/removed 0 gem\(s\)/).to_stdout
    end

    it "fails the build when its gemspec cannot be read" do
      write "lib/ruby/gems/3.4.0/specifications/debug-1.11.0.gemspec", "nil"
      expect { prune }.to raise_error(/build failed/).and output(/cannot read .*debug-1\.11\.0/).to_stderr
    end
  end

  describe "a gem the bundle also has" do
    it "is removed when the bundle's newest copy is at least as new" do
      ship "net-imap", "0.5.8"
      bundle "net-imap", "0.5.7"
      bundle "net-imap", "0.6.0"
      expect { prune }.to output(/net-imap-0\.5\.8 \(shadowed by net-imap-0\.6\.0\)/).to_stdout
      expect(left("net-imap")).to eq([])
    end

    it "is kept when the bundle's copy is older, and so is one the bundle lacks" do
      ship "rexml", "3.4.0"
      ship "rss", "0.3.1"
      bundle "rexml", "3.3.0"
      expect { prune }.to output(/cleared 3 cached/).to_stdout
      expect(left("rexml-3.4.0").size).to eq(2)
      expect(left("rss-0.3.1").size).to eq(2)
    end

    it "is kept when it is bundler" do
      ship "bundler", "2.6.7"
      bundle "bundler", "2.6.9"
      expect { prune }.to output.to_stdout
      expect(left("bundler-2.6.7").size).to eq(2)
    end
  end

  describe "a default gem" do
    before { write "lib/ruby/3.4.0/resolv.rb" }

    it "is removed, code and gemspec, when it is allowlisted and shadowed" do
      ship_default "resolv", "0.7.1", %w[ext/win32/resolv/extconf.rb resolv.rb]
      bundle "resolv", "0.7.2"
      expect { prune }.to output(/resolv-0\.7\.1 \(DEFAULT gem, .* 1 file\(s\) removed\)/).to_stdout
      expect(left("resolv")).to eq([])
    end

    it "is kept when it is not allowlisted, or not shadowed" do
      write "lib/ruby/3.4.0/erb.rb"
      ship_default "erb", "4.0.4", %w[erb.rb]
      ship_default "resolv", "0.7.1", %w[resolv.rb]
      bundle "erb", "6.0.0"
      expect { prune }.to output.to_stdout
      expect(left("erb").size).to eq(2)
      expect(left("resolv").size).to eq(2)
    end

    it "fails the build when its code is not where expected" do
      ship_default "resolv", "0.7.1", %w[elsewhere.rb]
      bundle "resolv", "0.7.2"
      expect { prune }.to raise_error(/build failed/).and output(/refusing to remove the gemspec/).to_stderr
      expect(left("resolv").size).to eq(2)
    end
  end

  it "refuses to run without Ruby's gems, or without a bundle" do
    FileUtils.rm_rf(File.join(@prefix, "bundle"))
    expect { prune }.to raise_error(/build failed/).and output(/no bundled gems found/).to_stderr
    FileUtils.rm_rf(File.join(@prefix, "lib"))
    expect { prune }.to raise_error(/build failed/).and output(/no Ruby gem specifications/).to_stderr
  end
end
