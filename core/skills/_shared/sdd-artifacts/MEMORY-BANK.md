# Optional workspace Memory Bank

Reference for the **workspace-scoped** `memory-bank/` format and explicit `adt-memory-bank` operations. Classic SDD and Orchestrated Delivery may consult an existing bank when relevant, but do not require creation, inventory, refresh, or any bank operation as a condition of analysis, planning, implementation, or closeout. Load on demand - do not paste into PRD/PLAN bodies.

For explicit bank creation and full refresh, the bank is the destination for project documentation. A navigable README links applicable domain, architecture, integration and operations deep dives. Existing `docs/` is a read-only source: never modify, move or delete it; removal is exclusively manual by the operator. Preserve human content, record source and destination evidence, and report conflicts and coverage limits. A light refresh is partial and says so.

Install path after sync: `{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/MEMORY-BANK.md`

Companion skill: `adt-memory-bank` (procedures in its `references/mode-*.md` and `references/coverage-gate.md`). Inventory script: `scripts/inventory/Invoke-MemoryBankInventory.ps1`, with the coverage gate `scripts/inventory/Test-MemoryBankCoverage.ps1` beside it. Resolve them via toolkit root / clone (see Inventory below); sync does **not** publish `scripts/` into the host skills install root. Storage resolution: `STORAGE.md` + `STORAGE-RESOLUTION.md` (same manifest as `features/`; load the latter when resolving `bank_root`).

**Credits:** durable-bank ideas are inspired in part by practices around [github/spec-kit](https://github.com/github/spec-kit); this toolkit does **not** run Spec Kit / uv / specify. See `docs/CREDITS.md`.

**Language:** This guideline is **English**. Consumer bank prose follows project convention / content-language (`LANGUAGE.md`); ask once on create only when no evidence of project doc language. Paths and identifiers stay English.

---

## Scope vs CONTINUITY

| Artifact | Scope | Role |
|----------|-------|------|
| `memory-bank/` | **Workspace** (cross-feature; co-located with `features/` via manifest) | Durable map: stack, architecture, domain, conventions, risks |
| `CONTINUITY.md` | **Feature** under `features/NNN-slug/` | Phase, `needs_*`, decisions, typed handoff; **reference** bank path/status only |

**Must not:** place `memory-bank/` under `features/NNN-slug/`. CONTINUITY must not duplicate bank body.

**Classic SDD and Orchestrated Delivery:** memory-bank is optional. Existing content may be read when relevant. Do not auto-create, refresh, or promote content into the bank as an O1/O2/O3 gate. Phase 2 files and refresh operations apply only when the operator explicitly requests a bank operation or another unchanged consumer requires them.

---

## Path resolution (manifest)

Resolve `$Cwd` as the target application/service workspace (not this toolkit repo unless that repo is the subject). Load `STORAGE.md` with `$Workflow = classic`, then:

| `storage_mode` | Bank root (`bank_root`) |
|----------------|-------------------------|
| **repository** | `$Cwd/memory-bank/` |
| **global** | `<classic.path>/memory-bank/` |

`features/` and `memory-bank/` share the same storage root. Never invent a bank path outside that root or under `features/NNN-slug/`.

---

## MVP contract tree

```text
memory-bank/
  README.md
  project-context.md
  tech-stack.json
  architecture.md
  domain-knowledge.md
  conventions.md
  known-risks.md
  .inventory/
    sources.json
    gaps.md
    refresh-history.jsonl
    modules.json
    changes.json
    run.json
    baseline.json
    coverage.json
```

| File | Purpose |
|------|---------|
| `README.md` | Navigable index: `Index`, `Read order`, `Task routing`, `Documents` (names every bank document by its bank-relative path) |
| `project-context.md` | Product purpose, actors, boundaries (short); first line `Language:` |
| `tech-stack.json` | Detected languages, frameworks, package managers, test runners |
| `architecture.md` | Layers, entry points, key modules |
| `domain-knowledge.md` | Bounded contexts / domain terms (evidence-based) |
| `conventions.md` | Repo conventions agents must follow |
| `known-risks.md` | Known footguns, fragile areas |
| `.inventory/sources.json` | Scan output: governance (`status`, `status_reason`), evidence index (curated sources with hash and summary) |
| `.inventory/gaps.md` | Blocking lines, phase 2 signals, conflicts, open gaps, notes |
| `.inventory/refresh-history.jsonl` | Append-only log of every scan (`action`: `inventory`, `create`, `refresh`, `refresh-light`, `close`) |
| `.inventory/modules.json` | Module map: module id, kind, tree hash and the path and SHA-256 of each file. Never file content |
| `.inventory/changes.json` | Added, changed and removed paths since the baseline, `since` (time of the last close) and `last_full_review` (time of the last passed `create` or `refresh` close; a passed `refresh-light` close keeps it) |
| `.inventory/run.json` | Run id, mode, start time and modules hash of the last `create`, `refresh` or `refresh-light` scan |
| `.inventory/baseline.json` | Copy of `modules.json` at the last passed close. Absent until a close passes |
| `.inventory/coverage.json` | Coverage record of the last run, written by the skill (contract in `references/coverage-gate.md`) |

Templates: `skills/_shared/templates/memory-bank/` in this toolkit.

### Phase 2 files (rich contracts)

| File | When **BLOCKING** (or promote immediately) |
|------|--------------------------------------------|
| `database-schema.md` | A migration (`Migrations/*.cs`, `migrations/*.sql`), a `schema.prisma`, or a `*.sql` file with `CREATE TABLE` exists in the repository; or a project manifest (`*.csproj`, `Directory.Packages.props`, `package.json`, `pom.xml`, `build.gradle*`, `requirements.txt`, `pyproject.toml`) declares an ORM or database driver dependency (`Microsoft.EntityFrameworkCore`, `Npgsql`, `Microsoft.Data.SqlClient`, `Dapper`, `MongoDB.Driver`, `typeorm`, `sequelize`, `mongoose`, `pg`, `prisma`, `@prisma/client`, `spring-boot-starter-data-jpa`, `hibernate-core`, `sqlalchemy`); or Prior / cited content has DDL or SQL |
| `api-contracts.md` | An OpenAPI / Swagger file (`openapi*` or `swagger*`, `.yaml`, `.yml` or `.json`) exists in the repository; or a project manifest declares a code-first OpenAPI generator (`Swashbuckle.*`, `NSwag.*`, `Microsoft.AspNetCore.OpenApi`, `@nestjs/swagger`, `swagger-ui-express`, `swagger-jsdoc`, `springdoc-openapi`, `fastapi`) |
| `component-catalog.md` | `package.json` depends on a large UI kit (`react`, `@mui/material`, `antd`, `@angular/core`, `vue`, `storybook`, `tailwindcss`) |

The scan detects files only. It writes a `- [ ] BLOCKING: <doc> required (signal: <path>)` line for each signal whose file is missing; the line disappears on the next scan after the file exists. Prior or cited content that already holds DDL, an OpenAPI body or a UI component map also makes the matching file required; no signal line is produced for it, so the agent writes the file. When a signal is **absent**, record the topic as not applicable or unverified in the coverage record, not as an unchecked gap. Do not require the file.

---

## Retired orchestration gate policy (reference only)

| Policy | Behavior |
|--------|----------|
| Classic / Orchestrated Delivery | No automatic bank gate; optionally read relevant existing files. |
| Explicit `adt-memory-bank` | Use the selected mode and its own authorization; the skill remains directly invocable. |

---

## Healthy bank (single definition)

A bank is **healthy** when all six conditions hold. They are read from the files on disk, without a scan:

1. The seven MVP files exist, `README.md` included.
2. `.inventory/baseline.json` exists and is readable. Only a passed close writes it.
3. `.inventory/sources.json` has `status` `ready`.
4. `.inventory/changes.json` lists no `added`, `changed` or `removed` path.
5. `.inventory/gaps.md` has no unchecked `- [ ] BLOCKING:` line.
6. The age anchor (`last_full_review` in `changes.json`, or `since` when that is absent) is not older than `stale_days`.

Phase 2 files are not required by this definition; a missing one that a signal requires makes condition 5 fail. The result describes the last scan. A repository change after that scan is reported by the next scan.

---

## Stale and not-ready reasons

The scan writes `status` (`ready` or `not-ready`) and one `status_reason` into `sources.json`. When several apply, the scan writes the first in this order: integrity reasons, close gate, `human_blocking`, `missing_document`, `stale_lockfile`, `pending_changes`, `stale_age`.

| `status_reason` prefix | Meaning and condition |
|------------------------|-----------------------|
| `pending_changes` | Stale. Files added, changed or removed since the baseline (compared by hash in `modules.json`). Cleared only by a passed close. |
| `stale_lockfile` | Stale. With a baseline: a lockfile or `*.sln` was added or changed since it (`package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `bun.lockb`, `Directory.Packages.props`, `packages.lock.json`, `Cargo.lock`, `poetry.lock`, `uv.lock`, `go.sum`, `Gemfile.lock`, `composer.lock`, `*.sln`). Without a baseline: such a file was written after the `generated_at` of the previous scan. |
| `stale_age` | Stale. The age anchor is older than `stale_days` (default 90, kept from the existing `sources.json`; no other override). The anchor is `last_full_review`; without it, the last close (`since`), or the previous `generated_at` when there is no baseline. |
| `human_blocking` | Not healthy. An unchecked `- [ ] BLOCKING:` line in `gaps.md` written by a person. Phase 2 signal lines are not counted here. |
| `missing_document` | Not healthy. A phase 2 signal names a file (`api-contracts.md`, `database-schema.md` or `component-catalog.md`) that is not written yet. It clears on the scan after the file exists. |
| `coverage_gate_not_passed` | Close only. The gate did not exit 0; the baseline did not move. |
| `coverage_gate_missing` | Close only. `Test-MemoryBankCoverage.ps1` is not beside the scan script. |
| `baseline_unreadable` | Not healthy. `baseline.json` exists but cannot be parsed; pending changes cannot be computed. |
| Integrity: `no_sources`, `path_escape`, `path_reparse_point`, `incomplete_hash`, `sources_unreadable`, `prior_snapshot_invalid`, `prior_hash_missing`, `source_limit_exceeded`, `invalid_root` | Not ready. Fix the cause and run again. |

`bloated_reset` is informational: the run stays `ready`. A changed source file no longer sets a status; it appears in `changes.json`.

A bank is **stale** when `pending_changes`, `stale_lockfile` or `stale_age` applies. It is **not healthy** when any reason applies, or when a condition of the healthy definition fails.

Exit codes of the scan: `0` = `ready`; `2` = `not-ready` (not a crash; read `status_reason`); any other exit = error.

---

## Blocking gaps and the gaps.md merge

`.inventory/gaps.md` is rewritten by each scan with these sections: `## Blocking`, `## Phase 2 / rich contracts`, `## Conflicts`, `## Open gaps` and `## Notes`.

- A `- [ ] BLOCKING:` line written by a person stays under Blocking. The skill never adds, edits, checks or removes it. The person checks the box or deletes the line after acknowledgement. A checked line stays as history and no longer blocks.
- A phase 2 signal line (`- [ ] BLOCKING: <doc> required (signal: <path>)`) is written by the scan and regenerated on every scan. It is unchecked until the file exists. The coverage gate does not report it as `blocked`: while the file is missing the gate reports `phase2_missing` (partial); once the file exists the line no longer fails the gate.
- `- [ ] Conflict: ...` lines are kept under Conflicts (rule 10). Other `- [ ] ...` lines are kept under Open gaps. Plain text is kept under Notes. Checked checklist lines that are not BLOCKING are dropped.
- A Conflicts or Open gaps line is removed only when what it records no longer exists in the repository (rule 11). Light refresh does not infer resolution without evidence.
- Source drift writes no checkbox. A legacy `source drift detected` line is removed on the next scan.
- Human notes pass the same sensitive-content redaction as the rest of the scan output.

---

## Explicit create / refresh rules

1. **Confirm before write** (user chat language): show path, mode and the check result; wait for **sim** / **ajustar** / **cancelar** (or session-equivalent). A healthy read-only path needs no confirm. The end-of-cycle offer (`developer-common/step-6-memory-bank-offer.md`, mode `refresh` only) is the confirmation for its own `refresh` call; direct calls keep this rule. The offer never uses `refresh-light`.
2. **No application code** - never create/edit `*.cs`, `*.ts`, app sources, migrations, etc. Bank + `.inventory/` only.
3. **No Spec Kit / uv / specify** - inventory is PowerShell (or agent Glob/Grep); no Python toolchain required on the consumer.
4. **Secrets** - never write API keys, tokens, connection strings, passwords, PII. Use env var **names** or `***`.
5. **Section ownership** - ownership is by section heading, not by comments. The sections a template defines are owned by the skill. `create` fills them. `refresh` rewrites them from current evidence, keeps each claim whose source still exists (rule 11), and keeps each existing overview, stack and layers statement unless current code contradicts it (rules 9 and 10). `refresh-light` rewrites only the sections of a document that cite or describe a changed path or module, its `## Inventory summary` section, and `tech-stack.json` when the stack changed. A section the template does not define is kept as written; a conflict with current code is reported under rule 10, not silently overwritten. Content in a bank document that does not fit the skill's pattern (an unlabeled note, a legacy checklist, text under an unknown heading, a section the template lacks) is incorporated as ordinary documentation: placed in the section and format the template defines for that kind of content, written in the bank language, with its `Fontes` when it is a claim. It is never tagged, prefixed or commented. If no template section fits, add a normal heading to the closest document and record it in the README `Documents` section.
6. **Selective read** - orchestrator parents load only the bank files needed for the current decision; never dump the entire bank into the parent prompt. Normative rule: `SELECTIVE-RETRIEVAL.md`; smoke: `Assert-CoreContracts.ps1` (SelectiveRetrieval section).
7. **Inventory → specialist synthesis** - after inventory, `adt-memory-bank` runs the signal→specialist flow in `skills/adt-memory-bank/references/inventory-specialist-synthesis.md`. Skip D: no tracker mutate, no external spec-tool constitution.
8. **Sources per material claim.** Each material claim in `architecture.md`, `domain-knowledge.md`, `conventions.md` and `known-risks.md` cites its source in the `Fontes` column or line. Use `path (hash12)` for a file that appears in `modules.json` or `sources.json`; `hash12` is the first 12 characters of that file's SHA-256. Otherwise use `path (verified YYYY-MM-DD)` when the bank's recorded `Language:` is English, or `path (verificado em AAAA-MM-DD)` when it is pt-BR, with the UTC date of the run. Separate several sources with `; `. A decision's date is the date of its source (commit or document); use the run date when the source has none. Cite files, not directories: the gate checks only paths with an extension.
9. **Admission of new synthesized content.** Add a flow, a pitfall or a decision only when it is costly to rediscover: it needs reading two or more files to reconstruct, or it is a trap that fails without an error message, or it records a reason that no single source states. Existing overview, stack and layers content stays as written.
10. **Conflicts.** When current code contradicts a bank claim, current code wins: update the claim and add `- [ ] Conflict: <old claim> vs <evidence path> (dated as in rule 8)` under `## Conflicts` in `.inventory/gaps.md`. Never update a claim without that line.
11. **Non-pruning.** An item (generated claim, gap line, flow, decision or risk) leaves the bank only when what it protects no longer exists in the repository. A later inventory that omits it, or a refresh that does not find it, is not a reason to remove it.
12. **Writing for agents.** State each claim so it can be verified: name the file path and symbol, or give the exact command in backticks. Do not copy code from the repository into the bank; link the canonical file path instead.
13. **Coverage gate.** A run is complete only when `Test-MemoryBankCoverage.ps1` exits `0` and `Invoke-MemoryBankInventory.ps1 -Action close -Mode <mode>` exits `0`. The verdict is `complete`, `partial` or `blocked`. `blocked` covers an unreadable input, a missing template folder, and an unchecked BLOCKING line. `partial` covers every other failure, including any `unverified` document. The gate writes nothing. Until close exits `0`, `baseline.json` does not move. The report starts with the verdict and lists every failure line.
14. **Coverage record.** After each scan of a mode, the skill writes `.inventory/coverage.json` with the `run_id` of `run.json`: one entry for each bank `.md` file and for `tech-stack.json`, the modules each document covers, and a reason for each module no document covers. The contract is in `skills/adt-memory-bank/references/coverage-gate.md`.
15. **No fallback completion.** Without the inventory and gate scripts there is no `run.json`, `modules.json` or gate. Such a run cannot be `complete`; its report says so and it does not run close.

### Modes (`adt-memory-bank`)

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

---

## Versioning (commit bank when product knowledge; never commit secrets)

| `storage_mode` | Bank on disk | Consumer `.gitignore` |
|----------------|--------------|------------------------|
| **repository** | `$Cwd/memory-bank/` | **Do not** add or require `/memory-bank/` in the SDD block (`STORAGE.md`). Commit bank when product knowledge; never commit secrets. |
| **global** | `<classic.path>/memory-bank/` | **Do not** edit project `.gitignore` (bank is outside the consumer git tree) |

Memory-bank holds durable product knowledge when useful — **commit bank when product knowledge; never commit secrets** (no keys, tokens, connection strings, raw `.env`). Do **not** treat `/memory-bank/` as a required SDD gitignore entry.

Toolkit itself may keep templates only - not a live bank unless documenting the toolkit as subject.

---

## Orchestrated phases

| Phase | Bank operation |
|-------|----------------|
| **O3** (`adt-orchestrate-implement`) | No automatic bank operation. The parent makes one end-of-cycle `refresh` offer (`developer-common/step-6-memory-bank-offer.md`); never `refresh-light` in that offer. |
| **O1** | After ARCH **sim**: **point-promote** `memory-bank/architecture.md` so it is not left draft / `needs-confirm`. Optional point-promote of domain/risk facts. **Not** a full scan. |
| **O2** | **No** full scan (O2 does not change app code). If style changed or ARCH was approved this feature, the CONTINUITY memory-bank status is `refreshed` (point-promote `architecture.md` if not already done). |

Do **not** run a full scan at every O1/O2 start. **Point-promote** of `architecture.md` after ARCH **sim** is a targeted file update, **not** a full scan.

---

## Inventory (script or agent fallback)

**Script resolution order** (do **not** Glob only under the host skills install root):

1. `{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1` (or agent-dev-toolkit clone / `AGENTS.md` toolkit root). `Test-MemoryBankCoverage.ps1` is in the same folder.
2. Relative from toolkit repo when `$Cwd` is the toolkit: `./scripts/inventory/Invoke-MemoryBankInventory.ps1`
3. Optional synced copy under install root **if present**
4. Only then agent fallback (`adt-memory-bank/references/inventory-fallback.md`), which cannot complete a run (rule 15).

Scan commands (`-Action` is `create`, `refresh`, `refresh-light`, `inventory` or `close`; `close` takes `-Mode`):

```powershell
pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -AllowCreateInventory -Action <action>
pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Action close -Mode <mode>
```

- **Discovery:** the file list is `git ls-files -co --exclude-standard` in the repository. Without git, or when `RepoPath` is a subfolder of a repository, a walk excludes `.git`, `node_modules`, `bin`, `obj`, `dist` and `vendor`. Files under the bank root are never modules.
- **Modules:** each file groups under its nearest ancestor folder that holds a manifest (`*.csproj`, `package.json`, `pyproject.toml`, `go.mod`, `Cargo.toml`, `pom.xml`, `build.gradle`, `build.gradle.kts`). A file with no manifest ancestor groups by the first two folders of its path. Files at the root form module `.`.
- **Writes:** only under `<bank_root>/.inventory/`. Create, refresh and refresh-light write `run.json`; close writes `baseline.json` only when its gate passes. Every action appends one line to `refresh-history.jsonl`.
- **Sources:** `sources.json` (schema_version **3**) keeps a curated list with `hash`, `length`, `last_write_utc` and a `summary`. Paths are repo-relative forward-slash paths; a path that is or passes through a reparse point is never read or hashed. More than 200 curated sources is the integrity reason `source_limit_exceeded` (not ready).
- **Portable roots (required):** `sources.json` top-level `repo_path` MUST be `.` and `bank_path` MUST be a repo-relative forward-slash path (usually `memory-bank`). **Never** write OS absolute / drive-letter / user-home machine paths — the file is versioned under `memory-bank/`. `refresh-history.jsonl` `repo` field uses the repo leaf name or `.`, never an absolute path.
- **Bloated index:** an existing `sources.json` with more than 200 paths is reset to curated discovery; the reset is noted as `bloated_reset`. A prior `sources.json` with no non-empty `sources` array is not a baseline: `prior_snapshot_invalid`.
- The skill passes `-AllowCreateInventory`. Preserve `- [ ] BLOCKING:` lines on every scan; the text after the prefix passes the same redaction as other notes.

---

## Handoff strings

```text
/adt-memory-bank
/adt-memory-bank - create
/adt-memory-bank - refresh
/adt-memory-bank - refresh-light
/adt-orchestrate-analyze
```

## adt-sdd-plan read

In `adt-sdd-plan`, an existing bank is read-only. An old or incomplete bank does not block. A missing bank asks permission once. Current code wins when it disagrees with the bank.
