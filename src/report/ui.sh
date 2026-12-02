#!/usr/bin/env bash
# ==================================================================================================
# BashProbe UI (case lines, sections, summary)
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-02 | Modified: 2026-09-20
# ==================================================================================================

_BTS_BORDER="+========================================================+"

_bts_ui_init() {
    local on=0
    case "${bts_config[color]:-}" in
        1) on=1 ;;
        0) on=0 ;;
        *) [[ -z "${NO_COLOR:-}" && -t 2 ]] && on=1 ;;
    esac
    if ((on)); then
        bts_config["ok"]=$'\033[1;32mOK\033[0m'
        bts_config["fail"]=$'\033[1;31mFAIL\033[0m'
        bts_config[color]=1
    else
        bts_config["ok"]=OK
        bts_config["fail"]=FAIL
        bts_config[color]=0
    fi
}

_bts_print() {
    _bts_emit "${1:-}"
}

bts_section() {
    [[ "${bts_config[format]}" == 1 ]] || return 0
    local title="${1:-}"
    _bts_print ""
    _bts_print "  ${_BTS_BORDER}"
    _bts_print "  |  ${title}"
    _bts_print "  ${_BTS_BORDER}"
}

_bts_case_ok() {
    _bts_emit "  [${bts_config[ok]}] $1"
}

_bts_case_fail() {
    _bts_emit "  [${bts_config[fail]}] $1"
}

_bts_summary() {
    local _bts_sum_passed="${bts_config[passed]:-0}"
    local _bts_sum_failed="${bts_config[failed]:-0}"
    local _bts_sum_total=""
    _bts_print ""
    bts_section "Test summary"
    _bts_print "  Passed: ${_bts_sum_passed}"
    _bts_print "  Failed: ${_bts_sum_failed}"
    _bts_sum_total="$(_bts_add_u64 "$_bts_sum_passed" "$_bts_sum_failed" 2>/dev/null)" || _bts_sum_total=""
    if [[ -n "$_bts_sum_total" ]]; then
        _bts_print "  Total:  ${_bts_sum_total}"
    else
        _bts_print "  Total:  unavailable"
    fi
    if _bts_outcome_ok; then
        _bts_print ""
        _bts_print "  [${bts_config[ok]}] - All tests passed"
        return 0
    fi
    _bts_print "  [${bts_config[fail]}] - ${_bts_sum_failed} test(s) failed"
    return 1
}
