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

# GNU bash release tarballs from ftp.gnu.org.
# Each .sig is a good signature by Chet Ramey <chet@cwru.edu>,
# DSA fingerprint 7C01 35FB 088A AF6C 66C6 50B9 BB58 69F0 64EA 74AB.
# That key was exported from https://ftp.gnu.org/gnu/gnu-keyring.gpg
# (sha256 4ca09b53f83528ed6b73d2e212f03f659fedc7e16da6369f0ae7b6da5c0acf82,
# two identical downloads) into dev/gnu-bash-maintainer.asc.
# GnuPG has no ownertrust path on the machine that checked them, so it also
# reports the key as uncertified. The signature itself is good.
# SHA-256 below is of the signed bytes and of the signature file.
BASH_5_2_37_VERSION=5.2.37
BASH_5_2_37_URL=https://ftp.gnu.org/gnu/bash/bash-5.2.37.tar.gz
BASH_5_2_37_SHA256=9599b22ecd1d5787ad7d3b7bf0c59f312b3396d1e281175dd1f8a4014da621ff
BASH_5_2_37_SIG_SHA256=f6498d2cd21061c271302f09065a32a5c52aa79584511d84e29b45ce493a69f4

BASH_5_3_0_VERSION=5.3.0
BASH_5_3_0_URL=https://ftp.gnu.org/gnu/bash/bash-5.3.tar.gz
BASH_5_3_0_SHA256=0d5cd86965f869a26cf64f4b71be7b96f90a3ba8b3d74e27e8e9d9d5550f31ba
BASH_5_3_0_SIG_SHA256=bd32023612c9554182393b10d9db909fc5e35e2f07b38e327ff65e500288a9ad
