#!/usr/bin/env bash
# Fetch pinned ShellCheck and Bats into a user cache. Tests do not download again.
# Automatic install is Linux x86_64. Elsewhere, install the pinned versions and
# export SHELLCHECK_BIN and BATS_BIN.
set -euo pipefail

_DEV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pins.sh
source "${_DEV_DIR}/pins.sh"

BASHPROBE_TOOLS_CACHE="${BASHPROBE_TOOLS_CACHE:-${XDG_CACHE_HOME:-${HOME}/.cache}/bash-probe/tools}"

_dev_sha256() {
    local file="$1" want="$2" got
    got="$(sha256sum "$file" | awk '{print $1}')"
    if [[ "$got" != "$want" ]]; then
        printf 'checksum mismatch for %s\n  got  %s\n  want %s\n' "$file" "$got" "$want" >&2
        return 1
    fi
}

_dev_linux_x64() {
    [[ "$(uname -s):$(uname -m)" == "Linux:x86_64" ]]
}

_dev_fetch() {
    local url="$1" dest="$2"
    if [[ -f "$dest" ]]; then
        return 0
    fi
    mkdir -p "$(dirname "$dest")"
    curl --fail --silent --show-error --location --max-time 120 "$url" -o "${dest}.partial"
    mv "${dest}.partial" "$dest"
}

dev_tools_shellcheck() {
    if [[ -n "${SHELLCHECK_BIN:-}" && -x "${SHELLCHECK_BIN}" ]]; then
        return 0
    fi
    _dev_linux_x64 || {
        printf 'Install ShellCheck %s and set SHELLCHECK_BIN.\n' "$SHELLCHECK_VERSION" >&2
        return 1
    }
    local dest="${BASHPROBE_TOOLS_CACHE}/shellcheck-${SHELLCHECK_VERSION}"
    local bin="${dest}/shellcheck"
    local arc="${BASHPROBE_TOOLS_CACHE}/shellcheck-v${SHELLCHECK_VERSION}.linux.x86_64.tar.xz"
    if [[ ! -x "$bin" ]]; then
        _dev_fetch "$SHELLCHECK_URL" "$arc"
        _dev_sha256 "$arc" "$SHELLCHECK_SHA256"
        mkdir -p "$dest"
        tar -xJf "$arc" -C "$dest" --strip-components=1
    fi
    SHELLCHECK_BIN="$bin"
}

dev_tools_bats() {
    if [[ -n "${BATS_BIN:-}" && -x "${BATS_BIN}" ]]; then
        return 0
    fi
    local dest="${BASHPROBE_TOOLS_CACHE}/bats-${BATS_VERSION}"
    local bin="${dest}/bin/bats"
    local arc="${BASHPROBE_TOOLS_CACHE}/bats-${BATS_VERSION}.tar.gz"
    if [[ ! -x "$bin" ]]; then
        _dev_fetch "$BATS_URL" "$arc"
        _dev_sha256 "$arc" "$BATS_SHA256"
        rm -rf "$dest"
        mkdir -p "$dest"
        tar -xzf "$arc" -C "$dest" --strip-components=1
    fi
    BATS_BIN="$bin"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    if [[ "${1:-}" == bash-* ]]; then
        # shellcheck source=compatibility/bash.sh
        source "${_DEV_DIR}/compatibility/bash.sh"
        dev_tools_bash "${1#bash-}"
        printf '%s\n' "$BASH_BIN"
        exit 0
    fi
    dev_tools_shellcheck
    dev_tools_bats
    printf 'shellcheck %s\n' "$SHELLCHECK_BIN"
    printf 'bats %s\n' "$BATS_BIN"
fi
