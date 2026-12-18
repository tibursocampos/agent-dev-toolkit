# Step 0: Repository context

**Required:** Run before other developer-common steps (unless the parent skill already loaded context).

---

## 0.1. Read project router docs (critical)

Follow the repository-context contract in `_shared/skill-boilerplate.md`, including hierarchical `AGENTS.md` and the configured memory bank. Read relevant root `README.md` sections when present. Project docs override generic toolkit defaults within the instruction hierarchy.

| Source | Rule |
|--------|------|
| `AGENTS.md` | Workflows, lazy-load paths, language rules |
| `README.md` | Build commands, folder layout, contribution notes |
| `docs/` | Feature-specific standards when listed in PLAN/PRD |
| None | Infer conventions from existing code (Glob, Grep, Read) |

Do not preload entire `{{TOOLKIT_ROOT}}/skills/_shared/` trees.

## Existing-repository conventions (before first implementation change)

When changing an existing repository, or when impact and local conventions are unclear, follow `{{TOOLKIT_ROOT}}/skills/_shared/agents/BROWNFIELD-ANALYSIS.md` before the first implementation change.

- Reuse a parent-provided analysis only after confirming it is current and covers the target area; re-check changed or uncovered target paths.
- Inspect representative files and tests only for convention categories relevant to the change, and record concise path/symbol evidence with confidence or gaps.
- Treat current repository instructions and examples as the technical reference. Do not turn toolkit or external examples into project defaults.
- Record non-applicability when a category is outside the scope. Surface evidence gaps that could change behavior, security, or validation instead of inventing a pattern.

Stack-specific commands and conventions remain with the routed stack skill. Do not copy the full discovery checklist into every stack skill.

---

## 0.2. Confirm workspace

1. You are in the **target repository** (not this toolkit repo unless that is the subject).
2. Note default branch (`main`, `develop`, etc.) - ask if unclear (answer rule: `{{TOOLKIT_ROOT}}/skills/_shared/agents/QUESTIONS.md`).
3. For SDD work: confirm PRD/PLAN paths when the user provides them. For **`adt-code-review`**, resolve artifacts via `{{TOOLKIT_ROOT}}/skills/_shared/sdd-artifacts/STORAGE.md` (repo + `{{SDD_ROOT}}/<repo-id>/`) - do not assume absence from an empty workspace `PRD/` folder alone.

---

## 0.3. High-level task list

Create a short tracked list (host todo list or equivalent) at the start:

1. Read `AGENTS.md` / `README.md` - `in_progress`
2. Review guidelines (step 0.5)
3. Create or checkout feature branch (step 3)
4. Implement change + tests
5. Pre-commit validation (step 3.5)
6. Commit and optional push (step 4)
7. Pre-PR checklist (step 7)

**Rules:** update status as you go; keep one item `in_progress` at a time; max ~10 items.

Detailed PLAN steps use the PLAN file as the control artifact - do not duplicate every PLAN step in this list.

Template: `templates/todo-list.md`.

---

## Step 0 checklist

- [ ] `AGENTS.md` or `README.md` reviewed when present
- [ ] Project conventions understood
- [ ] Applicable brownfield conventions and target-area evidence recorded, or non-applicability justified
- [ ] High-level task list created
- [ ] First item marked in progress
