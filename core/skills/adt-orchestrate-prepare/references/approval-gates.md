## One approval before implementation

Finish substantive review of the implementation PLANs before requesting approval. Present the complete portable PLAN path or the explicitly listed set of PLAN paths, with a concise summary of scope, material decisions, and notable validation limits. Include the O3 cadence options (below) in the same question.

Ask once whether the presented plan or set is approved for implementation, and which O3 cadence applies. Accept an explicit affirmative, a request to adjust, or cancellation in the user's language. Silence is not approval. Approval applies only to the plans presented; a new plan or material scope change needs its own decision.

No separate approval is required to draft, revise, or save FEATURE, STORY, PRD, or PLAN documents. Do not persist `write_confirmed`, `content_approved`, or another session token as authority. Do not ask again because O2 advances to another document phase or resumes without a material change.

| Answer | Action |
|---|---|
| Approve | Record the approval and the chosen cadence briefly in the PLAN (its `Cadência` row) or handoff context, and route only the listed plans to implementation. |
| Adjust | Update the affected draft, re-review it, and present the changed plan scope for a decision if the implementation outcome or scope changed materially. |
| Cancel | Stop before implementation and leave the prepared artifacts as drafts. |

## O3 cadence options in the approval question

Ask the cadence in the same message as the approval, in the user's conversation language (`{{TOOLKIT_ROOT}}/skills/_shared/agents/LANGUAGE.md`). It remains one approval. Each option states its coverage with numbers from the presented set (`<S>` stories/TS and `<T>` steps in total):

| Option | Covers |
|---|---|
| `per_story` (default, recommended) | The first story/TS PLAN in set order (`<story>`, `<n>` steps), then stops for a summary and a `continue` answer. |
| `step_by_step` | Stops after each of the `<T>` steps. |
| `continuous` | All `<S>` stories/TS and `<T>` steps, without a stop until completion or a real blocker. |

Pacing semantics are owned by `{{GUARDRAILS_PATH}}` section 3. A bare affirmative answer approves the set and records `per_story`. An answer that names a cadence records that cadence. A recorded cadence is reused at O3 start and on resume; it is not asked again.

O2 owns one progress table for preparation and approval. Do not add an approval/status table or make internal `adt-sdd-spec` / `adt-sdd-plan` calls display a second table.
