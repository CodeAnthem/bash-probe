#!/usr/bin/env bash
# Intentional crash. Teardown must not run.

bts_setup() {
    printf 'setup\n' >"${SHELF_MARK}/setup"
}

bts_teardown() {
    printf 'teardown\n' >"${SHELF_MARK}/teardown"
}

suite_die() {
    bts_pass "before exit"
    exit 9
}
