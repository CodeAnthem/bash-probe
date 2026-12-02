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

_api_rc_inner() {
    assert_rc 1 "inner-ok" false
    return 0
}

_api_cap_inner() {
    local nout="" nerr="" nrc=""
    assert_capture nout nerr nrc -- printf 'in'
    [[ "$nrc" == 0 && -z "$nerr" ]] || return 1
    printf '%s' "$nout"
    printf 'E' >&2
    return 8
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
    assert_rc 0 "outer-ok" _api_rc_inner
    assert_capture out err rc -- _api_cap_inner
    if [[ "$out" == in && "$err" == E && "$rc" == 8 ]]; then
        bts_pass "nested capture keeps the outer streams"
    else
        bts_fail "nested capture out=$(printf '%q' "$out") err=$(printf '%q' "$err") rc=${rc}"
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
    assert_capture BTS_WORK e2 r2 -- mark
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

    _api_write "${tmp}/nest_TEST.sh" <<EOF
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
    printf '%s|%s|%s\n' "\$out" "\$err" "\$rc" > "${tmp}/nest-oracle"
}
EOF
    _api_capture "$log" -f "${tmp}/nest_TEST.sh"
    _api_eq_rc "nested assert_rc fails the outer call" 1
    if [[ "$(grep -c '\[OK\] inner$' <<<"$_API_ERR")" == 1 && "$_API_ERR" == *"outer expected status 0 got 1"* && "$(cat "$log")" == *"outer expected status 0 got 1"* && "$(cat "$log")" != *"inner expected"* && "$(cat "${tmp}/nest-oracle")" == 'Z::0||9' ]]; then
        bts_pass "nested assert_rc keeps the outer label and the inner capture"
    else
        bts_fail "nest err=$(printf '%q' "$_API_ERR") oracle=$(printf '%q' "$(cat "${tmp}/nest-oracle" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/hook_TEST.sh" <<EOF
bts_setup() {
    assert_rc 0 "setup-inner" false
    return 0
}
suite_a() { printf ran > "${tmp}/hook-ran"; bts_pass suite; }
bts_teardown() { assert_rc 0 "td-inner" true; return 0; }
EOF
    _api_capture "$log" "${tmp}/hook_TEST.sh"
    _api_eq_rc "a nested assertion does not replace the hook status" 1
    if [[ "$(cat "${tmp}/hook-ran")" == ran && "$(cat "$log")" == *"setup-inner expected status 0 got 1"* && "$(cat "$log")" != *"bts_setup returned"* && "$(cat "$log")" != *"bts_teardown returned"* && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "setup still returns 0 after an inner assertion"
    else
        bts_fail "hook log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/dest_TEST.sh" <<EOF
mark() { printf x > "${tmp}/dest-ran"; }
say() { printf '%s\n' "\$1" >> "${tmp}/dest-oracle"; }
try_ro() { local -r out=KEEP; local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\$out" == KEEP && "\$err" == KEEP && "\$rc" == KEEP ]] && say ro-kept; }
try_int() { local -i out=4; local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\$out" == 4 && "\$err" == KEEP && "\$rc" == KEEP ]] && say int-kept; }
try_lower() { local -l out=Ab; local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\$out" == ab && "\$err" == KEEP && "\$rc" == KEEP ]] && say lower-kept; }
try_upper() { local -u out=Ab; local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\$out" == AB && "\$err" == KEEP && "\$rc" == KEEP ]] && say upper-kept; }
try_arr() { local -a out=(keep); local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\${out[0]}" == keep && \${#out[@]} == 1 ]] && say arr-kept; }
try_map() { local -A out=([k]=keep); local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\${out[k]}" == keep ]] && say map-kept; }
try_ref() { local cell=KEEP; local -n out=cell; local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\$cell" == KEEP && "\$err" == KEEP && "\$rc" == KEEP ]] && say ref-kept; }
try_chain() { local cell=KEEP; local -n mid=cell; local -n out=mid; local err=KEEP rc=KEEP; assert_capture out err rc -- mark; [[ "\$cell" == KEEP ]] && say chain-kept; }
try_cycle() { local -n left=right; local -n right=left; local rc=KEEP; assert_capture left right rc -- mark; [[ "\$rc" == KEEP ]] && say cycle-kept; }
try_same() { local cell=KEEP; local -n out=cell; local -n err=cell; local rc=KEEP; assert_capture out err rc -- mark; [[ "\$cell" == KEEP && "\$rc" == KEEP ]] && say same-kept; }
try_ifs() { local err=KEEP rc=KEEP old="\$IFS"; assert_capture IFS err rc -- mark; [[ "\$IFS" == "\$old" && "\$err" == KEEP ]] && say ifs-kept; }
try_uid() { local err=KEEP rc=KEEP old="\$UID"; assert_capture UID err rc -- mark; [[ "\$UID" == "\$old" ]] && say uid-kept; }
try_pwd() { local err=KEEP rc=KEEP old="\$PWD"; assert_capture PWD err rc -- mark; [[ "\$PWD" == "\$old" ]] && say pwd-kept; }
try_fix() {
    local -r dir=KEEP
    local before=0 after=0 d
    shopt -s nullglob
    for d in "\$BTS_WORK"/fixture.*; do before=\$((before + 1)); done
    bts_fixture dir
    for d in "\$BTS_WORK"/fixture.*; do after=\$((after + 1)); done
    shopt -u nullglob
    [[ "\$dir" == KEEP && "\$before" == "\$after" ]] && say fix-kept
}
suite_dest() {
    try_ro; try_int; try_lower; try_upper; try_arr; try_map
    try_ref; try_chain; try_cycle; try_same
    try_ifs; try_uid; try_pwd; try_fix
    assert_capture bts_config err rc -- mark
    assert_capture _bts_label err rc -- mark
    assert_capture BTS_WORK err rc -- mark
    say reserved-done
}
EOF
    _api_capture "$log" "${tmp}/dest_TEST.sh"
    _api_eq_rc "refused destinations fail the file" 1
    if [[ ! -e "${tmp}/dest-ran" && "$(cat "${tmp}/dest-oracle")" == $'ro-kept\nint-kept\nlower-kept\nupper-kept\narr-kept\nmap-kept\nref-kept\nchain-kept\ncycle-kept\nsame-kept\nifs-kept\nuid-kept\npwd-kept\nfix-kept\nreserved-done' ]]; then
        bts_pass "refused destinations do not run or change the variable"
    else
        bts_fail "dest oracle=$(printf '%q' "$(cat "${tmp}/dest-oracle" 2>/dev/null || true)") ran=$(printf '%q' "$(cat "${tmp}/dest-ran" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/export_TEST.sh" <<'EOF'
suite_export() {
    local out="" err="" rc=""
    export out err rc
    assert_capture out err rc -- printf 'ex'
    if [[ "$out" == ex && -z "$err" && "$rc" == 0 ]]; then
        bts_pass "exported scalars are destinations"
    else
        bts_fail "export out=$(printf '%q' "$out") err=$(printf '%q' "$err") rc=${rc}"
    fi
}
EOF
    _api_capture "$log" "${tmp}/export_TEST.sh"
    _api_eq_rc "an exported scalar is a destination" 0

    _api_write "${tmp}/noread_TEST.sh" <<EOF
poison() { chmod a-r "\${BTS_WORK}"/cap.*; printf hi; }
suite_noread() {
    local out=KEEP err=KEEP rc=KEEP
    assert_capture out err rc -- poison
    printf '%s|%s|%s\n' "\$out" "\$err" "\$rc" > "${tmp}/noread-oracle"
}
EOF
    _api_capture "$log" "${tmp}/noread_TEST.sh"
    _api_eq_rc "an unreadable capture is a failure" 1
    if [[ "$(cat "${tmp}/noread-oracle")" == 'KEEP|KEEP|KEEP' && "$(cat "$log")" == *"could not read the captured output"* && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "a failed capture read does not assign or pass"
    else
        bts_fail "noread oracle=$(printf '%q' "$(cat "${tmp}/noread-oracle" 2>/dev/null || true)") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/nowork_TEST.sh" <<EOF
mark() { printf x > "${tmp}/nowork-ran"; }
suite_nowork() {
    chmod a-w "\$BTS_WORK"
    assert_capture out err rc -- mark
    chmod u+w "\$BTS_WORK"
}
EOF
    _api_capture "$log" "${tmp}/nowork_TEST.sh"
    _api_eq_rc "an unwritable capture directory fails the file" 1
    if [[ ! -e "${tmp}/nowork-ran" && "$(cat "$log")" == *"could not create stdout capture"* ]]; then
        bts_pass "capture storage is created before the command"
    else
        bts_fail "nowork log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/max_TEST.sh" <<'EOF'
suite_max() { bts_config[failed]=9223372036854775807; }
EOF
    _api_capture "$log" "${tmp}/max_TEST.sh"
    _api_eq_rc "the maximum counter is a failure" 1
    if [[ "$_API_ERR" == FAIL\ 9223372036854775807\ * && "$(cat "$log")" == failed=9223372036854775807\ * && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "the maximum accepted count is kept"
    else
        bts_fail "max err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/max1_TEST.sh" <<'EOF'
suite_max1() {
    trap 'printf "passed=0\nfailed=9223372036854775808\nclean=1\n" > "${bts_config[counts_file]}"' EXIT
}
EOF
    _api_capture "$log" "${tmp}/max1_TEST.sh"
    _api_eq_rc "one past the maximum is a crash" 1
    if [[ "$_API_ERR" != OK && "$(cat "$log")" == *"CRASH rc="* ]]; then
        bts_pass "the maximum plus one is not a success"
    else
        bts_fail "max1 err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/leakmax_TEST.sh" <<'EOF'
suite_leakmax() { bts_config[failed]=9223372036854775807; printf x; }
EOF
    _api_capture "$log" "${tmp}/leakmax_TEST.sh"
    _api_eq_rc "a leak at the maximum is not a success" 1
    if [[ "$_API_ERR" != OK && "$(cat "$log")" == *"LEAK"* && "$(cat "$log")" == *"ACCOUNTING overflow"* ]]; then
        bts_pass "a leak does not wrap the failure count"
    else
        bts_fail "leakmax err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/a_max_TEST.sh" <<'EOF'
suite_amax() { bts_config[failed]=9223372036854775807; }
EOF
    _api_write "${tmp}/b_die_TEST.sh" <<'EOF'
suite_bdie() { exit 7; }
EOF
    _api_capture "$log" "${tmp}/a_max_TEST.sh" "${tmp}/b_die_TEST.sh"
    _api_eq_rc "a crash at the maximum is not a success" 1
    if [[ "$_API_ERR" != OK && "$(cat "$log")" == *"CRASH rc=7"* && "$(cat "$log")" == *"ACCOUNTING overflow"* ]]; then
        bts_pass "a crash does not wrap the failure count"
    else
        bts_fail "crmax err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/pmax_TEST.sh" <<'EOF'
suite_pmax() { bts_config[passed]=9223372036854775807; bts_pass one; }
EOF
    _api_capture "$log" "${tmp}/pmax_TEST.sh"
    _api_eq_rc "a pass at the maximum is not a success" 1
    if [[ "$_API_ERR" != OK && "$(cat "$log")" == *"CRASH rc="* ]]; then
        bts_pass "a pass does not wrap the pass count"
    else
        bts_fail "pmax err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/fmax_TEST.sh" <<'EOF'
suite_fmax() { bts_config[failed]=9223372036854775807; bts_fail more; }
EOF
    _api_capture "$log" "${tmp}/fmax_TEST.sh"
    _api_eq_rc "a failure at the maximum is not a success" 1
    if [[ "$_API_ERR" != OK && "$(cat "$log")" == *"CRASH rc="* ]]; then
        bts_pass "a failure does not wrap the failure count"
    else
        bts_fail "fmax err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/nulc_TEST.sh" <<'EOF'
suite_nulc() {
    trap 'printf "passed=0\0\nfailed=0\nclean=1\n" > "${bts_config[counts_file]}"' EXIT
}
EOF
    _api_capture "$log" "${tmp}/nulc_TEST.sh"
    _api_eq_rc "a NUL in the counts file is a crash" 1
    if [[ "$_API_ERR" != OK && "$(cat "$log")" == *"CRASH rc="* ]]; then
        bts_pass "a NUL in the counts file is not text"
    else
        bts_fail "nulc err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/initw_TEST.sh" <<'EOF'
suite_initw() {
    rm -f "${bts_config[counts_file]}"
    mkdir "${bts_config[counts_file]}"
    bts_pass one
}
EOF
    _api_capture "$log" "${tmp}/initw_TEST.sh"
    _api_eq_rc "a failed initial counts write is not a success" 1
    if [[ "$_API_ERR" != OK && "$(cat "$log")" == *"CRASH rc="* ]]; then
        bts_pass "the first counts write has to succeed"
    else
        bts_fail "initw err=$(printf '%q' "$_API_ERR") log=$(printf '%q' "$(cat "$log" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/post_TEST.sh" <<EOF
make_int() { declare -gi out; printf '1+2'; }
make_ref() { declare -gn slot=other; printf 'captured'; }
suite_post() {
    out=KEEP
    err=KEEP
    rc=KEEP
    assert_capture out err rc -- make_int
    printf '%s\n' "\$out" "\$err" "\$rc" > "${tmp}/int-oracle"
    slot=KEEP
    other=OLD
    err=KEEP
    rc=KEEP
    assert_capture slot err rc -- make_ref
    printf '%s\n' "\$other" "\$err" "\$rc" > "${tmp}/ref-oracle"
}
EOF
    _api_capture "$log" "${tmp}/post_TEST.sh"
    _api_eq_rc "a destination changed by the command fails the file" 1
    if [[ "$(cat "${tmp}/int-oracle")" == $'KEEP\nKEEP\nKEEP' && "$(cat "${tmp}/ref-oracle")" == $'OLD\nKEEP\nKEEP' && "$(grep -c 'after the command' "$log")" == 2 && "$(cat "$log")" != *"CRASH rc="* ]]; then
        bts_pass "integer and nameref changes are not published"
    else
        bts_fail "post int=$(printf '%q' "$(cat "${tmp}/int-oracle" 2>/dev/null || true)") ref=$(printf '%q' "$(cat "${tmp}/ref-oracle" 2>/dev/null || true)")"
    fi

    _api_write "${tmp}/acct_TEST.sh" <<'EOF'
suite_acct() { bts_config[failed]=9223372036854775807; printf x; }
EOF
    _api_write "${tmp}/ok2_TEST.sh" <<'EOF'
suite_ok2() { bts_pass ok; }
EOF
    _api_write "${tmp}/twice.sh" <<EOF
source "${_API_RUN}"
_rc=0
bts --log "${tmp}/log1" "${tmp}/acct_TEST.sh" >"${tmp}/out1" 2>"${tmp}/err1" || _rc=\$?
printf '%s\n' "\$_rc" > "${tmp}/rc1"
_rc=0
bts --log "${tmp}/log2" "${tmp}/ok2_TEST.sh" >"${tmp}/out2" 2>"${tmp}/err2" || _rc=\$?
printf '%s\n' "\$_rc" > "${tmp}/rc2"
EOF
    bash "${tmp}/twice.sh"
    if [[ "$(cat "${tmp}/rc1")" == 1 && "$(cat "${tmp}/rc2")" == 0 && "$(cat "${tmp}/err2")" == OK && ! -s "${tmp}/out2" && ! -e "${tmp}/log2" ]]; then
        bts_pass "a later bts run does not keep the accounting failure"
    else
        bts_fail "twice rc1=$(cat "${tmp}/rc1" 2>/dev/null || true) rc2=$(cat "${tmp}/rc2" 2>/dev/null || true) err2=$(printf '%q' "$(cat "${tmp}/err2" 2>/dev/null || true)")"
    fi

    rm -rf "$tmp"
}
