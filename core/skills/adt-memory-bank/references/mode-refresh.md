# Mode: refresh

Full update of an existing bank: every module, every signal, every document, the `Conflicts` and `Open gaps` lists, and `docs/` as a read-only source. Loaded only for a `refresh` run, after `SKILL.md` Process 4. Gate and close: `references/coverage-gate.md`.

## When

- The operator asks for a full refresh or for `/adt-memory-bank - refresh`.
- The Process 2 check selects `refresh`: no `baseline.json`, a stale age, a stale lockfile, or a `stale_lockfile` reason.
- The end-of-cycle offer is confirmed (`offer_confirmed=true`, mode `refresh`). The offer's `confirm` is this mode's confirmation.

## Refuses

- `bank_root` is missing or an MVP file is missing. Offer `create`.
- The bank language is not recorded and the caller did not give one (`SKILL.md` Process 3b).

## Evaluates

- Every module, every signal line, and every bank document.
- Each claim in each document against current evidence.
- The `## Conflicts` and `## Open gaps` lines in `gaps.md`, each against the repository.
- `docs/`, read-only, mapped topic by topic to a bank document.

## Reads

- Each current bank document, one section at a time, with its `Fontes` lines. Never paste the whole bank into a prompt (`SELECTIVE-RETRIEVAL.md`).
- `.inventory/gaps.md` (all sections), `.inventory/modules.json` as a summary, `.inventory/sources.json` (`inventory_summary`, `stack_hints`).
- Per module group: manifests, entry points, configuration and tests that the claims need.
- `README.md`, `AGENTS.md`, `CONTRIBUTING.md`, `docs/` (read-only). Validate the relative links and attachments that a bank document copies or cites.
- Never read: `node_modules`, build output, secret files (`references/secrets.md`).

## Touches

- Template-owned sections of every applicable document, rewritten from evidence (`MEMORY-BANK.md` rule 5). Human content and sections the template lacks stay as written.
- Claims contradicted by code: updated, with a `- [ ] Conflict: ...` line under `## Conflicts` in `gaps.md` (rule 10).
- `gaps.md`: `## Conflicts` and `## Open gaps` lines may be added or removed as rule 11 allows. `## Blocking` lines are never added, edited, checked or removed by the skill. `## Notes` is kept.
- Missing applicable files: created from templates. Phase 2 files named by signal lines. Topic documents only where evidence supports them.
- `tech-stack.json` from `stack_hints` and the manifests; `README.md` `Documents`.
- `.inventory/coverage.json`. The scan writes the other `.inventory/` files.
- Never `docs/` and never application code.

## Gate

`Test-MemoryBankCoverage.ps1 -Mode refresh`. Complete is exit 0. Inputs, verdicts and failure codes: `references/coverage-gate.md`.

## Baseline

`Invoke-MemoryBankInventory.ps1 -Action close -Mode refresh` moves `.inventory/baseline.json` to the current `modules.json`, empties `changes.json` and sets its `last_full_review` (the age anchor), only when the gate exits 0.

## Agents

`references/agent-waves.md` defines the waves. With `subagents` `native`, this mode splits: evidence per module group (wave 1), one writer per document (wave 2) and one verifier per document group (wave 3). With `none`, the same waves run in-parent, in order, with the same gate. The parent runs the scan, the gate, close, `README.md`, `gaps.md`, `coverage.json` and `tech-stack.json`. When `native`, emit one `[Spawn] delegate` line with `criterion=files-edited` before wave 1.

## Steps

1. Confirm the mode and `bank_root` (`SKILL.md` Process 4). With `offer_confirmed=true`, skip the question and use the passed `language`.
2. Run the scan. Exit `0` and exit `2` both continue; `not-ready` is a status (read `status_reason`). Any other exit code is an error: stop and report it.

   ```
   pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -AllowCreateInventory -Action refresh
   ```

3. Read `.inventory/run.json`. Keep `run_id` for step 10.
4. Read `.inventory/modules.json` as a summary (id, kind, file count), as in `references/mode-create.md` step 4.
5. Read `gaps.md` and each bank document, one section at a time.
6. Review each module group against its claims. For each document, keep every claim whose source still exists. Update each claim the code contradicts, and log it as a Conflict. Map each `docs/` topic to one bank document or to a linked deep dive under `bank_root`; keep meaningful examples and references; report what could not be read.
7. Rewrite the template-owned sections of each applicable document from evidence. Keep human content. Incorporate loose content as ordinary documentation in the section the template defines for it (rule 5); never tag it, prefix it or comment it. Delete every HTML comment in the document, including the `<!-- BEGIN GENERATED: x -->` and `<!-- END GENERATED: x -->` marker lines an older version wrote. Keep the content they enclosed as normal content under the template heading that owns it (rule 5). The gate rejects any `<!--`.
8. Create the missing applicable files from templates: the phase 2 files named by signal lines in `gaps.md`, and topic documents where evidence supports them. Update `README.md` `Documents`.
9. Update `tech-stack.json` from `stack_hints` and the manifests. Update the `## Inventory summary` sections from the scan output.
10. Write `.inventory/coverage.json` (contract in `references/coverage-gate.md`): `run_id` from step 3, `mode` `refresh`, one entry per bank `.md` file and for `tech-stack.json`, modules and excluded modules as in create step 9.
11. Run the gate.

    ```
    pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Test-MemoryBankCoverage.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Mode refresh
    ```

    Fix every listed line and repeat, with the same rule as `references/mode-create.md` step 11, until the verdict is `complete`. If a failure cannot be fixed in this run, go to step 13 with the remaining lines.
12. Run close. Exit `0`: the baseline moved. Exit `2`: not closed; the baseline did not move.

    ```
    pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Action close -Mode refresh
    ```

13. Report (`SKILL.md` Process 6), including per-document coverage, evidence paths, conflicts, open gaps and discovery limits.
