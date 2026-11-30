#!/usr/bin/env bats
# Tests for _build_block() output (the AGENTS.md block) and the on-demand
# guide it points to (system/using-clawflows.md)

load '../test_helper'

GUIDE="${TESTS_DIR}/../system/using-clawflows.md"
CREATE_GUIDE="${TESTS_DIR}/../docs/creating-workflows.md"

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
    assert_output --partial "create, edit, pause, resume, delete, schedule, troubleshoot"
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

@test "build_block: shows no workflows message when there are none" {
    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "No workflows yet"
}

@test "build_block: lists your workflows" {
    create_community_workflow "test-wf" "🧪" "A test workflow"
    enable_workflow "test-wf"

    run_clawflows sync-agent

    assert_success
    run cat "$AGENTS_MD"
    assert_output --partial "### Your Workflows"
    assert_output --partial "- **test-wf** (on-demand): A test workflow"
}

@test "build_block: each workflow adds exactly one line" {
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

    # "No workflows enabled" line becomes a heading and a one-line note,
    # plus one line per workflow
    [ "$after" -eq $((before + 3)) ]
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
    assert_output --partial "clawflows explore <topic>"
    refute_output --partial "clawflows list available"
    refute_output --partial "clawflows enable"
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

@test "guide: includes the service check after creating or installing" {
    run cat "$GUIDE"
    assert_output --partial "## After Creating or Installing a Workflow"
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

@test "guide: says to answer schedule questions from the list, not from files" {
    run cat "$GUIDE"
    assert_output --partial "run \`clawflows list\` for the current state"
    assert_output --partial "Do not open or search files in the ClawFlows folder"
}

@test "guide: says how to repair a scheduler pointing at the wrong CLI" {
    run cat "$GUIDE"
    assert_output --partial "clawflows setup-scheduler"
}

@test "guide: every file it references exists" {
    local root="${TESTS_DIR}/.."
    [ -f "$root/system/AGENT.md" ]
    [ -f "$root/docs/creating-workflows.md" ]
}

# ============================================================================
# Workflow-writing guidance lives in docs/creating-workflows.md
# ============================================================================

@test "creating guide: says a created workflow is on with no enable step" {
    run cat "$CREATE_GUIDE"
    assert_output --partial "turns it on"
    assert_output --partial "There is no separate enable step"
    refute_output --partial "clawflows enable"
    assert_output --partial "re-read your AGENTS.md"
}

@test "creating guide: advises plain language and short steps" {
    run cat "$CREATE_GUIDE"
    assert_output --partial "simple and clear"
    assert_output --partial "plain language"
    assert_output --partial "Fewer steps is better"
}

@test "creating guide: includes generic workflow guidance section" {
    run cat "$CREATE_GUIDE"
    assert_output --partial "## Keep Workflows Generic"
}

@test "creating guide: warns against hardcoding user details" {
    run cat "$CREATE_GUIDE"
    assert_output --partial "Never hardcode personal details"
    assert_output --partial "Names, locations, timezones"
}

@test "creating guide: includes bad and good examples" {
    run cat "$CREATE_GUIDE"
    assert_output --partial "**Bad:**"
    assert_output --partial "**Good:**"
}

@test "creating guide: advises runtime discovery over hardcoded values" {
    run cat "$CREATE_GUIDE"
    assert_output --partial "discover them at runtime"
}

@test "guide: explains pause, resume and delete" {
    run cat "$GUIDE"
    assert_output --partial "## Pausing, Resuming, Deleting"
    assert_output --partial "clawflows pause <name>"
    assert_output --partial "clawflows resume <name>"
    assert_output --partial "clawflows delete <name> --yes"
    assert_output --partial "there is no enable or disable step"
}
