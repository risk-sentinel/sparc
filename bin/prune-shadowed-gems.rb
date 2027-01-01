#!/usr/bin/env ruby
# frozen_string_literal: true

# Image hardening (#862): remove Ruby-shipped "bundled gems" that the
# application's own bundle already shadows with an equal-or-newer version.
#
# Why this exists
# ---------------
# Ruby ships a set of bundled gems under /usr/local/lib/ruby/gems/<abi>/gems.
# When the Gemfile pins a newer version, Bundler resolves the copy under
# /usr/local/bundle and the Ruby-shipped tree is never loaded — but it stays on
# disk, and every container scanner correctly reports its CVEs. That produced a
# standing set of false_positive dispositions in
# docs/compliance/sparc-findings.yml whose entire content was "present but
# shadowed" (net-imap 0.5.8 carried three CRITICALs on exactly this basis).
#
# Explaining a vulnerable artifact every 30 days is worse than not shipping it.
# This deletes the shadowed copy so the finding stops existing rather than being
# perpetually re-justified.
#
# What this deliberately does NOT touch
# -------------------------------------
# DEFAULT gems (specifications/default/*.gemspec — erb, zlib, and ~56 others),
# EXCEPT the few named in PRUNE_DEFAULT_GEMS below.
#
# Their code IS the Ruby standard library living in /usr/local/lib/ruby/<abi>;
# deleting only the gemspec would hide the package from scanners while leaving
# the vulnerable code in place, which is falsifying the scan rather than
# hardening the image.
#
# The original rule here also said "removing the code would break `require`".
# That is true in general and FALSE for a default gem the bundle replaces
# outright — measured, not assumed, before resolv was allowlisted. So the
# exception is per-gem and earned, never a blanket policy; see the allowlist.
#
# Safety rule
# -----------
# A gem is removed only when the bundle contains the SAME gem at a version >=
# the Ruby-shipped one. Anything with no bundle counterpart is left alone, except
# the few named in PRUNE_UNUSED_GEMS below, and KEEP_ALWAYS is an explicit
# backstop for gems the toolchain needs outside Bundler.

require "rubygems"
require "fileutils"

# Never remove, even if shadowed — needed outside Bundler.
KEEP_ALWAYS = %w[bundler].freeze
GEMSPEC_EXT = ".gemspec"

# DEFAULT gems that may also be pruned, by explicit name (#1065 follow-up).
#
# The block above says default gems are not touched, and that stays the rule:
# their code IS the standard library, so removing it is only safe when the bundle
# ships a COMPLETE replacement that Bundler already resolves to. That is a
# per-gem fact, not a policy — a C-extension default gem like `json` keeps
# compiled objects under /usr/local/lib/ruby/<abi>/<arch>/ that the bundle copy
# does not replace file-for-file, so a blanket flip would be reckless.
#
# So this is an ALLOWLIST, and a name earns its place here only by measurement.
#
# resolv — added 2026-09-03. Ruby 3.4.10 ships 0.7.1 on disk, which
# CVE-2026-80212/-80213 (published 2026-08-29) made vulnerable, and there is no
# newer Ruby to move to; #1065 was closed by moving 3.4.4 -> 3.4.10 and that
# route is exhausted. (Ruby 3.4.12, #1333, now ships the patched 0.7.2; the
# entry stays, since the bundle's 0.7.2 still shadows it.) The Gemfile already pins `resolv >= 0.7.2` so the LOADED
# copy is patched, leaving a vulnerable copy on disk purely for scanners to find
# — a standing CRITICAL/HIGH against a `high: 0` ratchet.
#
# Measured in the shipping image before adding it:
#   * `require "resolv"` under Bundler already resolves to
#     /usr/local/bundle/ruby/3.4.0/gems/resolv-0.7.2/lib/resolv.rb, NOT the
#     stdlib copy — so nothing loads the vulnerable file today
#   * the default gemspec owns exactly ["ext/win32/resolv/extconf.rb",
#     "resolv.rb"] — pure Ruby, no compiled artifact on linux
#   * with both removed, `require "resolv"` still loads 0.7.2, `Resolv::DNS.new`
#     works, and the app boots AND eager-loads; an untouched control image fails
#     and succeeds at exactly the same points
#
# This removes the vulnerable CODE, not just its gemspec. Deleting the gemspec
# alone would hide the package from scanners while leaving the flaw in place,
# which is falsifying the scan — see the header.
#
# THE COST, stated plainly: a BARE `require "resolv"` — outside Bundler, where
# /usr/local/bundle is not on GEM_PATH — now raises LoadError instead of loading
# the stdlib copy. Measured in the built image. That is acceptable here because
# this image exists to run one Rails application and every entry point goes
# through `bundle exec`, where `require "resolv"` resolves to 0.7.2. It would NOT
# be acceptable in a general-purpose Ruby image, and it is the thing to re-check
# before allowlisting any further gem.
PRUNE_DEFAULT_GEMS = %w[resolv].freeze

# Bundled gems removed although the production bundle has no copy, by explicit
# name. A name belongs here only if nothing at runtime loads the gem.
#
# debug: Ruby 3.4.13 ships 1.11.0, which GHSA-7r39-x8rp-x2hf and
# GHSA-wg5r-4h8f-3w25 (critical, fixed in 1.11.2) affect. The Gemfile has debug
# for development and test only, and config/initializers/debug.rb requires it only
# if the bundle loaded it. A debugger has no use in this image, so it stays out
# whatever version Ruby ships. The cost: `rdbg`, and `debug` inside irb, do not
# work in the container.
PRUNE_UNUSED_GEMS = %w[debug].freeze

module PruneShadowedGems
  module_function

  def run(prefix = "/usr/local")
    spec_dirs = Dir.glob("#{prefix}/lib/ruby/gems/*/specifications")
    abort "prune-shadowed-gems: no Ruby gem specifications directory found" if spec_dirs.empty?

    bundle_specs = newest_in_bundle(prefix)
    abort "prune-shadowed-gems: no bundled gems found under #{prefix}/bundle — refusing to run" if bundle_specs.empty?

    removed = spec_dirs.flat_map do |spec_dir|
      prune_bundled_gems(spec_dir, bundle_specs, File.join(prefix, "bin")) + prune_default_gems(spec_dir, bundle_specs)
    end
    cleared = spec_dirs.sum { |spec_dir| clear_cached_archives(spec_dir) }

    puts "prune-shadowed-gems: removed #{removed.size} gem(s)"
    removed.each { |line| puts "  - #{line}" }
    puts "prune-shadowed-gems: cleared #{cleared} cached .gem archive(s)"
  end

  # [ gemspec path, "name-version", name, version ] for each gemspec in a directory.
  def gemspecs(dir)
    Dir.glob(File.join(dir, "*#{GEMSPEC_EXT}")).sort.filter_map do |path|
      base = File.basename(path, GEMSPEC_EXT)
      name, version = base.match(/\A(.+)-([0-9][^-]*)\z/)&.captures
      [ path, base, name, Gem::Version.new(version) ] if name && Gem::Version.correct?(version)
    end
  end

  def newest_in_bundle(prefix)
    Dir.glob("#{prefix}/bundle/ruby/*/specifications").flat_map { |dir| gemspecs(dir) }
       .group_by { |_path, _base, name, _version| name }
       .transform_values { |specs| specs.map(&:last).max }
  end

  # False when the bundle has no counterpart (the Ruby copy is the only copy) or
  # an older one (do not strand the newer code).
  def shadowed?(name, shipped, bundle_specs)
    bundle_specs.key?(name) && bundle_specs[name] >= shipped
  end

  def prune_bundled_gems(spec_dir, bundle_specs, bin_dir)
    gemspecs(spec_dir).filter_map do |spec, base, name, shipped|
      next if KEEP_ALWAYS.include?(name)

      if PRUNE_UNUSED_GEMS.include?(name)
        remove_extension_and_commands(spec, base, bin_dir)
        reason = "not used at runtime"
      elsif shadowed?(name, shipped, bundle_specs)
        reason = "shadowed by #{name}-#{bundle_specs[name]}"
      else
        next
      end

      FileUtils.rm_rf(File.join(File.dirname(spec_dir), "gems", base))
      FileUtils.rm_f(spec)
      "#{base} (#{reason})"
    end
  end

  # Nothing replaces an unused gem, so its compiled extension and commands go too.
  def remove_extension_and_commands(spec, base, bin_dir)
    gemspec = Gem::Specification.load(spec)
    abort "prune-shadowed-gems: cannot read #{spec}, so its commands are unknown" if gemspec.nil?

    FileUtils.rm_f(gemspec.executables.map { |command| File.join(bin_dir, command) })
    FileUtils.rm_rf(Dir.glob(File.join(File.dirname(spec, 2), "extensions", "*", "*", base)))
  end

  # The allowlisted DEFAULT gems. Same safety rule: a bundle counterpart at an
  # equal-or-newer version, or the copy stays.
  def prune_default_gems(spec_dir, bundle_specs)
    # The stdlib lives at /usr/local/lib/ruby/<abi>, NOT at /usr/local/lib/ruby.
    # Dropping the abi segment makes every path resolve to a file that does not
    # exist — the prune would then remove nothing and still report success, which
    # is the failure mode this whole script exists to avoid. Verified against the
    # image: spec_dir /usr/local/lib/ruby/gems/3.4.0/specifications ->
    # /usr/local/lib/ruby/3.4.0.
    abi         = File.basename(File.dirname(spec_dir))
    stdlib_root = File.join(File.dirname(spec_dir, 3), abi)

    gemspecs(File.join(spec_dir, "default")).filter_map do |spec, base, name, shipped|
      next unless PRUNE_DEFAULT_GEMS.include?(name) && shadowed?(name, shipped, bundle_specs)

      deleted = remove_stdlib_files(spec, base, stdlib_root)
      FileUtils.rm_f(spec)
      "#{base} (DEFAULT gem, shadowed by #{name}-#{bundle_specs[name]}, #{deleted} file(s) removed)"
    end
  end

  # Remove the FILES the gemspec declares. Paths are relative to the stdlib root;
  # entries that do not exist on this platform (the win32 ext) are simply absent
  # and skipped.
  def remove_stdlib_files(spec, base, stdlib_root)
    owned   = Array(Gem::Specification.load(spec)&.files)
    present = owned.map { |rel| File.join(stdlib_root, rel) }.select { |path| File.file?(path) }

    # Removing the gemspec while leaving the code would hide the package from
    # scanners and leave the flaw running — the one outcome this must never
    # produce. If nothing is there to delete, the paths are wrong; fail the build.
    if present.empty?
      abort "prune-shadowed-gems: #{base} declared #{owned.size} file(s) but none " \
            "resolved under #{stdlib_root} — refusing to remove the gemspec and " \
            "leave the code behind"
    end

    FileUtils.rm_f(present)
    present.size
  end

  # Cached .gem archives are build residue: they are never loaded, and scanners
  # inventory them as installed packages.
  def clear_cached_archives(spec_dir)
    archives = Dir.glob(File.join(File.dirname(spec_dir), "cache", "*.gem"))
    FileUtils.rm_f(archives)
    archives.size
  end
end

if __FILE__ == $PROGRAM_NAME
  PruneShadowedGems.run

  # Prove the gem index still parses after the deletions. A broken index here is a
  # build failure, not a runtime surprise.
  #
  # Deliberately NOT `require`-ing any pruned gem: outside Bundler, /usr/local/bundle
  # is not on GEM_PATH, so a bare require would raise LoadError purely because the
  # bundle is not activated — a false alarm that says nothing about the prune. The
  # real end-to-end check is `bundle check` in the Dockerfile, which resolves the
  # lockfile against the bundle the application actually runs with.
  Gem::Specification.reset
  Gem::Specification.to_a
  puts "prune-shadowed-gems: gem index intact"
end
