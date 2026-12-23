# Step 6: End-of-cycle memory-bank offer

**Goal:** offer one `refresh` of the workspace memory bank per development cycle, before final validation and review. The operator decides. Nothing is written without `confirm`.

**Owner:** this file is the only definition of the offer. Skill files point here and do not restate it.

---

## 6.1. When it applies

Offer only when all of these hold:

- Development of the requested scope is finished: no eligible step remains in that scope.
- `bank_root` exists. Resolve it per `_shared/sdd-artifacts/MEMORY-BANK.md` § Path resolution (manifest): `repository` gives `<cwd>/memory-bank/`; `global` gives `<classic.path>/memory-bank/`. If `bank_root` does not exist, do not offer and do not create a bank.
- This run is not a child spawned by another skill.
- No `confirm` or `skip` answer for this offer exists in this conversation yet.

Never offer:

- between steps, or after a `step_by_step` step that is not the last step of the scope;
- from `adt-delivery-*` skills (ADT Delivery keeps its planned update in `adt-delivery-implement` Step 4);
- from `adt-commit`, `adt-push`, or `adt-open-github-pr`.

Children never ask the operator (`_shared/agents/QUESTIONS.md`, section Subagents). A child that would offer writes `bank offer: deferred to parent` in its receipt. The parent makes the offer.

## 6.2. Position

Run this step once, after development and before final validation and review. A skill with no final validation step runs it before its handoff.

## 6.3. Question

Ask one question with ids `confirm` and `skip`. Ids, host component rule, and text rendering: `_shared/agents/QUESTIONS.md`. Use the host question component when the host offers one; otherwise use numbered text. Render the header, question, and labels in the user's conversation language (`_shared/agents/LANGUAGE.md`). Show these fields:

- Mode: `refresh`. Never `refresh-light`.
- bank_root: the resolved path.
- Language: the value after `Language:` in the line that starts with `Language:` in `<bank_root>/project-context.md`.
- Files: the list in 6.4.

If `project-context.md` has no `Language:` line, do not ask. Report `bank offer skipped: bank language not recorded; run /adt-memory-bank - refresh to record it.` and continue to step 7.

Example, pt-BR (example only): `Atualizar o memory-bank em '{bank_root}' com o modo refresh? Idioma: {language}. Arquivos: {files}.` Labels: `confirm` = `Confirmar`; `skip` = `Pular`.

## 6.4. Files

Fixed list shown in the question:

- `<bank_root>/.inventory/sources.json`
- `<bank_root>/.inventory/{modules,changes,run,coverage,baseline}.json` (those that exist)
- `<bank_root>/.inventory/gaps.md`
- `<bank_root>/.inventory/refresh-history.jsonl`
- `<bank_root>/tech-stack.json`
- Template-owned sections of the bank documents that exist under `<bank_root>` (`_shared/sdd-artifacts/MEMORY-BANK.md` rule 5)
- `<repo>/.gitignore`, only when `storage_mode` is `repository` and the SDD block is missing (`_shared/sdd-artifacts/STORAGE.md`)

## 6.5. Answer

| Id | Action |
|---|---|
| `confirm` | Invoke `adt-memory-bank` with `refresh`, `offer_confirmed=true`, `bank_root=<bank_root>`, `language=<language>`. The skill skips its confirmation gate and its language question, then runs the refresh. |
| `skip` | Write nothing. Report `bank offer: skipped`. Continue to step 7. |

Any other reply, silence, or end of turn keeps the question pending (`QUESTIONS.md`). Write nothing while it is pending.

## 6.6. Failure and partial results

The refresh ends with the coverage gate verdict (`_shared/sdd-artifacts/MEMORY-BANK.md`; `adt-memory-bank` `references/coverage-gate.md`). Report it as follows, then continue to step 7 and the final validation:

- `complete`: report `bank update: complete`.
- `partial`: report `bank update: partial`, the gate lines that remain, and that the baseline did not advance.
- `blocked`: report `bank update: blocked`, the gate line that blocks it, and `status_reason`.
- The refresh fails before the gate: report `bank update: failed` with the cause and `status_reason`.

Never report `partial`, `blocked`, or `failed` as success. The result does not undo development work.

## 6.7. Limits

- Never use `refresh-light` in this offer.
- The offer is asked once per cycle. Do not repeat it after `skip` or after a completed refresh.
- Direct `adt-memory-bank` calls keep their own confirmation gate.
