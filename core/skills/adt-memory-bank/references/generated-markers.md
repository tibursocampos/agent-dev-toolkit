## Generated sections

Ownership is by section heading, not by comments. Each template under `templates/memory-bank/` defines the sections the skill owns:

- `## Inventory summary` in `architecture.md`, `api-contracts.md`, `component-catalog.md`, `database-schema.md` and `project-context.md`
- `## Documents` in `README.md`

On **create**: fill every template section from evidence. Each document keeps its template headings, `## Index` and no placeholder (`references/template-map.md`).

On **refresh**:

1. Run the scan (`-Action refresh`) and update `.inventory/` (scan outputs only).
2. Rewrite the template-owned sections from current evidence. Keep each claim whose source still exists (`MEMORY-BANK.md` rule 11).
3. Keep content outside those sections as written. Loose content is incorporated into the section the template defines for it (`MEMORY-BANK.md` rule 5). Report conflicts; a contradicted claim is updated and logged under `## Conflicts` (rule 10).

On **refresh-light**: only the sections of scope documents that cite or describe a changed path or module, their `## Inventory summary` section, and `tech-stack.json` when the stack hints changed. Do not rewrite any other section (`references/mode-refresh-light.md`).

Scan history: every scan appends one JSON line to `refresh-history.jsonl` (`at`, `action`, `repo`, `hints`). `action` is `inventory`, `create`, `refresh`, `refresh-light` or `close`.

If an older file has no `## Inventory summary` section, or still carries legacy comment markers around its summary: move that summary under a `## Inventory summary` heading placed after the Index block, drop the marker lines, and keep the rest of the file.
