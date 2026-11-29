#!/usr/bin/env bats
# Tests for _build_block() output (AGENTS.md content generation)

load '../test_helper'

setup() {
    setup_test_environment
    setup_agents_md
}

teardown() {
    teardown_test_environment
}

# The block is deliberately short: it is injected into the agent's prompt on
# every turn. Detailed guidance lives in docs/creating-workflows.md and
# system/AGENT.md, and the block points the agent at them.

GUIDE="${TESTS_DIR}/../docs/creating-workflows.md"
AGENT_GUIDE="${TESTS_DIR}/../system/AGENT.md"

# ============================================================================
# Creating Workflows
# ============================================================================

@test "build_block: points at the creating-workflows guide" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "docs/creating-workflows.md"
}

@test "build_block: directs agent to read the guide before creating" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "read this BEFORE creating a workflow"
}

@test "guide: says create auto-enables and warns against manual enable" {
    run cat "$GUIDE"
    assert_output --partial "auto-enables"
    assert_output --partial "You do NOT need to run \`clawflows enable\`"
    assert_output --partial "re-read your AGENTS.md"
}

# ============================================================================
# After Enabling Section (Service Dependency Check)
# ============================================================================

@test "build_block: includes after enabling section" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "### After Enabling or Creating a Workflow"
}

@test "build_block: instructs agent to check for skill references" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "**X skill**"
    assert_output --partial "**email skill**"
}

@test "build_block: distinguishes essential vs optional services" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "essential"
    assert_output --partial "optional"
}

# ============================================================================
# Workflow-writing guidance lives in the guide the block points at
# ============================================================================

@test "guide: advises plain language and short steps" {
    run cat "$GUIDE"
    assert_output --partial "simple and clear"
    assert_output --partial "plain language"
    assert_output --partial "Fewer steps is better"
}

@test "guide: includes generic workflow guidance section" {
    run cat "$GUIDE"
    assert_output --partial "## Keep Workflows Generic"
}

@test "guide: warns against hardcoding user details" {
    run cat "$GUIDE"
    assert_output --partial "Never hardcode personal details"
    assert_output --partial "Names, locations, timezones"
}

@test "guide: includes bad and good examples" {
    run cat "$GUIDE"
    assert_output --partial "**Bad:**"
    assert_output --partial "**Good:**"
}

@test "guide: advises runtime discovery over hardcoded values" {
    run cat "$GUIDE"
    assert_output --partial "discover them at runtime"
}

# ============================================================================
# Basic Block Structure
# ============================================================================

@test "build_block: includes clawflows markers" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "<!-- clawflows:start -->"
    assert_output --partial "<!-- clawflows:end -->"
}

@test "build_block: points at CLI help rather than listing commands" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "### References"
    assert_output --partial "clawflows --help"
    assert_output --partial "clawflows list"
}

@test "build_block: points at the agent guide for sharing and sync" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "system/AGENT.md"
    assert_output --partial "(install, sync, sharing)"
}

@test "build_block: warns against editing the registry and changing visibility" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "Never edit \`registry.json\` directly"
    assert_output --partial "Visibility defaults to public"
}

@test "build_block: stays small with no workflows enabled" {
    run_clawflows sync-agent

    assert_success
    # Every character here is paid for on every agent turn
    local size
    size="$(awk '/clawflows:start/,/clawflows:end/' "$AGENTS_MD" | wc -c | tr -d ' ')"
    [ "$size" -lt 4500 ]
}

@test "build_block: shows no workflows message when none enabled" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "No workflows enabled yet"
}

@test "build_block: lists enabled workflows" {
    create_community_workflow "test-wf" "🧪" "A test workflow"
    enable_workflow "test-wf"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "### Enabled Workflows"
    assert_output --partial "test-wf"
    assert_output --partial "A test workflow"
}
