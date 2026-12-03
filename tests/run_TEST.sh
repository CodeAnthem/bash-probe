#!/usr/bin/env bash
# ==================================================================================================
# BashProbe - CLI self-tests
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-18 | Modified: 2026-09-20
# ==================================================================================================

_BTS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
_BTS_RUN="${_BTS_ROOT}/src/main.sh"

_bts_capture() {
    local log="$1"
    shift
    local out err
    out="$(mktemp)"
    err="$(mktemp)"
    _BTS_RC=0
    "$_BTS_RUN" --log "$log" "$@" >"$out" 2>"$err" || _BTS_RC=$?
    _BTS_OUT="$(cat "$out")"
    _BTS_ERR="$(cat "$err")"
    rm -f "$out" "$err"
}

_bts_write() {
    mkdir -p "$(dirname "$1")"
    cat >"$1"
}

_bts_expect_rc() {
    local name="$1" want="$2"
    if [[ "$_BTS_RC" -eq "$want" ]]; then
        bts_pass "$name"
    else
        bts_fail "$name rc=$_BTS_RC want=$want out=$(printf '%q' "$_BTS_OUT") err=$(printf '%q' "$_BTS_ERR")"
    fi
}

_bts_expect_empty() {
    local name="$1" value="$2"
    if [[ -z "$value" ]]; then
        bts_pass "$name"
    else
        bts_fail "$name was $(printf '%q' "$value")"
    fi
}

suite_run_cli() {
    local tmp log
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_capture "$log"
    _bts_expect_rc "no args exits 2" 2
    if [[ "$_BTS_ERR" == *"Usage:"* ]]; then
        bts_pass "no args prints usage"
    else
        bts_fail "usage missing: $(printf '%q' "$_BTS_ERR")"
    fi
    if [[ ! -f "$log" ]]; then
        bts_pass "usage does not write fail log"
    else
        bts_fail "usage wrote fail log"
    fi

    _bts_capture "$log" "${tmp}/nope_TEST.sh"
    _bts_expect_rc "missing file exits 2" 2

    _bts_write "${tmp}/plain.sh" <<'EOF'
#!/usr/bin/env bash
suite_plain() { :; }
EOF
    _bts_capture "$log" "${tmp}/plain.sh"
    _bts_expect_rc "non _TEST.sh exits 2" 2

    _bts_capture "$log" "$tmp"
    _bts_expect_rc "empty dir exits 2" 2

    _bts_capture "$log" --selftest "${tmp}/ok_TEST.sh"
    _bts_expect_rc "--selftest rejects PATH" 2

    rm -rf "$tmp"
}

suite_run_quiet() {
    local tmp log body
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/ok_TEST.sh" <<'EOF'
suite_ok() {
    bts_pass "ok one"
    bts_pass "ok two"
}
EOF
    _bts_capture "$log" "${tmp}/ok_TEST.sh"
    _bts_expect_rc "pass exits 0" 0
    _bts_expect_empty "pass stdout empty" "$_BTS_OUT"
    if [[ "$_BTS_ERR" == "OK" ]]; then
        bts_pass "pass stderr is OK"
    else
        bts_fail "pass stderr=$(printf '%q' "$_BTS_ERR")"
    fi
    if [[ ! -f "$log" ]]; then
        bts_pass "pass deletes fail log"
    else
        bts_fail "pass left fail log"
    fi

    printf 'stale\n' >"$log"
    _bts_capture "$log" "${tmp}/ok_TEST.sh"
    if [[ ! -f "$log" ]]; then
        bts_pass "pass removes stale fail log"
    else
        bts_fail "stale fail log kept"
    fi

    _bts_write "${tmp}/bad_TEST.sh" <<'EOF'
suite_bad() {
    bts_pass "still counts"
    bts_fail "boom"
}
EOF
    _bts_capture "$log" "${tmp}/bad_TEST.sh"
    _bts_expect_rc "fail exits 1" 1
    _bts_expect_empty "fail stdout empty" "$_BTS_OUT"
    if [[ "$_BTS_ERR" == "FAIL 1 ${log}" ]]; then
        bts_pass "fail stderr is FAIL n path"
    else
        bts_fail "fail stderr=$(printf '%q' "$_BTS_ERR")"
    fi
    if [[ -f "$log" ]]; then
        body="$(cat "$log")"
        if [[ "$body" == failed=1* && "$body" == *"passed=1"* && "$body" == *"FAIL boom"* && "$body" != *"still counts"* ]]; then
            bts_pass "fail log has issues only"
        else
            bts_fail "fail log=$(printf '%q' "$body")"
        fi
    else
        bts_fail "fail log missing"
    fi

    _bts_capture "$log" "${tmp}/ok_TEST.sh" "${tmp}/bad_TEST.sh"
    _bts_expect_rc "mixed exits 1" 1
    if [[ "$_BTS_ERR" == "FAIL 1 ${log}" ]]; then
        bts_pass "mixed FAIL count is assertions"
    else
        bts_fail "mixed stderr=$(printf '%q' "$_BTS_ERR")"
    fi

    rm -rf "$tmp"
}

suite_run_discover() {
    local tmp log
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/setup_TEST.sh" <<'EOF'
suite_setup_only() {
    bts_fail "setup suite ran from dir"
}
EOF
    _bts_write "${tmp}/leaf/a_TEST.sh" <<'EOF'
suite_a() { bts_pass "a"; }
EOF
    _bts_write "${tmp}/leaf/b_TEST.sh" <<'EOF'
suite_b() { bts_pass "b"; }
EOF

    _bts_capture "$log" "$tmp"
    _bts_expect_rc "dir run skips setup_TEST.sh" 0
    if [[ "$_BTS_ERR" == "OK" ]]; then
        bts_pass "dir pass is OK"
    else
        bts_fail "dir stderr=$(printf '%q' "$_BTS_ERR")"
    fi

    _bts_write "${tmp}/onlysetup/setup_TEST.sh" <<'EOF'
# harness only
EOF
    _bts_capture "$log" "${tmp}/onlysetup"
    _bts_expect_rc "dir of only setup_TEST.sh exits 2" 2

    rm -rf "$tmp"
}

suite_run_setup() {
    local tmp log body
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/setup_TEST.sh" <<'EOF'
BTS_MARK=poison
EOF
    _bts_write "${tmp}/leaf/mark_TEST.sh" <<'EOF'
suite_mark() {
    if [[ -z "${BTS_MARK:-}" ]]; then
        bts_pass "setup_TEST.sh is not auto-sourced"
    else
        bts_fail "mark=${BTS_MARK}"
    fi
}
EOF

    _bts_capture "$log" "${tmp}/leaf/mark_TEST.sh"
    _bts_expect_rc "no walk-up setup" 0

    _bts_write "${tmp}/leaf/nosuite_TEST.sh" <<'EOF'
# no suite_* on purpose
EOF
    _bts_capture "$log" "${tmp}/leaf/nosuite_TEST.sh"
    _bts_expect_rc "no suite_* exits 1" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *"no suite_* functions"* ]]; then
        bts_pass "no suite_* is a FAIL"
    else
        bts_fail "no suite log=$(printf '%q' "$body")"
    fi

    rm -rf "$tmp"
}

suite_run_isolate() {
    local tmp log
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/pollute_TEST.sh" <<'EOF'
suite_pollute() {
    declare -g BTS_POLLUTE=1
    bts_pass "polluted self"
}
EOF
    _bts_write "${tmp}/clean_TEST.sh" <<'EOF'
suite_clean() {
    if [[ -n "${BTS_POLLUTE:-}" ]]; then
        bts_fail "saw BTS_POLLUTE"
    else
        bts_pass "isolated"
    fi
}
EOF

    _bts_capture "$log" "${tmp}/pollute_TEST.sh" "${tmp}/clean_TEST.sh"
    _bts_expect_rc "per-file isolate" 0

    rm -rf "$tmp"
}

suite_run_crash() {
    local tmp log body
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/crash_TEST.sh" <<'EOF'
suite_crash() {
    unset -v BTS_NO_SUCH
    echo "$BTS_NO_SUCH"
}
EOF
    _bts_capture "$log" "${tmp}/crash_TEST.sh"
    _bts_expect_rc "crash exits 1" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *$'\nCRASH rc='* ]]; then
        bts_pass "crash logged as CRASH"
    else
        bts_fail "crash log=$(printf '%q' "$body")"
    fi

    _bts_write "${tmp}/crashkeep_TEST.sh" <<'EOF'
suite_crashkeep() {
    bts_pass "before crash"
    unset -v BTS_NO_SUCH
    echo "$BTS_NO_SUCH"
}
EOF
    _bts_capture "$log" "${tmp}/crashkeep_TEST.sh"
    _bts_expect_rc "crash after pass exits 1" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == failed=1* && "$body" == *"passed=1"* && "$body" == *$'\nCRASH rc='* ]]; then
        bts_pass "crash keeps prior passes"
    else
        bts_fail "crashkeep log=$(printf '%q' "$body")"
    fi

    _bts_write "${tmp}/crashfail_TEST.sh" <<'EOF'
suite_crashfail() {
    bts_fail "boom"
    unset -v BTS_NO_SUCH
    echo "$BTS_NO_SUCH"
}
EOF
    _bts_capture "$log" "${tmp}/crashfail_TEST.sh"
    _bts_expect_rc "crash after fail exits 1" 1
    if [[ "$_BTS_ERR" == "FAIL 2 ${log}" ]]; then
        bts_pass "crash after fail is FAIL 2"
    else
        bts_fail "crashfail stderr=$(printf '%q' "$_BTS_ERR")"
    fi
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *"FAIL boom"* && "$body" == *$'\nCRASH rc='* ]]; then
        bts_pass "crash after fail keeps FAIL and CRASH"
    else
        bts_fail "crashfail log=$(printf '%q' "$body")"
    fi

    rm -rf "$tmp"
}

suite_run_errexit() {
    local tmp log body
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/nonzero_TEST.sh" <<'EOF'
suite_nonzero() {
    bts_pass "before"
    return 1
}
EOF
    _bts_capture "$log" "${tmp}/nonzero_TEST.sh"
    _bts_expect_rc "suite return 1 exits 1" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *"returned non-zero"* && "$body" != *$'\nCRASH rc='* ]]; then
        bts_pass "suite return 1 is FAIL not CRASH"
    else
        bts_fail "nonzero log=$(printf '%q' "$body")"
    fi

    _bts_write "${tmp}/cmdsub_TEST.sh" <<'EOF'
suite_cmdsub() {
    local got
    got=$(false)
    bts_pass "survived rc 1"
}
EOF
    _bts_capture "$log" "${tmp}/cmdsub_TEST.sh"
    _bts_expect_rc "cmdsub rc 1 does not crash" 0

    rm -rf "$tmp"
}

suite_run_format() {
    local tmp log
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/ok_TEST.sh" <<'EOF'
suite_ok() { bts_pass "visible"; }
EOF
    _BTS_RC=0
    local out err
    out="$(mktemp)"
    err="$(mktemp)"
    "$_BTS_RUN" -f --log "$log" "${tmp}/ok_TEST.sh" >"$out" 2>"$err" || _BTS_RC=$?
    _BTS_OUT="$(cat "$out")"
    _BTS_ERR="$(cat "$err")"

    _bts_expect_rc "format pass exits 0" 0
    if [[ "$_BTS_ERR" == *visible* && "$_BTS_ERR" == *"All tests passed"* && "$_BTS_ERR" == *"===="* ]]; then
        bts_pass "format prints pass, summary, equals borders"
    else
        bts_fail "format err=$(printf '%q' "$_BTS_ERR")"
    fi

    _BTS_RC=0
    BTS_COLOR=1 "$_BTS_RUN" -f --log "$log" "${tmp}/ok_TEST.sh" >"$out" 2>"$err" || _BTS_RC=$?
    _BTS_ERR="$(cat "$err")"
    if [[ "$_BTS_RC" -eq 0 && "$_BTS_ERR" == *$'\033[1;32mOK\033[0m'* ]]; then
        bts_pass "format colors OK when COLOR=1"
    else
        bts_fail "color err=$(printf '%q' "$_BTS_ERR")"
    fi
    rm -f "$out" "$err"

    rm -rf "$tmp"
}

suite_run_leak() {
    local tmp log body
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/ok_TEST.sh" <<'EOF'
suite_ok() {
    echo "product boom" >&2
    bts_pass "still asserts"
}
EOF
    _bts_capture "$log" "${tmp}/ok_TEST.sh"
    _bts_expect_rc "leaked stderr exits 1" 1
    if [[ "$_BTS_ERR" == "FAIL 1 ${log}" ]]; then
        bts_pass "leak is FAIL 1"
    else
        bts_fail "leak stderr=$(printf '%q' "$_BTS_ERR")"
    fi
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *$'\nLEAK\n'* && "$body" == *"product boom"* ]]; then
        bts_pass "leak log has the line"
    else
        bts_fail "leak log=$(printf '%q' "$body")"
    fi

    _BTS_RC=0
    local out err
    out="$(mktemp)"
    err="$(mktemp)"
    "$_BTS_RUN" -f --log "$log" "${tmp}/ok_TEST.sh" >"$out" 2>"$err" || _BTS_RC=$?
    _BTS_ERR="$(cat "$err")"
    if [[ "$_BTS_RC" -eq 1 && "$_BTS_ERR" == *"leaked: product boom"* ]]; then
        bts_pass "format prints leaked as FAIL"
    else
        bts_fail "format leak rc=$_BTS_RC err=$(printf '%q' "$_BTS_ERR")"
    fi
    rm -f "$out" "$err"

    _bts_write "${tmp}/swallowed_TEST.sh" <<'EOF'
suite_swallowed() {
    echo "expected" >/dev/null 2>&1
    bts_pass "quiet"
}
EOF
    _bts_capture "$log" "${tmp}/swallowed_TEST.sh"
    _bts_expect_rc "swallowed stderr is OK" 0

    _bts_write "${tmp}/indented_TEST.sh" <<'EOF'
suite_indented() {
    echo '  [ERROR] - product boom' >&2
    bts_pass "still asserts"
}
EOF
    _bts_capture "$log" "${tmp}/indented_TEST.sh"
    _bts_expect_rc "indented product [ERROR] is a leak" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *$'\nLEAK\n'* && "$body" == *'[ERROR] - product boom'* ]]; then
        bts_pass "indented [ERROR] is in the leak log"
    else
        bts_fail "indented leak log=$(printf '%q' "$body")"
    fi

    _bts_capture "$log" --debug "${tmp}/swallowed_TEST.sh"
    _bts_expect_rc "--debug does not leak" 0

    _bts_write "${tmp}/debug_TEST.sh" <<'EOF'
suite_debug() {
    bts_debug "probe"
    bts_pass "ok"
}
EOF
    _bts_capture "$log" --debug "${tmp}/debug_TEST.sh"
    _bts_expect_rc "--debug with bts_debug exits 0" 0
    if [[ "$_BTS_ERR" == *"DEBUG"*"probe"* && "$_BTS_ERR" == *$'\nOK' ]]; then
        bts_pass "--debug prints suite debug then OK"
    else
        bts_fail "debug stderr=$(printf '%q' "$_BTS_ERR")"
    fi

    _bts_capture "$log" "${tmp}/debug_TEST.sh"
    _bts_expect_rc "debug off is not a leak" 0
    if [[ "$_BTS_ERR" == "OK" ]]; then
        bts_pass "without --debug bts_debug is silent"
    else
        bts_fail "quiet debug stderr=$(printf '%q' "$_BTS_ERR")"
    fi

    rm -rf "$tmp"
}

_bts_run_as_root() {
    if [[ "$(id -u)" -eq 0 ]]; then
        "$@"
        return
    fi
    if unshare --user --map-root-user -- true >/dev/null 2>&1; then
        unshare --user --map-root-user -- "$@"
        return
    fi
    sudo -n -- "$@"
}

suite_run_leak_modes() {
    local tmp log mode
    local -a flags
    local out err
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/clean_TEST.sh" <<'EOF'
suite_clean() { bts_pass "clean"; }
EOF
    for mode in quiet format debug; do
        flags=()
        case "$mode" in
            format) flags=(-f) ;;
            debug) flags=(--debug) ;;
        esac
        out="$(mktemp)"
        err="$(mktemp)"
        _BTS_RC=0
        # Bash 4.3 treats an empty "${flags[@]}" as unbound when nounset is on.
        # shellcheck disable=SC2086
        "$_BTS_RUN" ${flags[@]+"${flags[@]}"} --log "$log" "${tmp}/clean_TEST.sh" >"$out" 2>"$err" || _BTS_RC=$?
        if [[ "$_BTS_RC" -eq 0 && ! -s "$out" ]]; then
            bts_pass "clean ${mode} stdout is empty"
        else
            bts_fail "clean ${mode} rc=${_BTS_RC} out=$(printf '%q' "$(cat "$out")")"
        fi
        rm -f "$out" "$err"
    done

    _bts_write "${tmp}/forged_out_TEST.sh" <<'EOF'
suite_forged_out() { printf '  [OK] forged\n'; bts_pass "still"; }
EOF
    _bts_write "${tmp}/forged_err_TEST.sh" <<'EOF'
suite_forged_err() { printf '  [OK] forged\n' >&2; bts_pass "still"; }
EOF
    _bts_write "${tmp}/blank_out_TEST.sh" <<'EOF'
suite_blank_out() { printf '\n'; bts_pass "still"; }
EOF
    _bts_write "${tmp}/blank_err_TEST.sh" <<'EOF'
suite_blank_err() { printf '\n' >&2; bts_pass "still"; }
EOF
    _bts_write "${tmp}/unterminated_out_TEST.sh" <<'EOF'
suite_unterminated_out() { printf 'tail'; bts_pass "still"; }
EOF
    _bts_write "${tmp}/unterminated_err_TEST.sh" <<'EOF'
suite_unterminated_err() { printf 'tail' >&2; bts_pass "still"; }
EOF
    _bts_write "${tmp}/nul_out_TEST.sh" <<'EOF'
suite_nul_out() { printf '\0'; bts_pass "still"; }
EOF
    _bts_write "${tmp}/nul_err_TEST.sh" <<'EOF'
suite_nul_err() { printf '\0' >&2; bts_pass "still"; }
EOF
    _bts_write "${tmp}/binary_out_TEST.sh" <<'EOF'
suite_binary_out() { printf 'a\0b'; bts_pass "still"; }
EOF
    _bts_write "${tmp}/binary_err_TEST.sh" <<'EOF'
suite_binary_err() { printf 'a\0b' >&2; bts_pass "still"; }
EOF
    for mode in quiet format debug; do
        flags=()
        case "$mode" in
            format) flags=(-f) ;;
            debug) flags=(--debug) ;;
        esac
        for name in forged_out forged_err blank_out blank_err unterminated_out unterminated_err nul_out nul_err binary_out binary_err; do
            # shellcheck disable=SC2086
            _bts_capture "$log" ${flags[@]+"${flags[@]}"} "${tmp}/${name}_TEST.sh"
            if [[ "$_BTS_RC" -eq 1 ]]; then
                bts_pass "${name} is a failure in ${mode}"
            else
                bts_fail "${name} ${mode} rc=${_BTS_RC} err=$(printf '%q' "$_BTS_ERR")"
            fi
            if grep -q '^LEAK$' "$log"; then
                bts_pass "${name} ${mode} is logged as LEAK"
            else
                bts_fail "${name} ${mode} log missing LEAK"
            fi
        done
    done

    rm -rf "$tmp"
}

suite_run_exit_account() {
    local tmp log body
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"

    _bts_write "${tmp}/silent_TEST.sh" <<EOF
suite_silent() {
    trap 'printf side > "${tmp}/silent.side"' EXIT
    bts_pass "ok"
}
EOF
    _bts_capture "$log" "${tmp}/silent_TEST.sh"
    _bts_expect_rc "silent EXIT handler still passes" 0
    if [[ "$(cat "${tmp}/silent.side" 2>/dev/null || true)" == "side" ]]; then
        bts_pass "silent EXIT handler ran"
    else
        bts_fail "silent EXIT handler did not run"
    fi

    _bts_write "${tmp}/replaced_TEST.sh" <<EOF
suite_replaced() {
    trap 'printf side > "${tmp}/replaced.side"; printf replaced\n' EXIT
    bts_pass "ok"
}
EOF
    _bts_capture "$log" "${tmp}/replaced_TEST.sh"
    _bts_expect_rc "EXIT handler output is a failure" 1
    if grep -q '^LEAK$' "$log" && grep -q 'replaced' "$log"; then
        bts_pass "EXIT handler output is a leak"
    else
        bts_fail "replaced leak log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi
    if [[ "$(cat "${tmp}/replaced.side" 2>/dev/null || true)" == "side" ]]; then
        bts_pass "printing EXIT handler still ran"
    else
        bts_fail "printing EXIT handler did not run"
    fi

    _bts_write "${tmp}/keep_TEST.sh" <<EOF
suite_keep() {
    bts_pass "ok"
    trap 'printf side > "${tmp}/keep.side"; bts_config[clean]=0; _bts_writeCounts' EXIT
}
EOF
    _bts_capture "$log" "${tmp}/keep_TEST.sh"
    _bts_expect_rc "chained counts writer keeps clean=1" 0
    if [[ "$(cat "${tmp}/keep.side" 2>/dev/null || true)" == "side" ]]; then
        bts_pass "chained EXIT handler ran"
    else
        bts_fail "chained EXIT handler did not run"
    fi

    _bts_write "${tmp}/chain_TEST.sh" <<'EOF'
suite_chain() {
    trap '_bts_writeCounts' EXIT
    bts_pass "kept"
    exit 0
}
EOF
    _bts_capture "$log" "${tmp}/chain_TEST.sh"
    _bts_expect_rc "chained exit is a crash" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == failed=1\ passed=1\ * && "$body" == *"CRASH rc=0"* ]]; then
        bts_pass "chained exit keeps the pass"
    else
        bts_fail "chain log=$(printf '%q' "$body")"
    fi

    _bts_write "${tmp}/raw_TEST.sh" <<'EOF'
suite_raw() {
    bts_pass "dropped"
    trap true EXIT
    exit 0
}
EOF
    _bts_capture "$log" "${tmp}/raw_TEST.sh"
    _bts_expect_rc "raw exit is a crash" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == failed=1\ passed=0\ * && "$body" == *"CRASH rc=0"* ]]; then
        bts_pass "raw exit drops the pass"
    else
        bts_fail "raw log=$(printf '%q' "$body")"
    fi

    _bts_write "${tmp}/badwrite_TEST.sh" <<EOF
suite_badwrite() {
    bts_pass "ok"
    rm -f "\${bts_config[counts_file]}"
    mkdir "\${bts_config[counts_file]}"
    trap 'printf side > "${tmp}/badwrite.side"' EXIT
}
EOF
    _bts_capture "$log" "${tmp}/badwrite_TEST.sh"
    _bts_expect_rc "failed counts write is a crash" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *"CRASH rc="* && "$body" != *"All tests passed"* ]]; then
        bts_pass "failed counts write is not a pass"
    else
        bts_fail "badwrite log=$(printf '%q' "$body")"
    fi
    if [[ "$(cat "${tmp}/badwrite.side" 2>/dev/null || true)" == "side" ]]; then
        bts_pass "failed counts write still runs the EXIT handler"
    else
        bts_fail "failed counts write suppressed the EXIT handler"
    fi

    _bts_write "${tmp}/blankexit_TEST.sh" <<'EOF'
suite_blankexit() {
    trap 'printf "\n"' EXIT
    exit 1
}
EOF
    _bts_capture "$log" "${tmp}/blankexit_TEST.sh"
    _bts_expect_rc "blank EXIT line is a crash" 1
    if grep -q '^CRASH rc=' "$log" && grep -qx '  ' "$log"; then
        bts_pass "blank EXIT line is kept in the crash record"
    else
        bts_fail "blankexit log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _bts_write "${tmp}/exit1_TEST.sh" <<'EOF'
suite_exit1() {
    bts_pass "ok"
    trap 'exit 1' EXIT
}
EOF
    _bts_capture "$log" "${tmp}/exit1_TEST.sh"
    _bts_expect_rc "silent EXIT exit 1 is not a pass" 1
    if grep -q '^CRASH rc=1$' "$log"; then
        bts_pass "silent EXIT exit 1 is a crash"
    else
        bts_fail "exit1 log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _bts_write "${tmp}/exit7_TEST.sh" <<'EOF'
suite_exit7() {
    bts_pass "ok"
    trap 'exit 7' EXIT
}
EOF
    _bts_capture "$log" "${tmp}/exit7_TEST.sh"
    _bts_expect_rc "silent EXIT exit 7 is not a pass" 1
    if grep -q '^CRASH rc=7$' "$log"; then
        bts_pass "silent EXIT exit 7 is a crash"
    else
        bts_fail "exit7 log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _bts_write "${tmp}/signal_TEST.sh" <<'EOF'
suite_signal() {
    bts_pass "ok"
    trap 'kill -TERM $$' EXIT
}
EOF
    _bts_capture "$log" "${tmp}/signal_TEST.sh"
    # Bash 5.2 and newer report kill -TERM $$ inside an EXIT trap as 143.
    # Older Bash keeps the status the shell already had, which here is 0.
    # That limit is the EXIT trap, not a signal delivered by another process.
    if ((BASH_VERSINFO[0] > 5 || (BASH_VERSINFO[0] == 5 && BASH_VERSINFO[1] >= 2))); then
        _bts_expect_rc "signal after accounting is not a pass" 1
        if grep -q '^CRASH rc=143$' "$log"; then
            bts_pass "signal after accounting is a crash"
        else
            bts_fail "signal log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
        fi
    else
        _bts_expect_rc "EXIT kill is not a signal status before Bash 5.2" 0
        if [[ "$_BTS_ERR" == "OK" && ! -f "$log" ]]; then
            bts_pass "EXIT kill keeps status 0 before Bash 5.2"
        else
            bts_fail "signal before 5.2 rc=${_BTS_RC} err=$(printf '%q' "$_BTS_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
        fi
    fi

    _bts_write "${tmp}/external_TEST.sh" <<'EOF'
suite_external() {
    bts_pass "ok"
    ( sleep 0.2; kill -TERM $$ ) &
    sleep 5
}
EOF
    _bts_capture "$log" "${tmp}/external_TEST.sh"
    _bts_expect_rc "external signal after accounting is not a pass" 1
    if grep -q '^CRASH rc=143$' "$log"; then
        bts_pass "external signal after accounting is a crash"
    else
        bts_fail "external signal log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _bts_write "${tmp}/handlerfail_TEST.sh" <<'EOF'
suite_handlerfail() {
    bts_pass "before"
    trap 'bts_fail "from handler"' EXIT
}
EOF
    _bts_capture "$log" "${tmp}/handlerfail_TEST.sh"
    _bts_expect_rc "EXIT assertion fails the run" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *"FAIL from handler"* && "$body" != *"CRASH rc="* ]]; then
        bts_pass "EXIT assertion is counted and is not a crash"
    else
        bts_fail "handlerfail log=$(printf '%q' "$body")"
    fi

    _bts_write "${tmp}/handlerexit_TEST.sh" <<'EOF'
suite_handlerexit() {
    bts_pass "before"
    trap 'bts_fail "from handler"; exit 1' EXIT
}
EOF
    _bts_capture "$log" "${tmp}/handlerexit_TEST.sh"
    _bts_expect_rc "EXIT assertion then exit 1 fails the run" 1
    body="$(cat "$log" 2>/dev/null || true)"
    if [[ "$body" == *"FAIL from handler"* && "$body" != *"CRASH rc="* ]]; then
        bts_pass "EXIT assertion then exit 1 stays an assertion failure"
    else
        bts_fail "handlerexit log=$(printf '%q' "$body")"
    fi

    rm -rf "$tmp"
}

suite_run_order() {
    local tmp log
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"
    _bts_write "${tmp}/order_TEST.sh" <<EOF
suite_z() { printf z >> "${tmp}/order"; bts_pass z; }
suite_a() { printf a >> "${tmp}/order"; bts_pass a; }
EOF
    _bts_capture "$log" "${tmp}/order_TEST.sh"
    _bts_expect_rc "sorted suites pass" 0
    if [[ "$(cat "${tmp}/order")" == "az" ]]; then
        bts_pass "suite_z then suite_a runs as a then z"
    else
        bts_fail "order=$(printf '%q' "$(cat "${tmp}/order" 2>/dev/null || true)")"
    fi
    rm -rf "$tmp"
}

suite_run_find_fail() {
    local tmp log real_find root_rc id_got
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"
    real_find="$(command -v find)"
    mkdir -p "${tmp}/bin"
    cat >"${tmp}/bin/find" <<EOF
#!/usr/bin/env bash
printf '%s\\n' "\$*" >> "${tmp}/find.args"
exec "${real_find}" "\$@"
EOF
    chmod +x "${tmp}/bin/find"

    PATH="${tmp}/bin:${PATH}" _bts_capture "$log" "${tmp}/missing-start"
    _bts_expect_rc "missing start path fails discovery" 2
    if [[ -s "${tmp}/find.args" ]]; then
        bts_pass "missing start path runs find"
    else
        bts_fail "find was not executed"
    fi

    rm -f "${tmp}/find.args" "${tmp}/euid" "${tmp}/which-find"
    root_rc=0
    # Pass PATH inside the namespace. unshare does not keep the caller's PATH.
    _bts_run_as_root /usr/bin/env "PATH=${tmp}/bin:${PATH}" bash -c "id -u > '${tmp}/euid'; command -v find > '${tmp}/which-find'; exec '${_BTS_RUN}' --log '${log}' '${tmp}/missing-root'" >"${tmp}/root.out" 2>"${tmp}/root.err" || root_rc=$?
    id_got="$(cat "${tmp}/euid" 2>/dev/null || true)"
    if [[ "$id_got" == 0 && "$root_rc" -ne 0 && -s "${tmp}/find.args" ]]; then
        bts_pass "root discovery fails on a missing start path"
    else
        bts_fail "root proof rc=${root_rc} euid=$(printf '%q' "$id_got") find=$(printf '%q' "$(cat "${tmp}/which-find" 2>/dev/null || true)") args=$(printf '%q' "$(cat "${tmp}/find.args" 2>/dev/null || true)") err=$(printf '%q' "$(cat "${tmp}/root.err" 2>/dev/null || true)")"
    fi

    rm -rf "$tmp"
}

suite_run_sort_fail() {
    local tmp log
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"
    mkdir -p "${tmp}/bin"
    cat >"${tmp}/bin/sort" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
    chmod +x "${tmp}/bin/sort"
    _bts_write "${tmp}/ran_TEST.sh" <<EOF
suite_ran() { printf ran > "${tmp}/ran"; bts_pass ran; }
EOF
    PATH="${tmp}/bin:${PATH}" _bts_capture "$log" "${tmp}/ran_TEST.sh"
    if [[ "$_BTS_RC" -ne 0 && ! -f "${tmp}/ran" ]]; then
        bts_pass "failed sort does not pass with zero suites"
    else
        bts_fail "sort fail rc=${_BTS_RC} ran=$(printf '%q' "$(cat "${tmp}/ran" 2>/dev/null || true)")"
    fi
    rm -rf "$tmp"
}

suite_run_find_partial() {
    local tmp log real_find
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"
    real_find="$(command -v find)"
    mkdir -p "${tmp}/tree" "${tmp}/bin"
    _bts_write "${tmp}/tree/ok_TEST.sh" <<EOF
suite_ok() { printf ran > "${tmp}/ran"; bts_pass ok; }
EOF
    cat >"${tmp}/bin/find" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "${tmp}/tree" ]]; then
    printf '%s\n' "${tmp}/tree/ok_TEST.sh"
    exit 1
fi
exec "${real_find}" "\$@"
EOF
    chmod +x "${tmp}/bin/find"
    PATH="${tmp}/bin:${PATH}" _bts_capture "$log" "${tmp}/tree"
    if [[ "$_BTS_RC" -ne 0 && ! -f "${tmp}/ran" ]]; then
        bts_pass "partial find failure does not run the listed file"
    else
        bts_fail "partial find rc=${_BTS_RC} ran=$(printf '%q' "$(cat "${tmp}/ran" 2>/dev/null || true)") err=$(printf '%q' "$_BTS_ERR")"
    fi
    rm -rf "$tmp"
}
