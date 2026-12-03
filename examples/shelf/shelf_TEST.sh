#!/usr/bin/env bash
# Passing shelf checks. Every helper here is part of the public runner API.

shelf_app="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/shelf.sh"

bts_setup() {
    mkdir -p -- "$SHELF_MARK"
    printf 'setup\n' >"${SHELF_MARK}/setup"
    shelf_extra="$(mktemp -d)"
    printf '%s\n' "$shelf_extra" >"${SHELF_MARK}/extra"
}

bts_teardown() {
    local extra=""
    extra="$(cat -- "${SHELF_MARK}/extra")"
    rm -rf -- "$extra"
    printf 'teardown\n' >"${SHELF_MARK}/teardown"
}

suite_store() {
    local shelf="" out="" err="" rc=""
    bts_section "store"
    bts_fixture shelf
    export SHELF_DIR="$shelf"
    assert_rc 0 "add a note" "$shelf_app" add alpha hello
    assert_capture out err rc -- "$shelf_app" get alpha
    assert_eq "$rc" 0 "get status"
    assert_eq "$out" $'hello\n' "stored text"
    assert_ne "$out" "goodbye" "not the other note"
    assert_contains "$out" "hello" "text contains hello"
    assert_not_contains "$err" "missing" "get did not miss"
    assert_capture out err rc -- "$shelf_app" list
    assert_contains "$out" "alpha" "list names the note"
    assert_capture out err rc -- "$shelf_app" add 'a/b' hello
    assert_eq "$rc" 2 "slash name is usage"
    assert_contains "$err" "usage" "usage names the command"
    assert_capture out err rc -- "$shelf_app" get absent
    assert_eq "$rc" 1 "missing note fails"
    assert_contains "$err" "missing" "missing note says so"
    bts_pass "stored in this shell"
    shelf_stored="alpha"
}

suite_store_again() {
    assert_eq "$shelf_stored" "alpha" "same shell remembers the note"
    [[ -f "${SHELF_DIR}/alpha" ]]
    assert_rc 0 "note file remains" test -s "${SHELF_DIR}/alpha"
}
