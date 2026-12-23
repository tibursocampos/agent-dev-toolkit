# Mode: refresh-light

Updates only what changed since the last baseline: the affected sections of the affected documents. Loaded only for a `refresh-light` run, after `SKILL.md` Process 4. Gate and close: `references/coverage-gate.md`.

## When

- The operator asks for a light refresh or for `/adt-memory-bank - refresh-light`.
- The Process 2 check finds added, changed or removed paths in `changes.json` and no stale reason.

## Refuses

- `bank_root` or an MVP file is missing. Stop and offer `create`.
- No baseline (`changes.json` has `"baseline": false`, or `baseline.json` is missing). Stop and offer `refresh` with confirmation.
- No previous `.inventory/coverage.json`. Stop and offer `refresh`.
- A changed path maps to no coverage entry (`unmapped_change`): a new module, a new file in an unmapped area, or a document that does not cite it. Stop and offer `refresh` with confirmation. This mode never creates documents.

## Evaluates

- Only the change set: `added`, `changed` and `removed` paths from `changes.json`.
- Only the documents in scope: entries of the previous `coverage.json` whose `modules` contain the module of a changed path, or whose `sources` contain the changed path.
- This mode does not review documents outside its scope, so overview documents (`project-context.md`, `README.md`) may need `refresh` after behaviour changes.

## Reads

- `.inventory/changes.json`, `.inventory/run.json`.
- `.inventory/modules.json` for the module of each added or changed path. `.inventory/baseline.json` for the module of each removed path.
- The previous `.inventory/coverage.json`.
- For each scope document: the sections that cite or describe a changed path or module, and the source files those sections cite.
- Neighbours: other sections of the same document that the affected section links to.

## Touches

- Only the sections of scope documents that cite or describe a changed path or module (D1). A section the change does not affect is not rewritten.
- `## Inventory summary` of each scope document that has that section.
- `tech-stack.json`, only when `stack_hints` changed.
- `Fontes` of the touched claims: new `hash12` values for the files now cited.
- `.inventory/coverage.json`. The scan writes the other `.inventory/` files.
- `README.md` is not changed by this mode.
- Never `docs/` and never application code.

## Gate

`Test-MemoryBankCoverage.ps1 -Mode refresh-light`. Complete means every change maps to a document in scope and every in-scope document is `reviewed`. The gate runs its document-wide checks (`placeholder`, `html_comment`, `index_missing`, `not_linked`) on every bank document, and its template, `Fontes` and source checks only on the in-scope documents. Inputs, verdicts and failure codes: `references/coverage-gate.md`.

## Baseline

`Invoke-MemoryBankInventory.ps1 -Action close -Mode refresh-light` moves `.inventory/baseline.json` to the current `modules.json` and empties `changes.json`, only when the gate exits 0. Close sets `since` for every mode, but only a passed `create` or `refresh` close sets `last_full_review`, the age anchor. A light refresh keeps the previous `last_full_review`, so it never resets the full-review age.

## Agents

`references/agent-waves.md` defines the waves. When `subagents` is `native`, a small run (at most 3 edited files, 6 read files, 150 lines and no exclusion, per the `SPAWN.md` Delegation checklist) stays in the parent in `adaptive`: emit one `[Spawn] trivial` line with `criterion=none` and spawn nothing. In `always`, or for a larger run, emit one `[Spawn] delegate` line and run waves 1 to 3 for the scope documents only, with one writer per scope document. With `none`, the same steps run in-parent. The parent runs the scan, the gate, close and `tech-stack.json` when `stack_hints` changed.

## Steps

1. Run the scan. Exit `0` and exit `2` both continue.

   ```
   pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -AllowCreateInventory -Action refresh-light
   ```

   Any other exit code is an error: stop and report its message.
2. Read `.inventory/changes.json`. If `baseline` is `false`, stop and offer `refresh` (Refuses). If `added`, `changed` and `removed` are all empty, report `no changes since baseline`, do not run close (the age anchor stays), and stop.
3. Read `.inventory/run.json`. Keep `run_id` for step 7.
4. Map each changed path to its module: `modules.json` for `added` and `changed`, `baseline.json` for `removed`.
5. Read the previous `.inventory/coverage.json`. Select the scope entries: those whose `modules` contain a mapped module, or whose `sources` contain a changed path. A changed path with no scope entry is `unmapped_change`: stop and offer `refresh`.
6. Review each scope document. Read the sections that cite or describe a changed path or module, and the changed source files. Update only those sections, the `## Inventory summary` section, `tech-stack.json` when the stack hints changed, and the `Fontes` of the touched claims. Log a code-contradicted claim as a Conflict in `gaps.md` (`MEMORY-BANK.md` rule 10). A scope document that needs no text change, including `tech-stack.json` and an unchanged `## Inventory summary`, is still re-checked here and listed as reviewed in step 7.
7. Update `.inventory/coverage.json`. Start from the previous content. Set `run_id` from step 3 and `mode` to `refresh-light`. For each scope entry set `state` to `reviewed`. Set `modules` to the current values, and `sources` to the files the document cites now (after step 6), each with its current `hash12` from `modules.json` or `sources.json`. Drop every source the document no longer cites. Leave the other entries and `excluded_modules` unchanged.
8. Run the gate.

   ```
   pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Test-MemoryBankCoverage.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Mode refresh-light
   ```

   If the verdict is not `complete`, fix every listed line and repeat with the same rule as `references/mode-create.md` step 11. If a failure needs a new document or a new module, stop and offer `refresh`.
9. Run close only when the gate of step 8 exited `0`. Otherwise skip close: the baseline does not move. Close exit `0`: the baseline moved. Close exit `2`: not closed.

   ```
   pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Action close -Mode refresh-light
   ```

10. Report (`SKILL.md` Process 6): the changed paths, the scope documents, the sections rewritten, the verdict, and the sections left unchecked (a light refresh never covers the whole bank). Say that documents outside the scope were not reviewed, and that overview documents (`project-context.md`, `README.md`) may need `refresh` after behaviour changes.
