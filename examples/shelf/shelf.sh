#!/usr/bin/env bash
# A note shelf. One directory, one file per note.
set -euo pipefail

dir="${SHELF_DIR:?}"
cmd="${1:-}"

case "$cmd" in
    add)
        name="${2:-}"
        text="${3:-}"
        if [[ -z "$name" || "$name" == */* || "$name" == "." || "$name" == ".." || -z "$text" ]]; then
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
        if [[ -z "$name" || ! -f "${dir}/${name}" ]]; then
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
