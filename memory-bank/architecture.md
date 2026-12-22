# Architecture

## Index

- Responde: layers, entry points, integration points and recorded decisions.
- Ler quando: before changing module boundaries, entry points or integrations.
- Seções: Inventory summary, Overview, Feature delivery paths, Layers, Runtime and integration boundaries, CI and release flow, External behavior and evidence limits, Decisions, Notes.

## Inventory summary

_Entry points and layout from the current inventory (2026-12-22T18:12:50.7461283Z; 142 source(s); stack: markdown, powershell; 50 skills; hash `9333f5f569a6826f601f97f0b0423ebcea48343676b9fbe57d70a2ea9b5201a6`; status: not-ready)._

| Signal | Path |
|--------|------|
| Operator CLI | `scripts/toolkit.ps1` |
| Sync orchestrator | `scripts/sync-agent.ps1` |
| Agent validator | `scripts/validate-agent.ps1` |
| Core validation suite | `scripts/validation/validate-core.ps1` |
| Memory Bank inventory | `scripts/inventory/Invoke-MemoryBankInventory.ps1` |
| Agent registry | `adapters/registry.json` |
| Skills catalog | `core/skills/_shared/skills-catalog/CATALOG.md` |
| Shared SDD contracts | `core/skills/_shared/sdd-artifacts/` |
| Specialist prompt contracts | `core/skills/_shared/agents/prompts/`, `RECEIPT.md`, and `ROSTER.md` |
| Canonical SDD templates | `core/skills/_shared/templates/` |
| Router index | `core/router/AGENTS.md` |
| Session orchestration policy | `core/policy/orchestrator-session.md` |
| Host spawn contract | `docs/SPAWN.md` |
| Adapter path guard | `adapters/_shared/GuardCommon.ps1` |
| Shared adapter validation assertions | `scripts/_lib/AdapterChecks.ps1` |
| Host uninstallers | `adapters/grok/Uninstall-GrokToolkit.ps1`, `adapters/opencode/Uninstall-OpenCodeToolkit.ps1`, `adapters/openhands/Uninstall-OpenHandsToolkit.ps1` |

## Overview

The toolkit maintains an agent-neutral core and publishes host-specific layouts through adapters. The PowerShell CLI provides sync, validation, list, and uninstall operations. It defaults to an in-repository fixture; writes under a real user profile require `-AllowUserHome`.

Fontes: scripts/toolkit.ps1 (dcacc740557c); docs/ARCHITECTURE.md (3cacac97ad3b)

## Feature delivery paths

The catalog defines three feature-delivery paths with separate artifact lifecycles. Classic SDD writes a PRD and PLAN for a story; Orchestrated Delivery coordinates selected stories, approves the complete PLAN set once, and dispatches O3 serially; ADT Delivery carries refinement through implementation in one evolving feature-root `PLAN.md` with its own approval and closeout. Backlog Refine is optional preparation. Memory Bank, continuity files, specialist sidecars, and generic validators are not universal flow prerequisites. See `core/skills/_shared/skills-catalog/CATALOG.md`, `core/skills/_shared/sdd-artifacts/PIPELINE.md`, and `core/skills/_shared/adt-delivery/`.

Fontes: core/skills/_shared/skills-catalog/CATALOG.md (verified 2026-12-22); core/skills/_shared/sdd-artifacts/PIPELINE.md (verified 2026-12-21); core/skills/_shared/adt-delivery/PLAN-LIFECYCLE.md (verified 2026-12-21)

## Layers

| Layer | Responsibility | Main paths | Fontes |
|-------|----------------|------------|--------|
| Core | Skills, policy, router, SDD contracts, catalog | `core/skills/`, `core/policy/`, `core/router/` | core/router/AGENTS.md (efb5c76bc55f); docs/domains/core.md (ffef539741bb) |
| Adapters | Transform and publish core assets for each supported host | `adapters/<id>/`, `adapters/registry.json` | adapters/registry.json (a5a0845c8abb); docs/domains/adapters.md (afbef4f05ecf) |
| CLI | Operator menu and scripted actions | `scripts/toolkit.ps1`, `scripts/sync-agent.ps1`, `scripts/validate-agent.ps1` | scripts/toolkit.ps1 (dcacc740557c); scripts/sync-agent.ps1 (fdd99e218f41); docs/domains/cli-scripts.md (a092abc28ac0) |
| Validation | Assertions, fixtures, lab smokes, inventory and preflight checks | `scripts/validation/`, `scripts/inventory/` | scripts/validation/validate-core.ps1 (f3edb56b9795); docs/VALIDATION.md (012c7494dc6b) |
| Delivery automation | CI, docs build, release publication and ancestry reconciliation | `.github/workflows/` | .github/workflows/validate-toolkit.yml (f006fcf330b2); .github/workflows/release.yml (843c102983bc) |

## Runtime and integration boundaries

- Adapter capabilities and supported hosts are declared in `adapters/registry.json`; host-specific behavior is implemented by each adapter. Fontes: adapters/registry.json (a5a0845c8abb)
- `scripts/toolkit.ps1` dispatches command-line validation scripts in child PowerShell processes so their top-level `exit` codes return to the menu rather than terminating it. Standalone scripts retain their normal exit-code behavior. Fontes: scripts/toolkit.ps1 (dcacc740557c); scripts/_lib/Invoke-ToolkitChildScript.ps1 (8db018979098)
- Install roots are fixture-first. Profile writes require `-AllowUserHome`; local fixtures do not prove behavior in a live host. Fontes: docs/INSTALL.md (d5d4f4e1c8e6); scripts/_lib/Resolve-InstallRoot.ps1 (ef16fe8009d1)
- Copilot publishing supports `-Mode user|repo`. Codex direct sync defaults to `Both` (home skills and plugin package); guided Sync also offers `Both`, `Local`, and `Plugin`. Optional `-UserScope` mirrors skills to a second personal root. Fontes: adapters/copilot/Publish-CopilotSkills.ps1 (71f672b5b3a0); adapters/codex/CodexPathConstants.ps1 (verified 2026-12-21); adapters/codex/Publish-CodexSkills.ps1 (075440dac289)
- Runtime preferences are initialized by `scripts/_lib/Initialize-SddPreferences.ps1`; missing preferences default `orchestrator_mode` to `adaptive`. Fontes: scripts/_lib/Initialize-SddPreferences.ps1 (28938b8d1b2c)
- `core/skills/adt-settings/SKILL.md` defines session-wide subagent model and effort choice; omitted adapter overrides inherit the parent selection. This documents configuration behavior, while host runtime application still requires provider-specific evidence. Fontes: core/skills/adt-settings/SKILL.md (verified 2026-12-21)
- Hermes uninstall reports `KeyedOnly=true` and `WholesaleWipe=false` for its bounded toolkit-owned removal. `scripts/_lib/AdapterChecks.ps1` checks the folded policy and Copilot publish-mode install-root checks; contract assertions do not prove live-host behavior. Fontes: adapters/hermes/Uninstall-HermesToolkit.ps1 (700155d292dc); scripts/_lib/AdapterChecks.ps1 (54e1962df505)
- Each `Publish-Hooks` returns a `HookActivation` (`manual`, `automatic`, `unavailable`, or `blocked`); sync prints it per adapter. A hook publish failure does not stop sync: failures are collected, listed at the end with a fix line, and sync exits 0. Fontes: scripts/sync-agent.ps1 (fdd99e218f41); adapters/copilot/Publish-CopilotHooks.ps1 (e02ada4d664e)
- Codex publishes only the SubagentStop trace hook (`emit-trace.ps1`); Copilot publishes an empty `hooks.json`; Hermes publishes the compatibility plugin without agent-hooks and registers no hook. The shared `GuardCommon.ps1` is an always-allow shim, so path and secret verdicts are host-owned for these hosts. Fontes: adapters/codex/Publish-CodexHooks.ps1 (9ed9949652c3); adapters/copilot/Publish-CopilotHooks.ps1 (e02ada4d664e); adapters/hermes/Publish-HermesHooks.ps1 (5a83c5f4d183); adapters/_shared/GuardCommon.ps1 (verified 2026-12-21)
- Uninstall removes legacy guard files (`guard-pre-tool.*`, `_hook-common.ps1`, `GuardCommon.ps1`, `authorization-contract.json`) listed in `scripts/runtime/uninstall-artifacts.json`, so installs made before the change are cleaned. Fontes: scripts/runtime/uninstall-artifacts.json (verified 2026-12-21)
- The SDD storage source of truth is `core/skills/_shared/sdd-artifacts/STORAGE.md`; feature and Memory Bank storage share the resolved root. Fontes: core/skills/_shared/sdd-artifacts/STORAGE.md (verified 2026-12-21); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22)

## CI and release flow

- GitHub CI runs for pull requests to `develop`. The current source defines `validate` and `ci-ok` aggregate checks, adapter smokes, and `docs-strict`; the current local changes passed `validate-core.ps1` and a strict MkDocs build. A pushed feature branch without a PR has no run from this PR-triggered workflow. Fontes: .github/workflows/validate-toolkit.yml (f006fcf330b2); .github/workflows/docs.yml (dc0490e5e308)
- The release path is a `develop` to `master` PR merged with a merge commit only; `protect-release` allows only that method (changed 2026-10-31). Required `release-source` checks the head is `develop`. The release workflow publishes the tag/assets and opens a reconciliation PR to bring the promoted commit into `develop`. Fontes: .github/workflows/enforce-release-source.yml (95bcec8f3694); .github/workflows/release.yml (843c102983bc)
- Recovery uses `workflow_dispatch` on `master`/`main` with `reconcile_only=true` and no version input. It reconciles the current promoted commit without creating another release. The GitHub App credentials `RELEASE_SYNC_APP_ID` and `RELEASE_SYNC_APP_PRIVATE_KEY` are configured and the App is installed on the repository; the preflight passed on 2026-10-31. Fontes: .github/workflows/release.yml (843c102983bc)
- Release and CI branch rules are configured in GitHub, not fully represented by files in this repository. Validate the actual required checks on a PR before treating a new workflow as remotely verified. Fontes: .github/workflows/enforce-release-source.yml (95bcec8f3694)

## External behavior and evidence limits

- `TOOLKIT_RELEASE_OWNER`, `TOOLKIT_RELEASE_REPO`, `TOOLKIT_RELEASE_ZIP_ASSET`, `TOOLKIT_RELEASE_CHECKSUM_ASSET`, and `TOOLKIT_SYNC_AGENT` are release-bootstrap environment variable names; never store their values here. Fontes: scripts/bootstrap/bootstrap.ps1 (verified 2026-12-21); docs/INSTALL.md (d5d4f4e1c8e6)
- `HERMES_HOME`, `ADT_ANTIGRAVITY_SUBAGENTS`, and `ADT_ANTIGRAVITY_PRODUCT_VERSION` are supported environment override/probe names. Fontes: adapters/hermes/HermesPathConstants.ps1 (verified 2026-12-21); adapters/antigravity/AntigravityAdapter.ps1 (777ac0685156)
- Classic external-access contracts and fixture tests establish local authorization rules, not provider-wide production I/O or host isolation. O3 receipt `files[]` is evidence-only and grants no Classic read/write access. Fontes: core/skills/_shared/sdd-artifacts/CLASSIC-EXTERNAL-ACCESS.md (verified 2026-12-21)

## Decisions

| Date | Decision | Fontes |
|------|----------|--------|
| 2026-12-22 | Section ownership instead of inline comments in the memory bank. Ownership is by section heading, so bank documents carry no HTML comment markers or provenance prefixes. Reason: comment regions read as merge noise and make the files look disorganized; heading ownership keeps them clean. Legacy gaps lines are migrated on read by the inventory script; legacy bank documents are migrated by refresh. | core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22); core/skills/adt-memory-bank/references/generated-markers.md (verified 2026-12-22); scripts/inventory/Invoke-MemoryBankInventory.ps1 (verified 2026-12-22) |
| 2026-12-21 | Feature delivery paths keep separate artifact lifecycles: Classic SDD writes a PRD and PLAN per story, Orchestrated Delivery approves the complete PLAN set once, and ADT Delivery keeps one evolving feature-root `PLAN.md`. Memory Bank and continuity files are never flow gates. | core/skills/_shared/sdd-artifacts/PIPELINE.md (verified 2026-12-21); core/skills/_shared/adt-delivery/PLAN-LIFECYCLE.md (verified 2026-12-21); core/skills/_shared/skills-catalog/CATALOG.md (verified 2026-12-22) |
| 2026-12-21 | The Memory Bank and SDD feature artifacts share one resolved storage root; the bank is never placed under `features/NNN-slug/`. | core/skills/_shared/sdd-artifacts/STORAGE.md (verified 2026-12-21); core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22) |
| 2026-10-31 | Release promotion is a `develop` to `master` PR merged with a merge commit only, so `master` keeps `develop` history; the release workflow reconciles the promoted commit back to `develop`. The ruleset change date is recorded in `known-risks.md`. | .github/workflows/enforce-release-source.yml (95bcec8f3694); .github/workflows/release.yml (843c102983bc) |
| 2026-12-21 | The toolkit menu runs dispatched CLI scripts in a child process so a script's top-level `exit` cannot end the menu. | scripts/toolkit.ps1 (dcacc740557c); scripts/_lib/Invoke-ToolkitChildScript.ps1 (8db018979098); scripts/validation/Assert-ToolkitScriptIsolation.ps1 (verified 2026-12-21) |

## Notes

Use `.inventory/gaps.md` for unresolved evidence and external dependencies. Do not infer live-host behavior from fixture validation.
