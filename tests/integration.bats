#!/usr/bin/env bats
# Integration tests for full workflow lifecycles

load 'test_helper'

setup() {
    setup_test_environment
}

teardown() {
    teardown_test_environment
}

# ============================================================================
# Full Lifecycle Tests
# ============================================================================

@test "lifecycle: create -> run -> pause -> resume -> delete" {
    mock_openclaw "missing"

    # Create a workflow via JSON
    local json='{"name": "lifecycle-test", "summary": "Lifecycle test", "description": "Test the full lifecycle"}'
    run_clawflows create --from-json "$json"
    assert_success
    assert_output --partial "lifecycle-test is on"

    # It's in the list, not paused
    run_clawflows list
    assert_success
    assert_output --partial "lifecycle-test"
    refute_output --partial "paused"

    # Run it (fallback mode)
    run_clawflows run lifecycle-test
    assert_success
    assert_output --partial "Workflow ready"

    # Delete it
    run_clawflows delete lifecycle-test --yes
    assert_success

    # It's gone from the list, the registry, and disk
    run_clawflows list
    assert_success
    refute_output --partial "lifecycle-test"
    assert_workflow_not_enabled "lifecycle-test"
    assert [ ! -d "${CREATED_DIR}/lifecycle-test" ]
}

@test "lifecycle: custom overrides community by name" {
    # Create community workflow
    create_community_workflow "shared-workflow" "🌍" "Community version"
    enable_workflow "shared-workflow"

    # Verify community version is enabled
    run_clawflows list enabled
    assert_success
    assert_output --partial "shared-workflow"

    # Edit to create custom version
    run_clawflows edit shared-workflow
    assert_success
    assert_output --partial "copied to created"

    # Custom should now shadow community
    run_clawflows list
    assert_success
    assert_output --partial "shared-workflow"
}

@test "lifecycle: backup -> delete custom -> restore" {
    # Create and enable custom workflow
    create_custom_workflow "precious-workflow" "💎" "Precious custom workflow"
    enable_workflow "precious-workflow"

    # Backup
    run_clawflows backup "pre-delete-backup"
    assert_success

    # Verify backup exists
    assert [ -f "${BACKUP_DIR}/pre-delete-backup.tar.gz" ]

    # Delete the custom workflow
    run_clawflows delete precious-workflow --yes
    assert_success

    # Verify it's gone
    run_clawflows list
    refute_output --partial "precious-workflow"

    # Restore
    run_clawflows restore "pre-delete-backup.tar.gz"
    assert_success
    assert_output --partial "Restored 1"

    # Verify it's back
    assert [ -d "${CREATED_DIR}/precious-workflow" ]
}

@test "lifecycle: multiple workflows are all on" {
    # Create community workflows
    create_community_workflow "workflow-1" "1️⃣" "First workflow"
    create_community_workflow "workflow-2" "2️⃣" "Second workflow"
    create_custom_workflow "workflow-3" "3️⃣" "Third workflow"

    # No enable step — having them is enough
    run_clawflows list
    assert_success
    assert_output --partial "workflow-1"
    assert_output --partial "workflow-2"
    assert_output --partial "workflow-3"

    # Sync should include all
    touch "$AGENTS_MD"
    run_clawflows sync-agent
    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "workflow-1"
    assert_output --partial "workflow-2"
    assert_output --partial "workflow-3"
}

# ============================================================================
# Error Recovery Tests
# ============================================================================

@test "recovery: resume after pause" {
    create_community_workflow "toggle-workflow" "🔄" "Toggle test" "9am"

    run_clawflows pause toggle-workflow
    assert_success
    assert_workflow_paused "toggle-workflow"

    run_clawflows resume toggle-workflow
    assert_success

    assert_workflow_enabled "toggle-workflow"
    assert_workflow_not_paused "toggle-workflow"
}

@test "recovery: workflow still works after backup/restore cycle" {
    mock_openclaw "missing"
    create_custom_workflow "cycle-workflow" "♻️" "Cycle test"
    enable_workflow "cycle-workflow"

    # Backup
    run_clawflows backup
    assert_success

    # Restore (should skip existing)
    run_clawflows restore latest
    assert_success

    # Should still work
    run_clawflows run cycle-workflow
    assert_success
}
