#!/usr/bin/env bats
# Tests for the code-driven scheduler: schedule parsing, run-due, setup-scheduler

load '../test_helper'

setup() {
    setup_test_environment
    mock_openclaw "success"
}

teardown() {
    teardown_test_environment
}

# Add a workflow with the given schedule
scheduled_workflow() {
    create_community_workflow "$1" "⏰" "Test workflow" "$2"
    enable_workflow "$1"
}

# ── Schedule formats ──────────────────────────────────────────────────────────

@test "run-due: cron schedule is due at a matching minute" {
    scheduled_workflow "cron-wf" "0 9,13,17 * * *"

    run_clawflows run-due --dry-run --now "2026-11-30 13:00"
    assert_success
    assert_output --partial "cron-wf (13:00)"

    run_clawflows run-due --dry-run --now "2026-11-30 13:01"
    assert_success
    assert_output --partial "Nothing due."
}

@test "run-due: simple time wording still works" {
    scheduled_workflow "simple-wf" "9am, 5pm"

    run_clawflows run-due --dry-run --now "2026-11-30 17:00"
    assert_output --partial "simple-wf (17:00)"

    run_clawflows run-due --dry-run --now "2026-11-30 12:00"
    assert_output --partial "Nothing due."
}

@test "run-due: weekday wording only fires on that weekday" {
    scheduled_workflow "monday-wf" "monday 8am"

    # 2026-11-30 is a Monday
    run_clawflows run-due --dry-run --now "2026-11-30 08:00"
    assert_output --partial "monday-wf (08:00)"

    run_clawflows run-due --dry-run --now "2026-12-01 08:00"
    assert_output --partial "Nothing due."
}

@test "run-due: cron day-of-week range" {
    scheduled_workflow "weekday-wf" "30 7 * * 1-5"

    run_clawflows run-due --dry-run --now "2026-12-04 07:30"   # Friday
    assert_output --partial "weekday-wf (07:30)"

    run_clawflows run-due --dry-run --now "2026-12-05 07:30"   # Saturday
    assert_output --partial "Nothing due."
}

@test "run-due: day-of-month wording" {
    scheduled_workflow "monthly-wf" "1st 9am"

    run_clawflows run-due --dry-run --now "2026-12-01 09:00"
    assert_output --partial "monthly-wf (09:00)"

    run_clawflows run-due --dry-run --now "2026-12-02 09:00"
    assert_output --partial "Nothing due."
}

@test "run-due: interval wording" {
    scheduled_workflow "interval-wf" "every 15 minutes"

    run_clawflows run-due --dry-run --now "2026-11-30 10:45"
    assert_output --partial "interval-wf (10:45)"
}

@test "run-due: interval inside a window that crosses midnight" {
    scheduled_workflow "night-wf" "every 15 minutes from 9pm to 7:30am"

    run_clawflows run-due --dry-run --now "2026-11-30 23:15"
    assert_output --partial "night-wf (23:15)"

    run_clawflows run-due --dry-run --now "2026-11-30 07:30"
    assert_output --partial "night-wf (07:30)"

    run_clawflows run-due --dry-run --now "2026-11-30 07:45"
    assert_output --partial "Nothing due."

    run_clawflows run-due --dry-run --now "2026-11-30 12:00"
    assert_output --partial "Nothing due."
}

@test "run-due: several cron expressions separated by semicolons" {
    scheduled_workflow "multi-wf" "0 10 * * *; 30 16 * * *"

    run_clawflows run-due --dry-run --now "2026-11-30 16:30"
    assert_output --partial "multi-wf (16:30)"

    run_clawflows run-due --dry-run --now "2026-11-30 16:00"
    assert_output --partial "Nothing due."
}

@test "run-due: on-demand workflows are never due" {
    scheduled_workflow "manual-wf" ""

    run_clawflows run-due --dry-run --now "2026-11-30 09:00"
    assert_success
    assert_output --partial "Nothing due."
}

@test "run-due: skips a schedule it cannot read and says so" {
    scheduled_workflow "vague-wf" "sometime in the morning"
    scheduled_workflow "good-wf" "0 9 * * *"

    run_clawflows run-due --dry-run --now "2026-11-30 09:00"
    assert_success
    assert_output --partial "good-wf (09:00)"
    assert_output --partial "skipping vague-wf"
}

# ── Firing ────────────────────────────────────────────────────────────────────

@test "run-due: starts the due workflow through clawflows run --scheduled" {
    scheduled_workflow "fire-wf" "0 9 * * *"

    run_clawflows run-due --wait --now "2026-11-30 09:00"
    assert_success
    assert_output --partial "Starting fire-wf (09:00)"

    # The agent was invoked for this workflow's scheduled slot
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "gateway call agent"
    run cat "${CLAWFLOWS_DIR}/system/scheduler.log"
    assert_output --partial "Running fire-wf for scheduled slot 09:00"
}

@test "run-due: nothing due makes no openclaw call at all" {
    scheduled_workflow "quiet-wf" "0 9 * * *"

    run_clawflows run-due --now "2026-11-30 10:00"
    assert_success
    assert_output --partial "Nothing due."
    assert [ ! -f "${TEST_TMPDIR}/openclaw.log" ]
}

@test "run-due: never fires the same slot twice" {
    scheduled_workflow "once-wf" "0 9 * * *"

    run_clawflows run-due --wait --now "2026-11-30 09:00"
    assert_output --partial "Starting once-wf"

    run_clawflows run-due --wait --now "2026-11-30 09:00"
    assert_output --partial "Nothing due."

    run_clawflows run-due --wait --now "2026-11-30 09:05"
    assert_output --partial "Nothing due."
}

@test "run-due: a late tick still runs the slot it missed" {
    scheduled_workflow "late-wf" "0 9 * * *"

    run_clawflows run-due --wait --now "2026-11-30 08:55"
    assert_output --partial "Nothing due."

    # Next tick arrives late, at 09:07
    run_clawflows run-due --wait --now "2026-11-30 09:07"
    assert_output --partial "Starting late-wf (09:00)"
}

@test "run-due: does not replay slots from long before the last check" {
    scheduled_workflow "old-wf" "0 9 * * *"

    run_clawflows run-due --wait --now "2026-11-30 08:00"
    # Scheduler was down for hours; the 09:00 slot is more than an hour old
    run_clawflows run-due --wait --now "2026-11-30 12:00"
    assert_output --partial "Nothing due."
}

@test "run-due: first ever check does not fire past slots" {
    scheduled_workflow "fresh-wf" "0 9 * * *"

    run_clawflows run-due --wait --now "2026-11-30 09:20"
    assert_output --partial "Nothing due."
}

@test "run-due: dry run does not record the slot as fired" {
    scheduled_workflow "dry-wf" "0 9 * * *"

    run_clawflows run-due --dry-run --now "2026-11-30 09:00"
    assert_output --partial "dry-wf (09:00)"

    run_clawflows run-due --wait --now "2026-11-30 09:00"
    assert_output --partial "Starting dry-wf (09:00)"
}

@test "run-due: a failed run leaves a blocked line in the run log" {
    mock_openclaw "run-fails"
    scheduled_workflow "broken-wf" "0 9 * * *"

    run_clawflows run-due --wait --now "2026-11-30 09:00"
    assert_success

    run cat "${CLAWFLOWS_DIR}/system/runs.jsonl"
    assert_output --partial '"workflow":"broken-wf"'
    assert_output --partial '"scheduled_time":"09:00"'
    assert_output --partial "Blocked: clawflows run failed"
}

@test "run-due: fails clearly when openclaw is missing and something is due" {
    mock_openclaw "missing"
    scheduled_workflow "nooc-wf" "0 9 * * *"

    run_clawflows run-due --wait --now "2026-11-30 09:00"
    assert_failure
    assert_output --partial "openclaw not found"
}

# ── Validation at create ─────────────────────────────────────────────

# create_with_schedule <name> <schedule> — create a workflow from JSON
create_with_schedule() {
    run_clawflows create --from-json "{\"name\":\"$1\",\"summary\":\"x\",\"description\":\"y\",\"schedule\":\"$2\"}"
}

@test "create: rejects a schedule the scheduler cannot read" {
    create_with_schedule "vague-wf" "whenever feels right"
    assert_failure
    assert_output --partial "can't understand schedule"
    assert_output --partial "cron"
    assert_workflow_not_enabled "vague-wf"
}

@test "create: accepts cron and shows the next run" {
    create_with_schedule "cron-wf" "0 9 * * 1-5"
    assert_success
    assert_output --partial "Schedule: 0 9 * * 1-5"
    assert_output --partial "Next run: "
}

@test "create: rejects out-of-range cron" {
    create_with_schedule "bad-cron" "61 9 * * *"
    assert_failure
    assert_output --partial "can't understand schedule"
}

@test "an unreadable schedule on disk is registered but never runs, and doctor flags it" {
    create_community_workflow "vague-disk" "🌫" "Vague" "whenever feels right"

    run_clawflows list
    assert_success
    assert_workflow_enabled "vague-disk"

    run_clawflows run-due --dry-run --now "2026-12-07 09:00"
    refute_output --partial "vague-disk ("

    run_clawflows doctor
    assert_output --partial "vague-disk"
    assert_output --partial "can't be understood"
}

@test "create --from-json: rejects an unreadable schedule before writing anything" {
    run_clawflows create --from-json '{"name":"vague-new","summary":"x","description":"y","schedule":"in the morning"}'
    assert_failure
    assert_output --partial "can't understand schedule"
    assert [ ! -d "${CREATED_DIR}/vague-new" ]
}

@test "create --from-json: accepts a cron schedule" {
    run_clawflows create --from-json '{"name":"cron-new","summary":"x","description":"y","schedule":"*/15 * * * *"}'
    assert_success
    assert_output --partial "Schedule: */15 * * * *"
    assert_workflow_enabled "cron-new"
}

@test "doctor: flags an enabled schedule that will never run" {
    scheduled_workflow "vague-wf" "sometime soon"

    run_clawflows doctor
    assert_output --partial "vague-wf"
    assert_output --partial "can't be understood"
}

# ── Schedule edits after adding ─────────────────────────────────────────────

# Rewrite (or remove, when $2 is empty) the schedule line in a workflow's WORKFLOW.md
edit_schedule() {
    local wf_file="${COMMUNITY_DIR}/testuser/$1/WORKFLOW.md"
    grep -v '^schedule:' "$wf_file" > "${wf_file}.tmp"
    if [ -n "$2" ]; then
        awk -v line="schedule: \"$2\"" 'NR==1 { print; print line; next } { print }' "${wf_file}.tmp" > "$wf_file"
        rm -f "${wf_file}.tmp"
    else
        mv "${wf_file}.tmp" "$wf_file"
    fi
}

registry_schedule() {
    python3 -c "
import json, sys
for e in json.load(open(sys.argv[1])):
    if e.get('name') == sys.argv[2]:
        print(e.get('schedule', ''))
" "$CLAWFLOWS_JSON" "$1"
}

@test "sync-agent: picks up a schedule edited in WORKFLOW.md" {
    setup_agents_md
    scheduled_workflow "edited-wf" "9am"
    edit_schedule "edited-wf" "weekdays at 5pm"

    run_clawflows sync-agent
    assert_success
    assert_output --partial "schedule updated: edited-wf now runs: weekdays at 5pm (was: 9am)"

    run registry_schedule "edited-wf"
    assert_output "weekdays at 5pm"
    run cat "$AGENTS_MD"
    assert_output --partial "**edited-wf** (weekdays at 5pm)"
}

@test "sync-agent: says nothing about schedules when none changed" {
    setup_agents_md
    scheduled_workflow "steady-wf" "9am"

    run_clawflows sync-agent
    assert_success
    refute_output --partial "schedule updated"
}

@test "sync-agent: removing the schedule from WORKFLOW.md makes it on-demand" {
    setup_agents_md
    scheduled_workflow "unsched-wf" "9am"
    edit_schedule "unsched-wf" ""

    run_clawflows sync-agent
    assert_success
    assert_output --partial "unsched-wf now runs: on-demand (was: 9am)"

    run registry_schedule "unsched-wf"
    assert_output ""
}

@test "sync-agent: an unreadable edited schedule keeps the old one" {
    setup_agents_md
    scheduled_workflow "vague-edit" "9am"
    edit_schedule "vague-edit" "sometime soon"

    run_clawflows sync-agent
    assert_success
    assert_output --partial "can't understand schedule \"sometime soon\""
    refute_output --partial "schedule updated"

    run registry_schedule "vague-edit"
    assert_output "9am"
}

@test "run-due: uses a schedule edited in WORKFLOW.md on its own" {
    scheduled_workflow "moved-wf" "9am"
    edit_schedule "moved-wf" "5pm"

    run_clawflows run-due --dry-run --now "2026-11-30 17:00"
    assert_success
    assert_output --partial "schedule updated: moved-wf"
    assert_output --partial "moved-wf (17:00)"

    run_clawflows run-due --dry-run --now "2026-11-30 09:00"
    assert_success
    refute_output --partial "moved-wf (09:00)"
}

@test "doctor: flags an edited schedule the scheduler can't understand" {
    scheduled_workflow "drift-wf" "9am"
    edit_schedule "drift-wf" "sometime soon"

    run_clawflows doctor
    assert_output --partial "drift-wf: WORKFLOW.md says schedule \"sometime soon\""
    assert_output --partial "still running: 9am"
}

@test "doctor: flags a schedule edit that has not been applied yet" {
    scheduled_workflow "pending-wf" "9am"
    edit_schedule "pending-wf" "5pm"

    run_clawflows doctor
    assert_output --partial "pending-wf: WORKFLOW.md says: 5pm, but the scheduler is using: 9am"
    assert_output --partial "clawflows sync-agent"
}

@test "doctor: healthy when WORKFLOW.md and the registry agree" {
    scheduled_workflow "agree-wf" "9am"

    run_clawflows doctor
    assert_output --partial "All workflows look healthy"
}

# ── setup-scheduler ───────────────────────────────────────────────────────────

@test "setup-scheduler: creates a command automation, not an agent turn" {
    run_clawflows setup-scheduler
    assert_success
    assert_output --partial "Scheduler running"

    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron add"
    assert_output --partial "--command"
    assert_output --partial "run-due"
    refute_output --partial "--message"
}

@test "setup-scheduler: leaves an existing command scheduler alone" {
    mock_openclaw "cron-exists"

    run_clawflows setup-scheduler
    assert_success
    assert_output --partial "Scheduler already running"

    run cat "${TEST_TMPDIR}/openclaw.log"
    refute_output --partial "cron add"
    refute_output --partial "cron remove"
}

@test "setup-scheduler: repairs a scheduler that points at another copy of the CLI" {
    mock_openclaw "cron-stale"

    run_clawflows setup-scheduler
    assert_success
    assert_output --partial "Scheduler repaired"

    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron add"
    assert_output --partial "'${CLAWFLOWS_DIR}/system/cli/clawflows' run-due"
    assert_output --partial "cron remove job-stale-1"
}

@test "scheduler: repairs a stale scheduler when a scheduled workflow is added" {
    mock_openclaw "cron-stale"
    create_custom_workflow "stale-fix" "⏰" "Scheduled" "9am"

    run_clawflows sync-agent
    assert_success

    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron remove job-stale-1"
}

@test "test environment: never reaches the real openclaw, home folder or clawflows.ai" {
    # setup() mocks openclaw; a fresh environment must default to "not found"
    setup_test_environment
    [ "${OPENCLAW_CMD+set}" = "set" ]
    [ -z "$OPENCLAW_CMD" ]
    [[ "$HOME" == "${TEST_TMPDIR}"/* ]]
    [[ "$CLAWFLOWS_HUB_URL" == http://127.0.0.1:* ]]
}

@test "setup-scheduler: replaces the old agent-turn scheduler" {
    mock_openclaw "cron-json-legacy"

    run_clawflows setup-scheduler
    assert_success
    assert_output --partial "Scheduler upgraded"

    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "--command"
    assert_output --partial "cron remove job-legacy-1"
}

@test "setup-scheduler: falls back to an agent-turn job on OpenClaw without command automations" {
    mock_openclaw "no-command-payload"

    run_clawflows setup-scheduler
    assert_success
    assert_output --partial "compatibility mode"

    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "scheduler.md"
}

@test "setup-scheduler: does not add blindly when the job list cannot be read" {
    mock_openclaw "fail"

    run_clawflows setup-scheduler
    assert_failure
    assert_output --partial "Could not reach OpenClaw"

    run cat "${TEST_TMPDIR}/openclaw.log"
    refute_output --partial "cron add"
}

@test "setup-scheduler: reports when openclaw is missing" {
    mock_openclaw "missing"

    run_clawflows setup-scheduler
    assert_failure
    assert_output --partial "openclaw not found"
}

@test "run-due: starts every workflow due at the same time" {
    scheduled_workflow "first-wf" "0 9 * * *"
    scheduled_workflow "second-wf" "9am"
    scheduled_workflow "third-wf" "0 9 * * 1"

    run_clawflows run-due --wait --now "2026-11-30 09:00"
    assert_success
    assert_output --partial "Starting first-wf (09:00)"
    assert_output --partial "Starting second-wf (09:00)"
    assert_output --partial "Starting third-wf (09:00)"

    run grep -c "gateway call agent" "${TEST_TMPDIR}/openclaw.log"
    assert_output "3"
}

@test "run-due: detached runs still reach the agent" {
    scheduled_workflow "bg-wf" "0 9 * * *"

    run_clawflows run-due --now "2026-11-30 09:00"
    assert_success
    assert_output --partial "Starting bg-wf (09:00)"

    # The run is detached; give it a moment to start
    local tries=0
    until grep -q "gateway call agent" "${TEST_TMPDIR}/openclaw.log" 2>/dev/null || [ "$tries" -ge 50 ]; do
        sleep 0.1
        tries=$((tries + 1))
    done
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "gateway call agent"
}

# ── Plain-word schedules ──────────────────────────────────────────────────────
# 2026-11-30 is a Monday; December 2026 starts on a Tuesday.

# assert_due <schedule> <now>   /   assert_not_due <schedule> <now>
assert_due() {
    scheduled_workflow "wf" "$1"
    run_clawflows run-due --dry-run --now "$2"
    assert_success
    assert_output --partial "wf ("
}

assert_not_due() {
    scheduled_workflow "wf" "$1"
    run_clawflows run-due --dry-run --now "$2"
    assert_success
    assert_output --partial "Nothing due."
}

@test "wording: 'and' between times, with a day group" {
    assert_due "weekdays at 9am and 5pm" "2026-12-04 17:00"       # Friday
    assert_not_due "weekdays at 9am and 5pm" "2026-12-05 17:00"   # Saturday
}

@test "wording: day ranges" {
    assert_due "monday to friday 8:30am" "2026-12-02 08:30"       # Wednesday
    assert_not_due "monday to friday 8:30am" "2026-12-06 08:30"   # Sunday
    assert_due "mon-fri 8:30am" "2026-12-04 08:30"
    # A range can wrap around the weekend
    assert_due "friday through monday at noon" "2026-12-06 12:00" # Sunday
    assert_not_due "friday through monday at noon" "2026-12-02 12:00"
}

@test "wording: several days joined with 'and'" {
    assert_due "every monday and thursday at 6pm" "2026-12-03 18:00"      # Thursday
    assert_not_due "every monday and thursday at 6pm" "2026-12-02 18:00"  # Wednesday
}

@test "wording: interval limited to certain days" {
    assert_due "every 30 minutes on weekdays" "2026-11-30 10:30"
    assert_not_due "every 30 minutes on weekdays" "2026-12-05 10:30"      # Saturday
}

@test "wording: interval inside a daytime window" {
    assert_due "every hour from 9am to 5pm" "2026-11-30 17:00"
    assert_not_due "every hour from 9am to 5pm" "2026-11-30 18:00"
    assert_due "every hour between 9am and 5pm on weekdays" "2026-11-30 12:00"
    assert_not_due "every hour between 9am and 5pm on weekdays" "2026-12-06 12:00"
}

@test "wording: an uneven interval works inside a window" {
    assert_due "every 45 minutes from 9am to 12pm" "2026-11-30 10:30"
    assert_not_due "every 45 minutes from 9am to 12pm" "2026-11-30 10:00"
}

@test "wording: every other hour and every half hour" {
    assert_due "every other hour" "2026-11-30 14:00"
    assert_not_due "every other hour" "2026-11-30 15:00"
    assert_due "every half hour from 8am to 10am" "2026-11-30 09:30"
}

@test "wording: several days of the month" {
    assert_due "1st and 15th at 9am" "2026-12-15 09:00"
    assert_not_due "1st and 15th at 9am" "2026-12-14 09:00"
    assert_due "on the 1st of the month at 9am" "2026-12-01 09:00"
}

@test "wording: first weekday of the month fires only once a month" {
    assert_due "first monday of the month at 10am" "2026-12-07 10:00"
    assert_not_due "first monday of the month at 10am" "2026-12-14 10:00"   # second Monday
    assert_not_due "first monday of the month at 10am" "2026-12-01 10:00"   # the 1st, a Tuesday
}

@test "wording: nth and last weekday of the month" {
    assert_due "2nd tuesday at 3pm" "2026-12-08 15:00"
    assert_not_due "2nd tuesday at 3pm" "2026-12-01 15:00"
    assert_due "last friday of the month at 5pm" "2026-12-25 17:00"
    assert_not_due "last friday of the month at 5pm" "2026-12-18 17:00"
}

@test "wording: last day of the month follows the month's length" {
    assert_due "last day of the month at 6pm" "2026-11-30 18:00"
    assert_due "last day of the month at 6pm" "2027-02-28 18:00"
    assert_not_due "last day of the month at 6pm" "2026-12-30 18:00"
}

@test "wording: months" {
    assert_due "january 1st at 9am" "2027-01-01 09:00"
    assert_not_due "january 1st at 9am" "2026-12-01 09:00"
    assert_due "every day in december at 8am" "2026-12-10 08:00"
    assert_not_due "every day in december at 8am" "2026-11-30 08:00"
}

@test "wording: weekly, monthly and yearly words" {
    assert_due "weekly on sunday at 12pm" "2026-12-06 12:00"
    assert_not_due "weekly on sunday at 12pm" "2026-12-07 12:00"
    assert_due "monthly on the 1st at 5pm" "2026-12-01 17:00"
    assert_due "yearly on march 15th at 9am" "2027-03-15 09:00"
}

@test "wording: cron extensions for last day and nth weekday" {
    assert_due "0 9 L * *" "2026-11-30 09:00"
    assert_due "0 9 * * 1#1" "2026-12-07 09:00"
    assert_not_due "0 9 * * 1#1" "2026-12-14 09:00"
    assert_due "0 17 * * 5L" "2026-12-25 17:00"
}

# reject_schedule <schedule> <expected message fragment>
reject_schedule() {
    create_with_schedule "bad-wf" "$1"
    assert_failure
    assert_output --partial "can't understand schedule"
    assert_output --partial "$2"
    assert [ ! -d "${CREATED_DIR}/bad-wf" ]
}

@test "wording: refuses to guess" {
    reject_schedule "morning" "could not understand 'morning'"
    reject_schedule "twice a day" "could not understand"
    reject_schedule "weekly at 9am" "'weekly' needs a day"
    reject_schedule "monthly at 9am" "'monthly' needs a day"
    reject_schedule "tuesday" "a day was given without a time"
    reject_schedule "every 7 minutes" "does not divide an hour evenly"
    reject_schedule "monday the 1st at 9am" "either weekdays or days of the month"
    reject_schedule "6th monday at 9am" "there is no 6th monday"
    reject_schedule "every 2 weeks on monday at 9am" "could not understand"
}

@test "wording: rejection message suggests plain wording before cron" {
    create_with_schedule "bad-wf" "sometime"
    assert_failure
    assert_output --partial "weekdays at 8:30am"
    assert_output --partial "5-field cron"
}

# ── Paused workflows ─────────────────────────────────────────────────────────

@test "run-due: a paused workflow is never due" {
    scheduled_workflow "paused-wf" "9am"
    scheduled_workflow "running-wf" "9am"
    pause_workflow "paused-wf"

    run_clawflows run-due --dry-run --now "2026-12-07 09:00"
    assert_success
    assert_output --partial "running-wf (09:00)"
    refute_output --partial "paused-wf"
}

@test "run-due: a resumed workflow is due again at its next slot" {
    scheduled_workflow "back-wf" "9am"
    run_clawflows pause back-wf
    assert_success

    run_clawflows run-due --dry-run --now "2026-12-07 09:00"
    refute_output --partial "back-wf"

    run_clawflows resume back-wf
    assert_success

    run_clawflows run-due --dry-run --now "2026-12-08 09:00"
    assert_output --partial "back-wf (09:00)"
}

@test "run-due: does not start a paused workflow" {
    mock_openclaw "success"
    scheduled_workflow "paused-wf" "9am"
    pause_workflow "paused-wf"

    run_clawflows run-due --wait --now "2026-12-07 09:00"
    assert_success
    assert_output --partial "Nothing due."
}
