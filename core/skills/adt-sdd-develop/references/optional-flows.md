## Closeout after the requested implementation scope

When the requested scope completes, first make the end-of-cycle bank offer once in direct context (`{{TOOLKIT_ROOT}}/skills/_shared/developer-common/step-6-memory-bank-offer.md`), then run the validation required by the PLAN and perform one substantive `adt-code-review`. Reuse a current result when it covers the same stack, command, and unchanged working tree; do not repeat a full suite for ceremony. If the review causes an in-scope correction, rerun only affected checks and recheck the correction. Record results and limits in the PLAN evidence. For `step_by_step`, do not close the whole plan after an intermediate step; stop at the cadence boundary. See `_shared/sdd-artifacts/PIPELINE.md` § Closeout.

## Optional handoffs (user-driven)

| After last step | User may run |
|-----------------|--------------|
| Commit | `/adt-commit` (asks only for the commit message) |
| Open PR | GitHub web UI with repo template - no external work-item fields |

Do not auto-create PRs or link external trackers.

## After all requested PLAN scope is done

Report completion and its evidence. Commit and PR remain optional handoffs and require the user's request.

Example handoff in pt-BR:

```text
US/PLAN concluído. Posso ajudar com uma revisão ou preparar o commit se você solicitar.
```

### Commit handoff

`/adt-commit` asks only for the commit message. It asks no memory-bank or documentation question. The end-of-cycle bank offer runs once before final validation and review (line 3 above and `{{TOOLKIT_ROOT}}/skills/_shared/developer-common/step-6-memory-bank-offer.md`).

### After `/adt-code-review` with Changes required

Recommended loop (not mandatory) — ask each (**sim** / **pular**); see `adt-code-review` Handoff.

---
