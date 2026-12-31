# frozen_string_literal: true

require "rails_helper"
require "open3"
require "rbconfig"
require "tmpdir"

# bin/prune-shadowed-gems.rb runs once, in the image build, on fixed paths under
# /usr/local. Here a copy of it runs on a small tree laid out the same way.
RSpec.describe "bin/prune-shadowed-gems.rb" do
  around { |example| Dir.mktmpdir { |dir| @prefix = dir and example.run } }

  before do
    ship "debug", "1.11.0"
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

  def gemspec(name, version)
    executables = name == "debug" ? %w[rdbg] : []
    "Gem::Specification.new { |s| s.name = #{name.inspect}; s.version = #{version.inspect}; " \
      "s.summary = 'x'; s.authors = ['x']; s.executables = #{executables.inspect} }\n"
  end

  def ship(name, version)
    write "lib/ruby/gems/3.4.0/specifications/#{name}-#{version}.gemspec", gemspec(name, version)
    write "lib/ruby/gems/3.4.0/gems/#{name}-#{version}/lib/#{name}.rb"
    write "lib/ruby/gems/3.4.0/cache/#{name}-#{version}.gem"
  end

  def bundle(name, version)
    write "bundle/ruby/3.4.0/specifications/#{name}-#{version}.gemspec", gemspec(name, version)
  end

  def prune
    script = Rails.root.join("bin/prune-shadowed-gems.rb").read.gsub("/usr/local", @prefix)
    write "prune.rb", script
    Open3.capture2e(RbConfig.ruby, File.join(@prefix, "prune.rb"))
  end

  def left(name)
    Dir.glob("#{@prefix}/{lib,bin}/**/*").select { |path| File.file?(path) && path.include?(name) }
  end

  it "removes every file of the debug gem, which the bundle does not have" do
    output, status = prune

    expect(status).to be_success, output
    expect(left("debug") + left("rdbg")).to eq([])
    expect(output).to include("debug-1.11.0 (not used at runtime")
  end

  it "keeps any other gem the bundle does not have, and other commands" do
    ship "rss", "0.3.1"
    output, status = prune

    expect(status).to be_success, output
    expect(left("rss-0.3.1").size).to eq(2)
    expect(left("bin/irb").size).to eq(1)
  end

  it "still removes a gem the bundle has at a newer version, and keeps one it has older" do
    ship "net-imap", "0.5.8"
    ship "rexml", "3.4.0"
    bundle "net-imap", "0.6.0"
    bundle "rexml", "3.3.0"
    output, status = prune

    expect(status).to be_success, output
    expect(left("net-imap")).to eq([])
    expect(left("rexml-3.4.0").size).to eq(2)
  end

  it "succeeds when Ruby no longer ships debug" do
    FileUtils.rm_rf(Dir.glob("#{@prefix}/lib/ruby/gems/3.4.0/**/debug-1.11.0*"))
    output, status = prune

    expect(status).to be_success, output
  end
end
