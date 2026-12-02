#!/usr/bin/env bash
# ==================================================================================================
# BashProbe execute one test file (current process)
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-20 | Modified: 2026-12-02
# ==================================================================================================

_bts_sourceFile() {
    local path="${1:-}"
    [[ -n "$path" && -f "$path" ]] || return 1
    # shellcheck disable=SC1090
    source "$path"
}

# The hook runs with errexit off. This does not use ||, so a hook that turns
# errexit on and then fails still aborts the process. The caller's errexit
# bit is restored when the hook returns. bts_teardown is not installed here.
# _bts_hook_rc is the caller's local. A nested assertion has its own locals.
_bts_invoke_hook() {
    local _bts_caller_e=0
    case $- in
        *e*) _bts_caller_e=1 ;;
    esac
    set +e
    "$1"
    _bts_hook_rc=$?
    if [[ "$_bts_caller_e" == 1 ]]; then
        set -e
    else
        set +e
    fi
    return 0
}

_bts_executeFile() {
    local _bts_exec_path="$1"
    local _bts_fn
    local _bts_hook_rc=0 _bts_setup_rc=0
    local -A _bts_seen=()
    local -a _bts_suites=()

    bts_config["current_file"]="$_bts_exec_path"

    while read -r _ _ _bts_fn; do
        [[ -n "$_bts_fn" ]] || continue
        _bts_seen["$_bts_fn"]=1
    done < <(declare -F)

    _bts_sourceFile "$_bts_exec_path" || return 1

    while read -r _ _ _bts_fn; do
        [[ "$_bts_fn" == suite_* ]] || continue
        [[ -z ${_bts_seen[$_bts_fn]:-} ]] || continue
        _bts_suites+=("$_bts_fn")
    done < <(declare -F)

    if ((${#_bts_suites[@]} == 0)); then
        bts_fail "no suite_* functions in ${_bts_exec_path}"
        return 0
    fi

    local _bts_sorted_name _bts_listing _bts_sorted _bts_sort_rc=0
    local -a _bts_ordered=()
    _bts_listing="$(mktemp)"
    _bts_sorted="$(mktemp)"
    printf '%s\n' "${_bts_suites[@]}" >"$_bts_listing"
    LC_ALL=C sort "$_bts_listing" >"$_bts_sorted" || _bts_sort_rc=$?
    if ((_bts_sort_rc != 0)); then
        rm -f "$_bts_listing" "$_bts_sorted"
        bts_fail "suite sort failed"
        return 1
    fi
    while IFS= read -r _bts_sorted_name || [[ -n "$_bts_sorted_name" ]]; do
        [[ -n "$_bts_sorted_name" ]] || continue
        _bts_ordered+=("$_bts_sorted_name")
    done <"$_bts_sorted"
    rm -f "$_bts_listing" "$_bts_sorted"
    if ((${#_bts_ordered[@]} == 0)); then
        bts_fail "suite sort produced no names"
        return 1
    fi

    # Setup, suites, teardown. Teardown is a normal call after that sequence.
    # A failing setup skips the suites and still reaches teardown. exit does not.
    if declare -F bts_setup >/dev/null; then
        bts_config["suite"]="setup"
        _bts_invoke_hook bts_setup
        _bts_setup_rc="$_bts_hook_rc"
        if [[ "$_bts_hook_rc" != 0 ]]; then
            bts_fail "bts_setup returned ${_bts_hook_rc}"
        fi
    fi

    if [[ "$_bts_setup_rc" == 0 ]]; then
        for _bts_fn in "${_bts_ordered[@]}"; do
            bts_config["suite"]="${_bts_fn#suite_}"
            bts_section "Suite: ${bts_config[suite]}"
            _bts_invoke_hook "$_bts_fn"
            if [[ "$_bts_hook_rc" != 0 ]]; then
                bts_fail "suite ${bts_config[suite]} returned non-zero"
            fi
        done
    fi

    if declare -F bts_teardown >/dev/null; then
        bts_config["suite"]="teardown"
        _bts_invoke_hook bts_teardown
        if [[ "$_bts_hook_rc" != 0 ]]; then
            bts_fail "bts_teardown returned ${_bts_hook_rc}"
        fi
    fi
    return 0
}
