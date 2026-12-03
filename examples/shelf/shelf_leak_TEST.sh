#!/usr/bin/env bash
# Intentional stdout leak.

suite_leak() {
    printf 'leaked\n'
    bts_pass "printed outside a capture"
}
