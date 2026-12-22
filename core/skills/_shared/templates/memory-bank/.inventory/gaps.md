# Inventory gaps

## Index

- Responde: open uncertainties, conflicts and blocking items of this bank.
- Ler quando: before a refresh and before trusting a bank document.
- Seções: Blocking, Conflicts, Open gaps, Notes.

Ownership is by section. Lines in Blocking are human acknowledgements: the skill never removes or checks them. Lines in Conflicts and Open gaps are removed only when the repository no longer contains what they record. Notes holds plain explanatory text.

## Blocking

Add `- [ ] BLOCKING: <reason>` here only when the bank must be treated as stale or incomplete until a person reviews it.

## Conflicts

## Open gaps

## Notes

Gaps are regenerable under `.inventory/`. Prefer gitignoring `.inventory/` in the consumer.
Phase 2 signals seen at scaffold: OpenAPI/Swagger {{OPENAPI_HINT}}; EF/Prisma/SQL migrations {{DB_HINT}}; design system / UI kit {{UI_HINT}}. Absent signals are not gaps.
