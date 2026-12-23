# Coverage gate and close

The gate decides whether a `create`, `refresh` or `refresh-light` run covered its scope. Script: `Test-MemoryBankCoverage.ps1`, in the same folder as `Invoke-MemoryBankInventory.ps1`. Both scripts are resolved in the order of `SKILL.md` Process 5.

## Command

```
pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Test-MemoryBankCoverage.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Mode <create|refresh|refresh-light>
```

Output: the first line is `verdict: complete`, `verdict: partial` or `verdict: blocked`. Each failure follows as one `code: detail` line. Exit `0` = complete; exit `2` = partial or blocked. The gate writes no file and prints no file content.

## Close

```
pwsh -NoProfile -File "{{TOOLKIT_ROOT}}/scripts/inventory/Invoke-MemoryBankInventory.ps1" -RepoPath "<consumer>" -BankPath "<bank_root>" -Action close -Mode <mode>
```

Close rewrites the scan outputs, then runs the gate for `-Mode`. Only when the gate exits `0` and the scan has no integrity failure does close write `baseline.json` (copy of `modules.json`) empty `changes.json` and record `last_full_review` (`create` and `refresh` only; a `refresh-light` close keeps the previous value). Exit `0` = baseline moved. Exit `2` = not closed, with the gate lines above and `status_reason` (`coverage_gate_not_passed`, or an integrity reason). Close does not write `run.json`; it checks the gate against the `run.json` of the last run. A repository change since that run fails the gate with `modules_hash_stale`.

## Inputs

| File | Written by | Used by |
|------|------------|---------|
| `.inventory/run.json` | scan, for `create`, `refresh`, `refresh-light` | all modes |
| `.inventory/modules.json` | scan, every action | all modes |
| `.inventory/gaps.md` | scan; `Conflicts` and `Open gaps` lines also by the skill | all modes |
| `.inventory/coverage.json` | the skill | all modes |
| `.inventory/changes.json` | scan | `refresh-light` |
| `.inventory/baseline.json` | close | `refresh-light`, for removed paths |

Run identity: `run.json` `run_id` and `mode` are written by the scan. Every scan with one of the three modes writes a new `run_id`, so `coverage.json` must be updated with it after each scan. A scan with `inventory` or `close` does not write `run.json`.

## coverage.json

The skill writes this file. Relative paths use forward slashes.

```json
{
  "schema_version": 1,
  "run_id": "<run_id from run.json>",
  "mode": "refresh",
  "documents": [
    {
      "path": "architecture.md",
      "state": "reviewed",
      "reason": "",
      "modules": ["Api/OrdersApi"],
      "sources": [{ "path": "Api/OrdersApi/Program.cs", "hash12": "0123456789ab" }]
    }
  ],
  "excluded_modules": [{ "id": "Tools/Scripts", "reason": "build helpers without product behaviour" }]
}
```

- `documents`: one entry for each bank `.md` file (including `README.md` and phase 2 files that exist) and for `tech-stack.json`. `refresh-light` lists at least the scope documents.
- `state`: `reviewed`, `not-applicable` or `unverified`. `not-applicable` and `unverified` need a `reason`. `unverified` always makes the verdict `partial`.
- `reviewed` needs at least one `sources` entry, except `tech-stack.json` and `README.md`.
- `sources`: repository files only. A bank file is not a source. `hash12` is the first 12 characters of the SHA-256 of the file: take it from `modules.json` (`files[].hash`) or from `sources.json` (`sources[].hash`). The gate compares it with the file on disk.
- `modules`: module ids from `modules.json` (for example `Api/OrdersApi`, or `.` for files at the root).
- `excluded_modules`: a module that no `reviewed` document covers needs an entry with a reason. The reason is required.
- `schema_version` must be `1`, and `documents` must be present.

## Verdicts and failure codes

`blocked` is reported when an input cannot be read or a human decision is open. Every other failure is `partial`.

| Code | Verdict | Meaning | Fix |
|------|---------|---------|-----|
| `invalid_root` | blocked | `RepoPath` or `BankPath` is not a directory | correct the arguments |
| `templates_unreadable` | blocked | template folder not found or empty | restore the toolkit template folder |
| `run_unreadable` | blocked | `run.json` missing or incomplete | run the scan with the mode |
| `modules_unreadable` | blocked | `modules.json` missing or incomplete | run the scan |
| `coverage_unreadable` | blocked | `coverage.json` missing, unreadable, or without `schema_version` 1 | write it |
| `gaps_unreadable` | blocked | `gaps.md` missing | run the scan |
| `changes_unreadable` | blocked | `changes.json` missing (refresh-light) | run the scan |
| `blocking_gap` | blocked | an unchecked `- [ ] BLOCKING:` line in `gaps.md` written by a person (a phase 2 signal line is not counted) | the person who wrote the line checks it or removes it; the skill never edits it |
| `gate_error` | blocked | unexpected error inside the gate | report the message |
| `mode_mismatch` | partial | `run.json` or `coverage.json` mode differs from `-Mode` | run the scan with that mode, or set `mode` |
| `run_id_mismatch` | partial | `coverage.json` `run_id` differs from `run.json` | copy the `run_id` |
| `modules_hash_stale` | partial | the repository changed after `run.json` was written | run the scan with the mode |
| `no_baseline` | partial | refresh-light and `changes.json` has no baseline | run `refresh` |
| `unmapped_change` | partial | refresh-light: a changed path maps to no document | run `refresh` |
| `mapped_not_reviewed` | partial | refresh-light: a scope document is not `reviewed` | review it |
| `reason_missing` | partial | a `not-applicable` or `unverified` document, or an excluded module, has no reason | add the reason |
| `unknown_module` | partial | a module id is not in `modules.json` | use the id from `modules.json` |
| `path_invalid` | partial | a path escapes its root or is absolute | use a relative path |
| `reparse_point` | partial | a path or one of its parents is a symbolic link or junction | replace the link with a regular file, or drop the reference |
| `document_missing` | partial | a `documents` entry names a missing file | create the file or remove the entry |
| `state_invalid` | partial | `state` is not `reviewed`, `not-applicable` or `unverified` | correct it |
| `unverified` | partial | a document is `unverified` | review it, or give it a state with evidence |
| `no_sources` | partial | a `reviewed` document has no sources | add sources |
| `source_missing` | partial | a source file is not in the repository | correct or remove it |
| `source_hash_mismatch` | partial | the file changed since its `hash12` was written | review the document, then update `hash12` |
| `module_uncovered` | partial | create or refresh: a module is neither covered nor excluded | cover it or exclude it with a reason |
| `uncovered_document` | partial | create or refresh: a bank `.md` file or `tech-stack.json` has no entry | add the entry |
| `mvp_missing` | partial | an MVP file is missing | create it |
| `phase2_missing` | partial | a phase 2 signal line (`- [ ] BLOCKING: <doc> required (signal: <path>)`, checked or unchecked) names a phase 2 file that is missing | write the file, then run the scan again (until then the scan reports `missing_document`) |
| `placeholder` | partial | `{{` or the standalone word `TBD` in a document | replace it with evidence or a state |
| `html_comment` | partial | `<!--` in a document | remove the comment |
| `index_missing` | partial | a document has no `## Index` heading | add it |
| `not_linked` | partial | `README.md` does not name a bank document by its path | add the path to `Documents` |
| `template_section_missing` | partial | a document lacks a heading of its template | add the heading and its content |
| `fontes_missing` | partial | a `Fontes` entry cites a path that is in neither the repository nor the bank | correct the path |
| `fontes_hash_mismatch` | partial | a `Fontes` entry with a `hash12` differs from the file | review the claim, then update the hash |

Scope of the document checks: create and refresh apply every check to every bank document. refresh-light applies `placeholder`, `html_comment`, `index_missing` and `not_linked` to every document, and `template_section_missing`, `fontes_missing`, `fontes_hash_mismatch`, `source_missing` and `source_hash_mismatch` only to the scope documents.

## Fix loop

- A change only to a document or to `coverage.json`: run the gate again.
- A change to a repository file, to a phase 2 file, or to the module set: run the scan again with the same `-Action`, copy the new `run_id` into `coverage.json`, then run the gate.
- Stop the loop when a failure needs a human decision (`blocking_gap`), a new document or module in refresh-light (`unmapped_change`), or a fix this run cannot make. Report every remaining line.

## Verdict meanings

- `complete`: every check passed. Only then may close run and the report say complete.
- `partial`: the bank is usable but a listed part is not covered. The baseline does not move.
- `blocked`: an input is missing or a human decision is open. The baseline does not move.
