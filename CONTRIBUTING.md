# Contributing

Verified interpreters are listed in the README. `dev/compatibility/versions.txt` is the list CI and the release workflow both run, in parallel. Every `check (<version>)` cell from that file, and `docs`, is a required check. Do not remove a version from that file while the ruleset still names its check. ShellCheck runs once, in the 5.3.0 job.

Git, `curl`, `gpg`, `make`, `patch`, and `sha256sum` are used by `bash dev/tools.sh bash-<version>`. That command delegates to `dev/compatibility/bash.sh`. `bash V trusted cache` means the cache root, the interpreter prefix, and the directories down to the binary were private and not symlinks, and the stamp matched this machine's platform, architecture, build flags, and signing key. The binary runs only after that check. `bash V signature verification` means those checks missed and the tarball was verified again. A symlink, another owner's directory, or a group- or other-writable directory is refused and is not executed. 4.3.48 is the only 4.3 patch in `dev/compatibility/versions.txt`. Earlier 4.3 patches were not run. GCC 14 needs `-Wno-error=implicit-function-declaration`, `-Wno-error=implicit-int`, `-Wno-error=incompatible-pointer-types`, and `-Wno-error=int-conversion` for Bash older than 5.3. Bash 5.2.37's bundled termcap is the implicit `write` that started that set.

```bash
bash dev/tools.sh
bash dev/selftest.sh
bash dev/shellcheck.sh
bash dev/docs.sh
bash dev/contract.sh
```

`dev/docs.sh` is separate from `dev/selftest.sh`. It needs `python3`. Python is not a runtime dependency. [docs/checks.md](docs/checks.md) separates the static checks from the review a person still does. [docs/next.md](docs/next.md) records work that is not implemented.

`dev/tools.sh` downloads ShellCheck 0.11.0 and Bats 1.13.0 on Linux x86_64 and checks the pins in `dev/pins.sh`. On another platform, install those versions and set `SHELLCHECK_BIN` and `BATS_BIN`. After that, the three checks do not use the network.

`dev/selftest.sh` is the native suite. `dev/docs.sh` is a separate check. `dev/contract.sh` is the external Bats suite and stops at 60 seconds (`BASHPROBE_CONTRACT_DEADLINE`). Bats is not needed by a project that only runs BashProbe.

### Runner log

These calls are not test commands. They are not in the reference.

| Call |
|------|
| `bts_debug` |
| `bts_error` |
| `bts_fatal` |
| `bts_info` |
| `bts_log` |
| `bts_status` |
| `bts_warn` |

Versions are in `VERSION`. The `main` ruleset requires `docs` and `check (4.3.48)`, `check (4.4.23)`, `check (5.0.18)`, `check (5.1.16)`, `check (5.2.37)`, `check (5.3.0)`, and `check (5.3.20)`. The release workflow runs those checks, then publishes the changelog section for that version. Tags look like `v0.3.0` and are not moved. The LOC badge counts `src/**/*.sh` on `main` and on manual dispatch. It does not run on pull requests. Before 1.0.0, a breaking change is allowed only in a minor version and must be described in `CHANGELOG.md`. A patch does not change the contract. A dev-tool pin change does not by itself require a release.

Do not commit `.cache/` or a fail log.
