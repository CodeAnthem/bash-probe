#!/usr/bin/env bash
# ==================================================================================================
# BashProbe isolate (one child bash per file)
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-20 | Modified: 2026-09-20
# ==================================================================================================

_bts_ttySave() {
    bts_config["stty"]=""
    if { :; } 2>/dev/null </dev/tty; then
        bts_config["stty"]="$(stty -g </dev/tty 2>/dev/null || true)"
    fi
}

_bts_ttyRestore() {
    [[ -n "${bts_config["stty"]:-}" ]] || return 0
    {
        stty "${bts_config["stty"]}" </dev/tty
        printf '\033[?25h' >/dev/tty
    } 2>/dev/null || true
}

_bts_runCleanup() {
    _bts_ttyRestore
    if [[ -n "${bts_config[work]:-}" ]]; then
        rm -rf "${bts_config[work]}"
        bts_config[work]=
    fi
}

# Unsigned, and small enough that a later addition cannot wrap through a
# negative Bash integer without being noticed. Leading zeros are decimal.
_bts_norm_u64() {
    local stripped="${1:-}"
    [[ "$stripped" =~ ^[0-9]+$ ]] || return 1
    while [[ "$stripped" == 0* && ${#stripped} -gt 1 ]]; do
        stripped="${stripped#0}"
    done
    if ((${#stripped} > 19)); then
        return 1
    fi
    # Same length, so the lexical order is the numeric order. -gt cannot
    # represent a value past the signed 64-bit maximum.
    # shellcheck disable=SC2071
    if ((${#stripped} == 19)) && [[ "$stripped" > 9223372036854775807 ]]; then
        return 1
    fi
    printf '%s\n' "$stripped"
}

_bts_add_u64() {
    local a b sum
    a="$(_bts_norm_u64 "$1")" || return 1
    b="$(_bts_norm_u64 "$2")" || return 1
    sum="$((10#$a + 10#$b))" 2>/dev/null || return 1
    [[ "$sum" == -* ]] && return 1
    printf '%s\n' "$sum"
}

# One more failure or pass. A wrapped counter is not stored.
_bts_bump() {
    local _bts_key="$1" _bts_next=""
    _bts_next="$(_bts_add_u64 "${bts_config[$_bts_key]}" 1)" || return 1
    bts_config["$_bts_key"]="$_bts_next"
    return 0
}

# Overflow or a counts write that cannot be recorded. The child must not
# exit 0. The parent keeps the flag so the final check cannot print OK.
_bts_mark_accounting() {
    bts_config["accounting"]=bad
    if [[ -n ${bts_config[fail_log]:-} ]]; then
        printf 'ACCOUNTING overflow\n' >>"${bts_config[fail_log]}" || bts_config["accounting"]=bad
    fi
    if [[ -n ${_bts_child_file:-} ]]; then
        bts_config[clean]=0
        _bts_invalidateCounts
        exit 4
    fi
    return 0
}

_bts_counts_valid() {
    [[ ${bts_config["accounting"]:-} == bad ]] && return 1
    _bts_norm_u64 "${bts_config[passed]}" >/dev/null || return 1
    _bts_norm_u64 "${bts_config[failed]}" >/dev/null || return 1
    return 0
}

# Success is a trustworthy zero. A negative, a wrapped, or an unreadable
# counter is not success.
_bts_outcome_ok() {
    local _bts_failed=""
    _bts_counts_valid || return 1
    _bts_failed="$(_bts_norm_u64 "${bts_config[failed]}")" || return 1
    [[ "$_bts_failed" == 0 ]]
}

# A NUL is not text. read would delete it and might accept the remainder.
# Return 0 only when the file is readable and contains no NUL. EOF from
# read is status 1. Status 0 means a NUL was found.
_bts_counts_text() {
    local _bts_file="$1" _bts_fd="" _bts_rc=1 _bts_probe=""
    [[ -f "$_bts_file" && -r "$_bts_file" ]] || return 1
    if [[ ! -s "$_bts_file" ]]; then
        return 0
    fi
    if ! { exec {_bts_fd}<"$_bts_file"; } 2>/dev/null; then
        return 1
    fi
    IFS= read -r -d '' _bts_probe <&"$_bts_fd"
    _bts_rc=$?
    if ! { exec {_bts_fd}<&-; } 2>/dev/null; then
        return 1
    fi
    [[ "$_bts_rc" -eq 1 ]]
}

_bts_countsAreSuccess() {
    local dest="$1" line val norm saw=0
    [[ -f "$dest" ]] || return 1
    _bts_counts_text "$dest" || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == clean=* ]] || continue
        val="${line#clean=}"
        norm="$(_bts_norm_u64 "$val")" || return 1
        [[ "$norm" == 1 ]] || return 1
        saw=1
    done <"$dest"
    [[ "$saw" == 1 ]]
}

_bts_writeCounts() {
    local dest="${bts_config[counts_file]:-}"
    local clean="${bts_config[clean]:-0}"
    [[ -n "$dest" ]] || return 0
    # A later writer may refresh a success record. It may not replace one.
    if [[ "$clean" != 1 ]] && _bts_countsAreSuccess "$dest"; then
        return 0
    fi
    # Redirect stderr first. A failed open must not become captured output.
    if ! printf 'passed=%s\nfailed=%s\nclean=%s\n' \
        "${bts_config[passed]:-0}" \
        "${bts_config[failed]:-0}" \
        "$clean" 2>/dev/null >"$dest"
    then
        return 1
    fi
    return 0
}

# Drop a success record that could not be refreshed. The parent treats a
# missing file and a non-integer field as a crash.
_bts_invalidateCounts() {
    local dest="${bts_config[counts_file]:-}"
    [[ -n "$dest" ]] || return 0
    if [[ -f "$dest" || ! -e "$dest" ]]; then
        if printf 'passed=\nfailed=\nclean=\n' 2>/dev/null >"$dest"; then
            return 0
        fi
    fi
    rm -f -- "$dest" 2>/dev/null || true
}

# rc 0 finishes normally. rc 1 is the assertion-failure exit, and only when
# the counts file recorded a failure. Every other status is termination.
_bts_completionUnexpected() {
    local rc="$1" failed="$2"
    if ((rc == 0)); then
        return 1
    fi
    if ((rc == 1)) && ((10#$failed > 0)); then
        return 1
    fi
    return 0
}

_bts_writeFailLog() {
    local passed="$1" failed="$2" nfiles="$3" body="$4" log="$5"
    local _bts_keep=0
    if [[ ${bts_config["accounting"]:-} == bad ]]; then
        _bts_keep=1
    fi
    if ! _bts_norm_u64 "$passed" >/dev/null || ! _bts_norm_u64 "$failed" >/dev/null; then
        _bts_keep=1
    fi
    if [[ "$failed" != 0 ]]; then
        _bts_keep=1
    fi
    if ((_bts_keep == 0)); then
        rm -f -- "$log" || return 1
        return 0
    fi
    if ! {
        printf 'failed=%s passed=%s files=%s\n' "$failed" "$passed" "$nfiles"
        cat -- "$body"
    } >"$log"
    then
        return 1
    fi
    return 0
}

# Exactly three fields, once each, in any order. No extra lines.
# clean is later accepted only as 0 or 1. Other values are not added.
_bts_readCounts() {
    local file="$1"
    local -n _bts_passed="$2"
    local -n _bts_failed="$3"
    local -n _bts_clean="$4"
    local line key val norm
    local saw_passed=0 saw_failed=0 saw_clean=0
    _bts_passed=0
    _bts_failed=0
    _bts_clean=0
    [[ -f "$file" ]] || return 1
    _bts_counts_text "$file" || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == *=* ]] || return 1
        key="${line%%=*}"
        val="${line#*=}"
        norm="$(_bts_norm_u64 "$val")" || return 1
        case "$key" in
            passed)
                [[ "$saw_passed" == 0 ]] || return 1
                saw_passed=1
                _bts_passed="$norm"
                ;;
            failed)
                [[ "$saw_failed" == 0 ]] || return 1
                saw_failed=1
                _bts_failed="$norm"
                ;;
            clean)
                [[ "$saw_clean" == 0 ]] || return 1
                saw_clean=1
                _bts_clean="$norm"
                ;;
            *) return 1 ;;
        esac
    done <"$file"
    [[ "$saw_passed" == 1 && "$saw_failed" == 1 && "$saw_clean" == 1 ]] || return 1
    return 0
}

# Any captured byte is a leak. read drops NUL, so a nonempty file with no
# readable line is still one failure.
_bts_recordLeak() {
    local out="$1" body="$2" file="$3"
    local line counted=0
    [[ -s "$out" ]] || return 0
    {
        printf '\nFILE %s\nLEAK\n' "$file"
        cat "$out"
    } >>"$body"
    while IFS= read -r line || [[ -n "$line" ]]; do
        counted=$((counted + 1))
        if ! _bts_bump failed; then
            printf 'ACCOUNTING overflow\n' >>"$body"
            _bts_mark_accounting
            break
        fi
        if [[ "${bts_config[format]}" == 1 ]]; then
            _bts_case_fail "leaked: ${line}"
        fi
    done <"$out"
    if ((counted == 0)); then
        if ! _bts_bump failed; then
            printf 'ACCOUNTING overflow\n' >>"$body"
            _bts_mark_accounting
        fi
        if [[ "${bts_config[format]}" == 1 ]]; then
            _bts_case_fail "leaked: binary"
        fi
    fi
}

_bts_renderReport() {
    local report="$1" line
    [[ -s "$report" ]] || return 0
    [[ "${bts_config[format]}" == 1 || "${bts_config[debug]}" == 1 ]] || return 0
    while IFS= read -r line || [[ -n "$line" ]]; do
        printf '%s\n' "$line" >&2
    done <"$report"
}

_bts_isolateFile() {
    local file="$1" body="$2" work="$3"
    local counts out report file_work rc=0 child_passed=0 child_failed=0 child_clean=0
    local counts_ok=0 clean_state="" added_passed="" added_failed=""

    counts="${work}/counts"
    out="${work}/out"
    report="${work}/report"
    file_work="${work}/file"
    rm -f "$counts"
    : >"$out"
    : >"$report"
    rm -rf "$file_work"
    if ! mkdir -p "$file_work"; then
        bts_fail "work directory: ${file}"
        return 0
    fi

    rc=0
    BTS_FORMAT="${bts_config[format]}" \
        BTS_DEBUG="${bts_config[debug]}" \
        BTS_FAIL_LOG="$body" \
        BTS_CURRENT_FILE="$file" \
        BTS_COUNTS_FILE="$counts" \
        BTS_COLOR="${bts_config[color]}" \
        BTS_REPORT_FILE="$report" \
        BTS_WORK="$file_work" \
        BTS_CHILD_FILE="$file" \
        bash "${bts_config[dir]}/src/main.sh" >"$out" 2>&1 || rc=$?

    _bts_ttyRestore
    _bts_renderReport "$report"

    if [[ -f "$counts" ]] \
        && _bts_readCounts "$counts" child_passed child_failed child_clean \
        && { [[ "$child_clean" == 0 ]] || [[ "$child_clean" == 1 ]]; }
    then
        added_passed="$(_bts_add_u64 "${bts_config[passed]}" "$child_passed")" || added_passed=""
        added_failed="$(_bts_add_u64 "${bts_config[failed]}" "$child_failed")" || added_failed=""
        if [[ -n "$added_passed" && -n "$added_failed" ]]; then
            bts_config["passed"]="$added_passed"
            bts_config["failed"]="$added_failed"
            counts_ok=1
            clean_state="$child_clean"
        fi
    fi

    # clean=1 is set only after the file returns. exit 0 leaves clean=0.
    # A missing field, a duplicate, an extra line, or a value Bash cannot add
    # leaves counts_ok=0, so the second test does not run.
    if ((counts_ok == 0)) || [[ "$clean_state" != 1 ]]; then
        if [[ "${bts_config[format]}" == 1 && -s "$out" ]]; then
            cat "$out" >&2
        fi
        {
            printf '\nFILE %s\nCRASH rc=%s\n' "$file" "$rc"
            if [[ -s "$out" ]]; then
                sed 's/^/  /' "$out"
            fi
        } >>"$body"
        if ! _bts_bump failed; then
            printf 'ACCOUNTING overflow\n' >>"$body"
            _bts_mark_accounting
        fi
        bts_debug "crash $file rc=$rc"
        return 0
    fi

    _bts_recordLeak "$out" "$body" "$file"
    if _bts_completionUnexpected "$rc" "$child_failed"; then
        {
            printf '\nFILE %s\nCRASH rc=%s\n' "$file" "$rc"
            if [[ -s "$out" ]]; then
                sed 's/^/  /' "$out"
            fi
        } >>"$body"
        if ! _bts_bump failed; then
            printf 'ACCOUNTING overflow\n' >>"$body"
            _bts_mark_accounting
        fi
        bts_debug "crash $file rc=$rc"
    fi
}
