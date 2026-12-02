#!/usr/bin/env bash
# ==================================================================================================
# BashProbe assertions
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-02 | Modified: 2026-12-02
# ==================================================================================================

# Reserved for the helpers. Test code that assigns these names collides with the runner.
declare -gA _bts_frame=()
declare -ga _bts_frame_cmd=()

_bts_appendFailLog() {
    local msg="${1:-}"
    [[ -n "${bts_config[fail_log]:-}" ]] || return 0
    local file="${bts_config[current_file]:-}"
    local suite="${bts_config[suite]:-}"
    local ctx="${file}"$'\t'"${suite}"
    {
        if [[ "${bts_config[log_context]:-}" != "$ctx" ]]; then
            printf '\nFILE %s\nSUITE %s\n' "$file" "$suite"
            bts_config[log_context]="$ctx"
        fi
        printf 'FAIL %s\n' "$msg"
    } >>"${bts_config[fail_log]}"
}

# After clean=1 the counts file is the parent's source of truth. A pass or
# a failure in the EXIT handler has to refresh it. A failed refresh must
# not leave that success record in place and then return.
_bts_refreshCounts() {
    [[ "${bts_config[clean]:-0}" == 1 ]] || return 0
    if _bts_writeCounts; then
        return 0
    fi
    _bts_invalidateCounts
    exit 3
}

bts_pass() {
    bts_config["passed"]=$((bts_config["passed"] + 1))
    _bts_refreshCounts
    [[ "${bts_config[format]}" == 1 ]] || return 0
    _bts_case_ok "$1"
}

bts_fail() {
    bts_config["failed"]=$((bts_config["failed"] + 1))
    _bts_appendFailLog "$1"
    _bts_refreshCounts
    [[ "${bts_config[format]}" == 1 ]] || return 0
    _bts_case_fail "$1"
}

# Identifier, and not one of the names the helpers bind as locals or globals.
_bts_ref_ok() {
    local name="${1:-}"
    [[ "$name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || return 1
    case "$name" in
        bts_config | _bts_frame | _bts_frame_cmd | _bts_nul_probe | bts_ref_slot | bts_cap_out | bts_cap_err | bts_cap_rc | BTS_WORK | BTS_REPORT_FD | BTS_REPORT_FILE)
            return 1
            ;;
    esac
    return 0
}

_bts_set_ref() {
    local -n bts_ref_slot="$1"
    # The nameref write is the assignment. ShellCheck sees the local name only.
    # shellcheck disable=SC2034
    bts_ref_slot="$2"
}

_bts_status_norm() {
    local stripped="${1:-}"
    [[ "$stripped" =~ ^[0-9]+$ ]] || return 1
    while [[ "$stripped" == 0* && ${#stripped} -gt 1 ]]; do
        stripped="${stripped#0}"
    done
    _bts_frame[want]="$stripped"
    return 0
}

# Errexit is off for the subject. Restoring it afterwards does not mean the
# subject ran with the caller's errexit: it did not. A subject that enables
# errexit and then fails aborts the process. Invoking it with || would hide
# that, so this function does not.
_bts_invoke_subject() {
    _bts_frame[caller_e]=0
    case $- in
        *e*) _bts_frame[caller_e]=1 ;;
    esac
    set +e
    "${_bts_frame_cmd[@]}"
    _bts_frame[status]=$?
    if [[ "${_bts_frame[caller_e]}" == 1 ]]; then
        set -e
    else
        set +e
    fi
    return 0
}

_bts_stream_has_nul() {
    local _bts_nul_probe=""
    [[ -s ${1:-} ]] || return 1
    IFS= read -r -d '' _bts_nul_probe <"$1"
}

_bts_capture_parse() {
    local arg seen=0
    local -a names=()
    _bts_frame_cmd=()
    for arg in "$@"; do
        if ((seen)); then
            _bts_frame_cmd+=("$arg")
            continue
        fi
        if [[ "$arg" == "--" ]]; then
            seen=1
            continue
        fi
        names+=("$arg")
    done
    if ((seen == 0)); then
        bts_fail "assert_capture: missing -- before the command"
        return 1
    fi
    if ((${#names[@]} != 3)); then
        bts_fail "assert_capture: want OUT ERR RC before --, got ${#names[@]}"
        return 1
    fi
    if ((${#_bts_frame_cmd[@]} == 0)); then
        bts_fail "assert_capture: missing command after --"
        return 1
    fi
    if [[ -z ${_bts_frame_cmd[0]:-} ]]; then
        bts_fail "assert_capture: missing command after --"
        return 1
    fi
    local name
    for name in "${names[@]}"; do
        if ! _bts_ref_ok "$name"; then
            bts_fail "assert_capture: refused variable name $(printf '%q' "$name")"
            return 1
        fi
    done
    if [[ "${names[0]}" == "${names[1]}" || "${names[0]}" == "${names[2]}" || "${names[1]}" == "${names[2]}" ]]; then
        bts_fail "assert_capture: OUT, ERR, and RC must be different names"
        return 1
    fi
    _bts_frame[out]="${names[0]}"
    _bts_frame[err]="${names[1]}"
    _bts_frame[rcname]="${names[2]}"
    return 0
}

_bts_publish_capture() {
    local -n bts_cap_out="${_bts_frame[out]}"
    local -n bts_cap_err="${_bts_frame[err]}"
    local -n bts_cap_rc="${_bts_frame[rcname]}"
    # shellcheck disable=SC2034
    bts_cap_out=""
    # shellcheck disable=SC2034
    bts_cap_err=""
    if [[ -s ${_bts_frame[out_path]} ]]; then
        # shellcheck disable=SC2034
        IFS= read -r -d '' bts_cap_out <"${_bts_frame[out_path]}" || true
    fi
    if [[ -s ${_bts_frame[err_path]} ]]; then
        # shellcheck disable=SC2034
        IFS= read -r -d '' bts_cap_err <"${_bts_frame[err_path]}" || true
    fi
    # shellcheck disable=SC2034
    bts_cap_rc="${_bts_frame[status]}"
}

_bts_capture_finish() {
    _bts_frame[nul_out]=0
    _bts_frame[nul_err]=0
    if _bts_stream_has_nul "${_bts_frame[out_path]}"; then
        _bts_frame[nul_out]=1
    fi
    if _bts_stream_has_nul "${_bts_frame[err_path]}"; then
        _bts_frame[nul_err]=1
    fi
    if [[ "${_bts_frame[nul_out]}" == 1 || "${_bts_frame[nul_err]}" == 1 ]]; then
        _bts_frame[msg]="assert_capture:"
        if [[ "${_bts_frame[nul_out]}" == 1 ]]; then
            _bts_frame[msg]="${_bts_frame[msg]} stdout contained a NUL;"
        fi
        if [[ "${_bts_frame[nul_err]}" == 1 ]]; then
            _bts_frame[msg]="${_bts_frame[msg]} stderr contained a NUL;"
        fi
        _bts_frame[msg]="${_bts_frame[msg]} (status ${_bts_frame[status]})"
        bts_fail "${_bts_frame[msg]}"
        return 0
    fi
    # A non-zero status is the RC variable. It is not a failed capture.
    _bts_publish_capture
    bts_pass "capture ${_bts_frame[out]}"
    return 0
}

_bts_capture_exec() {
    _bts_frame[out_path]="${BTS_WORK}/cap.out"
    _bts_frame[err_path]="${BTS_WORK}/cap.err"
    : >"${_bts_frame[out_path]}"
    : >"${_bts_frame[err_path]}"
    _bts_frame[caller_e]=0
    case $- in
        *e*) _bts_frame[caller_e]=1 ;;
    esac
    set +e
    "${_bts_frame_cmd[@]}" >"${_bts_frame[out_path]}" 2>"${_bts_frame[err_path]}"
    _bts_frame[status]=$?
    if [[ "${_bts_frame[caller_e]}" == 1 ]]; then
        set -e
    else
        set +e
    fi
    _bts_capture_finish
    return 0
}

assert_eq() {
    local got want label
    if (($# != 2 && $# != 3)); then
        bts_fail "assert_eq: want 2 or 3 arguments, got $#"
        return 0
    fi
    got="$1"
    want="$2"
    label="${3:-equal}"
    [[ -n "$label" ]] || label="equal"
    if [[ "$got" == "$want" ]]; then
        bts_pass "$label"
    else
        bts_fail "${label} expected $(printf '%q' "$want") got $(printf '%q' "$got")"
    fi
    return 0
}

assert_ne() {
    local got unwanted label
    if (($# != 2 && $# != 3)); then
        bts_fail "assert_ne: want 2 or 3 arguments, got $#"
        return 0
    fi
    got="$1"
    unwanted="$2"
    label="${3:-not equal}"
    [[ -n "$label" ]] || label="not equal"
    if [[ "$got" != "$unwanted" ]]; then
        bts_pass "$label"
    else
        bts_fail "${label} expected different from $(printf '%q' "$unwanted")"
    fi
    return 0
}

assert_rc() {
    if (($# < 3)); then
        bts_fail "assert_rc: want status, label, and command, got $#"
        return 0
    fi
    _bts_frame[want_raw]="$1"
    _bts_frame[label]="$2"
    shift 2
    if [[ -z ${_bts_frame[label]} ]]; then
        bts_fail "assert_rc: label is empty"
        return 0
    fi
    if ! _bts_status_norm "${_bts_frame[want_raw]}"; then
        bts_fail "assert_rc: status is not an unsigned integer: $(printf '%q' "${_bts_frame[want_raw]}")"
        return 0
    fi
    _bts_frame_cmd=("$@")
    if [[ -z ${_bts_frame_cmd[0]:-} ]]; then
        bts_fail "assert_rc: missing command"
        return 0
    fi
    _bts_invoke_subject
    if [[ "${_bts_frame[status]}" == "${_bts_frame[want]}" ]]; then
        bts_pass "${_bts_frame[label]}"
    else
        bts_fail "${_bts_frame[label]} expected status ${_bts_frame[want]} got ${_bts_frame[status]}"
    fi
    return 0
}

assert_contains() {
    local haystack="$1" needle="$2" label="${3:-output}"
    if [[ "$haystack" == *"$needle"* ]]; then
        bts_pass "${label} contains: ${needle}"
    else
        bts_fail "${label} missing: ${needle}"
    fi
    return 0
}

assert_not_contains() {
    local haystack="$1" needle="$2" label="${3:-output}"
    if [[ "$haystack" != *"$needle"* ]]; then
        bts_pass "${label} excludes: ${needle}"
    else
        bts_fail "${label} should not contain: ${needle}"
    fi
    return 0
}

assert_capture() {
    _bts_capture_parse "$@" || return 0
    if [[ -z ${BTS_WORK:-} || ! -d ${BTS_WORK} ]]; then
        bts_fail "assert_capture: BTS_WORK is not a directory"
        return 0
    fi
    _bts_capture_exec
    return 0
}

bts_fixture() {
    if (($# != 1)); then
        bts_fail "bts_fixture: want 1 variable name, got $#"
        return 0
    fi
    if ! _bts_ref_ok "$1"; then
        bts_fail "bts_fixture: refused variable name $(printf '%q' "$1")"
        return 0
    fi
    if [[ -z ${BTS_WORK:-} || ! -d ${BTS_WORK} ]]; then
        bts_fail "bts_fixture: BTS_WORK is not a directory"
        return 0
    fi
    # No local with a caller-chosen name. mktemp's path lives in _bts_frame.
    _bts_frame["fixture"]="$(mktemp -d -- "${BTS_WORK}/fixture.XXXXXX")" || {
        bts_fail "bts_fixture: could not create a directory"
        return 0
    }
    _bts_set_ref "$1" "${_bts_frame["fixture"]}"
    return 0
}
