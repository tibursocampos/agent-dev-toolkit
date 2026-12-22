# Known risks

## Index

- Responde: footguns, fragile areas and operational gotchas.
- Ler quando: before editing a fragile area or running an operation.
- Seções: Risks, Host model-option evidence, Uninstall path and preservation evidence, Fragile areas, Operational notes.

## Risks

| Risk | Area | Mitigation / evidence | Fontes |
|------|------|----------------------|--------|
| Live-home behavior is not covered by fixture-only CI | Install / adapters | Default destinations are in-repository fixtures; real profile writes require `-AllowUserHome`. Treat fixture smokes as local contract evidence, not live-host proof. | docs/INSTALL.md (d5d4f4e1c8e6); scripts/_lib/Resolve-InstallRoot.ps1 (ef16fe8009d1) |
| Release sync App was missing from the repository (resolved 2026-10-31) | Release | The preflight failed with 404 until the App was installed on the repository. The workflow `reconcile_only` run on 2026-10-31 passed preflight and opened the reconciliation PR. Keep the App installed with contents and pull-request write permissions. | .github/workflows/release.yml (843c102983bc); scripts/validation/Assert-ReleaseWorkflow.ps1 (verified 2026-12-21) |
| Current local CI changes have not been verified by a GitHub PR run | CI | `validate-core.ps1` and the strict docs build passed locally, but the workflow runs on PRs to `develop`; a pushed branch without a PR has no remote check evidence. Confirm `validate` and `ci-ok` on the final PR SHA. | .github/workflows/validate-toolkit.yml (f006fcf330b2); .github/workflows/docs.yml (dc0490e5e308) |
| Release reconciliation can be superseded when multiple runs are pending | Release | GitHub concurrency permits only one pending run per group. Reconciliation of the latest promoted `master`/`main` commit includes its ancestors; avoid queuing overlapping release runs and verify the final ancestry. | .github/workflows/release.yml (843c102983bc); .github/workflows/master-release-ci.yml (d0379126f442) |
| External-access fixtures do not prove production provider/host enforcement | SDD | Feature 020 remains `IN_PROGRESS`; production I/O, provider enforcement, isolation/TOCTOU, and true Windows case-sensitive-directory behavior remain deferred or unverified. Keep claims scoped to contract and fixture evidence. | core/skills/_shared/sdd-artifacts/CLASSIC-EXTERNAL-ACCESS.md (verified 2026-12-21); docs/ENFORCEMENT.md (f70613d616e9) |
| Registry capability and runtime capability can differ | Spawn / adapters | Use the effective Antigravity probe (`ADT_ANTIGRAVITY_SUBAGENTS`, then product version); treat missing/unknown `subagents` as `none`. | adapters/registry.json (a5a0845c8abb); adapters/antigravity/AntigravityAdapter.ps1 (777ac0685156) |
| Toolkit menu must isolate CLI scripts that use top-level `exit` | CLI / validation | `scripts/toolkit.ps1` now runs dispatched scripts through `scripts/_lib/Invoke-ToolkitChildScript.ps1`; `Assert-ToolkitScriptIsolation.ps1` covers success/failure codes and argument quoting. Keep new menu dispatches on this boundary. | scripts/toolkit.ps1 (dcacc740557c); scripts/_lib/Invoke-ToolkitChildScript.ps1 (8db018979098) |
| Repository rulesets are external configuration | Git / CI | `protect-develop` allows squash and merge only and requires `validate`; `protect-release` allows merge only and requires `release-source`. Both have no bypass actors. Local validation does not change GitHub rules; they were changed on 2026-10-31. | .github/workflows/enforce-release-source.yml (95bcec8f3694); .github/workflows/validate-toolkit.yml (f006fcf330b2) |
| Codex and Copilot run no toolkit path/secret guard | Adapters / hooks | Codex registers only the SubagentStop trace hook; Copilot publishes an empty `hooks.json`. The `GuardCommon.ps1` shim always allows, so host authorization decides. The malformed-payload deny of the removed guard no longer applies. | adapters/codex/Publish-CodexHooks.ps1 (9ed9949652c3); adapters/copilot/Publish-CopilotHooks.ps1 (e02ada4d664e); adapters/_shared/GuardCommon.ps1 (verified 2026-12-21) |
| Hook publish failures do not stop sync | Sync / hooks | Failures are listed at the end of sync with a fix line and the run exits 0 (`SyncCompletedWithHookFailures`). Check the listed failures, not only the exit code. | scripts/sync-agent.ps1 (fdd99e218f41) |
| Hermes `config.yaml` is checked structurally, not parsed as YAML | Hermes | `Test-HermesConfigYamlStructure` accepts only the `plugins` layouts that the keyed merge can edit and blocks before any write otherwise. It is not a YAML validator; other layouts may be valid YAML and still be blocked. | adapters/hermes/Publish-HermesHooks.ps1 (5a83c5f4d183) |
| Subagent settings and bounded uninstall reports do not prove live provider behavior | Settings / adapters | The `adt-settings` contract uses inheritance when no supported model/effort pair is available. Hermes removal reports keyed-only scope and Copilot root checks consume publish mode; validate provider behavior on the host before claiming runtime acceptance. Evidence: `core/skills/adt-settings/SKILL.md`, `scripts/_lib/AdapterChecks.ps1`. | core/skills/adt-settings/SKILL.md (verified 2026-12-21); scripts/_lib/AdapterChecks.ps1 (54e1962df505) |
| Hook trust and consent steps are provider-owned and not verified in CI | Hooks / providers | Codex `/hooks`, Grok `/hooks-trust` and similar steps are reported as `manual` with the step text. Fixtures do not prove the host trust UI or that a host runs the hook. | adapters/codex/Publish-CodexHooks.ps1 (9ed9949652c3); docs/HOOKS.md (1bd641d022cf) |

## Host model-option evidence

Model and effort choices depend on the active provider surface, schema, version, and configured route. Documentation or a visible schema does not prove account availability or effective runtime application. When a complete pair cannot be verified, preserve inheritance. Evidence: `docs/SPAWN.md`, `docs/guides/session-behavior.md`, `core/policy/orchestrator-session.md`.

## Uninstall path and preservation evidence

Grok and OpenHands validate shared-configuration paths under `InstallRoot` and recheck before writes/deletes; junction/symlink escapes and TOCTOU remain filesystem risks that static checks do not prove absent. OpenCode preserves shared authorization configuration and operator-added keys during uninstall. `scripts/_lib/AdapterChecks.ps1` includes a parent-reparse blocking assertion. Evidence: `adapters/grok/Uninstall-GrokToolkit.ps1`, `adapters/openhands/Uninstall-OpenHandsToolkit.ps1`, `adapters/opencode/Uninstall-OpenCodeToolkit.ps1`, `scripts/_lib/AdapterChecks.ps1`.

## Fragile areas

- `adapters/registry.json` declarations versus effective host capability probes. Fontes: adapters/registry.json (a5a0845c8abb)
- `core/skills/_shared/agents/LANGUAGE.md` versus published pt-BR defaults. Fontes: core/skills/_shared/agents/LANGUAGE.md (verified 2026-12-21)
- `InstallRoot` resolution and its `-AllowUserHome`, Copilot `-Mode user|repo`, and optional Codex `-UserScope` gates. Fontes: scripts/_lib/Resolve-InstallRoot.ps1 (ef16fe8009d1)
- GitHub Actions release preflight, required-check names, App permissions, and ancestry reconciliation. Fontes: .github/workflows/release.yml (843c102983bc)
- Skill catalog mirrors; exact ID parity is checked by `scripts/validation/Assert-SkillCatalogParity.ps1`. Fontes: scripts/validation/Assert-SkillCatalogParity.ps1 (verified 2026-12-21)

## Operational notes

- `-Action Backup` is fail-closed unless the explicit stub override is used; it does not snapshot an install. Fontes: scripts/toolkit.ps1 (dcacc740557c)
- Uninstall removes toolkit-owned files but preserves alien files and `sdd/sessions`; sync is update-in-place. Fontes: scripts/_lib/ToolkitUninstallArtifacts.ps1 (a7e766927432)
- `verify_mode` defaults to false; read-only verification after implementation runs only when enabled. Fontes: scripts/_lib/Initialize-SddPreferences.ps1 (28938b8d1b2c)
- Use environment variable names only in docs and this bank. Never copy tokens, private keys, connection strings, or raw `.env` data. Fontes: core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22)

Update this file when new incidents or reviews change the evidence. Unknown external behavior belongs in `.inventory/gaps.md`.
