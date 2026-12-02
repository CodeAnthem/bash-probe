# BashProbe

BashProbe runs Bash `*_TEST.sh` files one process at a time. A pass prints `OK`. A failure prints `FAIL <n> <log>` and leaves the reasons in that log. Leftover stdout or stderr from a test file is a failure. The terminal is restored after each file.

The commands are `src/main.sh` and, once sourced, `bts`, `bts_pass`, `bts_fail`, `bts_section`, `assert_contains`, and `assert_not_contains`.

## Requirements

Verified on Bash 5.2.37 and 5.3.0. Bash 4.3 remains the intended older floor and is not verified: the 4.3.30 sources from `ftp.gnu.org` did not build on this host.

No package manager is required to run a suite. Development installs are in [CONTRIBUTING.md](CONTRIBUTING.md).

## Install

Clone the repository and call `src/main.sh`. There is no install step.

```bash
bash src/main.sh path/to/feature_TEST.sh
bash dev/selftest.sh
```

## Test file

A test file is named `*_TEST.sh`. It defines one or more `suite_<name>` functions. The runner sources the file and calls each new `suite_*` function in `LC_ALL=C` order. `suite_z` written above `suite_a` runs second. `setup_TEST.sh` is not collected when you pass a directory, and it is not sourced for you. If `find` cannot search a directory, discovery fails.

Record with `bts_pass` and `bts_fail`. Any other byte on stdout or stderr is a leak, including a blank line, a trailing newline, and text shaped like a runner line. Runner status goes to a report file, not to the test's stdout or stderr.

```bash
suite_lookup() {
    got="$(feature_get a)"
    if [[ "$got" == "1" ]]; then
        bts_pass "known key returns the value"
    else
        bts_fail "known key was '${got}'"
    fi
}
```

Use a real feature's own capture rules. BashProbe does not supply setup, teardown, or assertion helpers beyond the two substring checks.

| Call | Arguments | Effect |
|------|-----------|--------|
| `bts` | `[-f] [--log PATH] [--selftest] [--debug] [PATH ...]` | Run tests. Quiet status, or one line per case with `-f` |
| `bts_pass` | `<label>` | Count a pass. Print it only with `-f` |
| `bts_fail` | `<label>` | Count a failure, append it to the fail log, print it with `-f` |
| `bts_section` | `<title>` | Group header, `-f` only |
| `assert_contains` | `<haystack> <needle> [label]` | Pass or fail on a substring |
| `assert_not_contains` | `<haystack> <needle> [label]` | Pass or fail on a missing substring |

| Exit | stderr | Fail log |
|------|--------|----------|
| 0 | `OK` | removed |
| 1 | `FAIL <n> <path>` | failures, leaks, and crashes |
| 2 | usage or a bad path | none |

`-f` / `--format` prints each case. `--debug` prints suite debug lines. `--selftest` runs this repository's `tests/` directory.

## Bats

[Bats](https://github.com/bats-core/bats-core) and BashProbe answer different needs.

BashProbe keeps the test in Bash, isolates a whole file in one process, treats unexpected output as a failure, restores the terminal, and stays quiet when everything passed. Bats speaks TAP, isolates individual tests, and provides `run`, setup, teardown, and a large set of helpers and extensions.

This repository uses Bats only in `tests/contract.bats`, to watch BashProbe from the outside. A project that runs BashProbe does not install Bats.

## Limits

- There is no per-file timeout. `dev/contract.sh` stops at 60 seconds. A native run can still hang. A deadline inside the runner is later work.
- Suite order is `LC_ALL=C`. It is not source order.
- `exit` before the runner marks the file finished is `CRASH`. Passes already counted are kept when the EXIT trap still writes the counts. A trap that does not write them drops those passes. A normal return records success, then the file's EXIT handler still runs. The runner's counts writer does not replace that success record. Output from the handler is a leak. A handler that then exits 0 is finished. A handler that exits 1 is an assertion failure only when the counts recorded a failure. Any other status, including a signal, is `CRASH`. `bts_fail` in the handler is counted. Later suites in that file do not run after `exit`.
- A counts field that is not an unsigned integer is `CRASH`. It is not used in arithmetic.
- `SIGKILL` of a file is recorded as `CRASH` with status 137. The shell may also print `Killed` on stderr.

## License

[MIT](LICENSE)
