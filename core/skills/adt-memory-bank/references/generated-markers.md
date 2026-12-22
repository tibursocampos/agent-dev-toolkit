## Generated sections

Ownership is by section heading, not by comments. Each template under `templates/memory-bank/` defines the sections the skill owns:

- `## Inventory summary` in `architecture.md`, `api-contracts.md`, `component-catalog.md`, `database-schema.md` and `project-context.md`
- `## Documents` in `README.md`

On **refresh**:

1. Re-run inventory -> update `.inventory/` under resolved `bank_root`.
2. Rewrite the template-owned sections from current evidence. Keep each claim whose source still exists (`MEMORY-BANK.md` rule 11).
3. Keep content outside those sections as written. Loose content is incorporated into the section the template defines for it (`MEMORY-BANK.md` rule 5). Report conflicts; a contradicted claim is updated and logged under `## Conflicts` (rule 10).
4. Append one JSON line to `refresh-history.jsonl` (`at`, `action` = `refresh` \| `refresh-light` \| `inventory`, `repo`, `hints`).

On **refresh-light**: re-run inventory; update only the `## Inventory summary` section of each document and `tech-stack.json`; append history with `action: refresh-light`. Do not rewrite any other section.

If an older file has no `## Inventory summary` section, or still carries legacy comment markers around its summary: move that summary under a `## Inventory summary` heading placed after the Index block, drop the marker lines, and keep the rest of the file.
