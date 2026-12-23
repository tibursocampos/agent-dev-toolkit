# Portable question and gate contract (operator questions)

Canonical contract for **how** the agent asks the operator a blocking question, **how** an answer maps to a stable id, and **when** dependent work may continue. Orthogonal to **when** to spawn (`SPAWN.md`) and to **which** language each surface uses (`LANGUAGE.md`).

Install path after sync: `{{TOOLKIT_ROOT}}/skills/_shared/agents/QUESTIONS.md`

Other files point here. Gate wording and blocking rules are not restated elsewhere.

## Order rule

1. If the host offers a question component (see the host mechanism table) **and** the selected answer is returned to the agent in an observable form, use the component and wait. For an asynchronous component, follow section "Asynchronous question components" below.
2. If the component cannot open, disappears, expires, or stops delivering observable answers, keep the same question pending and present it in text in the conversation language with numbered options when applicable.
3. Keep the affected work paused. Independent work may continue within the active workflow. The question stays `pending` until its state is `answered` (see States). Silence, a timeout, or the end of the turn is never an answer.
4. A material doubt about business, architecture, scope, or behavior that the work depends on goes through this contract. The agent never decides it alone. Work that does not depend on the doubt continues.
5. Every blocked report uses one wording: `<state>. Cause: <cause>. Needed: <action>.` Example: `Step S3 BLOCKED; S4 continues. Cause: refund window not in the PLAN. Needed: operator states the window.`

A host **offers** a question component when the host mechanism table names a tool for it, or the row is explicitly `operator-confirmed component`, and the selected answer is returned to the agent. No other signal counts as an offer.

## Host mechanism table

| Host | Mechanism | Evidence in this repo |
|------|-----------|-----------------------|
| `claude` | `AskUserQuestion` | `adapters/_shared/GuardCommon.ps1` `Test-ToolkitReadOnlyToolName`, `$readOnlyTools` entry `claude`; operator also confirms a usable component for US03. |
| `grok` | `AskUserQuestion` | `adapters/_shared/GuardCommon.ps1` `$readOnlyTools` entry `grok` |
| `zcode` | `AskUserQuestion` | `adapters/_shared/GuardCommon.ps1` `$readOnlyTools` entry `zcode` |
| `hermes` | `ask_user` | `adapters/_shared/GuardCommon.ps1` `$readOnlyTools` entry `hermes`; `adapters/hermes/assets/plugins/agent-dev-toolkit-guard/__init__.py` (`ask_user` in the read-only tool list); operator also confirms a usable component for US03. |
| `cursor` | `cursor/ask_question` | Named by the official ACP reference and operator confirms a usable component for US03. Use it only when its selected answer reaches the agent; otherwise fall back to numbered text. |
| `antigravity` | `none` | No verified question component. |
| `codex` | `request_user_input_async` | Current Codex surface exposes this question component. The call returns immediately and the answer arrives only later; see section "Asynchronous question components" below. The operator selected an option and the answer reached the agent during US03 execution. |
| `copilot` | `operator-confirmed component` | Operator confirms the component is usable for US03 and its answer reaches the agent; this repository does not record the mechanism name. Do not invent a tool name. |
| `opencode` | `none` | Documented as the `question` permission, which asks the user during execution (https://opencode.ai/docs/permissions/). Blocking behaviour and subagent behaviour not verified: ask in text until a live run shows the answer reaching the agent. |
| `openhands` | `none` | No verified question component. |

Rules for this table:

- `none` means no question component is confirmed for the active host surface: use numbered text.
- `operator-confirmed component` means the operator has confirmed that the host component is usable and its answer reaches the agent, even though this repository does not record a mechanism name. Use the component and do not invent a tool name.
- For US03, the operator confirms usable components on Codex, Claude, Cursor, Hermes, and Copilot. This does not extend to other hosts. For any other host or any component whose answer is not observable, keep the numbered-text fallback.
- Use only the row for the current host. Never invoke another host's tool.
- A name in the evidence column shows that the toolkit knows the tool name. It does not prove that the answer returns to the agent. Treat the mechanism as usable only after a live run shows the selected answer reaching the agent, and record that run in the adapter evidence (`adapters/README.md`).

## Asynchronous question components

- A component is asynchronous when its call returns before the operator answers. Codex `request_user_input_async` is one. An `accepted` or similar return is not an answer. The question stays `pending`.
- After asking, do not send a final message and do not end the turn. Independent work may continue. When none is left, wait with the host wait tool (codex: `clock.sleep`, about 60 seconds) and check whether the answer arrived.
- If no answer arrived after the wait, present the same question once as numbered text in the conversation language. That message may end the turn; the question stays `pending`. Do not open the component again for the same unchanged question.
- If the host has no wait tool available in the session, do not use the asynchronous component. Ask in numbered text.
- The toolkit cannot control whether a host UI keeps the component visible.

## Decision: no capability flag in this phase

The table above is the contract. No `interactiveQuestion` capability is added to `adapters/registry.json` or `adapters/_contract/AdapterContract.ps1`. Reason: keeps this change small. The capability can be added later if a validator needs it.

## Option schema

- **Ids** are stable English tokens. They never change with the conversation language.
- **Labels and descriptions** are written in the user's conversation language.
- **Single select** is the default. Use multi-select only when the options are not mutually exclusive, and say so in the question.
- **Other / free text** is always allowed. It maps to `adjust` when it changes the proposal, or to an open answer where the question is open (see Legitimate free text).
- **Header** is one short line.
- **At most 4 options** per question. Split a longer question into several.

Common ids:

| Id | Meaning |
|----|---------|
| `confirm` | Approve the exact action or artifact shown. |
| `adjust` | Change the proposal before acting. |
| `cancel` | Stop. Do not perform the gated action. |
| `skip` | Leave an optional step undone and continue. |
| `decline` | Refuse an optional offer. |
| `feature`, `tech` | Requirement-review mode (`adt-requirement-review`). |
| `split` | Divide a story before drafting. |
| `manual`, `orchestrated` | Execution route for one PLAN step. |
| `series`, `parallel` | Orchestrated Delivery drafting mode. |

Domain ids are added per gate. They are still English and must be listed in the owning skill's contract.

`series` / `parallel` (adt-orchestrate-prepare drafting mode) and `serial` / `parallel` / `manual` (adt-orchestrate-implement queue mode) are distinct id sets for distinct questions.

## Answer to id mapping

- **Component selection** maps directly to the id the host returns.
- **Text answer**: a clear affirmation, adjustment, or cancellation in any language maps to `confirm`, `adjust`, or `cancel`. Examples of `confirm`: "yes", "sim", "ok", "oui", "好", "نعم".
- A reply that affirms and also changes the scope in the same message maps to `adjust`. Re-present the changed proposal before asking again.
- An isolated emoji, silence, or an ambiguous or unrelated reply keeps the question `pending`.
- Gate words in the user's language (for example `sim` / `ajustar` / `cancelar`) are labels. The ids behind them are `confirm` / `adjust` / `cancel`.

## Legitimate free text

Open questionnaires take free text on purpose. Example: the intake questions in `adt-sdd-spec`. Those questions have no fixed id set. The answer is recorded as text, and the question still blocks until it is answered.

## States

| State | Observable condition | May dependent work continue? |
|-------|----------------------|------------------------------|
| `presented` | The exact question, choices, and affected scope are in the current conversation. | No |
| `pending` | The prompt was emitted, but no supported answer has been processed. Silence, a queued message, a notification, or an unrelated reply stays pending. | No |
| `answered` | The agent has received and parsed an allowed answer for this question and can name the selected id. | Only the branch that answer authorizes |
| `resumed` | After an interruption or a new turn, the agent reloaded the pending question and confirmed which one is still active. | No, until the question becomes `answered` |

`adt-orchestrate-prepare/references/approval-gates.md` uses these same states and points here.

Record a material question in the owning durable workflow artifact when one exists. Include the question, options when useful and affected work. When the answer is observable, record the decision and its source. On resume, use that record to show the active question or its current status. Never infer an answer from earlier unrelated text.

A host displaying, queuing, retrying, or redelivering a message is not proof that the agent processed it. When the surface cannot expose processing events, report that boundary and keep the state `pending` until an answer reaches the agent. Toolkit instructions cannot force a host UI to show, retain, or retract a prompt.

## Git and write gates

An observable selection of a question component satisfies the **sim** requirement in `guardrails.md` sections 1 and 2 for the exact action asked. A clear text `confirm` in any language does the same. The approval covers only that action. It does not carry over to later actions.

Keep technical authorization, scope, and persisted session gates as separate checks.

## Caveman

Gates are never compressed. The protected text is the gate text in the user's language. It is not a fixed pt-BR literal. Component labels and descriptions are not compressed either. Auto-Clarity still applies to security and irreversible confirmations.

## Subagents

Children never ask the operator. Only the parent asks. This is a toolkit rule, not a host guarantee: on `claude`, the question tool is not available inside subagents (https://code.claude.com/docs/en/sub-agents), and the rule holds on every host. A child that needs an answer stops its pass and reports the need in its receipt (`RECEIPT.md`). A text pass (specialist or `developer-child`) emits the `needs-confirm.` token with the question, its ids, and its scope. An O3 `adt-sdd-develop` relay returns `status: blocked` and puts the question in `blockedReason`, in the wording of item 5 above. The child writes the receipt in en-US. The parent renders the question in the user's language and asks it, then blocks as above.

## Cross-refs (lazy-load)

| File | Use |
|------|-----|
| `core/policy/guardrails.md` | Blocking rule and the git and write gates that point here |
| `core/skills/adt-orchestrate-prepare/references/approval-gates.md` | Gate prompts for Orchestrated Delivery; uses the states defined here |
| `LANGUAGE.md` | Which language each surface uses; the gate text in the user's language |
| `SPAWN.md` | When to spawn; children report questions through the receipt |
| `RECEIPT.md` | Receipt schema and the `needs-confirm.` refusal token |
| `adapters/README.md` | Per-adapter evidence and retry or redelivery limits |

## Must not

- Ask a blocking question by a mechanism that the host table does not name for the current host.
- Invoke another host's question tool.
- Invent a tool name for a host marked `none`.
- Treat silence, a timeout, an emoji alone, or the end of a turn as an answer.
- Let a host-component selection stand for an answer the agent did not receive.
- Let one approval cover a later action.
- Compress gate text or component labels under Caveman.
- Let a child ask the operator directly.
