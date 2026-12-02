#!/usr/bin/env bash
# External Bats checks. Not required to run BashProbe on a project.
# Bounded so a hung child cannot wait forever. Kills the group if the deadline hits.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=tools.sh
source "${ROOT}/dev/tools.sh"
dev_tools_bats

log="$(mktemp)"
deadline="${BASHPROBE_CONTRACT_DEADLINE:-60}"
rc=0
timeout --signal=TERM --kill-after=5 "$deadline" \
    "$BATS_BIN" --timing "${ROOT}/tests/contract.bats" >"$log" 2>&1 || rc=$?

if ((rc == 0)); then
    rm -f "$log"
    printf 'OK\n' >&2
    exit 0
fi
cat "$log" >&2
rm -f "$log"
if ((rc == 124 || rc == 137)); then
    printf 'contract deadline %ss exceeded\n' "$deadline" >&2
fi
exit "$rc"
