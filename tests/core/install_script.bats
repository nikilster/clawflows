#!/usr/bin/env bats
# Tests for install.sh script structure and safety

load '../test_helper'

INSTALL_SCRIPT="${TESTS_DIR}/../system/install.sh"

setup() {
    setup_test_environment
}

teardown() {
    teardown_test_environment
}

# ── Script structure ──────────────────────────────────────────────────────────

@test "install.sh wraps in main() for curl-pipe safety" {
    # The script must wrap everything in main() so that `curl | bash` downloads
    # the entire script before execution begins. Without this, stdin-consuming
    # commands (like git) can eat part of the piped script.
    grep -q '^main()' "$INSTALL_SCRIPT" || grep -q '^main ()' "$INSTALL_SCRIPT"
    grep -q '^main "\$@"' "$INSTALL_SCRIPT"
}

@test "install.sh passes syntax check" {
    run bash -n "$INSTALL_SCRIPT"
    assert_success
}

# ── Stdin safety ──────────────────────────────────────────────────────────────

@test "git clone redirects stdin to /dev/null" {
    # When piped via curl | bash, git can consume stdin (the rest of the script)
    run grep 'git clone' "$INSTALL_SCRIPT"
    assert_success
    assert_output --partial '</dev/null'
}

@test "git pull redirects stdin to /dev/null" {
    run grep 'git.*pull' "$INSTALL_SCRIPT"
    assert_success
    assert_output --partial '</dev/null'
}

@test "openclaw cron commands redirect stdin to /dev/null" {
    # Both cron list and cron add should protect stdin
    run grep -c '</dev/null' "$INSTALL_SCRIPT"
    assert_success
    # At least 4: git clone, git pull, openclaw cron list, openclaw cron add
    local count="${output}"
    [ "$count" -ge 4 ]
}

# ── OpenClaw compatibility ────────────────────────────────────────────────────

@test "install.sh syncs AGENTS.md with sync-agent, not web sync" {
    # `clawflows sync` is the ClawFlows.ai web sync and fails when logged out,
    # which used to abort the installer under set -e.
    run grep -E '"\$BIN_TARGET" sync( |$)' "$INSTALL_SCRIPT"
    assert_failure
    run grep '"$BIN_TARGET" sync-agent' "$INSTALL_SCRIPT"
    assert_success
}

@test "install.sh checks for the scheduler including disabled jobs" {
    run grep 'cron list --all --json' "$INSTALL_SCRIPT"
    assert_success
}

@test "install.sh does not abort when scheduler setup fails" {
    # cron add must be guarded by `if` so a failure warns instead of exiting
    run grep 'if "$OPENCLAW" cron add' "$INSTALL_SCRIPT"
    assert_success
    run grep 'Could not set up the scheduler' "$INSTALL_SCRIPT"
    assert_success
}

@test "install.sh does not reference removed dashboard command" {
    run grep 'clawflows dashboard' "$INSTALL_SCRIPT"
    assert_failure
}

@test "install.sh does not pipe the job list into grep -q" {
    # Under pipefail a large job list makes `| grep -q` report "not found"
    run grep -E 'grep -q "clawflows-scheduler"' "$INSTALL_SCRIPT"
    assert_failure
}
