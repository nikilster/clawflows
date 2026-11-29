#!/usr/bin/env bats
# Tests for the sync-agent command

load '../test_helper'

setup() {
    setup_test_environment
}

teardown() {
    teardown_test_environment
}

# ============================================================================
# Basic Sync Tests
# ============================================================================

@test "sync-agent: creates block in AGENTS.md" {
    create_community_workflow "test-workflow" "🧪" "Test workflow"
    enable_workflow "test-workflow"
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    assert_output --partial "synced AGENTS.md"
    run cat "$AGENTS_MD"
    assert_output --partial "<!-- clawflows:start -->"
    assert_output --partial "<!-- clawflows:end -->"
}

@test "sync-agent: replaces existing block" {
    create_community_workflow "test-workflow" "🧪" "Test workflow"
    enable_workflow "test-workflow"
    setup_agents_md

    # First sync
    run_clawflows sync-agent
    assert_success

    # Create another workflow and enable
    create_community_workflow "second-workflow" "✌️" "Second workflow"
    enable_workflow "second-workflow"

    # Second sync should replace, not duplicate
    run_clawflows sync-agent
    assert_success

    # Should only have one pair of markers
    run grep -c "clawflows:start" "$AGENTS_MD"
    assert_output "1"
}

@test "sync-agent: with no AGENTS.md skips gracefully" {
    rm -f "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    assert_output --partial "skipping sync"
}

@test "sync-agent: includes all enabled workflows" {
    create_community_workflow "workflow-a" "🅰️" "Workflow A"
    create_community_workflow "workflow-b" "🅱️" "Workflow B"
    enable_workflow "workflow-a"
    enable_workflow "workflow-b"
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "workflow-a"
    assert_output --partial "workflow-b"
}

@test "sync-agent: shows schedule info" {
    create_community_workflow "scheduled-wf" "⏰" "Scheduled workflow" "9am"
    enable_workflow "scheduled-wf"
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "9am"
}

@test "sync-agent: shows when each enabled workflow runs" {
    create_custom_workflow "morning-wf" "🌅" "Morning workflow" "9am, 5pm"
    create_custom_workflow "manual-wf" "🖐" "Manual workflow"
    enable_workflow "morning-wf"
    enable_workflow "manual-wf"
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "- **morning-wf** (9am, 5pm): Morning workflow"
    assert_output --partial "- **manual-wf** (on-demand): Manual workflow"
}

@test "sync-agent: tells the agent to answer schedule questions from the list, not from files" {
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "run \`clawflows list\` for the current state"
    assert_output --partial "Do not open or search files in the ClawFlows folder"
}

@test "sync-agent: tells the agent schedules are plain words and run on their own" {
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "### Scheduled Workflows"
    assert_output --partial "clawflows run-due"
    # Plain wording first, cron only as a fallback
    assert_output --partial "in plain words with exact times"
    assert_output --partial "weekdays at 8:30am"
    assert_output --partial "first monday of the month at 10am"
    assert_output --partial "Only if the schedule can't be said that way, use 5-field cron"
}

@test "sync-agent: with broken registry entries skips them" {
    create_community_workflow "valid-workflow" "✅" "Valid workflow"
    enable_workflow "valid-workflow"
    # Add a broken entry
    python3 -c "
import json
data = json.load(open('${REGISTRY_FILE}'))
data.append({'name': 'broken-workflow', 'schedule': '', 'path': 'community/999/broken-workflow', 'source': 'community', 'created_at': '2026-01-01T00:00:00Z'})
json.dump(data, open('${REGISTRY_FILE}', 'w'), indent=2)
"
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "valid-workflow"
    refute_output --partial "broken-workflow"
}

@test "sync-agent: no workflows enabled shows message" {
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "No workflows enabled"
}

# ============================================================================
# Content Tests
# ============================================================================

@test "sync-agent: points the agent at the CLI help instead of listing every command" {
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "### References"
    assert_output --partial "clawflows --help"
    assert_output --partial "clawflows list"
}

@test "sync-agent: includes workflow file paths" {
    create_community_workflow "test-workflow" "🧪" "Test workflow"
    enable_workflow "test-workflow"
    touch "$AGENTS_MD"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "WORKFLOW.md"
}
