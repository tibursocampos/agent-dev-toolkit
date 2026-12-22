# Memory bank

## Index

- Responde: where each kind of repository knowledge lives in this bank.
- Ler quando: first, before any task that needs repository context.
- Seções: Read order, Task routing, Documents.

This index guides people and agents to the repository's documented knowledge.

## Read order

Read in this order when no row of the task table applies:

1. `project-context.md`
2. `architecture.md`
3. `domain-knowledge.md`
4. `conventions.md`
5. `known-risks.md`
6. `.inventory/gaps.md`

## Task routing

| Task | Read |
|------|------|
| Product purpose, actors and boundaries | `project-context.md` |
| Entry points, layers and recorded decisions | `architecture.md` |
| Domain terms, invariants and flows | `domain-knowledge.md` |
| Coding, testing and git rules | `conventions.md` |
| Fragile areas before a change | `known-risks.md` |
| Open uncertainties and conflicts | `.inventory/gaps.md` |
| Inventory status and evidence index | `.inventory/sources.json` |

Phase 2 files and deep dives exist only when the bank contains them.

## Documents

| Document | Coverage | Notes |
|----------|----------|-------|
| [project-context.md](project-context.md) | reviewed | Purpose, actors and boundaries; inventory summary is `not-ready` (source_drift). |
| [tech-stack.json](tech-stack.json) | reviewed | Detected stack; JSON file, no Index block. |
| [architecture.md](architecture.md) | reviewed | Layers, runtime boundaries, CI and release flow, decisions. Fontes on each claim. |
| [domain-knowledge.md](domain-knowledge.md) | reviewed | Bounded contexts, terms, invariants, flows. Feature 020 source is not versioned; see Conflict in `.inventory/gaps.md`. |
| [conventions.md](conventions.md) | reviewed | Language, structure, testing, git rules. |
| [known-risks.md](known-risks.md) | reviewed | Risks, fragile areas, operational notes. |
| [.inventory/sources.json](.inventory/sources.json) | inventory output | Inventory index (schema v3). |
| [.inventory/gaps.md](.inventory/gaps.md) | inventory output | Open gaps, blocking items and conflicts. |
| [.inventory/refresh-history.jsonl](.inventory/refresh-history.jsonl) | append-only | Refresh log. |

Not present (signals absent in the inventory): `database-schema.md` (no SQL/DDL migrations detected), `api-contracts.md` (no OpenAPI/Swagger detected), `component-catalog.md` (no UI component map detected), and the deep dives `domains/`, `architecture/`, `integrations/`, `operations/` (no topic guide created in this refresh).
