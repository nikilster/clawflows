#!/usr/bin/env bats
# Tests for the delete command (works for created and installed workflows)

load '../test_helper'

setup() {
    setup_test_environment
    # Never talk to the real server from tests
    export HOME="${TEST_TMPDIR}/home"
    mkdir -p "$HOME"
}

teardown() {
    teardown_test_environment
}

@test "delete: removes a created workflow from disk and registry" {
    create_custom_workflow "my-workflow" "🏠" "My workflow"
    enable_workflow "my-workflow"

    run_clawflows delete my-workflow --yes

    assert_success
    assert_output --partial "Deleted 'my-workflow'"
    assert [ ! -d "${CREATED_DIR}/my-workflow" ]
    assert_workflow_not_enabled "my-workflow"
}

@test "delete: removes an installed (community) workflow" {
    create_community_workflow "their-workflow" "🌍" "Installed workflow" "" "" "someuser"
    enable_workflow "their-workflow"

    run_clawflows delete their-workflow --yes

    assert_success
    assert_output --partial "Deleted 'their-workflow'"
    assert [ ! -d "${COMMUNITY_DIR}/someuser/their-workflow" ]
    assert_workflow_not_enabled "their-workflow"
}

@test "delete: installed workflow stays gone on the next command" {
    create_community_workflow "their-workflow" "🌍" "Installed workflow" "" "" "someuser"

    run_clawflows delete their-workflow --yes
    assert_success

    run_clawflows list
    assert_success
    refute_output --partial "their-workflow"
    assert_workflow_not_enabled "their-workflow"
}

@test "delete: removes a paused workflow" {
    create_custom_workflow "morning-brief" "☀️" "Morning briefing" "7am"
    enable_workflow "morning-brief"
    pause_workflow "morning-brief"

    run_clawflows delete morning-brief --yes

    assert_success
    assert_workflow_not_enabled "morning-brief"
}

@test "delete: only touches the named workflow" {
    create_community_workflow "keep-me" "🌍" "Keep" "" "" "someuser"
    create_community_workflow "remove-me" "🗑️" "Remove" "" "" "someuser"

    run_clawflows delete remove-me --yes

    assert_success
    assert [ -d "${COMMUNITY_DIR}/someuser/keep-me" ]
    assert_workflow_enabled "keep-me"
}

@test "delete: asks for confirmation and cancels on no" {
    create_community_workflow "their-workflow" "🌍" "Installed workflow" "" "" "someuser"

    run_clawflows delete their-workflow <<< "n"

    assert_success
    assert_output --partial "Cancelled"
    assert [ -d "${COMMUNITY_DIR}/someuser/their-workflow" ]
    assert_workflow_enabled "their-workflow"
}

@test "delete: edited copy first, installed original stays until deleted too" {
    create_community_workflow "shared-name" "🌍" "Installed version" "" "" "someuser"
    create_custom_workflow "shared-name" "🏠" "My edited version"

    run_clawflows delete shared-name --yes

    assert_success
    assert_output --partial "installed original is still here"
    assert [ ! -d "${CREATED_DIR}/shared-name" ]
    assert [ -d "${COMMUNITY_DIR}/someuser/shared-name" ]
    assert_workflow_enabled "shared-name"

    run_clawflows delete shared-name --yes

    assert_success
    assert [ ! -d "${COMMUNITY_DIR}/someuser/shared-name" ]
    assert_workflow_not_enabled "shared-name"
}

@test "delete: updates AGENTS.md" {
    setup_agents_md
    create_community_workflow "their-workflow" "🌍" "Installed workflow" "" "" "someuser"
    run_clawflows sync-agent
    run cat "$AGENTS_MD"
    assert_output --partial "their-workflow"

    run_clawflows delete their-workflow --yes
    assert_success

    run cat "$AGENTS_MD"
    refute_output --partial "their-workflow"
}

@test "delete: unknown workflow fails" {
    run_clawflows delete does-not-exist --yes

    assert_failure
    assert_output --partial "not found"
}

@test "delete: rejects path traversal" {
    run_clawflows delete "../../etc" --yes

    assert_failure
    assert_output --partial "invalid workflow name"
}
