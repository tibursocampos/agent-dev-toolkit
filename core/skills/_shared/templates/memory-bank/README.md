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
| Database tables and migrations | `database-schema.md` |
| API endpoints and contracts | `api-contracts.md` |
| UI components | `component-catalog.md` |
| Deep dives by topic | `domains/README.md`, `architecture/README.md`, `integrations/README.md`, `operations/README.md` |

Phase 2 files and deep dives exist only when the bank contains them.

## Documents

List existing bank documents and evidence-backed topic guides here using links relative to this file. Mark missing, conflicting or unverified coverage. Include domain, architecture, integrations and operations guides only when supported by sources. Identify repository source paths as text when the bank is stored outside the repository.
