# Agents: waves of adt-memory-bank

Loaded by `SKILL.md` Step -2 and the Agents section only when a wave is planned. With `subagents` `native`, the children below run the waves. With `none` or unknown, the parent runs the same waves in-parent, in the same order, with the same gate and no `[Spawn]` line. Absence of an Agent tool never fails a run.

Contracts used: `{{TOOLKIT_ROOT}}/skills/_shared/agents/SPAWN.md` (limits, handoff, lifecycle, audit line), `ROSTER.md` (roles), `RECEIPT.md` (writer, evidence and verifier receipts), `SUBAGENT-MODEL.md` (the one session question, asked in `SKILL.md` Step -2).

## Ownership

| Output | Owner |
|--------|-------|
| `.inventory/` scan outputs and `run.json` | parent, through the scan |
| `.inventory/coverage.json` | parent; merges the writer `coverage[]` entries |
| `README.md` | parent |
| `.inventory/gaps.md` (`Conflicts` and `Open gaps` lines) | parent |
| `tech-stack.json` | parent, in-skill, from `stack_hints` and the manifests |
| Each other bank `.md` file, its `## Inventory summary` included | the one writer named in its handoff |
| Gate, close, baseline | parent |

No bank file has two writers in one run. A writer writes only its own bank files. No child writes `docs/`, `.inventory/`, application code or test code. `docs/` is read-only everywhere.

## Caps and order

- At most 4 children run at once in any wave (`SPAWN.md` Limits, row `adt-memory-bank`).
- More groups, documents or document groups than 4 run in successive waves of 4.
- A later wave starts only after the receipts of the earlier wave it reads have been validated.

## Grouping modules

Input: `.inventory/modules.json`, read as a summary only (id, kind, file count, as in `references/mode-create.md` step 4). File entries and hashes never go into a prompt.

1. Group key: the first segment of the module id (`Api/Blip.Api.ModuleAutocred` gives `Api`). Module id `.` gives `root`.
2. A group takes up to 8 modules and up to 300 files (sum of file counts). A key above that limit splits by the second segment, then by sorted module id.
3. A single module above 300 files splits into file subsets by directory. Each subset is a part of that module, and its coverage entry still names the module id.
4. Groups keep a stable order: by key, then by first module id.
5. Refresh-light groups only the modules of the change set: `modules.json` for added and changed paths, `baseline.json` for removed paths (`references/mode-refresh-light.md` step 4).

## Handoff

Every child receives the six fields of `SPAWN.md` (Minimal handoff payload). Paths are portable (`STORAGE.md`, Portable path).

| Field | Content |
|-------|---------|
| Role | `repo-analyst`, `database`, `security` (evidence and verification), or `developer-child` (writer) |
| Objective | One bounded outcome: the evidence of one group, the documents one writer owns, or the documents one verifier checks |
| Scoped paths | Files the child may read. A writer also gets the bank files it may write, and nothing else |
| Relevant references | Template paths from `references/template-map.md` for its documents, the signal lines that apply, the bank language, the `inventory_summary` values |
| Expected result | Finding blocks, documents with `Fontes` lines, or verifier findings |
| Receipt | The `RECEIPT.md` row of its role |

Never paste the whole bank, `modules.json` entries or hashes, `sources.json` bodies, guideline packs or the `SKILL.md` body into a prompt (`SR-NO-FULL-DUMP`, `SELECTIVE-RETRIEVAL.md`).

## Wave 0: scan

The parent runs the scan with the command of the active mode file. The parent may hand exactly that command to `shell-runner` when `subagents` is `native`; the handoff then gives the exact command, the working directory and the evidence path, and the return is the `shell-runner` command receipt (`RECEIPT.md`). Either way the parent checks the exit code (`0` and `2` continue, any other code stops the run) and reads `run.json`.

## Wave 1: evidence

- Role `repo-analyst` for each group. `database` is added for a group with persistence evidence (DDL, migrations, DbContext, ORM mapping) or a phase 2 signal line that names `database-schema.md`. `security` is added for a group with auth, secrets, PII or supply-chain tokens. A specialist receives only the groups its signal selects.
- Scoped paths: the files of the group (paths only), the root manifests and instructions (`README.md`, `AGENTS.md`, `CONTRIBUTING.md`), and `docs/` read-only. Never `node_modules`, build output or secret files (`references/secrets.md`).
- Expected result: finding blocks (`RECEIPT.md`, finding specialist row). Each block names its target bank document in `section` and gives a portable evidence path, or `no-evidence`.
- Refresh-light: the handoff names the changed paths and the affected sections only.
- Wave 1 writes nothing. The parent keeps the blocks and passes each writer only the blocks for its documents.

## Wave 2: drafting

- Role `developer-child`, used as the document writer (`RECEIPT.md`, memory-bank writer row). One writer per document. A writer may own several documents of one topic, for example the deep dives of one domain.
- Objective: rewrite the template-owned sections named in the handoff from the evidence blocks, each claim with its `Fontes` line. Create writes every owned document. Refresh rewrites the owned template sections. Refresh-light rewrites only the affected sections named in the handoff and `## Inventory summary`.
- Scoped paths: the owned bank files (write), their templates (read), the evidence blocks (excerpt), and the source paths the blocks cite (read).
- A claim the code contradicts is corrected from the code and returned as `conflict: <section> <claim>` in `needs-confirm.[]`. The parent logs the `Conflicts` line (`MEMORY-BANK.md` rule 10).
- Bank prose uses the bank language of `SKILL.md` Process 3b. Placeholders, `TBD`, `{{` and HTML comments are never written; the gate rejects them.
- Citation format (the gate checks it, `coverage-gate.md`). Write each `Fontes` entry as `path (hash12)` when the file is listed in `modules.json` or `sources.json`, with the 12-character hash the parent puts in the handoff (the child's receipt still carries no hash). For any other file write `path (verified YYYY-MM-DD)` in an English bank or `path (verificado em AAAA-MM-DD)` in a pt-BR bank, with the UTC run date. One space before the parenthesis, several sources separated by `; `, and cite files with an extension, never a directory. The gate pattern (`FontesPattern` in `Test-MemoryBankCoverage.ps1`) accepts exactly these three forms.
- Label words by bank language. A pt-BR bank keeps the template labels: `Fontes`, `Responde:`, `Ler quando:`, `Seções:`. An English bank uses `Sources`, `Answers:`, `Read when:`, `Sections:`. The gate does not check these words; it checks `## Index`, the template headings and the citation form.
- Headings. Copy every template heading exactly: same words, case, punctuation and order, including `## Index`. Template headings are English in every bank language, and the gate compares them case-sensitively. A document without a template (`integrations/README.md`, `operations/README.md`, `coverage.md`) still needs `## Index` (`template-map.md`).
- Language line. The first line of `memory-bank/project-context.md` is `Language: <recorded language>`, with `pt-BR` or `English` from the handoff. Fill it with that value. Never leave `{{BANK_LANGUAGE}}` or any other placeholder.
- Legacy markers. Delete every HTML comment in a document, including the `<!-- BEGIN GENERATED: x -->` and `<!-- END GENERATED: x -->` lines of an older version. Keep the content they enclosed as normal content under the template heading that owns it (`mode-refresh.md` step 7).
- Return: the memory-bank writer receipt (`RECEIPT.md`).

## Wave 3: verification

- Role `repo-analyst`, one fresh invocation per document group, at most 4 at once. A verifier is never the writer of a document it checks: writers finish before wave 3 and are not reused for verification.
- Objective: check each claim of the listed documents against the source it cites, and list every claim the code contradicts. The gate checks the mechanics (paths, hashes, sections, placeholders); the verifier checks meaning. This reduces the semantic risk and does not remove it.
- Scoped paths: the listed documents and their cited sources (read). Writes nothing.
- Expected result: the verifier shape of `RECEIPT.md`: `verifierStatus`, `findings[]`, `reqCoverage[]`. Each finding names document, section, claim and source path. `reqCoverage[]` lists the documents checked.

Outcome per document:

- `pass`: the document goes on to the gate.
- `fail`: the findings go back to the owning writer as a fresh invocation carrying only the failing lines and its owned paths. A fix edits files, so it is `new-child`, never a continuation. Then one fresh verifier pass runs on those documents. The gate runs after that. A document that still fails keeps state `unverified` with its reason, so the verdict is `partial`.
- `skip`: not a pass. The document is `unverified` with the verifier reason.

In-parent fallback: the same checks run as a separate pass after drafting. The separate child context is not available, and the report says so.

## End: parent

The parent validates the receipts (below), writes `README.md`, `gaps.md`, `coverage.json` and `tech-stack.json`, runs the gate (`coverage-gate.md`) and then close. A gate failure is fixed as follows: a document or `coverage.json` change needs the gate alone; a repository file, phase 2 file or module-set change needs the scan again first. A writer fix is a fresh writer invocation, never a continuation.

## Receipt validation (parent)

1. Writer: `files[]` lies inside the owned paths of its handoff. `status: done` only when every owned document has a `coverage[]` entry. Each entry is well formed: `state` is one of `reviewed`, `not-applicable`, `unverified`; `reason` is present for the last two; `sources[]` holds repository paths inside the scoped paths. The parent resolves each `hash12` from `modules.json` (`files[].hash`) or `sources.json` (`sources[].hash`); the child sends no hash. A failed check rejects that writer output and sends the document back as a fresh invocation.
2. Evidence: blocks whose paths lie outside the group are dropped. `no-evidence` blocks stay in the parent notes and are not written to the bank.
3. Verifier: `verifierStatus` is required. `skip` is not `pass`.
4. `blocked` or `failed`: owned documents are left as the writer last wrote them; their coverage entries are `unverified` with the receipt reason. The gate then reports `partial`.

## Audit line

One line per classification or continuation decision, never per child (`SPAWN.md`, Audit line):

`[Spawn] <verb> mode=<adaptive|always> edited=<n> read=<n> lines=<n> criterion=<code>`

| Decision | Verb | Criterion |
|----------|------|-----------|
| Create or refresh with `native` | `delegate` | `files-edited` |
| Refresh-light, small, `adaptive` (stays in the parent) | `trivial` | `none` |
| Refresh-light, `always`, no limit exceeded | `delegate` | `none` |
| Refresh-light, larger than the small case | `delegate` | the first exceeded code |
| Read-only follow-up to a returned evidence or verifier child | `continue` | `none` |
| Fix pass after a verifier or gate failure (edits files) | `new-child` | `scope` |

`edited` counts the bank files the run writes, `read` the files it opens, and `lines` the estimated lines written. Integers only: no paths, no model or effort. With `subagents` `none` no line is written.

## Lifecycle

- One bounded assignment per child, as in the handoff. A returned child is idle.
- Children never spawn children. The parent spawns every wave child.
- A returned evidence or verifier child may take at most two read-only follow-ups for the same topic and scope (`SPAWN.md`). Writers never continue, because a fix edits files.
- The parent never states that a child was stopped or that its context was erased.

## Questions and session model

- Children never ask the operator. A child that needs a decision returns `needs-confirm.` with the question, its options and its scope (`QUESTIONS.md`, Subagents). The parent asks, waits, and continues only the work that depends on the answer. A material architecture choice found in evidence follows the same path.
- The one session choice of `SKILL.md` Step -2 applies to every child. Children omit `model` and `effort` unless that choice selected a verified pair (`SUBAGENT-MODEL.md`).

## Language

Child prompts and receipts are en-US (`LANGUAGE.md`). Bank prose uses the recorded bank language. Identifiers, file names and paths stay English.

## Mode use

| Mode | Waves | Notes |
|------|-------|-------|
| `create` | 0 to 3 on all modules and on every applicable document | One writer per document |
| `refresh` | 0 to 3 on all modules and every document | Writers rewrite the template-owned sections |
| `refresh-light` | 1 to 3 on the scope documents; the small case in `adaptive` stays in the parent | Writers rewrite the affected sections only |
