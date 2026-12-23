# 08 — Git and repository docs

`adt-commit`, `adt-push`, and `adt-open-github-pr` never use chat compression. They do not open a pull request except through `adt-open-github-pr`. None of them force-push `main`, `master`, or `develop`.

For feature work, allowed heads are `feature/<slug>` or `feat/<id>` (one segment); integration branches are blocked as feature heads. Release PRs are a separate mode and use the repository's documented release source, normally `develop` → `master` or `main`.

## `adt-commit`

Drafts a Conventional Commit and **waits**. Types: `feat`, `fix`, `docs`, `style`, `adt-refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`. Subject and body in English. Approve the exact text before `git commit`. Prefer explicit paths over `git add -A`.

`/adt-commit` does not ask about memory bank or project docs. Presence of those trees does not add a question, and this skill does not start `/adt-memory-bank`. `adt-orchestrate-implement` offers the end-of-cycle memory-bank **refresh** before it hands off (`_shared/developer-common/step-6-memory-bank-offer.md`). That offer is not part of `/adt-commit`.

After every commit, read `git log -1`. A `Co-authored-by` trailer (any agent) is stripped with amend until it is gone. Do not finish while that trailer remains. Do not add `--author` or `--trailer` for an agent.

Push only when asked: that is `/adt-push`. A pull request is `/adt-open-github-pr`, not a web compare link from this skill.

## `adt-push`

`git push -u origin HEAD` after the branch check. On success, if this conversation already asked for a pull request, load `adt-open-github-pr` immediately. Otherwise ask whether to open one. `confirm` enters that skill. The GitHub web UI is not offered from `/adt-push`.

## `adt-open-github-pr`

This skill owns `gh pr create`. Ad-hoc `gh pr create` is out of contract.

| Mode | Head | Base | Auto-merge method |
|------|------|------|-------------------|
| `feature` (default only if the operator accepts that default) | current `feature/*` or `feat/*` | `develop` | `--squash` |
| `release` | `develop` | `master` or `main` (ask if both exist on `origin`) | `--rebase` |

Ask once if the mode was omitted.

Content confirmation is separate from auto-merge. Show title, base, head, full body, and template path. `confirm` / `adjust` / `cancel` on the content. Then, every time, including “full flow”: enable auto-merge? `confirm` / `decline`. Do not infer auto-merge from the earlier request to open a PR.

If the repository disallows auto-merge, still create the PR and say auto-merge cannot be enabled. If the required method (squash or rebase) is disabled, stop and ask. Do not switch methods silently.

Needs authenticated `gh`. If the branch is not on `origin`, hand off to `/adt-push` first.

## `adt-help-skills`

Read-only. Presents `core/skills/_shared/skills-catalog/CATALOG.md` and, when the question is about confirmations or quirks, `OPERATOR.md`. It does not load every `SKILL.md` and does not invent ids. Shared packs and the architect role are not skills. There is no `open-pr` id; the id is `adt-open-github-pr`.

No write gate for a catalog answer. Invoke forms: `/adt-help-skills`, `$adt-help-skills`, `use skill adt-help-skills`, or the host’s skill tool.

## Repository documentation

Use `adt-memory-bank` to write the workspace `memory-bank/`: `create` for a missing bank, `refresh` for a full update, `refresh-light` for what changed since the last baseline. Each run ends with the coverage gate verdict (`complete`, `partial` or `blocked`); only `complete` advances the baseline. Existing `docs/` is a read-only source.
