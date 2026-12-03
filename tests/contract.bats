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
    # Bash 5.2 and newer report kill from an EXIT trap as signal 143.
    # Older Bash keeps the status the shell already had. That limit is the
    # EXIT trap, not a signal delivered by another process.
    if ((BASH_VERSINFO[0] > 5 || (BASH_VERSINFO[0] == 5 && BASH_VERSINFO[1] >= 2))); then
        [ "$status" -eq 1 ]
        grep -q '^CRASH rc=143$' "${FIX}/fail.log"
    else
        [ "$status" -eq 0 ]
        [ "$stderr" = "OK" ]
        [ ! -f "${FIX}/fail.log" ]
    fi
}

@test "an external signal after successful accounting is a crash" {
    _write "${FIX}/external_TEST.sh" <<'EOF'
suite_external() {
    bts_pass "ok"
    ( sleep 0.2; kill -TERM $$ ) &
    sleep 5
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/external_TEST.sh"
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

@test "assert_eq and assert_ne keep empty, whitespace, and multiline values" {
    _write "${FIX}/eq_TEST.sh" <<EOF
suite_eq() {
    assert_eq $'a\\nb\\n' $'a\\nb\\n' "lines"
    assert_eq "" "" "empty"
    assert_eq $' \\t' $' \\t' "ws"
    assert_ne " a" "a" "pad"
    assert_ne "" "x" "empty differs"
    assert_eq 1 2 "bad"
    printf continued > "${FIX}/continued"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/eq_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$(cat "${FIX}/continued")" = continued ]
    grep -q 'bad expected' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "assert_capture keeps stdout, stderr, status, and trailing newlines" {
    _write "${FIX}/cap_TEST.sh" <<EOF
emit() { printf 'a\\n\\n'; printf 'e\\n' >&2; return 4; }
empty() { return 7; }
ws() { printf ' \\t\\n'; }
args() { [[ \$# -eq 2 && \$1 == 'a b' && \$2 == 'c d' ]]; printf '%s' "\$1"; return 3; }
suite_cap() {
    local out err rc
    assert_capture out err rc -- emit
    printf '%q\\n' "\$out" > "${FIX}/out"
    printf '%q\\n' "\$err" > "${FIX}/err"
    printf '%s\\n' "\$rc" > "${FIX}/rc"
    assert_capture out err rc -- empty
    printf '%q %q %s\\n' "\$out" "\$err" "\$rc" > "${FIX}/empty"
    assert_capture out err rc -- ws
    printf '%q\\n' "\$out" > "${FIX}/ws"
    assert_capture out err rc -- args 'a b' 'c d'
    printf '%q %s\\n' "\$out" "\$rc" > "${FIX}/args"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/cap_TEST.sh"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$stderr" = OK ]
    [ "$(cat "${FIX}/out")" = "\$'a\\n\\n'" ]
    [ "$(cat "${FIX}/err")" = "\$'e\\n'" ]
    [ "$(cat "${FIX}/rc")" = 4 ]
    [ "$(cat "${FIX}/empty")" = "'' '' 7" ]
    [ "$(cat "${FIX}/ws")" = "\$' \\t\\n'" ]
    [ "$(cat "${FIX}/args")" = 'a\ b 3' ]
}

@test "a NUL stream fails and does not assign truncated output" {
    _write "${FIX}/nul_TEST.sh" <<EOF
emit() { printf 'a\\0b'; printf 'c\\0' >&2; return 5; }
suite_nul() {
    local out=KEEP err=KEEP rc=KEEP
    assert_capture out err rc -- emit
    printf '%q %q %s\\n' "\$out" "\$err" "\$rc" > "${FIX}/oracle"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/nul_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [ "$(cat "${FIX}/oracle")" = "KEEP KEEP KEEP" ]
    grep -q 'stdout contained a NUL' "${FIX}/fail.log"
    grep -q 'stderr contained a NUL' "${FIX}/fail.log"
    grep -q '(status 5)' "${FIX}/fail.log"
}

@test "assert_rc runs in this shell and does not keep the caller's errexit" {
    _write "${FIX}/rc_TEST.sh" <<EOF
off() { case \$- in *e*) return 9;; esac; false; return 0; }
pipes() { false | true; }
inner() { set -e; false; printf no > "${FIX}/no"; return 0; }
bts_teardown() { printf t > "${FIX}/td"; }
suite_rc() {
    local myrc=KEEP
    setrc() { myrc=NEXT; return 4; }
    assert_rc 0 "off" off
    assert_rc 1 "pipe" pipes
    assert_rc 00 "zero" true
    assert_rc 4 "name" setrc
    printf '%s\\n' "\$myrc" > "${FIX}/myrc"
    assert_rc 0 "abort" inner
    printf after > "${FIX}/after"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/rc_TEST.sh"
    [ "$status" -eq 1 ]
    [ "$(cat "${FIX}/myrc")" = NEXT ]
    [ ! -e "${FIX}/no" ]
    [ ! -e "${FIX}/after" ]
    [ ! -e "${FIX}/td" ]
    grep -q 'CRASH rc=1' "${FIX}/fail.log"
}

@test "a failed assert under set -e still runs the next assert" {
    _write "${FIX}/se_TEST.sh" <<EOF
suite_se() {
    set -e
    assert_eq 1 2 "bad"
    assert_rc 1 "false continues" false
    printf still > "${FIX}/still"
    case \$- in *e*) printf E > "${FIX}/eflag";; *) printf e > "${FIX}/eflag";; esac
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/se_TEST.sh"
    [ "$status" -eq 1 ]
    [ "$(cat "${FIX}/still")" = still ]
    [ "$(cat "${FIX}/eflag")" = E ]
    grep -q 'bad expected' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "bad helper arguments do not run the command" {
    _write "${FIX}/bad_TEST.sh" <<EOF
mark() { printf x > "${FIX}/touched"; }
suite_bad() {
    assert_capture o e r --
    assert_capture BTS_WORK e2 r2 -- mark
    assert_capture o o r3 -- mark
    assert_eq 1 1 extra more
    assert_rc no "lab" mark
    assert_rc 0 "" true
    printf continued > "${FIX}/continued"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/bad_TEST.sh"
    [ "$status" -eq 1 ]
    [ ! -e "${FIX}/touched" ]
    [ "$(cat "${FIX}/continued")" = continued ]
    grep -q 'missing command' "${FIX}/fail.log"
    grep -q 'refused variable name' "${FIX}/fail.log"
    grep -q 'different names' "${FIX}/fail.log"
    grep -q 'want 2 or 3' "${FIX}/fail.log"
    grep -q 'not an unsigned integer' "${FIX}/fail.log"
    grep -q 'label is empty' "${FIX}/fail.log"
}

@test "assert_rc does not capture command output" {
    _write "${FIX}/leak_TEST.sh" <<'EOF'
suite_leak() { assert_rc 0 "prints" printf hi; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/leak_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^LEAK$' "${FIX}/fail.log"
    grep -q 'hi' "${FIX}/fail.log"
}

@test "helpers do not replace the EXIT trap" {
    _write "${FIX}/trap_TEST.sh" <<EOF
suite_trap() {
    printf '%s\\n' "\$(trap -p EXIT)" > "${FIX}/trap"
    assert_eq 1 1 "eq"
    assert_rc 0 "rc" true
    local out err rc dir
    assert_capture out err rc -- true
    bts_fixture dir
    printf '%s\\n' "\$(trap -p EXIT)" > "${FIX}/trap2"
    bts_pass ok
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/trap_TEST.sh"
    [ "$status" -eq 0 ]
    [ "$(cat "${FIX}/trap")" = "trap -- '_bts_writeCounts' EXIT" ]
    [ "$(cat "${FIX}/trap")" = "$(cat "${FIX}/trap2")" ]
}

@test "setup, suites, and teardown run in that order" {
    _write "${FIX}/order_TEST.sh" <<EOF
bts_setup() { printf s >> "${FIX}/order"; }
bts_teardown() { printf t >> "${FIX}/order"; }
suite_b() { printf b >> "${FIX}/order"; bts_pass b; }
suite_a() { printf a >> "${FIX}/order"; bts_pass a; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/order_TEST.sh"
    [ "$status" -eq 0 ]
    [ "$(cat "${FIX}/order")" = sabt ]
}

@test "a failing setup skips suites and still runs teardown" {
    _write "${FIX}/setup_TEST.sh" <<EOF
bts_setup() { printf s >> "${FIX}/order"; return 4; }
bts_teardown() { printf t >> "${FIX}/order"; }
suite_a() { printf u >> "${FIX}/order"; bts_pass ran; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/setup_TEST.sh"
    [ "$status" -eq 1 ]
    [ "$(cat "${FIX}/order")" = st ]
    grep -q 'bts_setup returned 4' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "a failing teardown is an assertion failure" {
    _write "${FIX}/td_TEST.sh" <<'EOF'
bts_teardown() { return 9; }
suite_a() { bts_pass ok; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/td_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^failed=1 passed=1 ' "${FIX}/fail.log"
    grep -q 'bts_teardown returned 9' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "exit skips teardown and the parent still removes the fixture" {
    _write "${FIX}/exit_TEST.sh" <<EOF
bts_teardown() { printf t > "${FIX}/tore"; rm -f "${FIX}/keep"; }
suite_a() {
    bts_fixture dir
    printf '%s\\n' "\$dir" > "${FIX}/path"
    printf kept > "${FIX}/keep"
    exit 0
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/exit_TEST.sh"
    [ "$status" -eq 1 ]
    [ ! -e "${FIX}/tore" ]
    [ "$(cat "${FIX}/keep")" = kept ]
    [ ! -d "$(cat "${FIX}/path")" ]
    grep -q 'CRASH rc=0' "${FIX}/fail.log"
}

@test "teardown and the parent both clean up on a normal return" {
    _write "${FIX}/keep_TEST.sh" <<EOF
bts_teardown() { rm -f "${FIX}/keep"; }
suite_a() {
    local dir
    bts_fixture dir
    printf '%s\\n' "\$dir" > "${FIX}/path"
    printf kept > "${FIX}/keep"
    bts_pass ok
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/keep_TEST.sh"
    [ "$status" -eq 0 ]
    [ ! -e "${FIX}/keep" ]
    [ ! -d "$(cat "${FIX}/path")" ]
}

@test "bts_pass inside an EXIT handler is counted" {
    _write "${FIX}/hpass_TEST.sh" <<'EOF'
suite_hpass() {
    bts_pass before
    trap 'bts_pass "from handler"' EXIT
    bts_fail boom
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/hpass_TEST.sh"
    [ "$status" -eq 1 ]
    grep -q '^failed=1 passed=2 ' "${FIX}/fail.log"
    grep -q 'FAIL boom' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "a failed counts refresh is a crash" {
    _write "${FIX}/ro_TEST.sh" <<'EOF'
suite_ro() {
    bts_pass before
    trap 'chmod a-w "${bts_config[counts_file]}"; bts_pass late' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/ro_TEST.sh"
    [ "$status" -eq 1 ]
    [ -z "$output" ]
    [[ "$stderr" != OK ]]
    grep -q 'CRASH rc=3' "${FIX}/fail.log"
}

@test "malformed counts cannot finish as a success" {
    local body spec
    for spec in extra missing dup clean2 huge; do
        case "$spec" in
            extra) body='printf "passed=1\nfailed=0\nclean=1\nextra=1\n"' ;;
            missing) body='printf "passed=1\nclean=1\n"' ;;
            dup) body='printf "passed=1\npassed=0\nfailed=0\nclean=1\n"' ;;
            clean2) body='printf "passed=1\nfailed=0\nclean=2\n"' ;;
            huge) body='printf "passed=999999999999999999999\nfailed=0\nclean=1\n"' ;;
        esac
        _write "${FIX}/mal_TEST.sh" <<EOF
suite_mal() {
    trap '${body} > "\${bts_config[counts_file]}"' EXIT
    exit 0
}
EOF
        run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/mal_TEST.sh"
        [ "$status" -eq 1 ]
        [[ "$stderr" != OK ]]
        grep -q 'CRASH rc=0' "${FIX}/fail.log"
    done
}

@test "a nested assert_rc keeps the outer failure" {
    _write "${FIX}/nest_TEST.sh" <<EOF
subject() {
    assert_rc 1 "inner" false
    return 1
}
cap_subject() {
    local out="" err="" rc=""
    assert_capture out err rc -- printf 'Z'
    printf '%s:%s:%s' "\$out" "\$err" "\$rc"
    return 9
}
suite_nest() {
    assert_rc 0 "outer" subject
    local out="" err="" rc=""
    assert_capture out err rc -- cap_subject
    printf '%s|%s|%s' "\$out" "\$err" "\$rc" > "${FIX}/oracle"
}
EOF
    run --separate-stderr "$RUN" -f --log "${FIX}/fail.log" "${FIX}/nest_TEST.sh"
    [ "$status" -eq 1 ]
    [ "$(grep -c '\[OK\] inner$' <<<"$stderr")" -eq 1 ]
    [[ "$stderr" == *"outer expected status 0 got 1"* ]]
    grep -q 'outer expected status 0 got 1' "${FIX}/fail.log"
    ! grep -q 'inner expected' "${FIX}/fail.log"
    [ "$(cat "${FIX}/oracle")" = 'Z::0||9' ]
}

@test "a nested assertion does not replace the hook status" {
    _write "${FIX}/hook_TEST.sh" <<EOF
bts_setup() {
    assert_rc 0 "setup-inner" false
    return 0
}
suite_a() { printf ran > "${FIX}/ran"; bts_pass suite; }
bts_teardown() { assert_rc 0 "td-inner" true; return 0; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/hook_TEST.sh"
    [ "$status" -eq 1 ]
    [ "$(cat "${FIX}/ran")" = ran ]
    grep -q 'setup-inner expected status 0 got 1' "${FIX}/fail.log"
    ! grep -q 'bts_setup returned' "${FIX}/fail.log"
    ! grep -q 'bts_teardown returned' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "a refused destination does not run the command" {
    _write "${FIX}/dest_TEST.sh" <<EOF
mark() { printf x > "${FIX}/ran"; }
suite_dest() {
    local -r out=KEEP
    local err=KEEP rc=KEEP
    assert_capture out err rc -- mark
    local -i n=4
    assert_capture n err rc -- mark
    local -a arr=(keep)
    assert_capture arr err rc -- mark
    local -A map=([k]=keep)
    assert_capture map err rc -- mark
    local cell=KEEP
    local -n ref=cell
    assert_capture ref err rc -- mark
    local -n left=right
    local -n right=left
    assert_capture left right rc -- mark
    local -n one=cell
    local -n two=cell
    assert_capture one two rc -- mark
    assert_capture IFS err rc -- mark
    assert_capture UID err rc -- mark
    assert_capture PWD err rc -- mark
    assert_capture bts_config err rc -- mark
    local -r dir=KEEP
    bts_fixture dir
    if [[ "\$out" == KEEP && "\$n" == 4 && "\${arr[0]}" == keep && "\${map[k]}" == keep && "\$cell" == KEEP && "\$dir" == KEEP && "\$PWD" == "$PWD" ]]; then
        printf kept > "${FIX}/oracle"
    fi
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/dest_TEST.sh"
    [ "$status" -eq 1 ]
    [ ! -e "${FIX}/ran" ]
    [ "$(cat "${FIX}/oracle")" = kept ]
    grep -q 'refused variable name' "${FIX}/fail.log"
}

@test "an exported scalar is a capture destination" {
    _write "${FIX}/export_TEST.sh" <<'EOF'
suite_export() {
    local out="" err="" rc=""
    export out err rc
    assert_capture out err rc -- printf 'ex'
    if [[ "$out" == ex && -z "$err" && "$rc" == 0 ]]; then
        bts_pass "exported"
    else
        bts_fail "export out=$(printf '%q' "$out")"
    fi
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/export_TEST.sh"
    [ "$status" -eq 0 ]
    [ "$stderr" = OK ]
}

@test "a failed capture read does not assign" {
    _write "${FIX}/noread_TEST.sh" <<EOF
poison() { chmod a-r "\${BTS_WORK}"/cap.*; printf hi; }
suite_noread() {
    local out=KEEP err=KEEP rc=KEEP
    assert_capture out err rc -- poison
    printf '%s|%s|%s' "\$out" "\$err" "\$rc" > "${FIX}/oracle"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/noread_TEST.sh"
    [ "$status" -eq 1 ]
    [ "$(cat "${FIX}/oracle")" = 'KEEP|KEEP|KEEP' ]
    grep -q 'could not read the captured output' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "capture storage is created before the command" {
    _write "${FIX}/nowork_TEST.sh" <<EOF
mark() { printf x > "${FIX}/ran"; }
suite_nowork() {
    chmod a-w "\$BTS_WORK"
    assert_capture out err rc -- mark
    chmod u+w "\$BTS_WORK"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/nowork_TEST.sh"
    [ "$status" -eq 1 ]
    [ ! -e "${FIX}/ran" ]
    grep -q 'could not create stdout capture' "${FIX}/fail.log"
}

@test "the maximum counter is kept and the next value is not a success" {
    _write "${FIX}/max_TEST.sh" <<'EOF'
suite_max() { bts_config[failed]=9223372036854775807; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/max_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" == FAIL\ 9223372036854775807\ * ]]
    grep -q '^failed=9223372036854775807 ' "${FIX}/fail.log"
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"

    _write "${FIX}/max1_TEST.sh" <<'EOF'
suite_max1() {
    trap 'printf "passed=0\nfailed=9223372036854775808\nclean=1\n" > "${bts_config[counts_file]}"' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/max1_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" != OK ]]
    grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "overflow while counting a leak, a crash, or an assertion is not OK" {
    _write "${FIX}/leakmax_TEST.sh" <<'EOF'
suite_leakmax() { bts_config[failed]=9223372036854775807; printf x; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/leakmax_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" != OK ]]
    grep -q 'LEAK' "${FIX}/fail.log"
    grep -q 'ACCOUNTING overflow' "${FIX}/fail.log"

    _write "${FIX}/a_max_TEST.sh" <<'EOF'
suite_amax() { bts_config[failed]=9223372036854775807; }
EOF
    _write "${FIX}/b_die_TEST.sh" <<'EOF'
suite_bdie() { exit 7; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/a_max_TEST.sh" "${FIX}/b_die_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" != OK ]]
    grep -q 'CRASH rc=7' "${FIX}/fail.log"
    grep -q 'ACCOUNTING overflow' "${FIX}/fail.log"

    _write "${FIX}/pmax_TEST.sh" <<'EOF'
suite_pmax() { bts_config[passed]=9223372036854775807; bts_pass one; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/pmax_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" != OK ]]
    grep -q 'CRASH rc=' "${FIX}/fail.log"

    _write "${FIX}/fmax_TEST.sh" <<'EOF'
suite_fmax() { bts_config[failed]=9223372036854775807; bts_fail more; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/fmax_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" != OK ]]
    grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "a NUL in the counts file is not a success record" {
    _write "${FIX}/nulc_TEST.sh" <<'EOF'
suite_nulc() {
    trap 'printf "passed=0\0\nfailed=0\nclean=1\n" > "${bts_config[counts_file]}"' EXIT
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/nulc_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" != OK ]]
    grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "a failed initial counts write is not a success" {
    _write "${FIX}/initw_TEST.sh" <<'EOF'
suite_initw() {
    rm -f "${bts_config[counts_file]}"
    mkdir "${bts_config[counts_file]}"
    bts_pass one
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/initw_TEST.sh"
    [ "$status" -eq 1 ]
    [[ "$stderr" != OK ]]
    grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "a destination changed during the command is not published" {
    _write "${FIX}/post_TEST.sh" <<EOF
make_int() { declare -gi out; printf '1+2'; }
make_ref() { declare -gn slot=other; printf 'captured'; }
suite_post() {
    out=KEEP
    err=KEEP
    rc=KEEP
    assert_capture out err rc -- make_int
    printf '%s\\n' "\$out" "\$err" "\$rc" > "${FIX}/int"
    slot=KEEP
    other=OLD
    err=KEEP
    rc=KEEP
    assert_capture slot err rc -- make_ref
    printf '%s\\n' "\$other" "\$err" "\$rc" > "${FIX}/ref"
}
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/post_TEST.sh"
    [ "$status" -eq 1 ]
    [ "$(cat "${FIX}/int")" = $'KEEP\nKEEP\nKEEP' ]
    [ "$(cat "${FIX}/ref")" = $'OLD\nKEEP\nKEEP' ]
    [ "$(grep -c 'after the command' "${FIX}/fail.log")" -eq 2 ]
    ! grep -q 'CRASH rc=' "${FIX}/fail.log"
}

@test "a second bts run does not keep an accounting failure" {
    _write "${FIX}/acct_TEST.sh" <<'EOF'
suite_acct() { bts_config[failed]=9223372036854775807; printf x; }
EOF
    _write "${FIX}/ok2_TEST.sh" <<'EOF'
suite_ok2() { bts_pass ok; }
EOF
    _write "${FIX}/twice.sh" <<EOF
source "${RUN}"
_rc=0
bts --log "${FIX}/log1" "${FIX}/acct_TEST.sh" >"${FIX}/out1" 2>"${FIX}/err1" || _rc=\$?
printf '%s\\n' "\$_rc" > "${FIX}/rc1"
_rc=0
bts --log "${FIX}/log2" "${FIX}/ok2_TEST.sh" >"${FIX}/out2" 2>"${FIX}/err2" || _rc=\$?
printf '%s\\n' "\$_rc" > "${FIX}/rc2"
EOF
    run bash "${FIX}/twice.sh"
    [ "$status" -eq 0 ]
    [ "$(cat "${FIX}/rc1")" = 1 ]
    [ "$(cat "${FIX}/rc2")" = 0 ]
    [ "$(cat "${FIX}/err2")" = OK ]
    [ ! -s "${FIX}/out2" ]
    [ ! -e "${FIX}/log2" ]
}

@test "a file with no suite does not run teardown" {
    _write "${FIX}/none_TEST.sh" <<EOF
bts_teardown() { printf t > "${FIX}/tore"; }
EOF
    run --separate-stderr "$RUN" --log "${FIX}/fail.log" "${FIX}/none_TEST.sh"
    [ "$status" -eq 1 ]
    [ ! -e "${FIX}/tore" ]
    grep -q 'no suite_' "${FIX}/fail.log"
}
