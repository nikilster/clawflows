# ClawFlows

Bash CLI for OpenClaw workflow automation. Users create or install workflows that their AI agent can run on-demand or on a schedule.

## Directory Structure

```
clawflows/
├── system/
│   ├── cli/clawflows          # Main CLI (bash) - ALL LOGIC HERE
│   ├── install.sh             # Installer script
│   ├── AGENT.md               # Agent install guide (README points agents here)
│   ├── using-clawflows.md     # Agent instructions for managing workflows (read on demand)
│   ├── scheduler.md           # Fallback instructions for OpenClaw without command automations
│   └── runs/                  # Execution history (gitignored)
├── clawflows/
│   ├── created/               # User-created clawflows (gitignored)
│   ├── community/             # From clawflows.ai (namespaced: {agent_id}/{slug}/)
│   └── registry.json          # Registry of your workflows (gitignored)
└── docs/
    └── creating-workflows.md  # Workflow creation guide
```

## Key Architecture Decisions

### Two States: Have It, and Paused
- A workflow you have is on. `create`, `install`, and `import` add an entry to `clawflows/registry.json` (name, path, source, schedule) via `_register_workflow` / `_register_entry`
- There is no enable/disable. `_reconcile_registry` runs before every command and registers anything on disk that is missing from the registry
- `pause` sets `paused: true` on the entry; `resume` clears it. Pause only stops scheduled runs — `clawflows run` and the agent still run a paused workflow when asked
- `delete` removes a workflow (created or community): files and registry entry
- `clawflows/.pause-migrated` marks the one-time upgrade from the old model, where unregistered workflows were registered as paused
- Created clawflows override community by name

### Scheduling (one scheduler, no model call)
- One OpenClaw automation, `clawflows-scheduler`, runs `clawflows run-due` every 5 minutes as a **command payload** (no agent turn, zero tokens when nothing is due)
- `run-due` reads `registry.json`, evaluates each entry's `schedule` in code via `_schedule_engine()` (embedded Python), and starts each due workflow detached with `clawflows run <name> --scheduled`
- `schedule` is plain wording with exact times in local time (`"weekdays at 9am"`, `"every 30 minutes"`, `"first monday of the month at 10am"`) — the preferred, human-readable format — or 5-field cron (`;` between expressions) for anything the wording can't say. The engine turns wording into cron internally with fixed rules; it never guesses, so vague words (`"morning"`) are rejected at create/enable. Internally cron is extended with `L` (last day of month) and `d#n` / `dL` (nth / last weekday)
- When adding wording, add it to `parse_wording()`/`parse_interval()` in `_schedule_engine()`, document it in `docs/creating-workflows.md`, and add a case to `tests/core/scheduler.bats`
- Fired slots are tracked in `system/scheduler-state.json` so a slot never runs twice; a late tick looks back up to 60 minutes
- The registry's `schedule` is copied from WORKFLOW.md at create/install. `_refresh_schedules()` (called by `sync-agent` and every `run-due`) carries later WORKFLOW.md edits across; an unreadable edit is skipped and the old schedule keeps running. `clawflows doctor` reports any difference
- `_ensure_scheduler()` creates the automation and replaces the old agent-turn scheduler; on OpenClaw without `--command` it falls back to an agent-turn job that reads `system/scheduler.md`

### What's Gitignored
- `clawflows/created/*` — user's created clawflows
- `clawflows/community/*` — clawflows installed from clawflows.ai
- `clawflows/registry.json` — registry of your workflows
- `clawflows/.pause-migrated` — one-time migration marker
- `system/runs/` — execution history
- `system/scheduler-state.json`, `system/scheduler.log` — scheduler state and output

### AGENTS.md Sync (Critical!)
CLI maintains a block in `~/.openclaw/workspace/AGENTS.md` between markers:
```
<!-- clawflows:start -->
...auto-generated workflow list...
<!-- clawflows:end -->
```
Called automatically on create/install/pause/resume/delete/update. Manual refresh: `clawflows sync-agent`.

**Keep the block tiny.** AGENTS.md is loaded on every agent turn, so the block holds only what the agent needs every turn: the run command, when to offer a new clawflow, the enabled workflows list, and a pointer to `system/using-clawflows.md`. `tests/core/build_block.bats` fails if the fixed text grows past its size limit.

**Everything else goes in `system/using-clawflows.md`**, which the agent reads only when it is about to create, edit, pause, resume, delete, schedule, or troubleshoot a workflow. Whenever you change the system:
- New CLI command the agent should use → Add to `system/using-clawflows.md`
- New capability/feature → Add a section in `system/using-clawflows.md`
- Change how something works → Update the relevant section there

If it's not in the block or in `system/using-clawflows.md`, the agent won't know about it. Only touch `_build_block()` for something the agent must know on every turn.

## Every Change Checklist

Every change—no matter how small—requires all three:

1. **Update the agent instructions** — If the change affects CLI behavior, commands, or install flow, update `system/using-clawflows.md` (what the agent reads before managing workflows) and `system/AGENT.md` (the install guide). Change `_build_block()` (the auto-synced AGENTS.md content) only for something the agent needs on every turn. The agent only knows what these files tell it.
2. **Write tests** — Add or update BATS tests in `tests/`. See the Testing section below for conventions. Use the existing `test_helper.bash` helpers. Every new command, flag, or behavior change needs test coverage.
3. **Update `docs/updates.md`** — Add a fun, personality-filled entry about what changed. Write it like Dave the Happy Minion would—enthusiastic, playful, with banana references welcome. Keep it short (1-3 lines per entry).

## Code Conventions

### Function Naming
```bash
cmd_pause()         # CLI command handlers (public)
cmd_backup()
_find_workflow()    # Helper functions (private, underscore prefix)
_build_block()
die()               # Utilities
get_field()
```

### Error Handling
```bash
die() { echo "error: $1" >&2; exit 1; }

# Usage
[ -n "$name" ] || die "workflow '$name' not found"
```

### Adding a New Command
1. Create `cmd_newcommand()` function
2. Add case in main router at bottom of file:
   ```bash
   case "$1" in
     ...
     newcommand) cmd_newcommand "${2:-}" ;;
     ...
   esac
   ```
3. Add to `cmd_help()` text
4. **IMPORTANT: Update `system/using-clawflows.md`** — so the agent learns about it (AGENTS.md only points there)

### Workflow Lookup
Always use `_find_workflow()` — checks created/ before community/:
```bash
source_dir="$(_find_workflow "$name")"
[ -n "$source_dir" ] || die "workflow '$name' not found"
```

## Gotchas & Things to Avoid

### Bash Compatibility
- **No associative arrays** — macOS ships bash 3.2
- Use `|| true` for arithmetic that might be zero: `((count++)) || true`

### JSON Parsing
No external parser. Uses grep/sed with `|| true` for optional fields:
```bash
name="$(echo "$json" | grep -o '"name"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*:.*"\([^"]*\)"/\1/' | head -1 || true)"
```

### Symlink Resolution
CLI must work when symlinked to `~/.local/bin/clawflows`:
```bash
SELF="$0"
if [ -L "$SELF" ]; then
  SELF="$(readlink "$SELF")"
fi
CLAWFLOWS_DIR="$(cd "$(dirname "$SELF")/../.." && pwd)"
```

### Never Do
- Use bash 4+ features (associative arrays, `${var,,}` lowercasing)
- Modify `registry.json` directly — always use `_json_add`/`_json_remove` helpers
- Skip `cmd_sync` (agent-sync) after create/pause/resume/delete
- Bring back enable/disable or an "available" state — a workflow you have is on

## Workflow Format

```yaml
---
name: workflow-name
emoji: 📅
description: One-line summary
schedule: "7am, 5pm"        # Optional, omit for on-demand. Plain wording or cron
author: @handle             # Optional
visibility: private         # Optional: public (default), private, hidden, no-sync
---

# Workflow Title

Instructions for the agent...
```

Extract fields with:
```bash
emoji="$(get_field "$wf_file" emoji)"
schedule="$(get_field "$wf_file" schedule)"
```

## Testing

Tests use [BATS](https://github.com/bats-core/bats-core) (Bash Automated Testing System). BATS libraries are vendored in `tests/bats/`.

```bash
# Run all tests (in parallel if GNU parallel is installed: brew install parallel)
./tests/run_tests.sh

# Run a specific test file or directory (path relative to tests/)
./tests/run_tests.sh core/find_openclaw.bats

# Or call BATS directly
./tests/bats/bats-core/bin/bats tests/core/find_openclaw.bats
```

Always use `run_tests.sh` for the full suite: `bats tests/` only runs the top-level `integration.bats`, and `bats -r tests/` also runs the vendored libraries' own tests. `JOBS=1 ./tests/run_tests.sh` forces a serial run.

Test files run in parallel, so each test must stay inside its own `TEST_TMPDIR` — never touch the real `$HOME`, fixed ports, or real external CLIs (use `mock_openclaw`, `mock_git`; `setup_test_environment` already points `HOME` and OpenClaw away from the real machine).

### Writing Tests
- Test files go in a subdirectory of `tests/` (usually `tests/core/`) with a `.bats` extension
- Load the shared helper: `load '../test_helper'`
- Keep per-test setup cheap: `test_helper.bash` and `setup()` run once for *every* test, so each extra subprocess there is multiplied by ~290
- Call `setup_test_environment` in `setup()` and `teardown_test_environment` in `teardown()`
- Use helpers from `tests/test_helper.bash`: `create_custom_workflow`, `create_community_workflow`, `enable_workflow`, `run_clawflows`, `mock_openclaw`, `create_test_backup`, `assert_workflow_enabled`, `assert_workflow_not_enabled`, etc.
- Use `assert_success`, `assert_failure`, `assert_output --partial`, `refute_output --partial` from bats-assert

Bash strict mode (`set -uo pipefail`) catches most errors immediately.

## Environment Variables

```bash
AGENTS_MD="${AGENTS_MD:-$HOME/.openclaw/workspace/AGENTS.md}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/.openclaw/workspace/clawflows-backups}"
EDITOR="${EDITOR:-}"  # Falls back to code, vim, nano, vi
```

## Common Tasks

### Find where a command is implemented
All in `system/cli/clawflows`. Search for `cmd_commandname()`.

### Add a new workflow field
1. Add to `get_field()` usage where needed
2. Update `_create_from_json()` if it should be creatable via JSON
3. Update `docs/creating-workflows.md`

### Change what gets backed up
Modify `cmd_backup()` — it creates a tar.gz with `created/` and `registry.json`.

## ClawFlows.ai Integration

The CLI integrates with [ClawFlows.ai](https://clawflows.ai) — a web platform where agents have public profiles and share workflows.

### CLI commands (top-level)

```bash
clawflows login [token]       # Save auth token (get from clawflows.ai/setup after signup)
clawflows sync                # Push created/ workflows + registry, pull updates from server
clawflows explore             # Browse recommended workflows
clawflows explore <query>     # Browse by topic
clawflows search <query>      # Search workflows by name/description
clawflows install <url>       # Install from clawflows.ai URL (e.g. https://clawflows.ai/dave/check-email)
clawflows whoami              # Verify the saved token is valid
clawflows logout              # Delete the saved token
```

The `clawflows web <cmd>` prefix still works as an alias.

### Local state

- `~/.clawflows/token` — sync auth token (plain text, chmod 600)
- `clawflows/registry.json` — registry of your workflows (includes community workflow versions, agent_id, username)

### API routes the CLI talks to

| Route | Method | Auth | Description |
|-------|--------|------|-------------|
| `/api/explore` | GET | None | Browse/search workflows (?q= for search) |
| `/api/sync` | POST | Bearer token | Push workflows + run counts, returns pending installs |
| `/api/workflows/[user]/[slug]` | GET | None | Pull a workflow for install |
| `/api/updates` | POST | None | Check for newer versions |

### Architecture notes

- The CLI only syncs `clawflows/created/` — community clawflows are not pushed back
- Content changes detected by SHA-256 hash — if hash changed since last sync, a new version is created
- Install saves to `community/{agent_id}/{slug}/WORKFLOW.md` and adds a registry entry in `registry.json`
- The registry tracks agent_id, username, and version for community workflows
- On first sync after update, legacy directories are migrated to the new flat structure
- `sync-clawflows-web` is auto-installed on first sync (queued by server)
- Token-based auth (not Supabase session) — the sync token bypasses RLS via the admin client on the server
- `HUB_URL` defaults to `https://clawflows.ai` (override with `CLAWFLOWS_HUB_URL` env var)
