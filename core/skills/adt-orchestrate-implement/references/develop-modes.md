# O3 pacing (`step_by_step` | `per_story` | `continuous`)

Pacing controls when O3 stops between serial PLAN steps. It never changes the one-child-at-a-time rule. Cadence meanings and the `per_story` default are owned by `{{GUARDRAILS_PATH}}` section 3.

| Pacing | Parent behavior |
|---|---|
| `step_by_step` | Dispatch the first eligible step, reconcile it into the PLAN, refresh the O3 table, then stop and wait for authorization to continue. This is not a second approval of the PLAN. |
| `per_story` (default, recommended) | Dispatch and reconcile the eligible steps of one story/TS PLAN in PLAN order. When that story has no eligible step left, stop: summarize only that story's steps (outcome, changed paths, evidence, limits), refresh the O3 table, name the next story with its step count, and offer to continue. A plain `continue` runs the next story only. |
| `continuous` | After the initial approved scope and cadence are established, keep dispatching the next eligible step after each successful reconciliation, across all approved PLANs. Stop on completion, a real blocker, or a material scope decision. |

## Choosing the cadence

Reuse a valid cadence already recorded for the approved work. Otherwise ask once at O3 start, in the question form defined by `{{TOOLKIT_ROOT}}/skills/adt-orchestrate-prepare/references/approval-gates.md` (each option's coverage in numbers for the remaining work). A bare affirmative answer means `per_story`. Until the cadence is answered, no step is dispatched. Do not repeat this question on resume. An unanswered material question blocks only the affected work (`{{TOOLKIT_ROOT}}/skills/_shared/agents/QUESTIONS.md`).

## Per-story stop

- Offer to continue in the same conversation. The PLAN holds progress, so a new conversation is an option, never a requirement.
- Suggest a new conversation only when this one has become long.
- Do not dispatch or reconcile a step of the next story until the operator answers.
- The summary covers only the story just finished; earlier stories are not repeated.

## Reconciliation before advancement

After every child result:

1. Inspect changed files and the requested step's acceptance and validation evidence.
2. Update the canonical PLAN row only when its acceptance is met; otherwise preserve or record its blocked/pending state and reason.
3. Re-read the PLAN and refresh the O3 table (`{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/LIVE-STAGE-TABLE.md`).
4. `step_by_step`: stop. `per_story`: dispatch the next eligible step of the same story, or stop at the per-story boundary. `continuous`: continue only when the next step is eligible and no material decision or concurrent owner blocks it.

The receipt is a navigation aid, not completion proof. SESSION flags, claims, and session-specific authorization helpers are not O3 prerequisites. A completed persisted PLAN row is not rerun because a transcript or receipt is absent; inspect partial work before deciding how to resume.
