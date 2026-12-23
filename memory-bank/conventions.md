# Conventions

## Index

- Responde: naming, structure, testing and git rules the agent must follow.
- Ler quando: before writing code, tests or commits.
- Seções: Language & naming, Structure, Testing, Git / branches, Do / don't, Session startup and subagent choice, Notes.

## Language & naming

- Source, tests, and commit messages: English identifiers. Fontes: core/skills/_shared/agents/LANGUAGE.md (verified 2026-12-21)
- Chat output follows the user. Spawn prompts and receipts stay en-US (`core/skills/_shared/agents/LANGUAGE.md`). Fontes: core/skills/_shared/agents/LANGUAGE.md (verified 2026-12-21)
- SDD artifact prose follows content-language (`LANGUAGE.md`): invocation override, then `preferences.json` `artifact_language`, then manifest, else chat. Do not hard-code one locale. Fontes: core/skills/_shared/agents/LANGUAGE.md (verified 2026-12-21)
- Published files `core/policy/user-language-pt-br.md` and `core/policy/sdd-artifact-language-pt-br.md` are install defaults when the operator session is pt-BR. They do not override the `LANGUAGE.md` matrix when chat or preferences say otherwise. Fontes: core/policy/user-language-pt-br.md (verified 2026-12-21); core/policy/sdd-artifact-language-pt-br.md (verified 2026-12-21)

## Structure

- Agent-neutral material stays under `core/` (skills, policy, router, `core/skills/_shared/sdd-artifacts/` contracts). Fontes: docs/domains/core.md (ffef539741bb)
- Host-specific publish code stays under `adapters/<id>/` and is registered in `adapters/registry.json`. Fontes: adapters/registry.json (a5a0845c8abb); docs/domains/adapters.md (afbef4f05ecf)
- Operator CLI and validation asserts stay under `scripts/`. Fontes: docs/domains/cli-scripts.md (a092abc28ac0)
- Memory bank for this repo is `memory-bank/` (repository storage). Do not place it under `features/`. Fontes: core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22); core/skills/_shared/sdd-artifacts/STORAGE.md (verified 2026-12-21)
- Every memory-bank Markdown document and `.inventory/gaps.md` starts its navigation with a `## Index` block (Responde, Ler quando, Seções); JSON and JSONL files are excluded by format. Fontes: core/skills/_shared/sdd-artifacts/AUTHORING-CONTENT.md (verified 2026-12-22)
- Bank documents carry no HTML comment markers or provenance prefixes. Ownership is by section heading; content outside the template sections is incorporated as ordinary documentation in the section that fits its kind. Fontes: core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22)
- SDD feature artifacts, when written, use `features/NNN-slug/` with portable paths relative to the repo root. Fontes: core/skills/_shared/sdd-artifacts/STORAGE.md (verified 2026-12-21)
- `adt-help-skills` presents the canonical catalog and operator notes from `core/skills/_shared/skills-catalog/CATALOG.md` and `OPERATOR.md`. Exhaustive mirrors must match invocable skill IDs; README previews may remain partial and must not imply completeness. Fontes: core/skills/_shared/skills-catalog/CATALOG.md (verified 2026-12-22); core/skills/_shared/skills-catalog/OPERATOR.md (verified 2026-12-21)

## Testing

- Prefer the cheapest check that distinguishes a named regression risk. A wide suite is not the default. A removed test names the guarantee and the cheaper check that still covers it. Fontes: docs/VALIDATION.md (012c7494dc6b)
- In-repo PowerShell asserts live under `scripts/validation/` with fixture smokes. The default CI `validate` job runs named asserts and does not sync a live agent home. `validate-core` stays a local core suite. Fontes: scripts/validation/validate-core.ps1 (f3edb56b9795); .github/workflows/validate-toolkit.yml (f006fcf330b2)
- Layout: `scripts/validation/Assert-*.ps1`, `scripts/validation/validate-core.ps1`, fixtures under `scripts/validation/fixtures/`. Fontes: scripts/validation/validate-core.ps1 (f3edb56b9795)
- Run core checks with `pwsh -NoProfile -File scripts/validation/validate-core.ps1`; use `-Only <check-name>` for a bounded assertion. Build the docs site strictly with `pip install -r docs-site/requirements-docs.txt` followed by `python -m mkdocs build --strict -f docs-site/mkdocs.yml`. Fontes: scripts/validation/validate-core.ps1 (f3edb56b9795); docs-site/mkdocs.yml (verified 2026-12-21); docs-site/requirements-docs.txt (verified 2026-12-21)
- `scripts/toolkit.ps1` dispatches CLI scripts through `scripts/_lib/Invoke-ToolkitChildScript.ps1`; preserve this process boundary so a child script's top-level `exit` cannot terminate the interactive menu. `Assert-ToolkitScriptIsolation.ps1` is the regression check. Fontes: scripts/_lib/Invoke-ToolkitChildScript.ps1 (8db018979098); scripts/validation/Assert-ToolkitScriptIsolation.ps1 (verified 2026-12-21)
- Catalog changes must keep all 50 invocable IDs aligned across source, `CATALOG.md`, `docs/SKILLS.md`, and both docs-site first-use pages. `Assert-SkillCatalogParity.ps1` checks these exhaustive surfaces. Fontes: scripts/validation/Assert-SkillCatalogParity.ps1 (verified 2026-12-21); core/skills/_shared/skills-catalog/CATALOG.md (verified 2026-12-22)
- Session-wide subagent model/effort choice uses the host-supported complete pair when available and otherwise inherits the parent selection; published settings do not prove host runtime application. Fontes: core/skills/adt-settings/SKILL.md (verified 2026-12-21)

## Git / branches

- Commit messages follow Conventional Commits (`core/policy/conventional-commits.md`). Fontes: core/policy/conventional-commits.md (verified 2026-12-21)
- Commit and push only from `feature/<slug>` or `feat/<id>` (`core/policy/branch-validation.md`). Fontes: core/policy/branch-validation.md (verified 2026-12-21)
- `adt-sdd-spec`, `adt-sdd-plan`, `adt-orchestrate-analyze`, and `adt-orchestrate-prepare` write the canonical artifact on the current branch. `adt-orchestrate-implement`, `adt-sdd-develop`, and `adt-*-developer` still state the branch before code changes. Fontes: core/skills/adt-orchestrate-analyze/SKILL.md (verified 2026-12-21); core/skills/adt-orchestrate-prepare/SKILL.md (verified 2026-12-21); core/skills/adt-orchestrate-implement/SKILL.md (verified 2026-12-21)
- `/adt-commit` confirms the message and commits. It does not start a memory-bank refresh, documentation, `/adt-push`, or a pull request unless that same operator request already includes them. Fontes: docs/domains/git-ops.md (367de62f57e9)
- `/adt-code-review` does not suggest a pull request, a memory-bank refresh, or documentation. Report prose follows `LANGUAGE.md`. Band tokens stay English. Fontes: docs/domains/git-ops.md (367de62f57e9)
- Do not add `/memory-bank/` to the SDD `.gitignore` block. Commit bank prose when it is product knowledge. Never commit secrets. Fontes: core/skills/_shared/sdd-artifacts/STORAGE.md (verified 2026-12-21)
- Normal release path is a `develop` to `master` PR merged with a merge commit (never squash or rebase, so `master` keeps `develop` history); the release workflow tags/publishes, then reconciles the promoted commit back to `develop`. For recovery, dispatch `release.yml` on `master` with `reconcile_only=true` and no version; do not create a second tag for reconciliation. Fontes: .github/workflows/release.yml (843c102983bc); .github/workflows/enforce-release-source.yml (95bcec8f3694)
- Keep `RELEASE_SYNC_APP_ID` and `RELEASE_SYNC_APP_PRIVATE_KEY` in GitHub Actions secrets only. The App needs contents and pull-request write permissions without branch-rule bypass. Fontes: .github/workflows/release.yml (843c102983bc); .github/workflows/enforce-release-source.yml (95bcec8f3694)

## Do / don't

| Do | Don't | Fontes |
|----|--------|--------|
| Default publish to an in-repo fixture | Write a live user home without `-AllowUserHome` | docs/INSTALL.md (d5d4f4e1c8e6); scripts/_lib/Resolve-InstallRoot.ps1 (ef16fe8009d1) |
| Treat registry `subagents` as `native` or `none`; use effective Antigravity probe | Assume OpenHands can spawn children | adapters/registry.json (a5a0845c8abb); core/skills/_shared/agents/SPAWN.md (207486025194) |
| Keep one PLAN step per `adt-sdd-develop` session | Continue into the next PLAN step in the same session | core/skills/_shared/sdd-artifacts/PIPELINE.md (verified 2026-12-21) |
| Cite env var names only | Copy tokens, connection strings, or raw `.env` values into the bank | core/skills/_shared/sdd-artifacts/MEMORY-BANK.md (verified 2026-12-22) |

## Session startup and subagent choice

- Resolve effective `subagents` capability and read preferences before loading spawn or model-choice contracts. `none` or unknown skips those contracts and the model question; `orchestrator_mode` has `adaptive` and `always`, while `subagents=none` disables delegation.
- `orchestrator_mode` defaults to `adaptive`; delegate independent or substantial work when effective `subagents` is `native`, while bounded trivial work may stay in-parent. Children perform post-change validation.
- Every canonical prompt has one `## Output` contract naming its deliverable and consumer; output formats remain role-specific. `RECEIPT.md` and `finding-format.md` remain authoritative for their respective receipt and finding shapes.
- Caveman may compress conversational framing only. It never shortens required findings, evidence, analysis, artifact content, validation, or receipt fields.
- Resolve effective `subagents` capability before spawn/model-choice contracts. Missing or unknown capability safely behaves as `none`; registry declarations do not prove live host support.
- When native subagents are available, discover complete model-and-effort options for the current host surface before the single session choice. Offer `inherit` when no alternate pair is verified; unknown runtime application remains unverified.
- Evidence: `core/router/AGENTS.md`, `core/policy/orchestrator-session.md`, `core/skills/_shared/agents/SPAWN.md`, `docs/SPAWN.md`, `docs/guides/02-using-skills.md`, `docs/guides/08-orchestrator-mode.md`, `docs/guides/session-behavior.md`.

## Notes

Align with `README.md`, `core/policy/`, and `core/skills/_shared/agents/LANGUAGE.md`.
**No secrets.**
