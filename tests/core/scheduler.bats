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

# Add an enabled workflow with the given schedule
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

# ── Validation at create / enable ─────────────────────────────────────────────

@test "enable: rejects a schedule the scheduler cannot read" {
    create_community_workflow "vague-wf" "🌫" "Vague" "whenever feels right"

    run_clawflows enable vague-wf
    assert_failure
    assert_output --partial "can't understand schedule"
    assert_output --partial "cron"
    assert_workflow_not_enabled "vague-wf"
}

@test "enable: accepts cron and shows the next run" {
    create_community_workflow "cron-wf" "⏰" "Cron" "0 9 * * 1-5"

    run_clawflows enable cron-wf
    assert_success
    assert_output --partial "Schedule: 0 9 * * 1-5"
    assert_output --partial "Next run: "
}

@test "enable: rejects out-of-range cron" {
    create_community_workflow "bad-cron" "⏰" "Bad" "61 9 * * *"

    run_clawflows enable bad-cron
    assert_failure
    assert_output --partial "can't understand schedule"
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
