#!/usr/bin/env bats
# Tests for _find_openclaw and scheduler cron auto-setup

load '../test_helper'

setup() {
    setup_test_environment
    mock_openclaw "missing"  # Default: openclaw not available
}

teardown() {
    teardown_test_environment
}

# ============================================================================
# _find_openclaw Tests
# ============================================================================

@test "find_openclaw: returns empty when openclaw is missing" {
    mock_openclaw "missing"

    run_clawflows run test-nonexistent 2>&1 || true

    # The mock sets OPENCLAW_CMD="" so _find_openclaw returns nothing
    # This means run falls back to showing instructions
    create_community_workflow "test-workflow" "🧪" "Test"
    enable_workflow "test-workflow"

    run_clawflows run test-workflow

    assert_success
    assert_output --partial "Workflow ready: test-workflow"
}

@test "find_openclaw: finds openclaw when OPENCLAW_CMD is set" {
    mock_openclaw "success"
    create_community_workflow "test-workflow" "🧪" "Test"
    enable_workflow "test-workflow"

    run_clawflows run test-workflow

    assert_success
    assert_output --partial "Running test-workflow"
    assert_output --partial "Mock openclaw"
}

# ============================================================================
# Enable + Scheduler Cron Auto-Setup Tests
# ============================================================================

@test "scheduler: sets up scheduler cron when a scheduled workflow is added" {
    mock_openclaw "success"
    create_community_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows sync-agent

    assert_success

    # Verify cron add was called
    assert [ -f "${TEST_TMPDIR}/openclaw.log" ]
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron add"
    assert_output --partial "clawflows-scheduler"
    # The scheduler is a command automation (no model call), not an agent turn
    assert_output --partial "--command"
    assert_output --partial "run-due"
    refute_output --partial "--message"
}

@test "scheduler: does not set up scheduler for on-demand workflow" {
    mock_openclaw "success"
    create_community_workflow "test-workflow" "🧪" "Test workflow"
    # No schedule field

    run_clawflows sync-agent

    assert_success
    refute_output --partial "scheduler started"

    # cron add should not have been called
    if [ -f "${TEST_TMPDIR}/openclaw.log" ]; then
        run cat "${TEST_TMPDIR}/openclaw.log"
        refute_output --partial "cron add"
    fi
}

@test "scheduler: skips scheduler setup when cron already exists" {
    mock_openclaw "cron-exists"
    create_community_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows sync-agent

    assert_success
    refute_output --partial "scheduler started"

    # cron list was called but cron add should not have been
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron list"
    refute_output --partial "cron add"
}

@test "scheduler: skips scheduler when openclaw is missing" {
    mock_openclaw "missing"
    create_community_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows sync-agent

    assert_success
    refute_output --partial "scheduler started"

    # No log file since openclaw was never called
    assert [ ! -f "${TEST_TMPDIR}/openclaw.log" ]
}

@test "scheduler: scheduler setup is idempotent across multiple scheduled workflows" {
    mock_openclaw "success"
    create_community_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    create_community_workflow "evening-check" "🌙" "Evening check" "5pm"

    run_clawflows sync-agent
    assert_success

    # Second command — mock still returns no cron (fresh mock), so it will set up again
    # In real usage, cron list would return the existing job after first add
    mock_openclaw "cron-exists"
    run_clawflows sync-agent
    assert_success
    refute_output --partial "scheduler started"
}

# ============================================================================
# Uninstall + Scheduler Cron Removal Tests
# ============================================================================

@test "uninstall: removes scheduler cron by job id" {
    mock_openclaw "cron-json"
    setup_agents_md

    run_clawflows uninstall <<< "y"

    assert_success
    assert_output --partial "Removed scheduler cron"

    # OpenClaw's `cron remove` takes a job id, not --name
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron list --all --json"
    assert_output --partial "cron remove job-sched-1"
    refute_output --partial "--name"
    refute_output --partial "cron remove job-other"
}

@test "uninstall: reports when no scheduler cron exists" {
    mock_openclaw "cron-json-empty"
    setup_agents_md

    run_clawflows uninstall <<< "y"

    assert_success
    assert_output --partial "No scheduler cron found"
    refute_output --partial "Removed scheduler cron"

    run cat "${TEST_TMPDIR}/openclaw.log"
    refute_output --partial "cron remove"
}

@test "uninstall: does not claim success when cron removal fails" {
    mock_openclaw "cron-json-remove-fails"
    setup_agents_md

    run_clawflows uninstall <<< "y"

    assert_success
    refute_output --partial "Removed scheduler cron"
    assert_output --partial "Could not remove the scheduler cron"
    assert_output --partial "openclaw cron remove <id>"
}

@test "uninstall: does not claim no scheduler when the job list cannot be read" {
    # e.g. Gateway not running: every openclaw call fails
    mock_openclaw "fail"
    setup_agents_md

    run_clawflows uninstall <<< "y"

    assert_success
    assert_output --partial "Could not check for the scheduler cron"
    refute_output --partial "No scheduler cron found"
    refute_output --partial "Removed scheduler cron"
}

@test "scheduler: finds the scheduler in a very large job list" {
    mock_openclaw "cron-json-large"
    create_community_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows sync-agent

    assert_success
    run cat "${TEST_TMPDIR}/openclaw.log"
    refute_output --partial "cron add"
}

@test "uninstall: removes the scheduler from a very large job list" {
    mock_openclaw "cron-json-large"
    setup_agents_md

    run_clawflows uninstall <<< "y"

    assert_success
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron remove job-sched-1"
}

@test "scheduler: does not duplicate a disabled scheduler cron" {
    # Disabled jobs are hidden from plain `cron list`; --all must be used
    mock_openclaw "cron-json"
    create_community_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows sync-agent

    assert_success
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron list --all --json"
    refute_output --partial "cron add"
}

@test "scheduler: upgrades an old agent-turn scheduler to the command scheduler" {
    mock_openclaw "cron-json-legacy"
    create_community_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows sync-agent

    assert_success
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "--command"
    assert_output --partial "cron remove job-legacy-1"
}

@test "uninstall: skips cron removal when openclaw is missing" {
    mock_openclaw "missing"
    setup_agents_md

    run_clawflows uninstall <<< "y"

    assert_success
    refute_output --partial "Removed scheduler cron"
}
