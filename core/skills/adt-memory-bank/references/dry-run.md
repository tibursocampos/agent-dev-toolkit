## Dry-run mental tests

| Situation | Expected |
|-----------|----------|
| No `memory-bank/` + mode `create` (or `init`) | Check selects `create`; confirm; create after confirm at the resolved `bank_root`; verdict from the gate |
| All MVP files present, `create` requested | Refuse; offer `refresh` |
| Healthy bank, no mode requested | Report healthy; no write; no confirm |
| `baseline.json` missing, files present | Check selects `refresh` (first baseline) |
| `stale_lockfile` reason, or lockfile listed in `changes.json` | Check selects `refresh`; confirm |
| `changes.json` lists a changed source, mapped to a document | Check selects `refresh-light`; only affected sections change; close only if the gate is `complete` |
| `refresh-light` with `"baseline": false` | Refuse; offer `refresh` with confirm |
| `refresh-light` with a changed path that maps to no document | Refuse; offer `refresh` with confirm |
| `refresh-light` with no changes after the scan | Report no changes; no close; age anchor unchanged |
| Gate `partial` after a document fix | Run the gate again; baseline unchanged |
| Gate `partial` after a phase 2 file was written | Run the scan again with the same `-Action`; copy the new `run_id`; run the gate |
| Unchecked `- [ ] BLOCKING:` written by a person | Gate `blocked`; the skill does not edit the line; no close |
| Scan exit `2` with `status_reason` `pending_changes` before close | Not a failure; continue to gate and close |
| Close exit `2` | Not closed; baseline unchanged; report the gate lines and `status_reason` |
| Scripts not found | Fallback; the run cannot be `complete`; report `blocked`; no close |
| Global storage | `bank_root` = `<classic.path>/memory-bank/`; no `.gitignore` edit |
| O3 code changed | No automatic bank operation; the end-of-cycle offer may run `refresh` after `confirm` |
| Prior or cited DDL, OpenAPI or UI map | Write the matching phase 2 file; the scan writes no signal line for prior content |
| Scan outputs | Inventory writes only under `<bank_root>/.inventory/`; bank documents are written by the skill |
