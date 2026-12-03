#!/usr/bin/env bash
# A note shelf. One directory, one file per note.
set -euo pipefail

dir="${SHELF_DIR:?}"
cmd="${1:-}"

shelf_name_ok() {
    local name="$1"
    [[ -n "$name" && "$name" != */* && "$name" != "." && "$name" != ".." ]]
}

case "$cmd" in
    add)
        name="${2:-}"
        text="${3:-}"
        if ! shelf_name_ok "$name" || [[ -z "$text" ]]; then
            printf 'usage: shelf add NAME TEXT\n' >&2
            exit 2
        fi
        mkdir -p -- "$dir"
        printf '%s\n' "$text" >"${dir}/${name}"
        ;;
    list)
        mkdir -p -- "$dir"
        find "$dir" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' | LC_ALL=C sort
        ;;
    get)
        name="${2:-}"
        if ! shelf_name_ok "$name"; then
            printf 'usage: shelf add|list|get\n' >&2
            exit 2
        fi
        if [[ ! -f "${dir}/${name}" ]]; then
            printf 'missing\n' >&2
            exit 1
        fi
        cat -- "${dir}/${name}"
        ;;
    *)
        printf 'usage: shelf add|list|get\n' >&2
        exit 2
        ;;
esac
