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

# The pinned tarball must match Chet Ramey's signature, not only its hash.
_dev_verify_bash_sig() {
    local arc="$1" sig="$2"
    local home="${BASHPROBE_TOOLS_CACHE}/gnupg"
    command -v gpg >/dev/null || {
        printf 'gpg is required to verify the pinned Bash signature\n' >&2
        return 1
    }
    mkdir -p "$home"
    chmod 700 "$home"
    gpg --batch --quiet --homedir "$home" --import "${_DEV_DIR}/gnu-bash-maintainer.asc"
    gpg --batch --quiet --homedir "$home" --verify "$sig" "$arc"
}

# Build one pinned GNU bash. $1 is 5.2.37 or 5.3.0.
dev_tools_bash() {
    local version="$1" url sha sigsha
    case "$version" in
        5.2.37)
            url="$BASH_5_2_37_URL"
            sha="$BASH_5_2_37_SHA256"
            sigsha="$BASH_5_2_37_SIG_SHA256"
            ;;
        5.3.0)
            url="$BASH_5_3_0_URL"
            sha="$BASH_5_3_0_SHA256"
            sigsha="$BASH_5_3_0_SIG_SHA256"
            ;;
        *)
            printf 'no bash pin for %s\n' "$version" >&2
            return 1
            ;;
    esac
    local dest="${BASHPROBE_TOOLS_CACHE}/bash-${version}"
    local bin="${dest}/bin/bash"
    local src="${BASHPROBE_TOOLS_CACHE}/src/bash-${version}"
    local arc="${BASHPROBE_TOOLS_CACHE}/bash-${version}.tar.gz"
    local sig="${arc}.sig"
    if [[ ! -x "$bin" ]]; then
        _dev_linux_x64 || {
            printf 'Build Bash %s on Linux x86_64, or put that bash first on PATH.\n' "$version" >&2
            return 1
        }
        _dev_fetch "$url" "$arc"
        _dev_fetch "${url}.sig" "$sig"
        _dev_sha256 "$arc" "$sha"
        _dev_sha256 "$sig" "$sigsha"
        _dev_verify_bash_sig "$arc" "$sig"
        mkdir -p "$src" "$dest"
        tar -xzf "$arc" -C "$src" --strip-components=1
        # GCC 14 rejects an implicit write() in the 5.2.37 bundled termcap.
        local -a cflags=()
        if [[ "$version" == 5.2.37 ]]; then
            cflags=(CFLAGS=-Wno-error=implicit-function-declaration)
        fi
        (cd "$src" && ./configure "${cflags[@]}" --prefix="$dest" && make -j"$(nproc)" && make install)
    fi
    local got
    got="$("$bin" -c 'printf "%s.%s.%s" "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}" "${BASH_VERSINFO[2]}"')"
    if [[ "$got" != "$version" ]]; then
        printf 'built bash is %s, not %s\n' "$got" "$version" >&2
        return 1
    fi
    BASH_BIN="$bin"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    if [[ "${1:-}" == bash-* ]]; then
        dev_tools_bash "${1#bash-}"
        printf '%s\n' "$BASH_BIN"
        exit 0
    fi
    dev_tools_shellcheck
    dev_tools_bats
    printf 'shellcheck %s\n' "$SHELLCHECK_BIN"
    printf 'bats %s\n' "$BATS_BIN"
fi
