#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
# External process checks. These do not source BashProbe.

setup() {
    ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
    RUN="${ROOT}/main.sh"
    FIX="${BATS_TEST_TMPDIR}/work"
    mkdir -p "$FIX"
    REAL_BASH="$(command -v bash)"
}

_write() {
    mkdir -p "$(dirname "$1")"
    cat >"$1"
}

@test "no arguments exit 2 and do not write a fail log" {
    run --separate-stderr "$RUN" --log "${FIX}/fail.log"
    [ "$status" -eq 2 ]
    [ -z "$output" ]
    [[ "$stderr" == *"Usage:"* ]]
    [ ! -f "${FIX}/fail.log" ]
}

@test "a missing file and a non-test file exit 2" {
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/missing_TEST.sh"
    [ "$status" -eq 2 ]
    _write "${FIX}/plain.sh" <<'EOF'
suite_plain() { :; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/plain.sh"
    [ "$status" -eq 2 ]
    [ ! -f "${FIX}/fail.log" ]
}

@test "an empty directory and a setup-only directory exit 2" {
    mkdir -p "${FIX}/empty" "${FIX}/only"
    _write "${FIX}/only/setup_TEST.sh" <<'EOF'
suite_setup() { :; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/empty"
    [ "$status" -eq 2 ]
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/only"
    [ "$status" -eq 2 ]
}

@test "a directory run skips setup_TEST.sh" {
    _write "${FIX}/setup_TEST.sh" <<'EOF'
suite_setup() { bts_fail "setup ran"; }
EOF
    _write "${FIX}/leaf/ok_TEST.sh" <<'EOF'
suite_ok() { bts_pass "ok"; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "$FIX"
    [ "$status" -eq 0 ]
    [ "$stderr" = "OK" ]
    [ -z "$output" ]
    [ ! -f "${FIX}/fail.log" ]
}

@test "a passing file is quiet and removes a stale fail log" {
    _write "${FIX}/ok_TEST.sh" <<'EOF'
suite_ok() { bts_pass "one"; bts_pass "two"; }
EOF
    printf 'stale\n' >"${FIX}/fail.log"
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/ok_TEST.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$stderr" = "OK" ]
    [ ! -f "${FIX}/fail.log" ]
}

@test "a failing assertion exits 1 and the log keeps the failure only" {
    _write "${FIX}/bad_TEST.sh" <<'EOF'
suite_bad() {
    bts_pass "still counts"
    bts_fail "boom"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/bad_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$stderr" = "FAIL 1 ${FIX}/fail.log" ]
    [[ "$(cat "${FIX}/fail.log")" == *"FAIL boom"* ]]
    [[ "$(cat "${FIX}/fail.log")" != *"still counts"* ]]
}

@test "format mode prints the case and is not required for a pass" {
    _write "${FIX}/ok_TEST.sh" <<'EOF'
suite_ok() { bts_pass "visible"; }
EOF
    run --separate-stderr "$RUN" -f --log "${FIX}/fail.log" "${FIX}/ok_TEST.sh"
    [ "$status" -eq 0 ]
    [[ "$stderr" == *"visible"* ]]
    [[ "$stderr" == *"All tests passed"* ]]
}

@test "stdout and stderr leftovers fail the file" {
    _write "${FIX}/out_TEST.sh" <<'EOF'
suite_out() { echo product-stdout; bts_pass "still"; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/out_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == *"LEAK"* ]]
    [[ "$(cat "${FIX}/fail.log")" == *"product-stdout"* ]]

    _write "${FIX}/err_TEST.sh" <<'EOF'
suite_err() { echo product-stderr >&2; bts_pass "still"; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/err_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == *"product-stderr"* ]]
}

@test "files do not share variables" {
    _write "${FIX}/pollute_TEST.sh" <<'EOF'
suite_pollute() { declare -g BTS_POLLUTE=1; bts_pass "self"; }
EOF
    _write "${FIX}/clean_TEST.sh" <<'EOF'
suite_clean() {
    if [[ -n "${BTS_POLLUTE:-}" ]]; then bts_fail "saw it"; else bts_pass "isolated"; fi
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" \
        "${FIX}/pollute_TEST.sh" "${FIX}/clean_TEST.sh"
    [ "$status" -eq 0 ]
    [ "$stderr" = "OK" ]
}

@test "suite order follows declare -F, which sorts on bash 5.2 and 5.3" {
    _write "${FIX}/order_TEST.sh" <<EOF
suite_z() { printf z >> "${FIX}/order"; bts_pass z; }
suite_a() { printf a >> "${FIX}/order"; bts_pass a; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/order_TEST.sh"
    [ "$status" -eq 0 ]
    # Contract: declare -F order. On Bash 5.2 and 5.3 that is alphabetical, not source order "za".
    [ "$(cat "${FIX}/order")" = "az" ]
}

@test "a crashed file is CRASH and not a pass" {
    _write "${FIX}/crash_TEST.sh" <<'EOF'
suite_crash() {
    bts_pass "before"
    unset -v BTS_NO_SUCH
    echo "$BTS_NO_SUCH"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/crash_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" == FAIL\ * ]]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc="* ]]
}

@test "exit 0 before the file returns is a CRASH" {
    _write "${FIX}/early_TEST.sh" <<'EOF'
suite_early() { exit 0; }
suite_later() { bts_fail "should have run"; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/early_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$stderr" = "FAIL 1 ${FIX}/fail.log" ]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc=0"* ]]
    [[ "$(cat "${FIX}/fail.log")" != *"should have run"* ]]
}

@test "exit 0 after a pass keeps the pass and is a CRASH" {
    # suite_a runs before suite_z. The exit is after a recorded pass.
    _write "${FIX}/partial_TEST.sh" <<'EOF'
suite_z() { bts_fail "should have run"; }
suite_a() {
    bts_pass "kept"
    exit 0
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/partial_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$stderr" = "FAIL 1 ${FIX}/fail.log" ]
    [[ "$(cat "${FIX}/fail.log")" == failed=1\ passed=1\ * ]]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc=0"* ]]
    [[ "$(cat "${FIX}/fail.log")" != *"kept"* ]]
}

@test "a non-numeric counts file is a CRASH and is not evaluated" {
    _write "${FIX}/mal_TEST.sh" <<'EOF'
suite_mal() {
    trap 'printf "passed=nope\nfailed=0\nclean=1\n" > "${bts_config[counts_file]}"' EXIT
    exit 0
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/mal_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$stderr" = "FAIL 1 ${FIX}/fail.log" ]
    [[ "$stderr" != *"unbound variable"* ]]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc=0"* ]]
}

@test "SIGKILL is a CRASH with status 137" {
    _write "${FIX}/die_TEST.sh" <<'EOF'
suite_die() { kill -9 $$; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/die_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc=137"* ]]
}

@test "the child interpreter is the bash on PATH" {
    mkdir -p "${FIX}/bin"
    printf '#!%s\n' "$REAL_BASH" >"${FIX}/bin/bash"
    cat >>"${FIX}/bin/bash" <<EOF
if [[ -n "\${BTS_CHILD_FILE:-}" ]]; then
    printf child >> "${FIX}/mark"
fi
exec ${REAL_BASH} "\$@"
EOF
    chmod +x "${FIX}/bin/bash"
    _write "${FIX}/ok_TEST.sh" <<'EOF'
suite_ok() { bts_pass "ok"; }
EOF
    PATH="${FIX}/bin:${PATH}" run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/ok_TEST.sh"
    [ "$status" -eq 0 ]
    [ "$(cat "${FIX}/mark")" = "child" ]
}

@test "terminal settings are restored on a real PTY" {
    _write "${FIX}/tty_TEST.sh" <<'EOF'
suite_tty() {
    stty -echo
    bts_pass "changed echo"
}
EOF
    run --separate-stderr python3 "${ROOT}/test/pty_restore.py" "$RUN" "${FIX}/tty_TEST.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}
