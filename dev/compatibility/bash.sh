#!/usr/bin/env bash
# Build one pinned GNU bash. Invoked by dev/tools.sh bash-<version>.

_COMPAT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pins.sh
source "${_COMPAT_DIR}/pins.sh"
if ! declare -F _dev_fetch >/dev/null; then
    # shellcheck source=../tools.sh
    source "${_COMPAT_DIR}/../tools.sh"
fi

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
    gpg --batch --quiet --homedir "$home" --import "${_COMPAT_DIR}/gnu-bash-maintainer.asc"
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
    # dev/tools.sh prints this after the function returns.
    # shellcheck disable=SC2034
    BASH_BIN="$bin"
}
