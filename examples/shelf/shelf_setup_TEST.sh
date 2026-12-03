#!/usr/bin/env bash
# Setup failure skips the suite. Teardown still runs.

bts_setup() {
    printf 'setup\n' >"${SHELF_MARK}/setup"
    return 3
}

bts_teardown() {
    printf 'teardown\n' >"${SHELF_MARK}/teardown"
}

suite_should_skip() {
    bts_fail "suite ran"
}
