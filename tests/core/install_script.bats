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

@test "scheduler setup redirects stdin to /dev/null" {
    # setup-scheduler calls openclaw, which must not eat the piped script
    run grep 'setup-scheduler' "$INSTALL_SCRIPT"
    assert_success
    assert_output --partial '</dev/null'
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

@test "install.sh delegates scheduler setup to the CLI" {
    # One implementation (in the CLI) creates, detects and upgrades the scheduler
    run grep '/system/cli/clawflows" setup-scheduler' "$INSTALL_SCRIPT"
    assert_success
    run grep 'cron add' "$INSTALL_SCRIPT"
    assert_failure
}

@test "install.sh does not abort when scheduler setup fails" {
    # setup-scheduler must be guarded by `if` so a failure warns instead of exiting
    run grep 'if scheduler_msg="$(' "$INSTALL_SCRIPT"
    assert_success
}

@test "install.sh does not reference removed dashboard command" {
    run grep 'clawflows dashboard' "$INSTALL_SCRIPT"
    assert_failure
}
