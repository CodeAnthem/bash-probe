#!/usr/bin/env bash
# ==================================================================================================
# BashProbe discover *_TEST.sh
# ::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::::
# Date:          Created: 2026-09-20 | Modified: 2026-12-02
# ==================================================================================================

# find runs as its own command. A process substitution would drop its status.
_bts_collectDir() {
    local p="$1"
    local -n _bts_dest="$2"
    local listing sorted rc f abs

    listing="$(mktemp)"
    sorted="$(mktemp)"
    rc=0
    find "$p" -type f -name '*_TEST.sh' ! -name 'setup_TEST.sh' >"$listing" 2>"${listing}.err" || rc=$?
    if ((rc != 0)); then
        if [[ ! -e "$p" && ! -L "$p" ]]; then
            rm -f "$listing" "${listing}.err" "$sorted"
            bts_error "not found: $p"
            return 2
        fi
        bts_error "find failed: $p"
        if [[ -s "${listing}.err" ]]; then
            cat "${listing}.err" >&2
        fi
        rm -f "$listing" "${listing}.err" "$sorted"
        return 1
    fi
    rm -f "${listing}.err"
    LC_ALL=C sort "$listing" >"$sorted" || {
        rm -f "$listing" "$sorted"
        bts_error "sort failed: $p"
        return 1
    }
    rm -f "$listing"
    while IFS= read -r f || [[ -n "$f" ]]; do
        [[ -n "$f" ]] || continue
        abs="$(cd "$(dirname "$f")" && pwd -P)/$(basename "$f")"
        _bts_dest+=("$abs")
    done <"$sorted"
    rm -f "$sorted"
    return 0
}

_bts_collectFiles() {
    local -n _bts_files="$1"
    shift
    local p abs
    for p in "$@"; do
        if [[ -f "$p" ]]; then
            if [[ "$p" != *_TEST.sh ]]; then
                bts_error "not a *_TEST.sh: $p"
                return 2
            fi
            abs="$(cd "$(dirname "$p")" && pwd -P)/$(basename "$p")"
            _bts_files+=("$abs")
        else
            _bts_collectDir "$p" _bts_files || return $?
        fi
    done
    if ((${#_bts_files[@]} == 0)); then
        bts_error "no *_TEST.sh found"
        return 2
    fi
    return 0
}
