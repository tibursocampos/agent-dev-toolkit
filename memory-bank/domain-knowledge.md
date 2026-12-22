# Domain knowledge

## Index

- Responde: domain areas, key terms, invariants and flows.
- Ler quando: before changing a business rule or a flow that crosses modules.
- Seções: Bounded contexts, Key terms, Invariants, Flows, Notes.

## Bounded contexts

| Area | Description | Fontes |
|------|-------------|----------|
| Skills catalog | The toolkit has 50 invocable skills (directories under `core/skills/` that contain `SKILL.md`, excluding `_shared`). `adt-help-skills` presents the canonical catalog and operator notes; parity validation checks source skill IDs against the human and docs-site catalogs. | core/skills/_shared/skills-catalog/CATALOG.md (verified 2026-12-22); core/skills/adt-help-skills/references/present-catalog.md (verified 2026-12-21); scripts/validation/Assert-SkillCatalogParity.ps1 (verified 2026-12-21) |
| Repository documentation | `adt-memory-bank` creates and maintains documentation in the resolved memory bank; consumer `docs/` is a read-only source. Existing human content and unresolved conflicts are preserved and reported. | core/skills/adt-memory-bank/SKILL.md (verified 2026-12-22); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22) |
| Delivery workflows | Classic SDD handles a clear feature directly. Orchestrated Delivery uses O1 analyze, O2 deliver per story, then O3 develop; `adt-memory-bank` supports the workspace context. Human approval gates remain separate from validation and implementation. | core/skills/_shared/sdd-artifacts/PIPELINE.md (verified 2026-12-21); core/skills/adt-orchestrate-analyze/SKILL.md (verified 2026-12-21); core/skills/adt-orchestrate-prepare/SKILL.md (verified 2026-12-21); core/skills/adt-orchestrate-implement/SKILL.md (verified 2026-12-21) |
| Agent registry and adapters | Ten registered host adapters publish the shared core. `subagents` is declared as `native` or `none`; Antigravity uses a runtime capability probe, and fallback behavior is part of the contract. | adapters/registry.json (a5a0845c8abb); core/skills/_shared/agents/SPAWN.md (207486025194) |
| Storage and install | `InstallRoot` defaults to an in-repository fixture. Live user-home writes require `-AllowUserHome`. Manifest `storage_mode` selects repository or global SDD storage; feature artifacts and `memory-bank/` share the resolved root. | README.md (cdb1a09eab43); core/skills/_shared/sdd-artifacts/STORAGE.md (verified 2026-12-21); scripts/toolkit.ps1 (dcacc740557c) |
| External-access evidence | Feature 020 remains `IN_PROGRESS`. Contract and fixture checks establish scoped local behavior; they do not establish provider/host enforcement, production I/O, isolation, or TOCTOU behavior. O3 receipt paths are evidence-only, not Classic access grants. | features/020-classic-external-access/US01/PLAN/PLAN_020_classic_external_access.md (verified 2026-12-22). Note: `features/` is not versioned; the path is absent in this worktree (see `.inventory/gaps.md`); core/skills/_shared/sdd-artifacts/CLASSIC-EXTERNAL-ACCESS.md (verified 2026-12-21) |

## Key terms

| Term | Meaning | Fontes |
|------|---------|--------|
| Core | Agent-neutral skills, policies, router, catalog, and SDD contracts. | core/router/AGENTS.md (efb5c76bc55f) |
| Adapter | Host-specific publisher that maps the core into an install layout. | adapters/registry.json (a5a0845c8abb) |
| InstallRoot | Resolved destination for a publish; fixture-first, with profile writes gated by `-AllowUserHome`. | scripts/_lib/Resolve-InstallRoot.ps1 (ef16fe8009d1) |
| `subagents=native` / `none` | Whether a host exposes a documented Task-equivalent; `none` uses the contract's in-parent fallback. | core/skills/_shared/agents/SPAWN.md (207486025194) |
| O1 / O2 / O3 | Analyze, per-story specification/planning, and step-based development stages in Orchestrated Delivery. | core/skills/_shared/sdd-artifacts/PIPELINE.md (verified 2026-12-21) |
| Content-language | SDD prose language resolved from invocation, preferences, manifest, then chat language. | core/skills/_shared/agents/LANGUAGE.md (verified 2026-12-21) |
| `external:<alias>/<path>` | Portable evidence citation; it does not authorize a filesystem root or read/write access. | core/skills/_shared/sdd-artifacts/CLASSIC-EXTERNAL-ACCESS.md (verified 2026-12-21) |
| HookActivation | Per-adapter result of `Publish-Hooks`: `manual` (a provider step is required), `automatic`, `unavailable` (no toolkit hook runs), or `blocked` (a pre-write check failed; nothing was written). | adapters/copilot/Publish-CopilotHooks.ps1 (e02ada4d664e) |
| Catalog parity | Exact equality of invocable skill IDs across source and exhaustive human/docs-site listings; descriptive README previews are not exhaustive catalogs. | scripts/validation/Assert-SkillCatalogParity.ps1 (verified 2026-12-21) |

## Invariants

- A direct `adt-sdd-develop` session executes one PLAN step and then stops. O3 has its own bounded queue and receipt contracts. Fontes: core/skills/_shared/sdd-artifacts/PIPELINE.md (verified 2026-12-21)
- `subagents=none` is a fallback condition, not a reason to hard-fail or invent a host capability. Fontes: core/skills/_shared/agents/SPAWN.md (207486025194)
- Chat follows the user's language; skill bodies and specialist prompts/receipts stay en-US; SDD artifact prose follows the content-language resolver. Fontes: core/skills/_shared/agents/LANGUAGE.md (verified 2026-12-21)
- Local fixtures and assertions do not prove live host, provider, publication, or production integration behavior. Fontes: docs/VALIDATION.md (012c7494dc6b)
- GitHub release synchronization uses an App token with narrow contents and pull-request permissions; secret values stay in GitHub Actions, never in the repository or Memory Bank. Fontes: .github/workflows/enforce-release-source.yml (95bcec8f3694); .github/workflows/release.yml (843c102983bc)
- SQL/database, OpenAPI/Swagger, and UI component-map contracts are not indicated by the current inventory; phase-2 Memory Bank files are therefore not required. Fontes: scripts/inventory/Invoke-MemoryBankInventory.ps1 (verified 2026-12-21); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22)
- A material open question pauses only the work that depends on it. Independent work continues, the question is asked once through the question component, and it stays `pending` until an answer is processed; silence, a timeout, or the end of a turn is never an answer. Fontes: core/skills/_shared/agents/QUESTIONS.md (verified 2026-12-22)

## Flows

| Area | Flow | Steps | Fontes |
|------|------|-------|--------|
| Git / CI | Release promotion | PR `develop` to `master` merged with a merge commit only; `release.yml` tags and publishes; a reconciliation PR brings the promoted commit back to `develop`. Recovery: `release.yml` via `workflow_dispatch` on `master` with `reconcile_only=true` and no version. | .github/workflows/enforce-release-source.yml (95bcec8f3694); .github/workflows/release.yml (843c102983bc); .github/workflows/master-release-ci.yml (d0379126f442) |
| Delivery workflows | Classic SDD | `adt-sdd-spec` writes the PRD; `adt-sdd-plan` writes the PLAN with one approval; `adt-sdd-develop` executes PLAN steps, and `step_by_step` stops after one step. | docs/sessions/02-classic-sdd.md (33c6688c5421); core/skills/_shared/sdd-artifacts/PIPELINE.md (verified 2026-12-21) |
| Delivery workflows | Orchestrated Delivery | `adt-orchestrate-analyze` (O1) to `adt-orchestrate-prepare` (O2, one approval for the complete PLAN set) to `adt-orchestrate-implement` or `adt-sdd-develop` (O3, serial, one child per PLAN step); the parent makes one end-of-cycle `refresh` offer. | docs/sessions/01-orchestrated-delivery.md (b254d9da5c8a); core/skills/_shared/developer-common/step-6-memory-bank-offer.md (verified 2026-12-22); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22) |
| Repository documentation | Memory bank refresh | `adt-memory-bank` refresh runs `Invoke-MemoryBankInventory.ps1 -Action refresh`, which writes `.inventory/sources.json`; read `status`, `status_reason`, `inventory_hash` and `inventory_summary`; reconcile each document with its Fontes; log conflicts in `.inventory/gaps.md`. | core/skills/adt-memory-bank/SKILL.md (verified 2026-12-22); scripts/inventory/Invoke-MemoryBankInventory.ps1 (verified 2026-12-21); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22) |
| Repository documentation | End-of-cycle memory-bank offer | After development and before final validation, `developer-common` step 6 offers one `refresh` per cycle, never `refresh-light`. `confirm` passes `offer_confirmed=true`; `skip` writes nothing. `adt-commit`, `adt-push` and `adt-open-github-pr` never offer; ADT Delivery keeps its planned update. Child runs defer the offer to the parent. | core/skills/_shared/developer-common/step-6-memory-bank-offer.md (verified 2026-12-22); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22) |
| Repository documentation | gaps.md section routing | Refresh reads the existing `.inventory/gaps.md` before regenerating it and strips a legacy prefix or a trailing HTML comment from each line. A `- [ ] BLOCKING:` line (checked or not) goes to `## Blocking`; it is never removed or checked automatically, and an unchecked source-drift line keeps `status` `not-ready` (a drift line is restated with the current count while drift persists). A `- [ ] Conflict:` line goes to `## Conflicts`; other unchecked lines go to `## Open gaps`; plain text goes to `## Notes`; other checked `- [x]` stubs are dropped. Lines in Conflicts and Open gaps are removed only per `MEMORY-BANK.md` rule 11. | scripts/inventory/Invoke-MemoryBankInventory.ps1 (verified 2026-12-22); scripts/validation/Assert-MemoryBankInventory.ps1 (verified 2026-12-22); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22) |

## Notes

Do not infer product domain names beyond the toolkit's documented agent workflow, adapters, install behavior, and SDD contracts. Record unresolved behavior in `.inventory/gaps.md`.
