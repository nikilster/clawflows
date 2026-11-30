#!/usr/bin/env bats
# Tests for the list command

load '../test_helper'

setup() {
    setup_test_environment
}

teardown() {
    teardown_test_environment
}

# ============================================================================
# Basic List Tests
# ============================================================================

@test "list: shows your workflows in one list" {
    create_community_workflow "test-workflow" "🧪" "A test workflow"
    create_custom_workflow "my-workflow" "🏠" "My workflow"

    run_clawflows list

    assert_success
    assert_output --partial "Your workflows (2)"
    assert_output --partial "test-workflow"
    assert_output --partial "my-workflow"
}

@test "list: has no Enabled or Available sections" {
    create_community_workflow "test-workflow" "🧪" "A test workflow"

    run_clawflows list

    assert_success
    refute_output --partial "Enabled"
    refute_output --partial "Available"
    refute_output --partial "clawflows enable"
    refute_output --partial "clawflows disable"
}

@test "list: a workflow on disk shows up without any enable step" {
    create_custom_workflow "dropped-in" "📥" "Dropped into created/"

    run_clawflows list

    assert_success
    assert_output --partial "dropped-in"
    refute_output --partial "paused"
    assert_workflow_enabled "dropped-in"
}

@test "list: with no workflows shows 'No workflows yet'" {
    run_clawflows list

    assert_success
    assert_output --partial "No workflows yet"
}

@test "list: old filter arguments are ignored" {
    create_custom_workflow "my-workflow" "🏠" "My workflow"

    run_clawflows list enabled
    assert_success
    assert_output --partial "my-workflow"

    run_clawflows list available
    assert_success
    assert_output --partial "my-workflow"
}

@test "list: shows emoji and name" {
    create_community_workflow "test-workflow" "🧪" "A test workflow description"

    run_clawflows list

    assert_success
    assert_output --partial "🧪"
    assert_output --partial "test-workflow"
}

@test "list: skips .gitkeep files" {
    create_community_workflow "real-workflow" "🧪" "Real workflow"
    touch "${CREATED_DIR}/.gitkeep"

    run_clawflows list

    assert_success
    assert_output --partial "real-workflow"
    refute_output --partial ".gitkeep"
}

@test "list: custom workflows override community by name" {
    create_community_workflow "shared-name" "🌍" "Installed version"
    create_custom_workflow "shared-name" "🏠" "Custom version"

    run_clawflows list

    assert_success
    # Should show custom source, not @testuser (community)
    assert_output --partial "shared-name"
    assert_output --partial "created"
    refute_output --partial "@testuser"
    assert_output --partial "Your workflows (1)"
}

# ============================================================================
# Paused Marker
# ============================================================================

@test "list: marks paused workflows" {
    create_custom_workflow "running-one" "🏃" "Still running" "7am"
    create_custom_workflow "paused-one" "😴" "Taking a break" "8am"
    enable_workflow "running-one"
    enable_workflow "paused-one"
    pause_workflow "paused-one"

    run_clawflows list

    assert_success
    assert_output --partial "Your workflows (2, 1 paused)"
    assert_line --regexp "paused-one.*⏸ paused"
    refute_line --regexp "running-one.*paused"
}

@test "list: marks paused community workflows" {
    create_community_workflow "their-workflow" "🌍" "Installed workflow" "9am" "" "someuser"
    enable_workflow "their-workflow"
    pause_workflow "their-workflow"

    run_clawflows list

    assert_success
    assert_line --regexp "their-workflow.*⏸ paused"
}

@test "list: footer points at pause, resume, delete" {
    create_custom_workflow "my-workflow" "🏠" "My workflow"

    run_clawflows list

    assert_success
    assert_output --partial "clawflows pause <name>"
    assert_output --partial "clawflows resume <name>"
    assert_output --partial "clawflows delete <name>"
}

# ============================================================================
# Source Labels
# ============================================================================

@test "list: custom workflows show 'created' source" {
    create_custom_workflow "my-workflow" "🏠" "My custom workflow"

    run_clawflows list

    assert_success
    assert_output --partial "my-workflow"
    assert_output --partial "created"
}

@test "list: community workflows show @username source" {
    create_community_workflow "their-workflow" "🌍" "Installed workflow" "" "" "someuser"

    run_clawflows list

    assert_success
    assert_output --partial "their-workflow"
    assert_output --partial "@someuser"
}
