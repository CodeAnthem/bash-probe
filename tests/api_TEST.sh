#!/usr/bin/env bash
# BashProbe API. Failure paths run in a child so this file's own failures stay explicit.

_API_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
_API_RUN="${_API_ROOT}/src/main.sh"

_api_capture() {
    local log="$1"
    shift
    local out err
    out="$(mktemp)"
    err="$(mktemp)"
    _API_RC=0
    "$_API_RUN" --log "$log" "$@" >"$out" 2>"$err" || _API_RC=$?
    _API_OUT="$(cat "$out")"
    _API_ERR="$(cat "$err")"
    rm -f "$out" "$err"
}

_api_write() {
    mkdir -p "$(dirname "$1")"
    cat >"$1"
}

_api_eq_rc() {
    local name="$1" want="$2"
    if [[ "$_API_RC" -eq "$want" ]]; then
        bts_pass "$name"
    else
        bts_fail "$name rc=${_API_RC} out=$(printf '%q' "$_API_OUT") err=$(printf '%q' "$_API_ERR")"
    fi
}

_api_off() {
    case $- in
        *e*) return 9 ;;
    esac
    false
    return 0
}

_api_pipe() { false | true; }

_api_args() {
    [[ $# -eq 2 && $1 == 'a b' && $2 == 'c d' ]]
    printf '%s' "$1"
    return 3
}

_api_nl() {
    printf 'a\n\n'
    printf 'e\n' >&2
    return 4
}

_api_empty() { return 7; }

_api_ws() { printf ' \t\n'; }

_api_bump() {
    _API_N=$((${_API_N:-0} + 1))
    printf x
    return 2
}

suite_api() {
    local tmp log out err rc dir before after
    tmp="$(mktemp -d)"
    log="${tmp}/fail.log"
    _API_N=0

    before="$(trap -p EXIT)"
    assert_eq $'a\nb\n' $'a\nb\n' "multiline"
    assert_eq "" "" "empty equal"
    assert_eq $' \t' $' \t' "whitespace equal"
    assert_ne " a" "a" "padding differs"
    assert_ne "" "x" "empty differs"
    assert_rc 0 "errexit is off in the subject" _api_off
    assert_rc 1 "pipefail still applies" _api_pipe
    assert_rc 00 "leading zeros are the same status" true
    assert_capture out err rc -- _api_nl
    if [[ "$out" == $'a\n\n' && "$err" == $'e\n' && "$rc" == 4 ]]; then
        bts_pass "capture keeps streams and a trailing newline"
    else
        bts_fail "capture out=$(printf '%q' "$out") err=$(printf '%q' "$err") rc=${rc}"
    fi
    assert_capture out err rc -- _api_empty
    if [[ -z "$out" && -z "$err" && "$rc" == 7 ]]; then
        bts_pass "empty capture keeps a non-zero status"
    else
        bts_fail "empty capture out=$(printf '%q' "$out") err=$(printf '%q' "$err") rc=${rc}"
    fi
    assert_capture out err rc -- _api_ws
    if [[ "$out" == $' \t\n' && -z "$err" && "$rc" == 0 ]]; then
        bts_pass "capture keeps whitespace"
    else
        bts_fail "ws capture out=$(printf '%q' "$out")"
    fi
    assert_capture out err rc -- _api_args 'a b' 'c d'
    if [[ "$out" == 'a b' && "$rc" == 3 ]]; then
        bts_pass "capture keeps command arguments"
    else
        bts_fail "args out=$(printf '%q' "$out") rc=${rc}"
    fi
    assert_capture out err rc -- _api_bump
    if [[ "${_API_N}" == 1 && "$out" == x && "$rc" == 2 ]]; then
        bts_pass "capture runs in this shell"
    else
        bts_fail "bump n=${_API_N} out=$(printf '%q' "$out") rc=${rc}"
    fi
    bts_fixture dir
    if [[ -n "$dir" && -d "$dir" && "$dir" == "${BTS_WORK}/"* ]]; then
        bts_pass "fixture is under BTS_WORK"
    else
        bts_fail "fixture dir=$(printf '%q' "${dir:-}") work=$(printf '%q' "${BTS_WORK:-}")"
    fi
    after="$(trap -p EXIT)"
    if [[ "$before" == "$after" && "$after" == "trap -- '_bts_writeCounts' EXIT" ]]; then
        bts_pass "helpers do not replace EXIT"
    else
        bts_fail "trap was $(printf '%q' "$after")"
    fi
    case $- in
        *e*) bts_fail "direct suite turned errexit on" ;;
        *) bts_pass "direct suite left errexit off" ;;
    esac

    _api_write "${tmp}/cont_TEST.sh" <<EOF
suite_cont() {
    set -e
    assert_eq 1 2 "bad"
    printf continued > "${tmp}/continued"
    assert_rc 1 "false continues" false
    printf still > "${tmp}/still"
    case \$- in
        *e*) printf E > "${tmp}/eflag" ;;
        *) printf e > "${tmp}/eflag" ;;
    esac
}
EOF
    _api_capture "$log" "${tmp}/cont_TEST.sh"
    _api_eq_rc "a failed assert does not abort the file" 1
    if [[ "$(cat "${tmp}/continued" 2>/dev/null || true)" == continued && "$(cat "${tmp}/still" 2>/dev/null || true)" == still && "$(cat "${tmp}/eflag" 2>/dev/null || true)" == E ]]; then
        bts_pass "set -e stays on and later asserts run"
    else
        bts_fail "continuation markers missing"
    fi
    if [[ "$_API_OUT" == "" && "$(cat "$log")" == *"bad expected"* && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "failed assert is a failure, not a crash"
    else
        bts_fail "cont log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/order_TEST.sh" <<EOF
bts_setup() { printf s >> "${tmp}/order"; }
bts_teardown() { printf t >> "${tmp}/order"; }
suite_a() { printf u >> "${tmp}/order"; bts_pass ran; }
EOF
    _api_capture "$log" "${tmp}/order_TEST.sh"
    _api_eq_rc "setup suite teardown passes" 0
    if [[ "$(cat "${tmp}/order")" == sut ]]; then
        bts_pass "setup, suite, teardown is the order"
    else
        bts_fail "order=$(printf '%q' "$(cat "${tmp}/order" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/setup_fail_TEST.sh" <<EOF
bts_setup() { printf s >> "${tmp}/sorder"; return 4; }
bts_teardown() { printf t >> "${tmp}/sorder"; }
suite_a() { printf u >> "${tmp}/sorder"; bts_pass ran; }
EOF
    _api_capture "$log" "${tmp}/setup_fail_TEST.sh"
    _api_eq_rc "failing setup fails the file" 1
    if [[ "$(cat "${tmp}/sorder")" == st && "$(cat "$log")" == *"bts_setup returned 4"* && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "failing setup skips suites and still runs teardown"
    else
        bts_fail "setup order=$(printf '%q' "$(cat "${tmp}/sorder" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/td_fail_TEST.sh" <<EOF
bts_teardown() { return 9; }
suite_a() { bts_pass ok; }
EOF
    _api_capture "$log" "${tmp}/td_fail_TEST.sh"
    _api_eq_rc "failing teardown fails the file" 1
    if [[ "$(cat "$log")" == failed=1\ passed=1\ * && "$(cat "$log")" == *"bts_teardown returned 9"* && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "teardown failure keeps the pass and is not a crash"
    else
        bts_fail "teardown log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/exit_TEST.sh" <<EOF
bts_teardown() { printf t > "${tmp}/tore"; rm -f "${tmp}/keep"; }
suite_a() {
    bts_fixture dir
    printf '%s\n' "\$dir" > "${tmp}/epath"
    printf kept > "${tmp}/keep"
    exit 0
}
EOF
    _api_capture "$log" "${tmp}/exit_TEST.sh"
    _api_eq_rc "exit before return is a failure" 1
    if [[ ! -f "${tmp}/tore" && "$(cat "${tmp}/keep")" == kept && ! -d "$(cat "${tmp}/epath")" && "$(cat "$log")" == *"CRASH rc=0"* ]]; then
        bts_pass "exit skips teardown and the parent still removes the fixture"
    else
        bts_fail "exit cleanup tore=$(printf '%q' "$(cat "${tmp}/tore" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/keep_TEST.sh" <<EOF
bts_teardown() { rm -f "${tmp}/keep"; }
suite_a() {
    local dir
    bts_fixture dir
    printf '%s\n' "\$dir" > "${tmp}/kpath"
    printf kept > "${tmp}/keep"
    bts_pass ok
}
EOF
    _api_capture "$log" "${tmp}/keep_TEST.sh"
    _api_eq_rc "teardown cleanup passes" 0
    if [[ ! -e "${tmp}/keep" && ! -d "$(cat "${tmp}/kpath")" ]]; then
        bts_pass "teardown removes its resource and the parent removes the fixture"
    else
        bts_fail "keep cleanup left files"
    fi

    _api_write "${tmp}/pass_TEST.sh" <<'EOF'
suite_a() {
    bts_pass before
    trap 'bts_pass "from handler"' EXIT
    bts_fail boom
}
EOF
    _api_capture "$log" "${tmp}/pass_TEST.sh"
    _api_eq_rc "handler pass is a failure only because of bts_fail" 1
    if [[ "$(cat "$log")" == failed=1\ passed=2\ * && "$(cat "$log")" == *"FAIL boom"* && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "bts_pass in an EXIT handler is counted"
    else
        bts_fail "handler pass log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/ro_TEST.sh" <<'EOF'
suite_a() {
    bts_pass before
    trap 'chmod a-w "${bts_config[counts_file]}"; bts_pass late' EXIT
}
EOF
    _api_capture "$log" "${tmp}/ro_TEST.sh"
    _api_eq_rc "a failed counts refresh fails the file" 1
    if [[ "$_API_ERR" != OK && "$_API_OUT" == "" && "$(cat "$log")" == *"CRASH rc=3"* ]]; then
        bts_pass "a failed counts refresh is a crash"
    else
        bts_fail "refresh log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)") err=$(printf '%q' "$_API_ERR")"
    fi

    local spec body
    for spec in extra missing dup clean2 huge; do
        case "$spec" in
            extra) body='printf "passed=1\nfailed=0\nclean=1\nextra=1\n"' ;;
            missing) body='printf "passed=1\nclean=1\n"' ;;
            dup) body='printf "passed=1\npassed=0\nfailed=0\nclean=1\n"' ;;
            clean2) body='printf "passed=1\nfailed=0\nclean=2\n"' ;;
            huge) body='printf "passed=999999999999999999999\nfailed=0\nclean=1\n"' ;;
        esac
        _api_write "${tmp}/mal_TEST.sh" <<EOF
suite_a() {
    trap '${body} > "\${bts_config[counts_file]}"' EXIT
    exit 0
}
EOF
        _api_capture "$log" "${tmp}/mal_TEST.sh"
        if [[ "$_API_RC" -eq 1 && "$(cat "$log")" == *"CRASH rc=0"* && "$_API_ERR" != OK ]]; then
            bts_pass "malformed counts ${spec} are a crash"
        else
            bts_fail "malformed ${spec} rc=${_API_RC} log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
        fi
    done

    _api_write "${tmp}/abort_TEST.sh" <<EOF
inner() { set -e; false; printf no > "${tmp}/abort-no"; return 0; }
bts_teardown() { printf t > "${tmp}/abort-td"; }
suite_a() { assert_rc 0 "nope" inner; printf after > "${tmp}/abort-after"; }
EOF
    _api_capture "$log" "${tmp}/abort_TEST.sh"
    _api_eq_rc "subject errexit aborts the process" 1
    if [[ ! -e "${tmp}/abort-no" && ! -e "${tmp}/abort-after" && ! -e "${tmp}/abort-td" && "$(cat "$log")" == *"CRASH rc=1"* ]]; then
        bts_pass "enabling errexit inside the subject can abort"
    else
        bts_fail "abort log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/bad_TEST.sh" <<EOF
mark() { printf x > "${tmp}/touched"; }
suite_a() {
    assert_capture o e r --
    assert_capture bts_cap_out e2 r2 -- mark
    assert_capture o o r3 -- mark
    assert_eq 1 1 extra more
    assert_rc no "lab" mark
    assert_rc 0 "" true
    printf continued > "${tmp}/bad-cont"
}
EOF
    _api_capture "$log" "${tmp}/bad_TEST.sh"
    _api_eq_rc "bad helper arguments fail the file" 1
    if [[ ! -e "${tmp}/touched" && "$(cat "${tmp}/bad-cont" 2>/dev/null || true)" == continued ]]; then
        bts_pass "bad arguments do not run the command and do not abort"
    else
        bts_fail "bad args ran the command or aborted"
    fi
    local text
    text="$(cat "$log")"
    if [[ "$text" == *"missing command"* && "$text" == *"refused variable name"* && "$text" == *"different names"* && "$text" == *"want 2 or 3"* && "$text" == *"not an unsigned integer"* && "$text" == *"label is empty"* ]]; then
        bts_pass "bad arguments name the problem"
    else
        bts_fail "bad arg log=$(printf '%q' "$text")"
    fi

    _api_write "${tmp}/nul_TEST.sh" <<EOF
emit() { printf 'a\\0b'; printf 'c\\0' >&2; return 5; }
suite_a() {
    local out=KEEP err=KEEP rc=KEEP
    assert_capture out err rc -- emit
    printf '%q %q %s\n' "\$out" "\$err" "\$rc" > "${tmp}/nul-oracle"
}
EOF
    _api_capture "$log" "${tmp}/nul_TEST.sh"
    _api_eq_rc "NUL capture fails the file" 1
    if [[ "$(cat "${tmp}/nul-oracle")" == "KEEP KEEP KEEP" && "$(cat "$log")" == *"stdout contained a NUL"* && "$(cat "$log")" == *"stderr contained a NUL"* && "$(cat "$log")" == *"(status 5)"* ]]; then
        bts_pass "NUL leaves the variables unchanged"
    else
        bts_fail "nul oracle=$(printf '%q' "$(cat "${tmp}/nul-oracle" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/leak_TEST.sh" <<'EOF'
suite_a() { assert_rc 0 "prints" printf hi; }
EOF
    _api_capture "$log" "${tmp}/leak_TEST.sh"
    _api_eq_rc "assert_rc does not hide output" 1
    if [[ "$(cat "$log")" == *"LEAK"* && "$(cat "$log")" == *hi* ]]; then
        bts_pass "assert_rc leaves command output as a leak"
    else
        bts_fail "rc leak log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/nosuite_TEST.sh" <<EOF
bts_teardown() { printf t > "${tmp}/nosuite-td"; }
EOF
    _api_capture "$log" "${tmp}/nosuite_TEST.sh"
    _api_eq_rc "a file with no suite fails" 1
    if [[ ! -e "${tmp}/nosuite-td" && "$(cat "$log")" == *"no suite_"* ]]; then
        bts_pass "no suite does not run teardown"
    else
        bts_fail "nosuite ran teardown"
    fi

    rm -rf "$tmp"
}
