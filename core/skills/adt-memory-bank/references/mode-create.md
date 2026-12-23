# Mode: create

Runs when `bank_root` or one MVP file is missing. `init` is an alias of this mode. Loaded only for a `create` run, after `SKILL.md` Process 4. Gate and close: `references/coverage-gate.md`.

## When

- `bank_root` is missing, or any of the seven MVP files is missing (`README.md`, `project-context.md`, `tech-stack.json`, `architecture.md`, `domain-knowledge.md`, `conventions.md`, `known-risks.md`).
- The operator asks for `init` or `create`, or the Process 2 check selects `create`.

## Refuses

- Every MVP file exists. Report the bank as present and offer `refresh`. This mode never rewrites existing files.
- The bank language is not resolved (`SKILL.md` Process 3b).

## Evaluates

- Every module in `.inventory/modules.json`.
- Every phase 2 signal line the scan wrote to `.inventory/gaps.md`.
- Every MVP file, and every phase 2 file whose signal exists.

## Reads

- Templates under `{{TOOLKIT_ROOT}}/skills/_shared/templates/memory-bank/`, through `references/template-map.md`.
- `.inventory/modules.json` as a summary only: module id, kind and file count. Read a module's file list only when its hashes are needed.
- Per module group: the manifests, entry points and configuration that the claims need. Read the files the evidence requires, not the whole group.
- Repository documentation, read-only: `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `docs/`, other root documents.
- `.inventory/sources.json` (`inventory_summary`, `stack_hints`) and `.inventory/gaps.md`.
- Never read: `node_modules`, build output, secret files (`references/secrets.md`), or the bank beyond the templates and the files this run writes.

## Touches

- MVP files listed under When.
- Phase 2 files (`database-schema.md`, `api-contracts.md`, `component-catalog.md`) only for the signal lines that name them.
- Topic documents under `domains/`, `integrations/`, `operations/` or `architecture/`, only where the evidence supports them. Each has an `## Index` and is named in `README.md`.
- `README.md`: `Index`, `Read order`, `Task routing`, `Documents`.
- `.inventory/coverage.json`. The scan writes the other `.inventory/` files.
- Never `docs/` and never application code.

## Gate

`Test-MemoryBankCoverage.ps1 -Mode create`. Complete is exit 0. Inputs, verdicts and failure codes: `references/coverage-gate.md`.

## Baseline

`Invoke-MemoryBankInventory.ps1 -Action close -Mode create` moves `.inventory/baseline.json` to the current `modules.json`, empties `changes.json` and sets its `last_full_review` (the age anchor). It does so only when the gate exits 0.

## Agents

`references/agent-waves.md` defines the waves. With `subagents` `native`, this mode splits: evidence per module group (wave 1), one writer per document (wave 2) and one verifier per document group (wave 3). With `none`, the same waves run in-parent, in order, with the same gate. The parent runs the scan, the gate, close, `README.md`, `gaps.md`, `coverage.json` and `tech-stack.json`. When `native`, emit one `[Spawn] delegate` line with `criterion=files-edited` before wave 1.

## Steps

1. Confirm the mode and `bank_root` (`SKILL.md` Process 4). Before the first write, ensure the `.gitignore` block (Process 3) for repository storage.
2. Run the scan. Exit `0` (`ready`) and exit `2` (`not-ready`) both continue. `not-ready` is a status: read `status_reason` and keep it for the report. Any other exit code is an error: stop and report its message.

   ```
   pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -AllowCreateInventory -Action create
   ```

3. Read `.inventory/run.json`. Keep `run_id` for step 9.
4. Read `.inventory/modules.json` as a summary (id, kind, file count). Do not print the file entries.

   ```
   pwsh -NoProfile -Command "(Get-Content -Raw -Encoding UTF8 '<bank_root>/.inventory/modules.json' | ConvertFrom-Json).modules | Select-Object id, kind, @{n='files';e={@($_.files).Count}}"
   ```

5. Read the `## Blocking` and `## Phase 2 / rich contracts` sections of `gaps.md`. Each line `- [ ] BLOCKING: <doc> required (signal: <path>)` names a phase 2 file to write in step 7.
6. Evidence: for each module group, read the files that show its purpose, entry points and contracts. For every claim, record the source path and its `hash12`: the first 12 characters of the SHA-256 in `modules.json` (`files[].hash`).
7. Write the MVP files from the templates, then each phase 2 file named in step 5 (`references/template-map.md`). Replace every placeholder with evidence or with a state in `coverage.json`. No `TBD`, no `{{`, no HTML comment. Every document has `## Index` and every heading of its template.
8. Write `README.md`. Its `Documents` section names every bank document by its bank-relative path, topic documents included.
9. Write `.inventory/coverage.json` (contract in `references/coverage-gate.md`): `schema_version` 1, `run_id` from step 3, `mode` `create`. One entry for each bank `.md` file and for `tech-stack.json`. `modules` lists every module the document covers. `excluded_modules` gives a reason for each module no document covers.
10. Run the gate.

    ```
    pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Test-MemoryBankCoverage.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Mode create
    ```

11. Read the first line `verdict:`. If it is not `complete`, fix every listed line. A change to a repository file, to a phase 2 file or to `gaps.md` needs the scan again (step 2, same `-Action`), then copy the new `run_id` into `coverage.json`. A change only to a document or to `coverage.json` needs step 10 alone. Repeat until `complete`. If a failure cannot be fixed in this run, go to step 13 with the remaining lines.
12. Run close only when the gate of step 10 exited `0` (verdict `complete`). Otherwise skip close: the baseline does not move. Close exit `0`: the baseline moved. Close exit `2`: not closed; the gate lines and `status_reason` give the reason.

    ```
    pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Action close -Mode create
    ```

13. Report (`SKILL.md` Process 6).
