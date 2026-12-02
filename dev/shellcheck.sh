#!/usr/bin/env bash
# Lint production and dev scripts. Success prints OK. Findings stay on failure.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tools.sh
source "${ROOT}/dev/tools.sh"
dev_tools_shellcheck

_sc_list="$(mktemp)"
_sc_rc=0
find "$ROOT" -type f -name '*.sh' ! -path '*/.cache/*' >"$_sc_list" || _sc_rc=$?
if ((_sc_rc != 0)); then
    rm -f "$_sc_list"
    printf 'find failed\n' >&2
    exit 1
fi
mapfile -t scripts < <(LC_ALL=C sort "$_sc_list")
rm -f "$_sc_list"

if ((${#scripts[@]} == 0)); then
    printf 'no scripts to lint\n' >&2
    exit 1
fi

failed=0
for script in "${scripts[@]}"; do
    if ! "$SHELLCHECK_BIN" -s bash -S warning --rcfile "${ROOT}/.shellcheckrc" "$script"; then
        failed=$((failed + 1))
    fi
done

if ((failed > 0)); then
    printf 'FAIL %s\n' "$failed" >&2
    exit 1
fi
printf 'OK\n' >&2
