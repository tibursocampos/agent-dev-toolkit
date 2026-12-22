Language: English

# Project context

## Index

- Responde: product purpose, actors and boundaries of this repository.
- Ler quando: before planning work that changes scope or adds an external actor.
- Seções: Inventory summary, Purpose, Actors / users, Boundaries, Links, Notes.

## Inventory summary

| Field | Value |
|-------|-------|
| **Repo** | agent-dev-toolkit |
| **Inventory at** | 2026-12-22T18:12:50.7461283Z |
| **Status** | not-ready — source_drift_pending: unchecked drift BLOCKING line in gaps.md; review and check off (see `.inventory/gaps.md`) |
| **Inventory hash** | `9333f5f569a6826f601f97f0b0423ebcea48343676b9fbe57d70a2ea9b5201a6` |
| **Primary stack signals** | 142 source(s); stack: markdown, powershell; 50 skills |

## Purpose

**agent-dev-toolkit** ships one portable core (skills, policy, router, SDD contracts) plus per-agent adapters that publish that core into host install roots. The core includes `adt-settings` for session-wide subagent model and effort selection, with parent inheritance as the fallback. `scripts/toolkit.ps1` syncs, validates, and uninstalls. The default write destination is an in-repo fixture. Live profile writes require `-AllowUserHome`.

## Actors / users

- Operators who sync a supported agent and invoke skills by id.
- Maintainers who run core validation and fixture smokes.

## Boundaries

- In scope: `core/` (skills, policy, router, SDD contracts), `adapters/` (registry-backed host publishers), CLI and inventory tooling under `scripts/`, fixture-based installs, PowerShell contract assertions, and GitHub Actions for CI, docs, and releases. CI is PR-driven into `develop`; it includes aggregate checks `validate` and `ci-ok`, adapter smokes, and a strict docs build. Local validation does not prove behavior in a live agent home or host runtime.
- Out of scope: Spec Kit, uv, and specify as runtime dependencies; SQLite/FTS; production enforcement at external agent/provider boundaries.

## Links

- README: `README.md`
- Router index: `core/router/AGENTS.md`
- Agent registry: `adapters/registry.json`
- Skills catalog: `core/skills/_shared/skills-catalog/CATALOG.md`

## Notes

Keep this file short. Details belong in `architecture.md` / `domain-knowledge.md`.
**No secrets** - env var names only.
