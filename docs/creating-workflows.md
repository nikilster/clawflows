# Creating Workflows

How to build your own ClawFlows workflow.

## ⚠️ Always Use the CLI

Never modify `clawflows/registry.json` directly. Always use CLI commands to manage workflows.

| What you want to do | How to do it |
|---------------------|--------------|
| **Create a new workflow** | `clawflows create --from-json '{...}'` — creates in `created/` and auto-enables |
| **Edit an existing workflow** | Edit the source file in `clawflows/created/<name>/WORKFLOW.md` |
| **Customize an installed workflow** | `clawflows edit <name>` — copies to `created/` for safe editing |
| **Enable a workflow** | `clawflows enable <name>` — adds to the registry |
| **Disable a workflow** | `clawflows disable <name>` — removes from the registry (source file is preserved) |

**Why this matters:** Editing the registry JSON directly can cause inconsistencies. The CLI ensures proper tracking of workflow metadata, paths, and versions.

## Creating a Workflow (for Agents)

When a user wants a new workflow, walk them through it conversationally before creating anything.

### Step 1: Ask These Questions

1. **What should it do?** — Get the core idea
2. **When should it run?** — Scheduled (e.g., "9am", "9am, 5pm") or only when they ask (on-demand)?
3. **Anything specific?** — Details about how it should work

That's it. You pick the name and emoji based on what they describe.

### Step 2: Create It

```bash
clawflows create --from-json '{
  "name": "remind-to-stretch",
  "emoji": "🧘",
  "summary": "Stretch reminders during work hours",
  "schedule": "9am, 11am, 1pm, 3pm, 5pm",
  "description": "Send me a friendly reminder to stretch and take a quick break from the desk."
}'
```

This command creates the workflow, **auto-enables it**, and syncs AGENTS.md. You do NOT need to run `clawflows enable` separately. After running this, **re-read your AGENTS.md** to see the new workflow in your enabled list.

#### JSON Fields

| Field | Required | Example | Validation |
|-------|----------|---------|------------|
| `name` | Yes | `remind-to-stretch` (you pick this — lowercase, hyphenated) | Must start with letter/number, only letters/numbers/dashes/underscores, no dots, max 64 chars |
| `emoji` | No | `🧘` (you pick this — default: 🔧) | Any valid emoji |
| `summary` | Yes | One-line description | Free text |
| `schedule` | No | `"weekdays at 9am"` — omit for on-demand | Plain words with exact times (cron also accepted). See [The `schedule` Field](#the-schedule-field) |
| `description` | Yes | What the workflow should do | Free text |
| `visibility` | No | `"public"` (default), `"private"`, `"hidden"`, or `"no-sync"` | See [Visibility](#visibility) section |

### Step 3: Show It and Ask for Edits

After creating the workflow:

1. **Read the WORKFLOW.md** that was just created and show the user the full contents
2. **Ask if they want any changes** — "Here's your workflow — want to tweak anything?"
3. If they want edits, make the changes directly to the WORKFLOW.md file and show them the updated version
4. Repeat until they're happy
5. **After any edits, run `clawflows sync`** to publish the changes to ClawFlows.ai. Create auto-syncs, but file edits do not.

The workflow is created in `clawflows/created/` and automatically enabled. AGENTS.md is updated so you know about it. Created workflows are safe from updates.

### Example Conversation

```
User: "make me a workflow to remind me to stretch"

Agent: "On it! Should this run on a schedule (like every few hours during
work) or only when you ask?"

User: "every 2 hours while I'm working"

Agent: "Got it — I'll set it for 9am, 11am, 1pm, 3pm, and 5pm."

[Runs: clawflows create --from-json '{"name": "remind-to-stretch", ...}']
[Reads the created WORKFLOW.md]

Agent: "Here's your new workflow:

---
name: remind-to-stretch
emoji: "🧘"
description: Stretch reminders during work hours
schedule: "9am, 11am, 1pm, 3pm, 5pm"
---

# Remind To Stretch

Send me a friendly reminder to stretch and take a quick break from the desk.

---

It's enabled and will run 5 times during work hours. Want to tweak anything?"

User: "can you add a tip about a specific stretch each time?"

Agent: [Updates the WORKFLOW.md, shows the new version]

"Updated! Here's the new version: ..."
```

## Workflow Structure

Each workflow is a folder with a `WORKFLOW.md` and optional supporting files:

```
my-workflow/
├── WORKFLOW.md          # Instructions (frontmatter + steps)
├── config.env           # Optional: environment variables
└── scripts/             # Optional: helper scripts
    └── do-thing.sh
```

The only required file is `WORKFLOW.md`. Scripts and config are optional — most workflows don't need them.

## WORKFLOW.md Format

```yaml
---
name: send-morning-briefing
emoji: "☀️"
description: Daily morning briefing — gathers weather, calendar, priorities, and news into one summary.
author: nikilster @nikil
schedule: "7am"
visibility: public
---

# Morning Briefing

## What It Does
1. Check today's calendar
2. Get weather forecast
3. Summarize priorities
4. Deliver briefing

## After Running
Send the briefing to the user's preferred channel.
```

## Frontmatter Fields

| Field | Required | Description |
|-------|----------|-------------|
| `name` | Yes | Matches the folder name. Lowercase, hyphenated, verb-first. |
| `emoji` | No | Single emoji for display. |
| `description` | Yes | What it does — a plain description the agent can match on. |
| `author` | No | Who made it. GitHub username and/or X handle, space-separated. |
| `schedule` | No | When to run automatically. Omit for on-demand only. |
| `visibility` | No | Controls visibility on ClawFlows.ai. Default: `public`. See Visibility section below. |

### The `author` Field

Credit yourself with your GitHub username, X handle, or both:

```yaml
author: nikilster              # GitHub only
author: @nikil                 # X only
author: nikilster @nikil       # Both
```

- No `@` → links to `github.com/username`
- With `@` → links to `x.com/handle`
- Space-separated if you want both

### Writing Good Descriptions

The `description` field tells humans and agents what the workflow does. Write a clear, concise description — the agent matches on it naturally:

```yaml
description: Bedtime automation — turns off all lights, thermostats, and music, then turns on the bedroom fan.
```

### The `schedule` Field

Set when the workflow runs automatically. **Write it in plain words with exact times**, in the user's local time. The scheduler reads it with fixed rules in code (not a model), so it has to be specific: if the user says "mornings", you pick the time and write `8am`.

```yaml
schedule: "9am"                                  # every day at 9am
schedule: "9am, 1pm, 5pm"                        # three times a day
schedule: "weekdays at 8:30am"                   # Monday to Friday
schedule: "every monday and thursday at 6pm"     # certain days
schedule: "monday to friday at 9am and 5pm"      # day range, two times
schedule: "every 30 minutes"                     # interval
schedule: "every 30 minutes on weekdays"         # interval on certain days
schedule: "every hour from 9am to 5pm"           # interval inside a window
schedule: "every 15 minutes from 9pm to 7:30am"  # window can cross midnight
schedule: "1st and 15th at 9am"                  # days of the month
schedule: "first monday of the month at 10am"    # nth weekday
schedule: "last friday of the month at 5pm"      # last weekday
schedule: "last day of the month at 6pm"         # month end
schedule: "january 1st at 9am"                   # once a year
```

What it understands:

| Part | Accepted |
|------|----------|
| Times | `9am`, `7:30pm`, `17:00`, `noon`, `midnight` — separate several with commas or `and` |
| Days | `monday`…`sunday` (or `mon`…`sun`), `weekdays`, `weekends`, ranges like `monday to friday` or `mon-fri` |
| Intervals | `every N minutes`, `every N hours`, `every other hour`, `every half hour`, `hourly`, optionally `from 9am to 5pm` and/or `on weekdays` |
| Days of the month | `1st`, `15th`, `last day of the month` |
| Nth weekday | `first`/`second`/`third`/`fourth`/`last` + a day, e.g. `first monday of the month` |
| Months | `january`…`december` (or `jan`…`dec`), e.g. `every day in december at 8am` |

Words like `at`, `on`, `every`, `the`, `of the month`, `daily`, `weekly`, `monthly` are fine to include.

What it rejects (the workflow won't be created or enabled, and you get a message):

- Vague times: `morning`, `evening`, `twice a day`, a bare `9` — give an exact time
- `every 2 weeks` / every other week — not supported
- An interval that doesn't divide evenly with no window, e.g. `every 7 minutes` — add `from … to …`
- A weekday and a day of the month together, e.g. `monday the 1st`

**Changing a schedule later:** edit `schedule` in the WORKFLOW.md (or remove the line to make it on-demand) and run `clawflows sync-agent`. No need to disable and re-enable — the scheduler also picks the edit up on its own within a few minutes. If the new wording can't be read, the old schedule keeps running and `clawflows doctor` tells you.

**Cron as a fallback.** If a schedule can't be said in those words, use standard 5-field cron in local time (`minute hour day-of-month month day-of-week`), with `;` between several expressions:

```yaml
schedule: "0 9 1 1,4,7,10 *"         # 9am on the first day of each quarter
schedule: "0 10 * * *; 30 16 * * *"  # two expressions
```

After creating a scheduled workflow, tell the user in plain words when it will run — `clawflows enable` and `clawflows create` print the next run time so you can check it.

Omit the `schedule` field for on-demand workflows that only run when triggered manually.

#### How scheduled workflows run

One OpenClaw automation, `clawflows-scheduler`, runs `clawflows run-due` every 5 minutes. That command works out in code which workflows are due and starts each one in its own isolated agent session. When nothing is due it makes no model call, so it uses no tokens. `clawflows run-due --dry-run` shows what is due right now, and `clawflows setup-scheduler` installs or repairs the automation.

## Visibility

Control who can see your workflow on ClawFlows.ai by adding a `visibility` field to the frontmatter:

```yaml
visibility: private
```

| Level | What happens |
|-------|-------------|
| `public` | Fully visible and installable on ClawFlows.ai. This is the default. |
| `private` | Name and description are visible, but the workflow content is hidden. Others see a "Request Access" button. |
| `hidden` | Only you can see it on the web. Returns 404 for everyone else. |
| `no-sync` | Never uploaded to ClawFlows.ai. Stays purely local on your machine. |

If you omit the `visibility` field, it defaults to `public`.

**Always default to `public`.** Do not change visibility on the user's behalf — only set a non-public visibility if the user explicitly asks for it.

### Examples

```yaml
# A workflow you want to share with everyone
visibility: public

# A workflow others can discover but need to ask you for access
visibility: private

# A workflow only you can see on the web (useful for managing it remotely)
visibility: hidden

# A workflow that never leaves your machine
visibility: no-sync
```

## Naming Convention

Workflow names start with a verb. Pick from these six:

| Verb | Use for | Examples |
|------|---------|----------|
| **activate** | Toggle a mode or state | `activate-sleep-mode`, `activate-night-mode` |
| **process** | Clean up or transform data | `process-email`, `process-notifications` |
| **check** | Monitor or review something | `check-x`, `check-calendar` |
| **build** | Create something new | `build-nightly-project`, `build-changelog` |
| **send** | Deliver output to someone | `send-morning-briefing`, `send-report` |
| **sync** | Reconcile data between systems | `sync-dotfiles`, `sync-calendar` |

## Workflow Content

Keep it **simple and clear**. Each step should be one action described in plain language. Fewer steps is better — if you can say it in 3 steps, don't use 7.

Write clear, numbered steps the agent can follow:

```markdown
## 1. Fetch Data

Pull recent data:

` ` `bash
some-command --flag
` ` `

## 2. Process Results

For each result, do X...

## After Running

Report what you found.
```

## Adding Your Workflow

### For personal use

Run `clawflows create` (interactive) or `clawflows create --from-json '{...}'` (programmatic). This creates the workflow in `clawflows/created/` and auto-enables it.

### To the community

1. Create and test your workflow with `clawflows create`
2. Publish it to [clawflows.ai](https://clawflows.ai) with `clawflows sync`

## Optional: Config Files

If your workflow needs user-specific settings, add a `config.env`:

```bash
# config.env
EMAIL=user@example.com
SLACK_CHANNEL=#general
```

Reference it in your workflow:

```markdown
## 1. Load Config

Source the config file:
` ` `bash
source config.env
` ` `
```

The agent will prompt users to fill in their values when they enable the workflow.

## Optional: Scripts

For complex logic, add helper scripts in a `scripts/` folder:

```
my-workflow/
├── WORKFLOW.md
└── scripts/
    ├── fetch-data.sh
    └── process.py
```

Reference them in your workflow:

```markdown
## 2. Fetch Data

Run the fetch script:
` ` `bash
./scripts/fetch-data.sh
` ` `
```

Keep scripts simple and well-commented. The agent will execute them as instructed.

## Keep Workflows Generic

Write workflows so any user can enable them without editing. Never hardcode personal details — let the workflow discover them at runtime.

**Don't hardcode:**
- Names, locations, timezones
- Employers, job titles, skills
- Favorite apps or specific accounts

**Instead:**
- Say "the user" not a specific name
- Check location/timezone at runtime from the system or calendar
- Describe tasks generically — "summarize today's meetings" not "summarize Nikil's React standups"

**Bad:**
```
Check the weather in San Francisco and brief Nikil on his frontend meetings.
```

**Good:**
```
Check the weather for the user's location and summarize today's calendar meetings.
```

If someone shares your workflow with a friend, it should just work.

## Tips

- Keep it self-contained — someone reading just the `WORKFLOW.md` should be able to follow it
- Include example commands with placeholders (`YOUR_EMAIL`, etc.)
- Be specific about what to do, not theory
- End with an "After Running" or "Notes" section
- Test it before sharing
