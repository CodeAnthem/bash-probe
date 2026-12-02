#!/usr/bin/env bash
# ==================================================================================================
# BashProbe assertions
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-02 | Modified: 2026-12-02
# ==================================================================================================

# Invocation state is local to the function that calls the test command.
# A nested assert_rc or assert_capture has its own locals. The reserved
# names are _bts_*, BTS_*, and bts_config. Test code must not assign them.

_bts_appendFailLog() {
    local _bts_msg="${1:-}"
    [[ -n "${bts_config[fail_log]:-}" ]] || return 0
    local _bts_file="${bts_config[current_file]:-}"
    local _bts_suite="${bts_config[suite]:-}"
    local _bts_ctx="${_bts_file}"$'\t'"${_bts_suite}"
    {
        if [[ "${bts_config[log_context]:-}" != "$_bts_ctx" ]]; then
            printf '\nFILE %s\nSUITE %s\n' "$_bts_file" "$_bts_suite"
            bts_config[log_context]="$_bts_ctx"
        fi
        printf 'FAIL %s\n' "$_bts_msg"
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
    if ! _bts_bump passed; then
        _bts_mark_accounting
        return 0
    fi
    _bts_refreshCounts
    [[ "${bts_config[format]}" == 1 ]] || return 0
    _bts_case_ok "$1"
}

bts_fail() {
    if ! _bts_bump failed; then
        _bts_mark_accounting
        return 0
    fi
    if ! _bts_appendFailLog "$1"; then
        _bts_mark_accounting
        return 0
    fi
    _bts_refreshCounts
    [[ "${bts_config[format]}" == 1 ]] || return 0
    _bts_case_fail "$1"
}

# A destination is one plain scalar. Export is the only accepted attribute.
# Readonly, integer, case-changing, nameref, array, and trace variables are
# not destinations. Neither is a reserved name or a shell special parameter.
# An unset identifier may be created. PATH and HOME are ordinary strings.
_bts_dest_ok() {
    local _bts_name="${1:-}" _bts_decl="" _bts_flags=""
    [[ "$_bts_name" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || return 1
    case "$_bts_name" in
        _bts_* | BTS_* | bts_config) return 1 ;;
    esac
    case "$_bts_name" in
        BASH | BASH_* | COMP_* | DIRSTACK | EPOCHREALTIME | EPOCHSECONDS | EUID | \
        FUNCNAME | GROUPS | HISTCMD | HOSTNAME | HOSTTYPE | IFS | LINENO | MACHTYPE | \
        OLDPWD | OPTARG | OPTERR | OPTIND | OSTYPE | PIPESTATUS | PPID | PWD | \
        RANDOM | READLINE_* | REPLY | SECONDS | SHELLOPTS | SHLVL | SRANDOM | UID)
            return 1
            ;;
    esac
    _bts_decl="$(declare -p "$_bts_name" 2>/dev/null)" || return 0
    _bts_decl="${_bts_decl%%$'\n'*}"
    if [[ "$_bts_decl" =~ ^declare[[:space:]]+--[[:space:]] ]]; then
        return 0
    fi
    if [[ "$_bts_decl" =~ ^declare[[:space:]]+-([A-Za-z]+)[[:space:]] ]]; then
        _bts_flags="${BASH_REMATCH[1]//x/}"
        [[ -z "$_bts_flags" ]]
        return
    fi
    return 1
}

# $1 is the caller's variable. The value keeps trailing newlines.
_bts_put() {
    printf -v "$1" '%s' "$2" 2>/dev/null
}

# $2 receives the current value. $3 receives 1 when the variable was set.
_bts_hold() {
    if [[ -v $1 ]]; then
        printf -v "$2" '%s' "${!1}"
        printf -v "$3" '%s' 1
    else
        printf -v "$2" '%s' ""
        printf -v "$3" '%s' 0
    fi
}

_bts_restore() {
    local _bts_name="$1" _bts_flag="$2" _bts_value="$3"
    if [[ "$_bts_flag" == 1 ]]; then
        _bts_put "$_bts_name" "$_bts_value"
        return
    fi
    unset -v "$_bts_name"
}

_bts_status_text() {
    local _bts_stripped="${1:-}"
    [[ "$_bts_stripped" =~ ^[0-9]+$ ]] || return 1
    while [[ "$_bts_stripped" == 0* && ${#_bts_stripped} -gt 1 ]]; do
        _bts_stripped="${_bts_stripped#0}"
    done
    printf '%s\n' "$_bts_stripped"
}

# Fills the caller's _bts_out_name, _bts_err_name, _bts_rc_name, and _bts_argv.
# Returns 1 after recording a bad argument list. Does not run the command.
_bts_capture_split() {
    local _bts_arg _bts_seen=0 _bts_name
    local -a _bts_names=()
    _bts_argv=()
    for _bts_arg in "$@"; do
        if ((_bts_seen)); then
            _bts_argv+=("$_bts_arg")
            continue
        fi
        if [[ "$_bts_arg" == "--" ]]; then
            _bts_seen=1
            continue
        fi
        _bts_names+=("$_bts_arg")
    done
    if ((_bts_seen == 0)); then
        bts_fail "assert_capture: missing -- before the command"
        return 1
    fi
    if ((${#_bts_names[@]} != 3)); then
        bts_fail "assert_capture: want OUT ERR RC before --, got ${#_bts_names[@]}"
        return 1
    fi
    if ((${#_bts_argv[@]} == 0)) || [[ -z ${_bts_argv[0]:-} ]]; then
        bts_fail "assert_capture: missing command after --"
        return 1
    fi
    for _bts_name in "${_bts_names[@]}"; do
        if ! _bts_dest_ok "$_bts_name"; then
            bts_fail "assert_capture: refused variable name $(printf '%q' "$_bts_name")"
            return 1
        fi
    done
    if [[ "${_bts_names[0]}" == "${_bts_names[1]}" || "${_bts_names[0]}" == "${_bts_names[2]}" || "${_bts_names[1]}" == "${_bts_names[2]}" ]]; then
        bts_fail "assert_capture: OUT, ERR, and RC must be different names"
        return 1
    fi
    _bts_out_name="${_bts_names[0]}"
    _bts_err_name="${_bts_names[1]}"
    _bts_rc_name="${_bts_names[2]}"
    return 0
}

# Return 0 and set $2 when the file was read through EOF with no NUL.
# Return 2 when a NUL was seen. Return 1 when the file could not be read.
# EOF is status 1 from read. A successful open plus that status is the
# whole file. Status 0 means the NUL delimiter was found. Anything else,
# or a failed open, is an I/O error. The truncated prefix is not returned.
_bts_read_stream() {
    local _bts_path="$1"
    local _bts_fd="" _bts_rc=0 _bts_chunk=""
    [[ -f "$_bts_path" && -r "$_bts_path" ]] || return 1
    if ! { exec {_bts_fd}<"$_bts_path"; } 2>/dev/null; then
        return 1
    fi
    IFS= read -r -d '' _bts_chunk <&"$_bts_fd"
    _bts_rc=$?
    # A failed close is not EOF. Do not turn a NUL or a read error into one.
    if ! { exec {_bts_fd}<&-; } 2>/dev/null; then
        if ((_bts_rc == 1)); then
            _bts_rc=3
        fi
    fi
    if ((_bts_rc == 1)); then
        printf -v "$2" '%s' "$_bts_chunk"
        return 0
    fi
    if ((_bts_rc == 0)); then
        return 2
    fi
    return 1
}

_bts_capture_restore() {
    _bts_restore "$1" "$2" "$3" || true
    _bts_restore "$4" "$5" "$6" || true
    _bts_restore "$7" "$8" "$9" || true
}

assert_eq() {
    local _bts_got _bts_want _bts_label
    if (($# != 2 && $# != 3)); then
        bts_fail "assert_eq: want 2 or 3 arguments, got $#"
        return 0
    fi
    _bts_got="$1"
    _bts_want="$2"
    _bts_label="${3:-equal}"
    [[ -n "$_bts_label" ]] || _bts_label="equal"
    if [[ "$_bts_got" == "$_bts_want" ]]; then
        bts_pass "$_bts_label"
    else
        bts_fail "${_bts_label} expected $(printf '%q' "$_bts_want") got $(printf '%q' "$_bts_got")"
    fi
    return 0
}

assert_ne() {
    local _bts_got _bts_unwanted _bts_label
    if (($# != 2 && $# != 3)); then
        bts_fail "assert_ne: want 2 or 3 arguments, got $#"
        return 0
    fi
    _bts_got="$1"
    _bts_unwanted="$2"
    _bts_label="${3:-not equal}"
    [[ -n "$_bts_label" ]] || _bts_label="not equal"
    if [[ "$_bts_got" != "$_bts_unwanted" ]]; then
        bts_pass "$_bts_label"
    else
        bts_fail "${_bts_label} expected different from $(printf '%q' "$_bts_unwanted")"
    fi
    return 0
}

assert_rc() {
    local _bts_want_raw="" _bts_label="" _bts_want="" _bts_status=0 _bts_caller_e=0
    local -a _bts_argv=()
    if (($# < 3)); then
        bts_fail "assert_rc: want status, label, and command, got $#"
        return 0
    fi
    _bts_want_raw="$1"
    _bts_label="$2"
    shift 2
    if [[ -z "$_bts_label" ]]; then
        bts_fail "assert_rc: label is empty"
        return 0
    fi
    if ! _bts_want="$(_bts_status_text "$_bts_want_raw")"; then
        bts_fail "assert_rc: status is not an unsigned integer: $(printf '%q' "$_bts_want_raw")"
        return 0
    fi
    _bts_argv=("$@")
    if [[ -z ${_bts_argv[0]:-} ]]; then
        bts_fail "assert_rc: missing command"
        return 0
    fi
    case $- in
        *e*) _bts_caller_e=1 ;;
    esac
    set +e
    "${_bts_argv[@]}"
    _bts_status=$?
    if [[ "$_bts_caller_e" == 1 ]]; then
        set -e
    else
        set +e
    fi
    if [[ "$_bts_status" == "$_bts_want" ]]; then
        bts_pass "$_bts_label"
    else
        bts_fail "${_bts_label} expected status ${_bts_want} got ${_bts_status}"
    fi
    return 0
}

assert_contains() {
    local _bts_haystack="$1" _bts_needle="$2" _bts_label="${3:-output}"
    if [[ "$_bts_haystack" == *"$_bts_needle"* ]]; then
        bts_pass "${_bts_label} contains: ${_bts_needle}"
    else
        bts_fail "${_bts_label} missing: ${_bts_needle}"
    fi
    return 0
}

assert_not_contains() {
    local _bts_haystack="$1" _bts_needle="$2" _bts_label="${3:-output}"
    if [[ "$_bts_haystack" != *"$_bts_needle"* ]]; then
        bts_pass "${_bts_label} excludes: ${_bts_needle}"
    else
        bts_fail "${_bts_label} should not contain: ${_bts_needle}"
    fi
    return 0
}

assert_capture() {
    local _bts_out_name="" _bts_err_name="" _bts_rc_name=""
    local _bts_out_path="" _bts_err_path="" _bts_out_fd="" _bts_err_fd=""
    local _bts_status=0 _bts_caller_e=0
    local _bts_out_bytes="" _bts_err_bytes="" _bts_out_rc=0 _bts_err_rc=0
    local _bts_keep_out="" _bts_keep_err="" _bts_keep_rc=""
    local _bts_set_out=0 _bts_set_err=0 _bts_set_rc=0
    local _bts_msg="" _bts_bad=""
    local -a _bts_argv=()

    _bts_capture_split "$@" || return 0
    if [[ -z ${BTS_WORK:-} || ! -d ${BTS_WORK} ]]; then
        bts_fail "assert_capture: BTS_WORK is not a directory"
        return 0
    fi
    _bts_out_path="$(mktemp -- "${BTS_WORK}/cap.XXXXXX" 2>/dev/null)" || {
        bts_fail "assert_capture: could not create stdout capture"
        return 0
    }
    _bts_err_path="$(mktemp -- "${BTS_WORK}/cap.XXXXXX" 2>/dev/null)" || {
        rm -f -- "$_bts_out_path"
        bts_fail "assert_capture: could not create stderr capture"
        return 0
    }
    if ! { exec {_bts_out_fd}>"$_bts_out_path"; } 2>/dev/null; then
        bts_fail "assert_capture: could not open stdout capture"
        return 0
    fi
    if ! { exec {_bts_err_fd}>"$_bts_err_path"; } 2>/dev/null; then
        { exec {_bts_out_fd}>&-; } 2>/dev/null || true
        bts_fail "assert_capture: could not open stderr capture"
        return 0
    fi
    # The opens proved the files can be used. Close them and let the
    # command open the paths, so the two redirections are ordinary files.
    { exec {_bts_out_fd}>&-; } 2>/dev/null || true
    { exec {_bts_err_fd}>&-; } 2>/dev/null || true

    case $- in
        *e*) _bts_caller_e=1 ;;
    esac
    set +e
    "${_bts_argv[@]}" >"$_bts_out_path" 2>"$_bts_err_path"
    _bts_status=$?
    if [[ "$_bts_caller_e" == 1 ]]; then
        set -e
    else
        set +e
    fi

    # The command runs in this shell, so a name that was a plain scalar
    # may now be an integer, a nameref, an array, or readonly. Refuse
    # before storing any of the three values. Leave the command's changes.
    _bts_bad=""
    if ! _bts_dest_ok "$_bts_out_name"; then
        _bts_bad="$_bts_out_name"
    elif ! _bts_dest_ok "$_bts_err_name"; then
        _bts_bad="$_bts_err_name"
    elif ! _bts_dest_ok "$_bts_rc_name"; then
        _bts_bad="$_bts_rc_name"
    fi
    if [[ -n "$_bts_bad" ]]; then
        bts_fail "assert_capture: refused variable name after the command $(printf '%q' "$_bts_bad") (status ${_bts_status})"
        return 0
    fi

    _bts_read_stream "$_bts_out_path" _bts_out_bytes || _bts_out_rc=$?
    _bts_read_stream "$_bts_err_path" _bts_err_bytes || _bts_err_rc=$?
    if ((_bts_out_rc != 0 && _bts_out_rc != 2)) || ((_bts_err_rc != 0 && _bts_err_rc != 2)); then
        bts_fail "assert_capture: could not read the captured output (status ${_bts_status})"
        return 0
    fi
    if ((_bts_out_rc == 2 || _bts_err_rc == 2)); then
        _bts_msg="assert_capture:"
        if ((_bts_out_rc == 2)); then
            _bts_msg="${_bts_msg} stdout contained a NUL;"
        fi
        if ((_bts_err_rc == 2)); then
            _bts_msg="${_bts_msg} stderr contained a NUL;"
        fi
        _bts_msg="${_bts_msg} (status ${_bts_status})"
        bts_fail "$_bts_msg"
        return 0
    fi

    _bts_hold "$_bts_out_name" _bts_keep_out _bts_set_out
    _bts_hold "$_bts_err_name" _bts_keep_err _bts_set_err
    _bts_hold "$_bts_rc_name" _bts_keep_rc _bts_set_rc
    if ! _bts_put "$_bts_out_name" "$_bts_out_bytes" \
        || ! _bts_put "$_bts_err_name" "$_bts_err_bytes" \
        || ! _bts_put "$_bts_rc_name" "$_bts_status"
    then
        _bts_capture_restore \
            "$_bts_out_name" "$_bts_set_out" "$_bts_keep_out" \
            "$_bts_err_name" "$_bts_set_err" "$_bts_keep_err" \
            "$_bts_rc_name" "$_bts_set_rc" "$_bts_keep_rc"
        bts_fail "assert_capture: could not assign the captured output (status ${_bts_status})"
        return 0
    fi
    bts_pass "capture ${_bts_out_name}"
    return 0
}

bts_fixture() {
    local _bts_fix=""
    if (($# != 1)); then
        bts_fail "bts_fixture: want 1 variable name, got $#"
        return 0
    fi
    if ! _bts_dest_ok "$1"; then
        bts_fail "bts_fixture: refused variable name $(printf '%q' "$1")"
        return 0
    fi
    if [[ -z ${BTS_WORK:-} || ! -d ${BTS_WORK} ]]; then
        bts_fail "bts_fixture: BTS_WORK is not a directory"
        return 0
    fi
    _bts_fix="$(mktemp -d -- "${BTS_WORK}/fixture.XXXXXX" 2>/dev/null)" || {
        bts_fail "bts_fixture: could not create a directory"
        return 0
    }
    if ! _bts_put "$1" "$_bts_fix"; then
        rm -rf -- "$_bts_fix"
        bts_fail "bts_fixture: could not assign $(printf '%q' "$1")"
        return 0
    fi
    return 0
}
