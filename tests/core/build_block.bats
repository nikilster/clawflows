#!/usr/bin/env bats
# Tests for _build_block() output (the AGENTS.md block) and the on-demand
# guide it points to (system/using-clawflows.md)

load '../test_helper'

GUIDE="${TESTS_DIR}/../system/using-clawflows.md"

setup() {
    setup_test_environment
    setup_agents_md
}

teardown() {
    teardown_test_environment
}

# Prints only the ClawFlows block from AGENTS.md
block() {
    sed -n '/<!-- clawflows:start -->/,/<!-- clawflows:end -->/p' "$AGENTS_MD"
}

# ============================================================================
# The block: only what the agent needs on every turn
# ============================================================================

@test "build_block: includes clawflows markers" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "<!-- clawflows:start -->"
    assert_output --partial "<!-- clawflows:end -->"
}

@test "build_block: tells the agent how to run a matching workflow" {
    run_clawflows sync-agent

    assert_success
    run block
    assert_output --partial 'clawflows run <name> --input "<their message>"'
}

@test "build_block: tells the agent to ask its human about making a clawflow" {
    run_clawflows sync-agent

    assert_success
    run block
    assert_output --partial "ask your human if they'd like a clawflow for it"
}

@test "build_block: points to the guide by full path" {
    run_clawflows sync-agent

    assert_success
    run block
    assert_output --partial "${CLAWFLOWS_DIR}/system/using-clawflows.md"
    assert_output --partial "create, edit, enable, disable, schedule, troubleshoot"
}

@test "build_block: leaves the how-to out of AGENTS.md" {
    run_clawflows sync-agent

    assert_success
    run block
    refute_output --partial "### Scheduled Workflows"
    refute_output --partial "### After Enabling or Creating a Workflow"
    refute_output --partial "### References"
    refute_output --partial "5-field cron"
    refute_output --partial "**email skill**"
}

@test "build_block: fixed text stays small" {
    run_clawflows sync-agent
    assert_success

    # Measure the block without the install path, which varies by machine
    local size
    size="$(block | sed "s|${CLAWFLOWS_DIR}||g" | wc -c | tr -d ' ')"
    [ "$size" -lt 600 ] || fail "AGENTS.md block is $size bytes with no workflows enabled (limit 600). Put new guidance in system/using-clawflows.md instead."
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
    assert_output --partial "- **test-wf**: A test workflow"
}

@test "build_block: each enabled workflow adds exactly one line" {
    run_clawflows sync-agent
    local before
    before="$(block | wc -l | tr -d ' ')"

    create_community_workflow "test-wf" "🧪" "A test workflow"
    enable_workflow "test-wf"
    create_community_workflow "other-wf" "🧪" "Another workflow"
    enable_workflow "other-wf"
    run_clawflows sync-agent
    local after
    after="$(block | wc -l | tr -d ' ')"

    # "No workflows enabled" line becomes a heading, plus one line per workflow
    [ "$after" -eq $((before + 2)) ]
}

# ============================================================================
# The guide: everything the agent needs when managing workflows
# ============================================================================

@test "guide: exists where the block points" {
    [ -f "$GUIDE" ]
}

@test "guide: explains running a workflow and what to do when nothing matches" {
    run cat "$GUIDE"
    assert_output --partial "## Running a Workflow"
    assert_output --partial 'clawflows run <name> --input "<the user'"'"'s message>"'
    assert_output --partial "ask your human whether they'd like a clawflow for it"
    assert_output --partial "clawflows list available"
}

@test "guide: explains that scheduled workflows run on their own" {
    run cat "$GUIDE"
    assert_output --partial "## Scheduled Workflows"
    assert_output --partial "clawflows run-due"
    assert_output --partial "You never need to check schedules or start scheduled runs yourself"
}

@test "guide: schedules are plain words first, cron only as a fallback" {
    run cat "$GUIDE"
    assert_output --partial "in plain words with exact times"
    assert_output --partial "weekdays at 8:30am"
    assert_output --partial "first monday of the month at 10am"
    assert_output --partial "Only if the schedule can't be said that way, use 5-field cron"
}

@test "guide: includes the service check after enabling or creating" {
    run cat "$GUIDE"
    assert_output --partial "## After Enabling or Creating a Workflow"
    assert_output --partial "**X skill**"
    assert_output --partial "**email skill**"
    assert_output --partial "essential"
    assert_output --partial "optional"
}

@test "guide: points to the creation guide and the CLI help" {
    run cat "$GUIDE"
    assert_output --partial "docs/creating-workflows.md"
    assert_output --partial "read this BEFORE creating a workflow"
    assert_output --partial "clawflows --help"
}

@test "guide: keeps the registry and visibility rules" {
    run cat "$GUIDE"
    assert_output --partial "Never edit \`registry.json\` directly"
    assert_output --partial "Visibility defaults to public"
}

@test "guide: every file it references exists" {
    local root="${TESTS_DIR}/.."
    [ -f "$root/system/AGENT.md" ]
    [ -f "$root/docs/creating-workflows.md" ]
}
