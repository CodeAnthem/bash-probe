# GNU bash pins for the compatibility builds. Not a runtime dependency.
# Sourced by dev/compatibility/bash.sh.
# shellcheck disable=SC2034
# shellcheck shell=bash

# GNU bash release tarballs from ftp.gnu.org.
# Each .sig is a good signature by Chet Ramey <chet@cwru.edu>,
# DSA fingerprint 7C01 35FB 088A AF6C 66C6 50B9 BB58 69F0 64EA 74AB.
# That key was exported from https://ftp.gnu.org/gnu/gnu-keyring.gpg
# (sha256 4ca09b53f83528ed6b73d2e212f03f659fedc7e16da6369f0ae7b6da5c0acf82,
# two identical downloads) into dev/compatibility/gnu-bash-maintainer.asc.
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

# Later patch levels use the newest signed rolled tarball, then the signed
# patches in dev/compatibility/patches.sha256. Two downloads of each new
# file matched. 5.1.16 and 5.2.37 already are their latest patch levels.
# 5.3.0 stays; 5.3.20 is that same tarball plus patches 001-020.
BASH_4_3_48_VERSION=4.3.48
BASH_4_3_48_URL=https://ftp.gnu.org/gnu/bash/bash-4.3.30.tar.gz
BASH_4_3_48_SHA256=317881019bbf2262fb814b7dd8e40632d13c3608d2f237800a8828fbb8a640dd
BASH_4_3_48_SIG_SHA256=b3b789f44b44dba81c0fd6f9b55d6190fbc0cbd2072d7ecadc9b5192e94cb7d4

BASH_4_4_23_VERSION=4.4.23
BASH_4_4_23_URL=https://ftp.gnu.org/gnu/bash/bash-4.4.18.tar.gz
BASH_4_4_23_SHA256=604d9eec5e4ed5fd2180ee44dd756ddca92e0b6aa4217bbab2b6227380317f23
BASH_4_4_23_SIG_SHA256=380fac772033942fcffa9273b990e39cff7614c462ebdbaea3c3f1b3f8853ed7

BASH_5_0_18_VERSION=5.0.18
BASH_5_0_18_URL=https://ftp.gnu.org/gnu/bash/bash-5.0.tar.gz
BASH_5_0_18_SHA256=b4a80f2ac66170b2913efbfb9f2594f1f76c7b1afd11f799e22035d63077fb4d
BASH_5_0_18_SIG_SHA256=a7766ea28205a21b444f6bf9d9c8dcd95c80763653267668d9097006def626ff

BASH_5_1_16_VERSION=5.1.16
BASH_5_1_16_URL=https://ftp.gnu.org/gnu/bash/bash-5.1.16.tar.gz
BASH_5_1_16_SHA256=5bac17218d3911834520dad13cd1f85ab944e1c09ae1aba55906be1f8192f558
BASH_5_1_16_SIG_SHA256=5a32702889f92e27634cfbf068598d6ddcb9b31cc25e963d43a4ff2f2019aa82

BASH_5_3_20_VERSION=5.3.20
BASH_5_3_20_URL=https://ftp.gnu.org/gnu/bash/bash-5.3.tar.gz
BASH_5_3_20_SHA256=0d5cd86965f869a26cf64f4b71be7b96f90a3ba8b3d74e27e8e9d9d5550f31ba
BASH_5_3_20_SIG_SHA256=bd32023612c9554182393b10d9db909fc5e35e2f07b38e327ff65e500288a9ad
