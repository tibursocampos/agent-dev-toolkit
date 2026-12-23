# Getting started

End-to-end path from Release bootstrap (or clone) to first skill invoke.

## Prerequisites

Supported OS: **Windows**, **Linux** (Ubuntu, Debian, and derivatives), and **macOS**.

| Requirement | Notes |
|-------------|--------|
| **PowerShell** | **Windows:** 5.1+ or **pwsh 7+** (recommended). **Linux / macOS:** **pwsh 7+ only**. Details: [INSTALL.md § Prerequisites](../INSTALL.md#prerequisites) |
| **Git** | Optional — only for the clone alternative |

## 0. Release bootstrap (recommended)

Download an entrypoint from the latest Release, then run it. Fixed assets: `agent-dev-toolkit.zip` + `agent-dev-toolkit.zip.sha256`. After extract, interactive `toolkit.ps1` opens (Smart Manager). No Git / `gh` / Node / `.exe`. Details: [INSTALL.md § 0](../INSTALL.md#0-release-bootstrap-https--checksum--toolkit).

Windows:

```bat
curl.exe -fsSL -o bootstrap.bat https://github.com/tibursocampos/agent-dev-toolkit/releases/latest/download/bootstrap.bat
bootstrap.bat
```

(`bootstrap.bat` auto-fetches `bootstrap.ps1` if missing, clears the browser download mark, and starts PowerShell with `-ExecutionPolicy Bypass`. Do not double-click `bootstrap.ps1`; it can be run from a PowerShell terminal. A browser-downloaded script may be blocked by `RemoteSigned`.)

Linux / macOS:

```bash
curl -fsSL -o bootstrap.ps1 https://github.com/tibursocampos/agent-dev-toolkit/releases/latest/download/bootstrap.ps1
pwsh -NoProfile -File ./bootstrap.ps1
# or bootstrap.sh from the same Release URL
```

Optional non-interactive sync instead of Smart Manager: add `-DirectSync -Agent cursor` (and `-SyncWhatIf` for a safe smoke). Tests: `-SkipSync` / `-NoExtract`.

## 1. Clone the toolkit (alternative)

```powershell
git clone https://github.com/tibursocampos/agent-dev-toolkit.git agent-dev-toolkit
cd agent-dev-toolkit
```

## 2. Open the Smart Manager (after bootstrap or clone)

```powershell
pwsh -NoProfile -File .\scripts\toolkit.ps1
```

Option 0 opens this automatically after extract. From a clone, run the command above. Interactive menu with agent/target wizards and **Help and docs**. **Option 2+** (`-Action Sync` / `sync-agent.ps1`, or bootstrap `-DirectSync`) is for scripting and CI.
Quick path to learn safely:

1. **Validate core only** — confirms the repo is healthy (no home write).
2. **Sync agent** → pick e.g. `cursor` → **Live agent home** (Enter = default) → confirm write under your profile.
3. To learn without touching the profile: same flow → **In-repo fixture** instead.
4. **Validate agent** for the same agent/target.

Non-interactive equivalents and all flags: [INSTALL.md](../INSTALL.md).

## 3. Validate the repo (no home write)

From the menu: **Validate core only**, or:

```powershell
pwsh -NoProfile -File .\scripts\toolkit.ps1 -Action ValidateCore
```

Optional — same smokes CI runs (menu **Validation lab**, or):

```powershell
pwsh -NoProfile -File .\scripts\validation\Invoke-AdapterCiSmoke.ps1 -Adapter cursor
```

## 4. Sync your agent

### Option 1 — interactive wizard

```powershell
pwsh -NoProfile -File .\scripts\toolkit.ps1
```

Choose **Sync agent**, then:

| Target | Use when |
|--------|----------|
| In-repo fixture | Learning / CI-safe (non-interactive omit `-InstallRoot`) |
| Live agent home | Deploy to `~/.cursor`, `~/.claude`, … (wizard Enter default) |
| Custom path | Unusual InstallRoot |

Copilot: the wizard asks for **Mode** `user` or `repo`.

### Option 2+ — scripting / CI

```powershell
# Fixture
pwsh -NoProfile -File .\scripts\toolkit.ps1 -Action Sync -Agent cursor

# Live Cursor home
pwsh -NoProfile -File .\scripts\toolkit.ps1 -Action Sync -Agent cursor `
  -InstallRoot "$env:USERPROFILE\.cursor" -AllowUserHome
```

Same orchestrators as the menu: `sync-agent.ps1` is equivalent for scripting. More agents (including Hermes and OpenHands) and uninstall: [INSTALL.md](../INSTALL.md).

## 5. Open a consumer project

In Cursor / Claude / Copilot / … open the **application** repo you want to change (not only `agent-dev-toolkit`).

Confirm skills are visible (Cursor example after live sync):

```text
%USERPROFILE%\.cursor\skills\adt-sdd-spec\SKILL.md
```

Restart the agent or reload the window if skills do not appear immediately. Trust hooks in the agent UI if prompted (manual; not part of CI).

On first sync, if `preferences.json` is missing under the SDD root, the wizard asks **Always orchestrate** (default) vs **Adaptive** — see [08-orchestrator-mode.md](08-orchestrator-mode.md).

## 6. Run your first skill

Canonical form is the **skill id**. Host prefixes differ (`/id`, `$id`, `use skill id`, OpenCode `skill` tool) — see [02-using-skills.md](02-using-skills.md).

Start a feature with Orchestrated Delivery (Cursor/Claude example with `/`):

```text
/adt-orchestrate-analyze
```

Codex / ZCode: `$adt-orchestrate-analyze`. OpenCode: `skill({ name: "adt-orchestrate-analyze" })`.

That skill classifies the request, asks, and either continues into `adt-orchestrate-prepare` (which runs `adt-sdd-spec` then `adt-sdd-plan` per story) or exits early. A story that is already clear can go straight to `/adt-sdd-spec`. A single product item with no feature delivery uses `/adt-refine-story`. Mechanics: [sessions/01-orchestrated-delivery.md](../sessions/01-orchestrated-delivery.md).

**First feature write:** the agent asks whether to store SDD artifacts **local (repository)** or **global**. That choice sets where `features/` and `memory-bank/` land for the project (same root for both; never bank under `features/NNN-slug/`).

| Choice | PRD / PLAN / feature tree | Memory bank |
|--------|-------------|-------------|
| Repository | `$Cwd/features/NNN-slug/...` | `$Cwd/memory-bank/` |
| Global | Under `classic.path` on the SDD root (outside the consumer git tree) | Same `<path>/memory-bank/` |

`adt-memory-bank` writes that folder in three modes: `create` (missing bank), `refresh` (full update) and `refresh-light` (only what changed since the last baseline). `init` is accepted as an alias of `create`. Each run ends with the coverage gate verdict: `complete`, `partial` or `blocked`. Only `complete` advances the baseline.

Use **portable paths** in artifacts and slash handoffs (e.g. `features/NNN-slug/US01/PRD/...`), not OS absolute paths. In **repository** mode the agent may add `/features/` to `.gitignore` when `features_versioned` is false (default); choose versioned features when you want those trees in git. There is **no** flat `PRD/` or `PLAN/` at the repo root — only under `features/NNN-slug/USnn|TSnn/`. Details: [STORAGE.md](../../core/skills/_shared/sdd-artifacts/STORAGE.md), [domains/core.md](../domains/core.md) § SDD.

After the backlog is approved, deliver writes the PRD and PLAN. Develop runs one PLAN step per gate scope. O3 uses one child per step and, by default (`per_story`), stops after each story; direct Classic stops after one step by default. A bounded continuous sequence requires explicit authorization and reset/revalidation between steps.

Small change, one file, when analyze offers the shortcut:

```text
adt-developer
```

or a stack skill such as `adt-dotnet-developer` / `adt-react-developer`.

## 7. Next reading

| Goal | Doc |
|------|-----|
| How the feature path works | [sessions/01-orchestrated-delivery.md](../sessions/01-orchestrated-delivery.md) |
| Every skill | [sessions/09-every-skill.md](../sessions/09-every-skill.md) |
| Which skill | [guides/README.md](README.md) |
| Invoke tips per agent | [02-using-skills.md](02-using-skills.md) |
| Skill ids | [SKILLS.md](../SKILLS.md) |
| Adapter layouts | [ADAPTERS.md](../ADAPTERS.md) |
| Architecture layers A/B/C | [sessions/04-implement-and-guidelines.md](../sessions/04-implement-and-guidelines.md) |
