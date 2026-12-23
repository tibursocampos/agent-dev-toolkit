# adt-memory-bank - command playbook

**Load after Step -1 gates.** Ordered step discovery without dumping `SKILL.md` Process. Load **one** mode file for the active mode, plus `coverage-gate.md` before the first gate run (`SKILL-REFERENCE-RETRIEVAL.md`).

| Step | Action | Lazy section / contract |
|------|--------|-------------------------|
| -1b | Caveman Lite when active | `CAVEMAN.md` |
| 1 | Gate check; load MEMORY-BANK + STORAGE; resolve `invocation_context` | `MEMORY-BANK.md`, `STORAGE.md`, `INVOCATION-CONTEXTS.md` |
| 2 | Resolve `bank_root`; read-only check selects the mode (create, refresh, refresh-light, healthy) | `STORAGE.md`; `MEMORY-BANK.md` healthy and stale rules |
| 3 | Gitignore (repository mode only) | `STORAGE.md`; `references/versioning.md` |
| 3b | Bank language | `QUESTIONS.md` |
| 4 | Confirm before write (**sim**); skipped when `offer_confirmed=true` from the end-of-cycle offer | `QUESTIONS.md` |
| 5 | Resolve scripts; run the mode file (scan, coverage record, gate, close) | `references/mode-create.md`, `references/mode-refresh.md`, `references/mode-refresh-light.md`, `references/coverage-gate.md` |
| 5 | Documents from templates or evidence | `references/template-map.md`, `references/generated-markers.md`, `references/tech-stack.md` |
| 6 | Report: verdict word first; gate lines; scan governance fields; per-document coverage; handoff (STOP; no O1/O2/O3 in this skill) | `references/secrets.md`, `references/dry-run.md` |

Never place the bank under `features/`. Never write app code. Secrets checklist: `references/secrets.md`. Skip D: no tracker mutate, no external spec-tool constitution.
