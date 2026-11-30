# Using ClawFlows

Read this before you create, edit, pause, resume, delete, schedule, or troubleshoot a workflow. You don't need it just to run one — your AGENTS.md has the run command and the list of the user's workflows.

Paths below are relative to the ClawFlows folder: the one that contains the `system/` folder this file is in.

## Running a Workflow

1. Match the user's request to a workflow in the Your Workflows list in your AGENTS.md
2. Run `clawflows run <name> --input "<the user's message>"` — always pass the user's original message text as `--input` so the workflow has context

The list in your AGENTS.md has every workflow the user has. If the user asks for something that sounds like a workflow but no match fits, ask your human whether they'd like a clawflow for it. Before creating one, run `clawflows explore <topic>` — there may be a ready-made one you can `clawflows install`.

## Pausing, Resuming, Deleting

A workflow the user has is on — there is no enable or disable step. Creating or installing one turns it on.

- `clawflows pause <name>` — stops the workflow's scheduled runs. Nothing else changes: it stays in the list, and you still run it with `clawflows run` when the user asks. Running it does not unpause it.
- `clawflows resume <name>` — starts the scheduled runs again. Only resume when the user asks.
- `clawflows delete <name> --yes` — removes a workflow entirely, whether the user created it or installed it from someone else.

Pause only applies to workflows with a schedule; an on-demand workflow has nothing to pause.

## Scheduled Workflows

Scheduled workflows run on their own: one scheduler automation calls `clawflows run-due` every few minutes, and code (not you) works out what is due. You never need to check schedules or start scheduled runs yourself. `clawflows run-due --dry-run` shows what is due right now. If scheduled runs go missing from `clawflows logs` or log to a temp/test folder, run `clawflows setup-scheduler` — it repairs a scheduler pointing at the wrong copy of the CLI.

When you create or edit a workflow that should run on a schedule, write `schedule` in plain words with exact times, in the user's local time. Code reads it with fixed rules, so turn vague requests ("mornings") into a specific time yourself. Examples: `9am, 5pm` · `weekdays at 8:30am` · `every monday and thursday at 6pm` · `every 30 minutes on weekdays` · `every hour from 9am to 5pm` · `1st and 15th at 9am` · `first monday of the month at 10am` · `last day of the month at 6pm`. Only if the schedule can't be said that way, use 5-field cron (e.g. `0 9 1 1,4,7,10 *`). `clawflows create` rejects anything unreadable and print the next run time — check it, then tell the user when it will run.

To change when a workflow runs, edit `schedule` in its WORKFLOW.md (remove the line to make it on-demand), then run `clawflows sync-agent`. It prints `schedule updated: ...` and refreshes your AGENTS.md. The scheduler also picks the edit up by itself within a few minutes. If the new wording can't be read, the old schedule keeps running and `sync-agent` and `clawflows doctor` say so — fix the wording. When you change a schedule, update the workflow's `description` too if it mentions when it runs ("Daily…", "Hourly…").

## After Creating or Installing a Workflow

Read the WORKFLOW.md and check what services it references (`**X skill**` patterns like `**email skill**`, `**calendar skill**`). For each:

- Check if you have access to it
- If **essential** and missing: tell the user and offer to set it up
- If **optional**: mention it's available for a better experience
- Keep it brief — don't list services they already have

## References

- `clawflows --help` — all CLI commands
- `clawflows list` — all workflows + paths
- `system/AGENT.md` — install guide, plus syncing and sharing with ClawFlows.ai
- `docs/creating-workflows.md` — read this BEFORE creating a workflow
- **Never edit `registry.json` directly** — always use CLI commands
- **Questions about which workflows exist, are paused, or when they run** — answer from the Your Workflows list in your AGENTS.md (the brackets show when each runs on its own; `on-demand` means only when asked, `paused` means its scheduled runs are off), or run `clawflows list` for the current state. Do not open or search files in the ClawFlows folder to work it out; other files there can be out of date.
- **Visibility defaults to public** — do not change visibility on the user's behalf. Only set a non-public visibility if the user explicitly asks for it.
