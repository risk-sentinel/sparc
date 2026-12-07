# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

SPARC (Systematic and Regulatory Compliance) is a Rails 8.1 application for managing NIST 800-53 compliance documentation — System Security Plans (SSPs), Security Assessment Results (SARs), Component Definitions (CDEFs), and control catalogs. It replaces spreadsheet-based workflows with a web UI and REST API, with OSCAL export support.

## Tech Stack

Ruby 3.4.13, Rails 8.1.4.1, PostgreSQL 15, Sidekiq + Redis for background jobs, Hotwire (Turbo + Stimulus), Propshaft asset pipeline, importmap (no Node build step).

## Common Commands

```bash
# Run the full app with Docker
docker compose up --build

# Seed NIST catalogs (Rev 4 + Rev 5)
docker compose exec web bin/rails db:seed

# Local development
bundle install
bin/rails db:create db:migrate db:seed
bin/rails server

# Run full RSpec test suite
bundle exec rspec

# Run a single spec file
bundle exec rspec spec/models/ssp_document_spec.rb

# Run a single test by line number
bundle exec rspec spec/models/ssp_document_spec.rb:18

# Lint
bundle exec rubocop

# Security scan
bundle exec brakeman

# Rails console
bin/rails console

# Background jobs (Solid Queue is default in production; Sidekiq optional)
bundle exec sidekiq
```

## Architecture

### Domain Model Hierarchy

Each document type follows the same three-level structure:

- **Document** → has_many **Controls** → has_many **ControlFields**
- `SspDocument` → `SspControl` → `SspControlField`
- `SarDocument` → `SarControl` → `SarControlField`
- `CdefDocument` → `CdefControl` → `CdefControlField`

Control catalogs have a parallel hierarchy: `ControlCatalog` → `ControlFamily` → `CatalogControl`

### Key Services (app/services/)

- `JsonExportService` — serialize documents to downloadable JSON
- `SspUpdateService` — handle inline field updates from the UI
- `CatalogImportService` — import NIST control catalogs
- `OscalSspExportService` / `OscalComponentDefinitionExportService` — OSCAL JSON exports at `OscalSchema::DEFAULT_VERSION` (currently v1.2.3)
- `OscalSchemaValidationService` — validate OSCAL JSON against NIST schemas
- `AwsLabsCdefImportService` — runtime ingestion of OSCAL CDEFs from AWS Labs (#466)
- `SspExcelParserService` / `SarExcelParserService` / `SarExcelExportService` — parse/export Excel files (.xlsx). Code preserved for API consumers; no longer surfaced in the UI as of #479.

### Background Jobs

- `DocumentConversionJob` — async file-to-JSON parsing for document imports (large files)
- `AwsLabsCdefRefreshJob` — recurring Solid Queue job that ingests AWS Labs OSCAL CDEFs (#466, weekly default)
- Job status is tracked via the `ConversionJob` model

### API

REST API under `Api::V1::` namespace at `/api/v1/`. SSP and SAR documents have API controllers. Endpoints: `convert`, `update_fields`, `export`.

### Frontend

Hotwire-based (Turbo Frames/Streams + Stimulus controllers). No SPA framework. Interactive heat maps show control status by NIST family. Inline editing for designated editable fields.

### Database

Database name: `ssp_tpr_manager_development` (dev), `ssp_tpr_manager_test` (test). Docker Compose maps Postgres to port 5433 and Redis to port 6380 to avoid conflicts with local services.

## Testing

Uses RSpec with FactoryBot and Faker. Specs live under `spec/` with `spec/models/`, `spec/services/`, and `spec/factories/`. There is also a `test/` directory with Rails default Minitest structure — the project primarily uses RSpec.

## Linting

Uses `rubocop-rails-omakase` (Rails default style guide) with no custom overrides.

## Documentation

Documentation has three homes — put changes in the right one:

- **Public documentation → the GitHub wiki** (source under `wiki/`, mirrored via `wiki/PUSH_TO_WIKI.sh`). The wiki is the **canonical, kept-current** home for product usage, configuration, architecture, RBAC, screens, integrations, and the changelog. **When a change is public-facing (a user, operator, or integrator would read it), update the wiki.** `docs/MAP.md` indexes the in-repo docs and links out to the wiki.
- **Release notes → [GitHub Releases](https://github.com/risk-sentinel/sparc/releases)** (single source of truth; the wiki Changelog is a concise index that links to each release).
- **In-repo `docs/`** — technical reference that ships next to the code (`docs/api/`, `docs/data_mapping/`, `docs/ENVIRONMENT_VARIABLES.md`), artifacts consumed by CI (`docs/compliance/`, `docs/hdf/`), and **internal** development docs under `docs/dev/` (see `docs/dev/README.md`).

### Developer Docs (internal, `docs/dev/`)

- `docs/dev/issue_rules.md` — **mandatory** issue process workflow, hard guardrails, compliance artifact update requirements, authentication mode coverage matrix
- `docs/dev/roadmap.md` — **live**: release lines, cycle order, open decisions (work items are on the beads board)
- `docs/dev/implemented.md` — **archive**: Phases 1–16, shipped through v1.16.0 (history, not a plan)
- `docs/dev/Developer_Collision_Avoidance_Plan.md` — domain ownership, hot files, migration coordination

## Compliance Documentation

NIST SP 800-53 Rev 5 compliance docs live in `docs/compliance/`:

- `docs/compliance/README.md` — process guide, sparc-iac integration model
- `docs/compliance/nist-sp800-53-rev5-mapping.md` — central control mapping (Rev 5 HIGH baseline; 313 controls listed, 286 of the baseline's 370)
- `docs/compliance/oscal/cdefs/*.json` — OSCAL component definitions at `OscalSchema::DEFAULT_VERSION` (5 files, 74 implemented requirements)

When touching security-critical code, update the relevant CDEFs and add inline NIST control comments. See `docs/dev/issue_rules.md` for the full process.

## Work tracking

Work is tracked on the beads board for this repository (`bd`; embedded Dolt, synced through this
repository's `refs/dolt/data`). In a new clone, run `bd bootstrap` once to fetch the board, and
`git config beads.role maintainer` (or `contributor`). Run `bd prime` at the start of a session:
it prints the workflow and the board's memories, which carry the working agreements. Pull before
and push after claiming or closing a card (`bd dolt pull`, `bd dolt push`). The issues open on
2026-12-05 were imported to cards once; an issue filed since needs its card created with it
(`bd create --external-ref <issue URL>`), and a card is closed when its issue closes. Pull
requests still close issues with `Closes #<n>`. If the session-start
`bd prime` output was too large to show and was saved to a file, read that file in full before
starting work.
