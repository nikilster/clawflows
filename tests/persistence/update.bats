#!/usr/bin/env bats
# Tests for the update command

load '../test_helper'

setup() {
    setup_test_environment
    # Initialize as git repo for update tests
    git -C "$CLAWFLOWS_DIR" init -q 2>/dev/null || true
    git -C "$CLAWFLOWS_DIR" config user.email "test@test.com" 2>/dev/null || true
    git -C "$CLAWFLOWS_DIR" config user.name "Test" 2>/dev/null || true
}

teardown() {
    teardown_test_environment
}

# ============================================================================
# Basic Update Tests
# ============================================================================

@test "update: runs git pull" {
    mock_git "success"

    run_clawflows update

    assert_success
    assert_output --partial "Updating clawflows"
}

@test "update: calls sync-agent on success" {
    mock_git "success"
    setup_agents_md

    run_clawflows update

    assert_success
    assert_output --partial "synced AGENTS.md"
}

@test "update: replaces an old long AGENTS.md block with the short one" {
    mock_git "success"
    cat > "$AGENTS_MD" << 'OLD'
# My Agent

<!-- clawflows:start -->
## ClawFlows

### Scheduled Workflows
Old long instructions from a previous version.

### References
- old stuff
<!-- clawflows:end -->

My own notes below.
OLD

    run_clawflows update

    assert_success
    run cat "$AGENTS_MD"
    refute_output --partial "### Scheduled Workflows"
    refute_output --partial "Old long instructions"
    assert_output --partial "system/using-clawflows.md"
    # Everything outside the markers is left alone
    assert_output --partial "# My Agent"
    assert_output --partial "My own notes below."
}

@test "update: with offline/no network shows error" {
    mock_git "fail"

    run_clawflows update

    assert_failure
    assert_output --partial "Could not update"
}

@test "update: preserves custom workflows" {
    create_custom_workflow "my-custom" "🏠" "My custom workflow"
    mock_git "success"

    run_clawflows update

    assert_success
    # Custom workflow should still exist
    assert [ -d "${CREATED_DIR}/my-custom" ]
    assert [ -f "${CREATED_DIR}/my-custom/WORKFLOW.md" ]
}

# ============================================================================
# Edge Cases
# ============================================================================

@test "update: suggests manual git pull on failure" {
    mock_git "fail"

    run_clawflows update

    assert_failure
    assert_output --partial "git -C"
    assert_output --partial "pull"
}
