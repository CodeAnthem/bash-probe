# Tool pins for BashProbe development. Not a runtime dependency.
# Sourced by dev/tools.sh. ShellCheck, linting this file alone, cannot see those reads.
# shellcheck disable=SC2034
# shellcheck shell=bash

# ShellCheck 0.11.0 linux x86_64 tarball.
# SHA-256 matches the GitHub release asset digest and two local downloads.
# That digest is GitHub's hash of the hosted asset, not a signature from the
# ShellCheck maintainer.
SHELLCHECK_VERSION=0.11.0
SHELLCHECK_URL=https://github.com/koalaman/shellcheck/releases/download/v0.11.0/shellcheck-v0.11.0.linux.x86_64.tar.xz
SHELLCHECK_SHA256=8c3be12b05d5c177a04c29e3c78ce89ac86f1595681cab149b65b97c4e227198

# Bats 1.13.0. The GitHub tag archive has no release-asset checksum.
# SHA-256 is from two identical downloads of that generated archive.
# Two matching downloads show the bytes were stable; they do not prove origin.
BATS_VERSION=1.13.0
BATS_URL=https://github.com/bats-core/bats-core/archive/refs/tags/v1.13.0.tar.gz
BATS_SHA256=a85e12b8828271a152b338ca8109aa23493b57950987c8e6dff97ba492772ff3
