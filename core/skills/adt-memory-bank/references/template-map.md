## Template map

| Template | Target |
|----------|--------|
| `templates/memory-bank/README.md` | `bank_root/README.md` |
| `templates/memory-bank/project-context.md` | `memory-bank/project-context.md` (first line `Language:`) |
| `templates/memory-bank/tech-stack.json` | `memory-bank/tech-stack.json` |
| `templates/memory-bank/architecture.md` | `memory-bank/architecture.md` |
| `templates/memory-bank/domain-knowledge.md` | `memory-bank/domain-knowledge.md` |
| `templates/memory-bank/conventions.md` | `memory-bank/conventions.md` |
| `templates/memory-bank/known-risks.md` | `memory-bank/known-risks.md` |
| `templates/memory-bank/database-schema.md` | `memory-bank/database-schema.md` (phase 2 - when its signal line requires it) |
| `templates/memory-bank/api-contracts.md` | `memory-bank/api-contracts.md` (phase 2 - when its signal line requires it) |
| `templates/memory-bank/component-catalog.md` | `memory-bank/component-catalog.md` (phase 2 - when its signal line requires it) |

`.inventory/` has no template: the scan and the coverage record write it.

The templates use Portuguese labels (`Responde:`, `Ler quando:`, `Seções:`, `Fontes`). For an English bank, write the `## Index` labels as `Answers:`, `Read when:` and `Sections:`, and the `Fontes` label as `Sources`. `references/agent-waves.md` lists the same words.

Replace every `{{PLACEHOLDER}}` with evidenced values, or with a state in `coverage.json` (`not-applicable` or `unverified`, each with a reason). Do not write `TBD`: the gate rejects it. Remove HTML comments. Keep every heading of the template and the `## Index` block of each document. A document without a template (`integrations/README.md`, `operations/README.md`, `coverage.md`) still needs a `## Index` heading, because the gate checks every bank `.md` file.
