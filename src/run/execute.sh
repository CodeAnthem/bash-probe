#!/usr/bin/env bash
# ==================================================================================================
# BashProbe execute one test file (current process)
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-20 | Modified: 2026-09-20
# ==================================================================================================

_bts_sourceFile() {
    local path="${1:-}"
    [[ -n "$path" && -f "$path" ]] || return 1
    # shellcheck disable=SC1090
    source "$path"
}

_bts_executeFile() {
    local file="$1"
    local fn
    local -A seen=()
    local -a suites=()

    bts_config["current_file"]="$file"

    while read -r _ _ fn; do
        [[ -n "$fn" ]] || continue
        seen["$fn"]=1
    done < <(declare -F)

    _bts_sourceFile "$file" || return 1

    while read -r _ _ fn; do
        [[ "$fn" == suite_* ]] || continue
        [[ -z "${seen[$fn]:-}" ]] || continue
        suites+=("$fn")
    done < <(declare -F)

    if ((${#suites[@]} == 0)); then
        bts_fail "no suite_* functions in ${file}"
        return 0
    fi

    local suite_rc=0 sorted_name listing sorted sort_rc=0
    local -a ordered=()
    listing="$(mktemp)"
    sorted="$(mktemp)"
    printf '%s\n' "${suites[@]}" >"$listing"
    LC_ALL=C sort "$listing" >"$sorted" || sort_rc=$?
    if ((sort_rc != 0)); then
        rm -f "$listing" "$sorted"
        bts_fail "suite sort failed"
        return 1
    fi
    while IFS= read -r sorted_name || [[ -n "$sorted_name" ]]; do
        [[ -n "$sorted_name" ]] || continue
        ordered+=("$sorted_name")
    done <"$sorted"
    rm -f "$listing" "$sorted"
    if ((${#ordered[@]} == 0)); then
        bts_fail "suite sort produced no names"
        return 1
    fi

    for fn in "${ordered[@]}"; do
        bts_config["suite"]="${fn#suite_}"
        bts_section "Suite: ${bts_config[suite]}"
        set +e
        "$fn"
        suite_rc=$?
        set -e
        if ((suite_rc != 0)); then
            bts_fail "suite ${bts_config[suite]} returned non-zero"
        fi
    done
}
