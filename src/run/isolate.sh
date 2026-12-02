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

_bts_countsAreSuccess() {
    local dest="$1" line clean=""
    [[ -f "$dest" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" == clean=* ]] && clean="${line#clean=}"
    done <"$dest"
    [[ "$clean" == 1 ]]
}

_bts_writeCounts() {
    local dest="${bts_config[counts_file]:-}"
    local clean="${bts_config[clean]:-0}"
    [[ -n "$dest" ]] || return 0
    # A later writer may refresh a success record. It may not replace one.
    if [[ "$clean" != 1 ]] && _bts_countsAreSuccess "$dest"; then
        return 0
    fi
    printf 'passed=%s\nfailed=%s\nclean=%s\n' \
        "${bts_config[passed]:-0}" \
        "${bts_config[failed]:-0}" \
        "$clean" >"$dest"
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
    if ((failed == 0)); then
        rm -f "$log"
        return 0
    fi
    {
        printf 'failed=%s passed=%s files=%s\n' "$failed" "$passed" "$nfiles"
        cat "$body"
    } >"$log"
}

_bts_readCounts() {
    local file="$1"
    local -n _bts_passed="$2"
    local -n _bts_failed="$3"
    local -n _bts_clean="$4"
    local line
    _bts_passed=0
    _bts_failed=0
    _bts_clean=0
    [[ -f "$file" ]] || return 1
    while IFS= read -r line || [[ -n "$line" ]]; do
        case "$line" in
            passed=*) _bts_passed="${line#passed=}" ;;
            failed=*) _bts_failed="${line#failed=}" ;;
            clean=*) _bts_clean="${line#clean=}" ;;
        esac
    done <"$file"
    _bts_passed="${_bts_passed:-0}"
    _bts_failed="${_bts_failed:-0}"
    _bts_clean="${_bts_clean:-0}"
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
        bts_config[failed]=$((bts_config[failed] + 1))
        if [[ "${bts_config[format]}" == 1 ]]; then
            _bts_case_fail "leaked: ${line}"
        fi
    done <"$out"
    if ((counted == 0)); then
        bts_config[failed]=$((bts_config[failed] + 1))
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

# Unsigned integers only. Anything else must not reach $(( )).
_bts_decimal() {
    [[ "$1" =~ ^[0-9]+$ ]]
}

_bts_isolateFile() {
    local file="$1" body="$2" work="$3"
    local counts out report rc=0 child_passed=0 child_failed=0 child_clean=0
    local counts_ok=0

    counts="${work}/counts"
    out="${work}/out"
    report="${work}/report"
    rm -f "$counts"
    : >"$out"
    : >"$report"

    rc=0
    BTS_FORMAT="${bts_config[format]}" \
        BTS_DEBUG="${bts_config[debug]}" \
        BTS_FAIL_LOG="$body" \
        BTS_CURRENT_FILE="$file" \
        BTS_COUNTS_FILE="$counts" \
        BTS_COLOR="${bts_config[color]}" \
        BTS_REPORT_FILE="$report" \
        BTS_CHILD_FILE="$file" \
        bash "${bts_config[dir]}/src/main.sh" >"$out" 2>&1 || rc=$?

    _bts_ttyRestore
    _bts_renderReport "$report"

    if [[ -f "$counts" ]] \
        && _bts_readCounts "$counts" child_passed child_failed child_clean \
        && _bts_decimal "$child_passed" \
        && _bts_decimal "$child_failed" \
        && _bts_decimal "$child_clean"
    then
        counts_ok=1
        # 10# keeps a leading zero in decimal. 08 is not an octal error.
        bts_config["passed"]=$((bts_config["passed"] + 10#$child_passed))
        bts_config["failed"]=$((bts_config["failed"] + 10#$child_failed))
    fi

    # clean=1 is set only after the file returns. exit 0 leaves clean=0.
    # A non-integer field leaves counts_ok=0, so the second test does not run.
    if ((counts_ok == 0)) || ((10#$child_clean == 0)); then
        if [[ "${bts_config[format]}" == 1 && -s "$out" ]]; then
            cat "$out" >&2
        fi
        {
            printf '\nFILE %s\nCRASH rc=%s\n' "$file" "$rc"
            if [[ -s "$out" ]]; then
                sed 's/^/  /' "$out"
            fi
        } >>"$body"
        bts_config[failed]=$((bts_config[failed] + 1))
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
        bts_config[failed]=$((bts_config[failed] + 1))
        bts_debug "crash $file rc=$rc"
    fi
}
