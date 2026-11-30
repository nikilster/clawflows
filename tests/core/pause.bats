#!/usr/bin/env bats
# Tests for pause / resume, and the removal of enable / disable

load '../test_helper'

setup() {
    setup_test_environment
}

teardown() {
    teardown_test_environment
}

# ============================================================================
# Pause
# ============================================================================

@test "pause: sets paused on the registry entry" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"

    run_clawflows pause morning-brief

    assert_success
    assert_output --partial "paused: morning-brief"
    assert_workflow_enabled "morning-brief"
    assert_workflow_paused "morning-brief"
}

@test "pause: works on a community workflow" {
    create_community_workflow "their-brief" "🌍" "Their briefing" "7am"

    run_clawflows pause their-brief

    assert_success
    assert_workflow_paused "their-brief"
}

@test "pause: keeps files, schedule and run count" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    run_clawflows count-run morning-brief
    run_clawflows count-run morning-brief

    run_clawflows pause morning-brief

    assert_success
    assert [ -f "${CREATED_DIR}/morning-brief/WORKFLOW.md" ]
    run python3 -c "
import json
e = [x for x in json.load(open('${CLAWFLOWS_JSON}')) if x['name'] == 'morning-brief'][0]
print(e['schedule'], e['run_count'])
"
    assert_output "7am 2"
}

@test "pause: already paused is a no-op" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows pause morning-brief

    assert_success
    assert_output --partial "already paused: morning-brief"
    assert_workflow_paused "morning-brief"
}

@test "pause: on-demand workflow has nothing to pause" {
    create_custom_workflow "check-email" "📧" "Check email"
    enable_workflow "check-email"

    run_clawflows pause check-email

    assert_success
    assert_output --partial "nothing to pause"
    assert_workflow_not_paused "check-email"
}

@test "pause: unknown workflow fails" {
    run_clawflows pause does-not-exist

    assert_failure
    assert_output --partial "not found"
}

@test "pause: requires a name" {
    run_clawflows pause

    assert_failure
    assert_output --partial "usage: clawflows pause <name>"
}

# ============================================================================
# Resume
# ============================================================================

@test "resume: clears paused" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows resume morning-brief

    assert_success
    assert_output --partial "resumed: morning-brief"
    assert_output --partial "Schedule: 7am"
    assert_output --partial "Next run: "
    assert_workflow_enabled "morning-brief"
    assert_workflow_not_paused "morning-brief"
}

@test "resume: not paused is a no-op" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"

    run_clawflows resume morning-brief

    assert_success
    assert_output --partial "not paused: morning-brief"
}

@test "resume: sets up the scheduler cron if it is missing" {
    mock_openclaw "success"
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows resume morning-brief

    assert_success
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "cron add"
    assert_output --partial "clawflows-scheduler"
}

@test "resume: unknown workflow fails" {
    run_clawflows resume does-not-exist

    assert_failure
    assert_output --partial "not found"
}

# ============================================================================
# Paused workflows and running
# ============================================================================

@test "run: a paused workflow still runs manually and stays paused" {
    mock_openclaw "success"
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows run morning-brief

    assert_success
    refute_output --partial "skipped"
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "agent"
    assert_workflow_paused "morning-brief"
}

@test "run --scheduled: a paused workflow is skipped" {
    mock_openclaw "success"
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows run morning-brief --scheduled --scheduled-time "07:00"

    assert_success
    assert_output --partial "skipped: morning-brief is paused"
    if [ -f "${TEST_TMPDIR}/openclaw.log" ]; then
        run cat "${TEST_TMPDIR}/openclaw.log"
        refute_output --partial "gateway call"
    fi
}

@test "run --scheduled: a workflow that is not paused runs" {
    mock_openclaw "success"
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"

    run_clawflows run morning-brief --scheduled --scheduled-time "07:00"

    assert_success
    refute_output --partial "skipped"
    run cat "${TEST_TMPDIR}/openclaw.log"
    assert_output --partial "gateway call"
}

# ============================================================================
# What the agent is told
# ============================================================================

@test "pause: AGENTS.md marks the workflow as paused but keeps it listed" {
    setup_agents_md
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"

    run_clawflows pause morning-brief
    assert_success

    run cat "$AGENTS_MD"
    assert_output --partial "**morning-brief** (paused"
    assert_output --partial "still run it when asked"
}

@test "resume: AGENTS.md drops the paused marker" {
    setup_agents_md
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows resume morning-brief
    assert_success

    run cat "$AGENTS_MD"
    assert_output --partial "- **morning-brief** (7am): Morning briefing"
    refute_output --partial "**morning-brief** (paused"
}

@test "build_block: points at pause, resume and delete" {
    setup_agents_md
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows sync-agent
    assert_success

    run cat "$AGENTS_MD"
    assert_output --partial "pause, resume, delete"
    assert_output --partial "paused\` = scheduled runs are off"
    refute_output --partial "clawflows enable"
    refute_output --partial "clawflows disable"
}

@test "list: a paused workflow still shows its schedule" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows list

    assert_success
    assert_line --regexp "morning-brief.*⏸ paused \\(7am\\)"
}

# ============================================================================
# Paused state survives other commands
# ============================================================================

@test "edit: a paused community workflow stays paused after copying to created/" {
    create_community_workflow "their-brief" "🌍" "Their briefing" "7am"
    enable_workflow "their-brief"
    pause_workflow "their-brief"

    run_clawflows edit their-brief

    assert_success
    assert_workflow_paused "their-brief"
}

# ============================================================================
# enable / disable are gone
# ============================================================================

@test "enable: removed, points at resume" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"

    run_clawflows enable morning-brief

    assert_failure
    assert_output --partial "'enable' was removed"
    assert_output --partial "clawflows resume"
}

@test "disable: removed, points at pause and delete, changes nothing" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"

    run_clawflows disable morning-brief

    assert_failure
    assert_output --partial "'disable' was removed"
    assert_output --partial "clawflows pause"
    assert_output --partial "clawflows delete"
    assert_workflow_enabled "morning-brief"
    assert_workflow_not_paused "morning-brief"
}

@test "help: lists pause and resume, not enable and disable" {
    run_clawflows help

    assert_success
    assert_output --partial "pause"
    assert_output --partial "resume"
    refute_output --partial "enable <name>"
    refute_output --partial "disable <name>"
}

# ============================================================================
# One-time migration from the enable/disable model
# ============================================================================

@test "migration: workflows that were not enabled come across as paused" {
    rm -f "${CLAWFLOWS_DIR}/clawflows/.pause-migrated"
    create_custom_workflow "was-enabled" "✅" "Was enabled" "7am"
    create_custom_workflow "was-available" "💤" "Was only available" "8am"
    create_community_workflow "was-available-too" "💤" "Installed, not enabled"
    enable_workflow "was-enabled"

    run_clawflows list

    assert_success
    assert_workflow_not_paused "was-enabled"
    assert_workflow_paused "was-available"
    assert_workflow_paused "was-available-too"
    assert [ -f "${CLAWFLOWS_DIR}/clawflows/.pause-migrated" ]
}

@test "migration: does not set up the scheduler for migrated-paused workflows" {
    rm -f "${CLAWFLOWS_DIR}/clawflows/.pause-migrated"
    mock_openclaw "success"
    create_custom_workflow "was-available" "💤" "Was only available" "8am"

    run_clawflows list

    assert_success
    if [ -f "${TEST_TMPDIR}/openclaw.log" ]; then
        run cat "${TEST_TMPDIR}/openclaw.log"
        refute_output --partial "cron add"
    fi
}

@test "migration: runs once — later workflows on disk are on, not paused" {
    rm -f "${CLAWFLOWS_DIR}/clawflows/.pause-migrated"
    run_clawflows list
    assert_success

    create_custom_workflow "added-later" "🆕" "Added after the upgrade" "9am"
    run_clawflows list

    assert_success
    assert_workflow_enabled "added-later"
    assert_workflow_not_paused "added-later"
}

@test "migration: enable/disable error does not consume the migration" {
    rm -f "${CLAWFLOWS_DIR}/clawflows/.pause-migrated"
    create_custom_workflow "was-available" "💤" "Was only available" "8am"

    run_clawflows enable was-available
    assert_failure

    assert [ ! -f "${CLAWFLOWS_DIR}/clawflows/.pause-migrated" ]
}
