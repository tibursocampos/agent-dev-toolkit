# inventory → specialist synthesis

Contract id: `inventory-specialist-synthesis`. Applies to `/adt-memory-bank` create | refresh | refresh-light. It defines what the scan evidence becomes in the bank. Waves, grouping, handoffs, receipts, caps and lifecycle are not repeated here: they are in `references/agent-waves.md`, `RECEIPT.md` and `SPAWN.md`.

**Language:** English identifiers and reason codes. Operator chat follows the session language (`LANGUAGE.md`). Portable paths only (`STORAGE.md` § Portable path).

Companions: `MEMORY-BANK.md`, `SELECTIVE-RETRIEVAL.md`, `references/agent-waves.md`, `references/inventory-fallback.md`, `references/template-map.md`.

---

## Purpose

Turn the scan outputs (`.inventory/modules.json`, `sources.json`, `changes.json`, `run.json`) into evidence-backed bank fills. The scan alone is not enough: every claim of a bank document cites its source in `Fontes`, and every module is either covered by a document or excluded with a reason.

## Observable flow

```text
Scan (wave 0, parent)        modules.json, sources.json, changes.json, run.json
Signal map                   which evidence wave and which writers
Evidence (wave 1)            finding blocks per module group
Drafting (wave 2)            writer receipts, one writer per document
Verification (wave 3)        verifier receipts
Merge (parent)               coverage.json, README.md, gaps.md, tech-stack.json
Gate and close               references/coverage-gate.md
Report                       SKILL.md Process 6
```

## Signal → specialist map

Roles are the stable ids of `ROSTER.md`. Specialists return finding blocks or document receipts; they never write `.inventory/`, `README.md`, `gaps.md`, `coverage.json` or `docs/`.

| Signal in the evidence | Role (wave) | Bank targets |
|------------------------|-------------|--------------|
| Module groups with code (every mode) | `repo-analyst` (1, drafting in 2) | `project-context.md`, `architecture.md`, `domain-knowledge.md`, topic deep dives |
| Persistence: DDL, migrations, DbContext, ORM mapping | `database` (1) | `database-schema.md` (phase 2, named by a `BLOCKING:` signal line), `known-risks.md` |
| Auth, secrets, PII, supply-chain tokens | `security` (1) | `known-risks.md`; environment variable names only |
| Stack, lockfile or tooling only | parent, in-skill (no child) | `tech-stack.json`; the stack hints passed to the `conventions.md` writer |
| A material architecture choice found in evidence | returned as `needs-confirm.` | decided by the operator, then written by the owning writer |

Only the signal lines the scan wrote (`gaps.md`) and the manifests in the group decide which specialist runs. A signal with no matching group creates no child.

## Synthesis rules

1. Every claim has a `Fontes` entry: a repository path and its `hash12`. A claim without a source is removed or stated as a gap.
2. Human text that the template does not own is preserved. A writer rewrites template-owned sections only (`MEMORY-BANK.md` rule 5).
3. A claim the code contradicts is corrected from the code. The parent logs it as `- [ ] Conflict: ...` under `## Conflicts` in `gaps.md` (`MEMORY-BANK.md` rule 10).
4. Missing, inaccessible, conflicting or truncated sources are named as gaps. No document claims full coverage it did not establish; such a document is `unverified` with its reason.
5. `docs/` is read-only. Each topic in `docs/` maps to one bank document or to a linked deep dive under `bank_root`.
6. Relative bank links and attachments are validated. For a global bank, repository-relative source paths appear as text.
7. A phase 2 file is written when its signal line names it. A `BLOCKING:` line written by a person is never checked, edited or removed by the skill.
8. Refresh-light synthesizes only the affected sections of the scope documents (`references/mode-refresh-light.md`). A light run is complete only when its gate exits `0`, and it covers the change set, not the whole bank.

## Selective retrieval

| Do | Do not |
|----|--------|
| Cite portable paths and short summaries | Dump the entire `memory-bank/` into a skill or child prompt |
| Read the named bank files needed for the merge | Paste full `sources.json` or `modules.json` bodies into parent or child chat |
| Point to `SELECTIVE-RETRIEVAL.md` | Put a wholesale external corpus into a reference |

Normative: `SELECTIVE-RETRIEVAL.md` rule `SR-NO-FULL-DUMP`.

## Skip D — explicit

This skill **must not** introduce or invoke:

| Forbidden (Skip D) | Why |
|--------------------|-----|
| **Tracker mutate** / work-item create-update | OOS WS13; no work-item side effects |
| **External spec-tool** constitution / skill trees | OOS; not a second SoT |
| **External spec-tool constitution** / installers | Credits may mention inspiration; **do not** run that tool or adopt its constitution |

Also forbidden: inventing org-only prefixed names, or new skill folders for synthesis.

## STOP / reason codes

| Code | When |
|------|------|
| `inventory_not_ready` | `status` = `not-ready`: surface `status_reason` before any fill |
| `synthesis_skip_d_violation` | Prompt or diff would add tracker mutate or an external spec-tool constitution |
| `synthesis_full_dump` | A child or parent prompt would dump the integral bank or a full PRD |
| `synthesis_app_write` | A specialist attempted to write application or test source |

## Skill wiring

| Consumer | When it loads this contract |
|----------|-----------------------------|
| `adt-memory-bank` | Create, refresh and refresh-light, from wave 0 onward |
| `adt-delivery-implement` | Step 4 calls `adt-memory-bank` with `plan_approved=true` in mode `refresh`; these rules apply inside that run |
| Orchestrated Delivery O1 and O3 | Consume the bank selectively after a bank run. They do not re-run synthesis unless the gate asks for a refresh |

## Must not

- Skip evidence when the scan shows domain, schema or auth signals (no thin-trivial exception for those)
- Dump the integral `memory-bank/` or paste a full PRD into prompts
- Add tracker mutate or an external spec-tool constitution (Skip D)
- Write application or test source, or place the bank under `features/NNN-slug/`
- Create a parallel clarify or bootstrap skill folder for synthesis
