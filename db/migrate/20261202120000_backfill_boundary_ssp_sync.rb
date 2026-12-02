# #1412 — bring each authorization boundary and its editable SSPs into step on
# the facts they share (BoundarySspSync::FIELDS: C/I/A objectives, baseline,
# short name, date authorized, boundary description).
#
# Before this release nothing carried a value from an SSP to its boundary, so a
# boundary's adoption guide and categorization ignored what users entered on
# the SSP. From here on every save mirrors both ways; this fills what the past
# left blank.
#
# Deferred (app/lib/deferred_data_migration.rb): the schema_migrations row is
# recorded at db:migrate and the body runs after boot.
#
# ── What it does, per boundary and editable SSP ────────────────────────────
#
#   * a value only one side holds is copied to the side that is blank;
#   * a value both sides hold alike is left alone;
#   * a value both sides hold DIFFERENTLY is left on both sides, untouched:
#     BoundarySspSync.differences reports it on the boundary's screens for a
#     person to resolve. A guess in an authorization record is worse than a
#     visible disagreement.
#
# Published SSPs are never written: they are authorization records and keep
# what they were published with.
#
# ── Idempotency ────────────────────────────────────────────────────────────
#
# Every write fills a blank, so a second run finds nothing to do, and an
# interrupted run resumes from current state. It never clears a value.
class BackfillBoundarySspSync < ActiveRecord::Migration[8.1]
  include DeferredDataMigration
  data_migration_version "1.0.0"

  def up
    defer_data_migration do
      filled_boundary = filled_ssp = 0
      AuthorizationBoundary.find_each do |boundary|
        BoundarySspSync.editable_ssps(boundary).find_each do |ssp|
          written = BoundarySspSync.fill_blanks(boundary.reload, ssp)
          filled_boundary += written[:boundary].size
          filled_ssp += written[:ssp].size
        end
      end
      say "boundary/SSP sync: #{filled_boundary} boundary value(s) and #{filled_ssp} SSP value(s) filled"
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
