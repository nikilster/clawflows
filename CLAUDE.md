# ClawFlows

Bash CLI for OpenClaw workflow automation. Users create or install workflows that their AI agent can run on-demand or on a schedule.

## Directory Structure

```
clawflows/
├── system/
│   ├── cli/clawflows          # Main CLI (bash) - ALL LOGIC HERE
│   ├── install.sh             # Installer script
│   ├── AGENT.md               # Agent reference guide
│   ├── scheduler.md           # Scheduler instructions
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

### What's Gitignored
- `clawflows/created/*` — user's created clawflows
- `clawflows/community/*` — clawflows installed from clawflows.ai
- `clawflows/registry.json` — registry of your workflows
- `clawflows/.pause-migrated` — one-time migration marker
- `system/runs/` — execution history

### AGENTS.md Sync (Critical!)
CLI maintains a block in `~/.openclaw/workspace/AGENTS.md` between markers:
```
<!-- clawflows:start -->
...auto-generated workflow list...
<!-- clawflows:end -->
```
Called automatically on create/install/pause/resume/delete/update. Manual refresh: `clawflows sync-agent`.

**The agent only knows what's in AGENTS.md.** Whenever you change the system:
- New CLI command → Add to `_build_block()` CLI Commands section
- New capability/feature → Add a new section in `_build_block()`
- Change how something works → Update the relevant section in `_build_block()`

The `_build_block()` function generates what the agent sees. If it's not there, the agent won't know about it.

## Every Change Checklist

Every change—no matter how small—requires all three:

1. **Update the agent instructions** — If the change affects CLI behavior, commands, or install flow, update `system/AGENT.md` (the agent install/reference guide) and `_build_block()` in the CLI (the auto-synced AGENTS.md content). The agent only knows what these files tell it.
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
4. **IMPORTANT: Update `_build_block()`** — Add to CLI Commands section so the agent learns about it via AGENTS.md sync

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
schedule: "7am, 5pm"        # Optional, omit for on-demand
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
# Run all tests
./tests/bats/bats-core/bin/bats tests/integration.bats tests/core/*.bats tests/edge_cases/*.bats tests/workflows/*.bats tests/persistence/*.bats tests/sync/*.bats

# Run a specific test file
./tests/bats/bats-core/bin/bats tests/core/list.bats
```

### Writing Tests
- Test files go in `tests/core/` with a `.bats` extension
- Load the shared helper: `load '../test_helper'`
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
