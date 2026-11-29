#!/usr/bin/env bats
# Tests for the logs command

load '../test_helper'

setup() {
    setup_test_environment
}

teardown() {
    teardown_test_environment
}

# ============================================================================
# No Runs
# ============================================================================

@test "logs: no run log shows message" {
    run_clawflows logs

    assert_success
    assert_output --partial "No runs yet"
}

@test "logs: filter by nonexistent workflow shows message" {
    create_test_run "some-workflow" "2026-03-08" "07:00" "Did stuff"

    run_clawflows logs nonexistent-workflow

    assert_success
    assert_output --partial "No runs found for 'nonexistent-workflow'"
}

# ============================================================================
# Runs With Log Content
# ============================================================================

@test "logs: filter with no run log at all names the workflow" {
    run_clawflows logs some-workflow

    assert_success
    assert_output --partial "No runs found for 'some-workflow'"
}

@test "logs: shows what the run did" {
    create_community_workflow "test-wf" "🧪" "Test workflow"
    create_test_run "test-wf" "2026-03-08" "07:00" "Sent briefing: 65°F, 3 meetings"

    run_clawflows logs

    assert_success
    assert_output --partial "test-wf"
    assert_output --partial "Sent briefing: 65°F, 3 meetings"
}

@test "logs: run with no output says so" {
    create_test_run "test-wf" "2026-03-08" "07:00"

    run_clawflows logs

    assert_success
    assert_output --partial "(no output recorded)"
}

@test "logs: shows how the run was triggered" {
    create_test_run "test-wf" "2026-03-08" "07:00" "Did stuff"

    run_clawflows logs

    assert_success
    assert_output --partial "test-wf [manual]"
}

@test "logs: scheduled runs show their time slot" {
    create_test_run "test-wf" "2026-03-08" "07:01" "Did stuff" "scheduled" "07:00"

    run_clawflows logs

    assert_success
    assert_output --partial "test-wf [scheduled @ 07:00]"
}

@test "logs: skips lines that are not valid JSON" {
    create_test_run "test-wf" "2026-03-08" "07:00" "Good line"
    echo "this is not json" >> "${CLAWFLOWS_DIR}/system/runs.jsonl"

    run_clawflows logs

    assert_success
    assert_output --partial "Good line"
    refute_output --partial "this is not json"
}

@test "logs: shows at most the 20 newest runs" {
    local i
    for i in $(seq 10 34); do
        create_test_run "test-wf" "2026-03-08" "07:${i}" "run-${i}"
    done

    run_clawflows logs

    assert_success
    assert_output --partial "run-34"
    assert_output --partial "run-15"
    refute_output --partial "run-14"
}

# ============================================================================
# Filtering
# ============================================================================

@test "logs: filter by workflow name" {
    create_test_run "wf-a" "2026-03-08" "07:00" "Log A"
    create_test_run "wf-b" "2026-03-08" "08:00" "Log B"

    run_clawflows logs wf-a

    assert_success
    assert_output --partial "wf-a"
    assert_output --partial "Log A"
    refute_output --partial "wf-b"
    refute_output --partial "Log B"
}

@test "logs: filter by workflow and date" {
    create_test_run "wf-a" "2026-03-07" "07:00" "Yesterday log"
    create_test_run "wf-a" "2026-03-08" "07:00" "Today log"

    run_clawflows logs wf-a 2026-03-08

    assert_success
    assert_output --partial "Today log"
    refute_output --partial "Yesterday log"
}

# ============================================================================
# Ordering
# ============================================================================

@test "logs: newest runs appear first" {
    create_test_run "wf-a" "2026-03-07" "07:00" "Older"
    create_test_run "wf-a" "2026-03-08" "09:00" "Newer"

    run_clawflows logs

    assert_success
    # Newer date should come first in output
    local newer_pos older_pos
    newer_pos="$(echo "$output" | grep -n "Newer" | head -1 | cut -d: -f1)"
    older_pos="$(echo "$output" | grep -n "Older" | head -1 | cut -d: -f1)"
    [ "$newer_pos" -lt "$older_pos" ]
}

# ============================================================================
# Header Format
# ============================================================================

@test "logs: header contains timestamp and workflow name" {
    create_test_run "my-wf" "2026-03-08" "14:30" "Some log"

    run_clawflows logs

    assert_success
    assert_output --partial "─── 2026-03-08T14:30:00 my-wf [manual] ───"
}

# ============================================================================
# Runs are logged by the agent, not by the CLI
# ============================================================================

@test "run: does not write run files itself" {
    create_community_workflow "test-workflow" "🧪" "Test workflow"
    enable_workflow "test-workflow"
    mock_openclaw "missing"

    run_clawflows run test-workflow

    assert_success
    # The old per-run files under system/runs/ are gone; the agent appends
    # to system/runs.jsonl when it actually runs the workflow.
    assert [ ! -d "${CLAWFLOWS_DIR}/system/runs" ]
    assert [ ! -f "${CLAWFLOWS_DIR}/system/runs.jsonl" ]
}

# ============================================================================
# Hand-written log lines
# ============================================================================

@test "logs: survives oddly shaped lines in runs.jsonl" {
    mkdir -p "${CLAWFLOWS_DIR}/system"
    {
        echo '["not","an","entry"]'
        echo '"just a string"'
        echo '{"timestamp":20261128,"workflow":"odd-wf","trigger":"manual","output":{"sent":true}}'
        echo '{"timestamp":"2026-11-28T20:15:00-08:00","workflow":"good-wf","trigger":"scheduled","output":null}'
        printf '{"timestamp":"2026-11-28T20:16:00-08:00","workflow":"bytes-wf","trigger":"manual","output":"bad \xff byte"}\n'
        echo 'not json at all'
    } > "${CLAWFLOWS_DIR}/system/runs.jsonl"

    run_clawflows logs
    assert_success
    assert_output --partial "odd-wf"
    assert_output --partial '{"sent": true}'
    assert_output --partial "good-wf"
    assert_output --partial "bytes-wf"
    refute_output --partial "Traceback"

    run_clawflows logs odd-wf 2026
    assert_success
    assert_output --partial "odd-wf"
}
