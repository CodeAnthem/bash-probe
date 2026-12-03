#!/usr/bin/env bash
# Intentional assertion failures. The harness expects this file to fail.

suite_wrong() {
    bts_pass "counted"
    bts_fail "wrong value"
    assert_eq "1" "2" "one is not two"
}
