---
name: adt-memory-bank
description: Create, refresh or refresh-light the workspace memory-bank/ with a coverage gate; init is an alias of create. Path follows STORAGE manifest. No app code; no uv/specify. Use when invoking /adt-memory-bank or when the operator asks to init, refresh or update the memory bank.
---

## STOP - Read before ANY tool call

Read `_shared/skill-boilerplate.md` first. It holds the guardrails read, the session gate rule, the user `sim` rule, the one-step rule, the gate check, and the user chat language rule. The steps below are skill-specific only.

1. When a run ends, the report states the verdict (`complete`, `partial` or `blocked`): **STOP** - handoff only (do not start O1/O2/O3 in this skill)
---

# Skill: adt-memory-bank

Credits: memory-bank ideas inspired in part by [github/spec-kit](https://github.com/github/spec-kit); this skill does **not** run Spec Kit / uv / specify. See `docs/CREDITS.md`.

## Trigger
**Negative signal:** applies as defined in `_shared/skill-boilerplate.md`; the skill-specific signals are listed below.

Invoke when the user asks for: `/adt-memory-bank`, `init memory bank`, `refresh memory bank`, `refresh-light memory bank`, accepts the end-of-cycle offer (`offer_confirmed=true`), or `adt-delivery-implement` Step 4 passes `plan_approved=true` with mode `refresh`. Classic SDD and Orchestrated Delivery never start a bank run on their own.

Optional args: mode `create` (`init` is an alias), `refresh` or `refresh-light`; path to consumer repo; `plan_approved=true` (mode `refresh` only); `offer_confirmed=true` (end-of-cycle offer only); `bank_root=<path>` and `language=<label>` (see Process 4). Without a mode, Process 2 proposes one.

## Outcome

Under the resolved **`bank_root`** (`STORAGE.md` + `MEMORY-BANK.md`):

```text
memory-bank/
  README.md               # navigable index for people and agents (required)
  domains/                # domain deep dives, when applicable
  integrations/           # integration guides, when applicable
  operations/             # operation and troubleshooting, when applicable
  architecture/           # architecture deep dives, when applicable
  project-context.md
  tech-stack.json
  architecture.md
  domain-knowledge.md
  conventions.md
  known-risks.md
  database-schema.md      # phase 2 - when a signal line requires it
  api-contracts.md        # phase 2 - when a signal line requires it
  component-catalog.md    # phase 2 - when a signal line requires it
  .inventory/             # scan outputs, coverage.json, history
```

The seven MVP files are required, `README.md` among them. Produce deeper human- and agent-readable guides under bank_root for applicable domains, architecture, integrations and operations, including knowledge found in existing documentation. Choose paths proportional to the repository and link them from the README. Phase 2 files are written when their signal line requires them (`MEMORY-BANK.md`).

| `storage_mode` | `bank_root` |
|----------------|-------------|
| **repository** | `$Cwd/memory-bank/` |
| **global** | `<classic.path>/memory-bank/` |

**Does not** write application code. **Does not** install Python/uv/specify. **Does not** place the bank under `features/NNN-slug/`. **Commit bank when product knowledge; never commit secrets.** Do **not** add `/memory-bank/` as a required SDD gitignore entry.

### Modes

`init` is accepted as an alias of `create`. It is not a mode.

| | `create` | `refresh` | `refresh-light` |
|---|---|---|---|
| When | Bank missing, or an MVP file missing | Full update requested, or the bank is stale | Update what changed since the last baseline |
| Refuses | Every MVP file present: offer `refresh` | Bank or an MVP file missing: offer `create` | Bank or MVP missing: stop, offer `create`. No baseline, or a change with no mapped document: offer `refresh` with confirmation |
| Evaluates | All modules and signals | All modules, signals, documents, Conflicts, Open gaps, `docs/` | Only the change set (added, changed, removed) and the documents that cite or map those changes |
| Reads | Manifests, entry points, module evidence, `docs/` | The same, plus the whole current bank, section by section | Changed files, neighbours cited by the affected sections, the affected sections |
| Touches | Every applicable MVP and phase 2 document | Template-owned sections of every applicable document | Only affected sections, `## Inventory summary`, `tech-stack.json`, `.inventory/` |
| Gate | Every document and module covered | Every document and module covered | Every change and affected document covered |
| Baseline | Moves at a passed close | Moves at a passed close | Moves at a passed close, only when changes exist |
| Verdict | `complete` / `partial` / `blocked` | `complete` / `partial` / `blocked` | `complete` / `partial` / `blocked` |

The procedure of each mode is in its own file (Lazy-load). A run is `complete` only when the coverage gate and close both exit `0`.

## Lazy-load

| When | Path |
|------|------|
| Command playbook (step discovery after gates) | `{{TOOLKIT_ROOT}}/skills/adt-memory-bank/references/command.md` |
| Mode procedure, only the active mode | `{{TOOLKIT_ROOT}}/skills/adt-memory-bank/references/mode-create.md` (create, init) · `{{TOOLKIT_ROOT}}/skills/adt-memory-bank/references/mode-refresh.md` (refresh) · `{{TOOLKIT_ROOT}}/skills/adt-memory-bank/references/mode-refresh-light.md` (refresh-light) |
| Coverage gate, `coverage.json`, verdicts and failure codes | `{{TOOLKIT_ROOT}}/skills/adt-memory-bank/references/coverage-gate.md` |
| Caveman Mode (if active) | `{{TOOLKIT_ROOT}}/skills/_shared/caveman/CAVEMAN.md` - **Lite cap** |
| Narrative compact (optional) | `{{TOOLKIT_ROOT}}/skills/_shared/caveman/COMPACT.md` - CONTINUITY / known-risks only; requires user **sim** |
| Invocation contexts (`direct` vs `orchestrated`, `IC-DIRECT-ORCHESTRATED`) | `{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/INVOCATION-CONTEXTS.md` |
| Healthy and stale rules, modes, gate policy, versioning | `{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/MEMORY-BANK.md` |
| Manifest, `bank_root`, `.gitignore` | `{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/STORAGE.md` |
| Dynamic manifest / repository-global root resolution (only when resolving storage) | `{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/STORAGE-RESOLUTION.md` |
| Templates | `{{TOOLKIT_ROOT}}/skills/_shared/templates/memory-bank/` |
| Inventory script | Resolve per Process 5 order (toolkit clone / `{{TOOLKIT_ROOT}}` - **not** Glob-only under the host skills install root) |
| inventory → specialist synthesis | `skills/adt-memory-bank/references/inventory-specialist-synthesis.md` |
| Selective retrieval | `{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/SELECTIVE-RETRIEVAL.md` |
| Reference index (routing only) | `skills/adt-memory-bank/reference.md` |
| Session configuration and delegation (`native` only, Step -2) | `{{TOOLKIT_ROOT}}/skills/_shared/agents/SPAWN-DIGEST.md` · `{{TOOLKIT_ROOT}}/skills/_shared/agents/SPAWN.md` · `{{TOOLKIT_ROOT}}/skills/_shared/agents/SUBAGENT-MODEL.md` (section Session choice) |
| Question rendering; children never ask (`native`, or any wave question) | `{{TOOLKIT_ROOT}}/skills/_shared/agents/QUESTIONS.md` |
| Waves, grouping, handoff, receipt validation, audit, lifecycle (when a wave is planned) | `{{TOOLKIT_ROOT}}/skills/adt-memory-bank/references/agent-waves.md` |
| Specialist roles (when a wave is planned) | `{{TOOLKIT_ROOT}}/skills/_shared/agents/ROSTER.md` |
| Writer, evidence and verifier receipts (when a wave is planned) | `{{TOOLKIT_ROOT}}/skills/_shared/agents/RECEIPT.md` |
| Language surfaces (chat vs spawn) | `{{TOOLKIT_ROOT}}/skills/_shared/agents/LANGUAGE.md` |

**Never by default:** do not preload `references/command.md` before Step -1 gates; do not preload all `references/*.md`, the other mode files, the full PIPELINE pack, the agent contracts outside Step -2 and a planned wave, or all memory-bank templates at once. Contract first (`MEMORY-BANK` + `STORAGE`); after gates load `references/command.md`, then only the active mode file and `coverage-gate.md`, plus `references/agent-waves.md` when a wave is planned. Do **not** dump entire `memory-bank/` into prompts.

## Process

After gates: **Read `references/command.md`** for ordered step discovery. Then load the active mode file (Process 5). Do not load full `reference.md`.

### Step -2 - Session configuration (subagents)

Runs after the boilerplate guardrails and before Step -1b. While its question is pending nothing else runs: no scan and no bank read.

1. Resolve the effective `subagents` capability: `native` when the host exposes an Agent tool or a documented equivalent; otherwise `none`. Unknown means `none`.
2. If `none` or unknown: skip the contracts and the question, note `subagents=none` for the report, and run every wave in-parent, in order, with the same gate. Never fail the run for lack of an Agent tool.
3. If `native`:
   1. Read `{{SDD_ROOT}}/preferences.json` (`orchestrator_mode`; missing means `adaptive`), then `{{TOOLKIT_ROOT}}/skills/_shared/agents/SPAWN-DIGEST.md`, `SPAWN.md` and `SUBAGENT-MODEL.md`.
   2. Ask the one-time session model and effort question as `SUBAGENT-MODEL.md` section "Session choice" describes, with the rules of `{{TOOLKIT_ROOT}}/skills/_shared/agents/QUESTIONS.md`. Wait for an explicit answer. Silence is not an answer, and a saved preference does not answer it. Record `inherit`, `reuse_saved` or `choose_model`, and finish the new-model branch first.
   3. Ask it even when the run may stay in-parent under `adaptive`: the question does not decide whether to delegate.
   4. Show once: `[Orchestrator] Mode active: {orchestrator_mode}. Type orchestrator status to review.`

### Step -1b - Caveman Mode (Lite cap)
1. Read `{{SDD_ROOT}}/preferences.json` (create `{ "caveman_mode": false, "caveman_level": "full" }` if missing).
2. If `caveman_mode` is false: continue without compression.
3. If true: load `{{TOOLKIT_ROOT}}/skills/_shared/caveman/CAVEMAN.md`; apply **Lite** participation cap + prefs `caveman_level` (Lite skills never escalate); show once: `[Caveman] Modo ativo (respostas compactas, level={effective}). Digite caveman off para desativar.`
4. Honor `caveman on|off|status|lite|full|ultra` (and `stop caveman` / `normal mode`) during the session.
5. Auto-Clarity + never-compress gates/drafts/paths per `CAVEMAN.md`.

### 1. Gate check

Report Step -1 checklist. Load `MEMORY-BANK.md` and `STORAGE.md`. **STOP** if unchecked.
Resolve `invocation_context` per `INVOCATION-CONTEXTS.md` (`IC-DIRECT-ORCHESTRATED`): default `direct` unless the caller marks `orchestrated`. Apply the matching observable table.

### 2. Resolve target and check health

1. Confirm **consumer** repo (not toolkit unless explicit).
2. Resolve storage with `$Workflow = classic` (`STORAGE.md`). `bank_root` follows the storage table above. Never under `features/`.
3. Check the bank **read-only**, without running a script. Read under `bank_root`: the seven MVP files; `.inventory/baseline.json` (exists, readable); `.inventory/sources.json` (`status`, `status_reason`, `generated_at`, `stale_days`); `.inventory/changes.json` (`since`, `baseline`, `added`, `changed`, `removed`); `.inventory/gaps.md` (unchecked `- [ ] BLOCKING:` lines).
4. Take the first row that matches:

| Observed | Mode |
|----------|------|
| `bank_root` or an MVP file missing | `create` |
| `baseline.json` missing or unreadable | `refresh` (first baseline) |
| `status_reason` starts with `stale_age` or `stale_lockfile`, `since` is older than `stale_days`, or `changes.json` lists a lockfile or `*.sln` | `refresh` |
| `changes.json` lists added, changed or removed paths | `refresh-light` |
| none of the above | healthy: report it and stop, unless the caller asked for a mode |

An unchecked BLOCKING line selects no mode. Report it: the gate stays blocked until the person who wrote the line resolves it.

5. The check reads the last written state. A repository change after the last scan is seen only by the scan of the mode that runs.

### 3. Gitignore (repository only)

If `storage_mode` is **repository**: ensure SDD `.gitignore` block per `STORAGE.md` and `features_versioned` in manifest (safety-net; keep `docs/documentation-plan/plan.md` ignored without a negation rule; **do not** add or require `/memory-bank/`) **before** the first bank Write. Commit bank when product knowledge; never commit secrets.

If **global**: do **not** edit or suggest SDD patterns in the consumer `.gitignore`.

### 3b. Bank language (blocker)

Before the first bank write, use the established project documentation language or the user's explicit choice. If neither is known, ask once with a question component (`{{TOOLKIT_ROOT}}/skills/_shared/agents/QUESTIONS.md`) whose options carry these ids, or in numbered text in the user chat language when no component is available:

- `pt-BR`, label `Português (pt-BR)`
- `en`, label `English`

Header, in the user chat language: the question asks which language the memory bank uses.

If the user already named the language in this request, record that answer and do not ask again. Record the choice on the repo session and as the first line of `memory-bank/project-context.md` (`Language: pt-BR` or `Language: English`). Refresh keeps that recorded language. Do not write bank prose in another language.

### 4. Confirm before write

Show (user chat language): mode, the Process 2 check result, full `bank_root`, language, files to create/update. Ask:

Ask a confirmation question in the user chat language, rendered from a localized template that names the target `{path}`, with the ids `confirm` / `adjust` / `cancel` as labels (see `{{TOOLKIT_ROOT}}/skills/_shared/agents/QUESTIONS.md`). Do not copy a fixed-language line. Example, pt-BR (example only): `Posso gravar o memory-bank em '{path}'?`

Write only after `confirm`.

**Offer exception.** When the call passes `offer_confirmed=true` with mode `refresh` from the end-of-cycle offer (`{{TOOLKIT_ROOT}}/skills/_shared/developer-common/step-6-memory-bank-offer.md`), the operator's `confirm` on that offer is this confirmation. Skip the question above and step 3b, because the offer passes the recorded `language`. Go to Process 5. The offer already showed mode, `bank_root`, language and files. Every other invocation keeps this gate.

Plan-approved path: when the call passes `plan_approved=true` with mode `refresh` (from `adt-delivery-implement` Step 4), the approved PLAN is the confirmation for that single refresh: skip the confirm-before-write question and run the coverage gate, reporting its verdict. Step 3b still applies when no language is recorded. Go to Process 5.

### 5. Run the mode

1. Resolve `Invoke-MemoryBankInventory.ps1`. **Script resolution order** (do **not** Glob only under the host skills install root - sync does not publish `scripts/`):
   1. `{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1` (or agent-dev-toolkit clone / `AGENTS.md` toolkit root)
   2. Relative from toolkit repo when `$Cwd` is the toolkit: `./scripts/inventory/Invoke-MemoryBankInventory.ps1`
   3. Optional synced copy under install root **if present**
   4. Only then the fallback `references/inventory-fallback.md`. Without the scripts the run **cannot** be `complete`: report `blocked`, do not run close.
   `Test-MemoryBankCoverage.ps1` is resolved in the same folder.
2. Load the mode file for the active mode and run its numbered steps: `references/mode-create.md`, `references/mode-refresh.md` or `references/mode-refresh-light.md`. Each one runs the scan, the gate and close; `references/coverage-gate.md` defines the gate.
3. The scan exits `2` for `not-ready`: a status, not a crash. Read `status_reason`. Any other exit code is an error: stop and report its message.
4. The skill writes the bank documents, `coverage.json`, and the Conflicts and Open gaps lines of `gaps.md` (`MEMORY-BANK.md` rules 10 and 11). Every other `.inventory/` file comes from the scan.

### 6. Report and handoff

The final report:

- Starts with the verdict word in the user chat language (pt-BR examples: `COMPLETO`, `PARCIAL`, `BLOQUEADO`; English: `complete`, `partial`, `blocked`). Say `complete` only when the coverage gate and close both exit `0`.
- For `partial` or `blocked`: list every gate line (`code: detail`) and the scan `status_reason`. The baseline did not move.
- Always: mode, `bank_root`, storage mode, files written, `status`, `status_reason`, `inventory_hash` and `inventory_summary` from `sources.json`, the gate verdict, the per-document state and source count from `coverage.json`, conflicts and open gaps, and limits (`unverified` documents, anything that could not be inspected).
- Who did the evidence, the drafting and the verification (in-skill or delegated, per Agents), with the wave count and the `[Spawn]` line when one was written.

Handoff examples:

```text
/adt-orchestrate-analyze
/adt-memory-bank - refresh
/adt-memory-bank - refresh-light
```

## Agents

The parent runs the scan, the gate, close, `README.md`, `gaps.md` and `coverage.json` in every mode. Work splits into waves when `subagents` is `native`. `references/agent-waves.md` holds the grouping, handoffs, receipt validation and lifecycle. With `none` or unknown, the same waves run in-parent, in order, with the same gate.

| Wave | Who | Writes |
|------|-----|--------|
| 0 | Parent, or `shell-runner` for exactly the scan command | `.inventory/` scan outputs only |
| 1 | `repo-analyst` per module group; `database` or `security` when a signal names it | nothing; finding blocks return in the receipt |
| 2 | `developer-child` as document writer, one owner per bank file | the bank files named in its handoff |
| 3 | `repo-analyst` as verifier, never the writer of the document it checks | nothing |
| End | Parent | `README.md`, `gaps.md`, `coverage.json`, `tech-stack.json`, gate, close |

A verifier failure goes back to the owning writer before the gate runs again. More than 4 children in one wave run in successive waves. Each mode file's Agents section says what that mode splits.

## Must not

- Write application / test source
- Create bank under `features/NNN-slug/`
- Require external spec-tool CLI tooling (installers) or adopt an **external spec-tool constitution** (Skip D / REQ-013)
- Introduce **tracker mutate** / work-item side effects, or **external spec-tool** trees (Skip D / REQ-013)
- Skip confirm-before-write, except the `offer_confirmed` path and the `plan_approved=true` path in Process 4.
- Dump entire bank into orchestrator parent / specialist prompts (`SR-NO-FULL-DUMP` / `SELECTIVE-RETRIEVAL.md`)
- Do not ignore `IC-DIRECT-ORCHESTRATED` - resolve and apply `direct` vs `orchestrated` (`INVOCATION-CONTEXTS.md`)
- Report `complete` without the coverage gate and close both exiting `0`, or run close after a gate that did not exit `0`
- Check, edit or delete a `- [ ] BLOCKING:` line written by a person
- Write `TBD`, `{{...}}` or HTML comments in a bank document
- Auto-commit
- Edit consumer `.gitignore` when `storage_mode` is **global**
- Add or require `/memory-bank/` in `.gitignore`
- Commit secrets into the bank (keys, tokens, connection strings, raw `.env`)
- Leave a phase 2 file as gaps-only when its signal line requires it (write the file, then run the scan again)
- Let a child ask the operator: a child returns `needs-confirm.` and the parent asks
- Start a wave with more than 4 children at once
