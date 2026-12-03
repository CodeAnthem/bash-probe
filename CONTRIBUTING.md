# Contributing

Verified interpreters: Bash 5.2.37 and 5.3.0. Bash 4.3 is still the intended floor and is not verified. Git, `curl`, `gpg`, `make`, and `sha256sum` are used by `bash dev/tools.sh`. `bash dev/tools.sh bash-5.2.37` and `bash-5.3.0` delegate the build to `dev/compatibility/bash.sh`. CI builds those versions from `dev/compatibility/pins.sh` only after the maintainer signature and the SHA-256 both match, then runs the same checks on each. The 5.2.37 build adds `-Wno-error=implicit-function-declaration` because GCC 14 rejects an implicit `write` in that release's bundled termcap. It does not run Bash 4.3.

```bash
bash dev/tools.sh
bash dev/selftest.sh
bash dev/shellcheck.sh
bash dev/docs.sh
bash dev/contract.sh
```

[docs/checks.md](docs/checks.md) says what `dev/docs.sh` covers and what a person still has to read. [docs/next.md](docs/next.md) records work that is not implemented.

`dev/tools.sh` downloads ShellCheck 0.11.0 and Bats 1.13.0 on Linux x86_64 and checks the pins in `dev/pins.sh`. On another platform, install those versions and set `SHELLCHECK_BIN` and `BATS_BIN`. After that, the three checks do not use the network.

`dev/selftest.sh` is the native suite. `dev/docs.sh` checks the public reference against the source. `dev/contract.sh` is the external Bats suite and stops at 60 seconds (`BASHPROBE_CONTRACT_DEADLINE`). Bats is not needed by a project that only runs BashProbe.

`bts_log`, `bts_debug`, `bts_info`, `bts_warn`, `bts_error`, `bts_fatal`, and `bts_status` are runner logging. They are not a test command.

Versions are in `VERSION`. The release workflow checks out that exact commit, runs the same `check` matrix as pull requests, and only then may publish. Tags look like `v0.3.0` and are not moved. The LOC badge counts `src/**/*.sh` on `main` and on manual dispatch. It does not run on pull requests. Before 1.0.0, a breaking change is allowed only in a minor version and must be described in `CHANGELOG.md`. A patch does not change the contract. A dev-tool pin change does not by itself require a release.

Do not commit `.cache/` or a fail log.
