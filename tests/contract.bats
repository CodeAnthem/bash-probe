#!/usr/bin/env bats
bats_require_minimum_version 1.5.0
# External process checks. These do not source BashProbe.

setup() {
    ROOT="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)"
    RUN="${ROOT}/src/main.sh"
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

@test "suite order is LC_ALL=C, so suite_z before suite_a runs as a then z" {
    _write "${FIX}/order_TEST.sh" <<EOF
suite_z() { printf z >> "${FIX}/order"; bts_pass z; }
suite_a() { printf a >> "${FIX}/order"; bts_pass a; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/order_TEST.sh"
    [ "$status" -eq 0 ]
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

@test "a silent EXIT handler runs after a normal return" {
    _write "${FIX}/silent_TEST.sh" <<EOF
suite_silent() {
    trap 'printf side > "${FIX}/silent.side"' EXIT
    bts_pass "ok"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/silent_TEST.sh"
    [ "$status" -eq 0 ]
    [ "$stderr" = "OK" ]
    [ "$(cat "${FIX}/silent.side")" = "side" ]
}

@test "output from a replaced EXIT handler is a leak and the handler still runs" {
    _write "${FIX}/replaced_TEST.sh" <<EOF
suite_replaced() {
    trap 'printf side > "${FIX}/replaced.side"; printf replaced\n' EXIT
    bts_pass "ok"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/replaced_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    grep -q '^LEAK$' "${FIX}/fail.log"
    grep -q 'replaced' "${FIX}/fail.log"
    [ "$(cat "${FIX}/replaced.side")" = "side" ]
}

@test "a chained counts writer does not overwrite clean=1" {
    _write "${FIX}/keep_TEST.sh" <<EOF
suite_keep() {
    bts_pass "ok"
    trap 'printf side > "${FIX}/keep.side"; bts_config[clean]=0; _bts_writeCounts' EXIT
    bts_pass "ok"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/keep_TEST.sh"
    [ "$status" -eq 0 ]
    [ "$stderr" = "OK" ]
    [ "$(cat "${FIX}/keep.side")" = "side" ]
}

@test "an exit that chains the counts writer is a CRASH and keeps the pass" {
    _write "${FIX}/chain_TEST.sh" <<'EOF'
suite_chain() {
    trap '_bts_writeCounts' EXIT
    bts_pass "kept"
    exit 0
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/chain_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == failed=1\ passed=1\ * ]]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc=0"* ]]
}

@test "an exit that does not write counts is a CRASH and drops the pass" {
    _write "${FIX}/raw_TEST.sh" <<'EOF'
suite_raw() {
    bts_pass "dropped"
    trap true EXIT
    exit 0
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/raw_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == failed=1\ passed=0\ * ]]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc=0"* ]]
}

@test "a failed counts write is a CRASH and the EXIT handler still runs" {
    _write "${FIX}/badwrite_TEST.sh" <<EOF
suite_badwrite() {
    bts_pass "ok"
    rm -f "\${bts_config[counts_file]}"
    mkdir "\${bts_config[counts_file]}"
    trap 'printf side > "${FIX}/badwrite.side"' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/badwrite_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc="* ]]
    [ "$(cat "${FIX}/badwrite.side")" = "side" ]
}

@test "a silent EXIT handler that exits 1 is a crash" {
    _write "${FIX}/exit1_TEST.sh" <<'EOF'
suite_exit1() {
    bts_pass "ok"
    trap 'exit 1' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/exit1_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^CRASH rc=1$' "${FIX}/fail.log"
}

@test "a silent EXIT handler that exits 7 is a crash" {
    _write "${FIX}/exit7_TEST.sh" <<'EOF'
suite_exit7() {
    bts_pass "ok"
    trap 'exit 7' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/exit7_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^CRASH rc=7$' "${FIX}/fail.log"
}

@test "a signal after successful accounting is a crash" {
    _write "${FIX}/signal_TEST.sh" <<'EOF'
suite_signal() {
    bts_pass "ok"
    trap 'kill -TERM $$' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/signal_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^CRASH rc=143$' "${FIX}/fail.log"
}

@test "bts_fail inside an EXIT handler is counted" {
    _write "${FIX}/handlerfail_TEST.sh" <<'EOF'
suite_handlerfail() {
    bts_pass "before"
    trap 'bts_fail "from handler"' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/handlerfail_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == *"FAIL from handler"* ]]
    [[ "$(cat "${FIX}/fail.log")" != *"CRASH rc="* ]]
}

@test "bts_fail then exit 1 in an EXIT handler stays an assertion failure" {
    _write "${FIX}/handlerexit_TEST.sh" <<'EOF'
suite_handlerexit() {
    bts_pass "before"
    trap 'bts_fail "from handler"; exit 1' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/handlerexit_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == *"FAIL from handler"* ]]
    [[ "$(cat "${FIX}/fail.log")" != *"CRASH rc="* ]]
}

@test "a blank line from the EXIT handler is kept with the CRASH" {
    _write "${FIX}/blankexit_TEST.sh" <<'EOF'
suite_blankexit() {
    trap 'printf "\n"' EXIT
    exit 1
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/blankexit_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$(cat "${FIX}/fail.log")" == *"CRASH rc="* ]]
    grep -qx '  ' "${FIX}/fail.log"
}

@test "a NUL-only capture is a leak on stdout and stderr" {
    _write "${FIX}/nul_out_TEST.sh" <<'EOF'
suite_nul_out() { printf '\0'; bts_pass "still"; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/nul_out_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^LEAK$' "${FIX}/fail.log"
    _write "${FIX}/nul_err_TEST.sh" <<'EOF'
suite_nul_err() { printf '\0' >&2; bts_pass "still"; }
EOF
    run --separate-stderr "$RUN" -f --log "${FIX}/fail.log" "${FIX}/nul_err_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^LEAK$' "${FIX}/fail.log"
    run --separate-stderr "$RUN" --debug --log "${FIX}/fail.log" "${FIX}/nul_out_TEST.sh"
    [ "$status" -eq 1 ]
}

@test "a failed sort does not report success" {
    mkdir -p "${FIX}/bin"
    printf '#!/usr/bin/env bash\nexit 1\n' >"${FIX}/bin/sort"
    chmod +x "${FIX}/bin/sort"
    _write "${FIX}/ran_TEST.sh" <<EOF
suite_ran() { printf ran > "${FIX}/ran"; bts_pass ran; }
EOF
    PATH="${FIX}/bin:${PATH}" run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/ran_TEST.sh"
    [ "$status" -ne 0 ]
    [ ! -f "${FIX}/ran" ]
}

@test "find failure after partial output does not run the listed file" {
    mkdir -p "${FIX}/tree" "${FIX}/bin"
    _write "${FIX}/tree/ok_TEST.sh" <<EOF
suite_ok() { printf ran > "${FIX}/ran"; bts_pass ok; }
EOF
    real_find="$(command -v find)"
    cat >"${FIX}/bin/find" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "${FIX}/tree" ]]; then
    printf '%s\n' "${FIX}/tree/ok_TEST.sh"
    exit 1
fi
exec ${real_find} "\$@"
EOF
    chmod +x "${FIX}/bin/find"
    PATH="${FIX}/bin:${PATH}" run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/tree"
    [ "$status" -ne 0 ]
    [ ! -f "${FIX}/ran" ]
}

@test "find failure on a missing start path fails discovery" {
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/no-such-start"
    [ "$status" -ne 0 ]
    [ ! -f "${FIX}/fail.log" ]
}

@test "terminal settings are restored on a real PTY" {
    _write "${FIX}/tty_TEST.sh" <<'EOF'
suite_tty() {
    stty -echo
    bts_pass "changed echo"
}
EOF
    run --separate-stderr python3 "${ROOT}/tests/pty_restore.py" "$RUN" "${FIX}/tty_TEST.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}
