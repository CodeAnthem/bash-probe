#!/usr/bin/env bash
# BashProbe native self-test. Quiet: stderr is OK, or FAIL n <log>.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash "${ROOT}/dev/docs.sh"
exec bash "${ROOT}/src/main.sh" --selftest "$@"
