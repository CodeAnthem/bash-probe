# BashProbe

[![lines of code](https://raw.githubusercontent.com/CodeAnthem/bash-probe/images/loc.svg)](https://github.com/CodeAnthem/bash-probe)
[![CI](https://github.com/CodeAnthem/bash-probe/actions/workflows/ci.yml/badge.svg)](https://github.com/CodeAnthem/bash-probe/actions/workflows/ci.yml)
[![latest release](https://img.shields.io/github/v/release/CodeAnthem/bash-probe)](https://github.com/CodeAnthem/bash-probe/releases/latest)
[![Bash](https://img.shields.io/badge/Bash-shell-4EAA25?logo=gnu-bash&logoColor=white)](https://www.gnu.org/software/bash/)
[![last commit](https://img.shields.io/github/last-commit/CodeAnthem/bash-probe)](https://github.com/CodeAnthem/bash-probe/commits/main)
[![MIT](https://img.shields.io/github/license/CodeAnthem/bash-probe)](LICENSE)

BashProbe runs Bash `*_TEST.sh` files one process at a time. A pass prints `OK`. A failure prints `FAIL <n> <log>` and leaves the reasons in that log. Leftover stdout or stderr from a test file is a failure. The terminal is restored after each file.

The commands are `src/main.sh` and, once sourced, `bts`, `bts_pass`, `bts_fail`, `bts_section`, `assert_eq`, `assert_ne`, `assert_rc`, `assert_contains`, `assert_not_contains`, `assert_capture`, and `bts_fixture`. A file may also define `bts_setup` and `bts_teardown`.

## Compatibility

| Bash | Result |
|------|--------|
| 5.2.37 | Verified. Required check `check (5.2.37)` |
| 5.3.0 | Verified. Required check `check (5.3.0)` |
| 4.3 | Unverified. Still the intended older floor. The 4.3.30 sources were not built on this host. Not a required check |
| 5.3.20 | Unverified. Not executed, and not a support claim |
| older than 4.3 | Unsupported |

No package manager is required to run a suite. Nix is not required. Development installs are in [CONTRIBUTING.md](CONTRIBUTING.md).

A run needs Bash, `find`, `sort`, `mktemp`, `mkdir`, `rm`, and `cat`. `stty` is used only to restore a controlling terminal.

## Install

Clone the repository and call `src/main.sh`. There is no install step.

```bash
git clone https://github.com/CodeAnthem/bash-probe.git
cd bash-probe
bash src/main.sh path/to/feature_TEST.sh
```

```bash
feature_get() {
    [[ "$1" == a ]] && printf '1\n'
}

suite_lookup() {
    local got
    got="$(feature_get a)"
    assert_eq "$got" "1" "known key returns the value"
}

suite_temp() {
    local dir
    bts_fixture dir
    printf 'ok\n' >"$dir/note"
    assert_rc 0 "note exists" test -s "$dir/note"
}
```

Save that as `lookup_TEST.sh` and run `bash src/main.sh lookup_TEST.sh`.

## Test file

A test file is named `*_TEST.sh`. It defines one or more `suite_<name>` functions. The runner sources the file and calls each new `suite_*` function in `LC_ALL=C` order. `suite_z` written above `suite_a` runs second. `setup_TEST.sh` is not collected when you pass a directory, and it is not sourced for you. If `find` cannot search a directory, discovery fails.

Record with `bts_pass` and `bts_fail`, or with one of the helpers. Any other byte on stdout or stderr is a leak, including a blank line, a trailing newline, and text shaped like a runner line. Runner status goes to a report file, not to the test's stdout or stderr. A joined condition stays one `if`: the helpers each record one result.

| Call | Arguments | Effect |
|------|-----------|--------|
| `bts` | `[-f] [--log PATH] [--selftest] [--debug] [PATH ...]` | Run tests. Quiet status, or one line per case with `-f` |
| `bts_pass` | `<label>` | Count a pass. Print it only with `-f` |
| `bts_fail` | `<label>` | Count a failure, append it to the fail log, print it with `-f` |
| `bts_section` | `<title>` | Group header, `-f` only |
| `assert_eq` | `<got> <want> [label]` | One string equality. Label defaults to `equal` |
| `assert_ne` | `<got> <unwanted> [label]` | One string inequality. Label defaults to `not equal` |
| `assert_rc` | `<status> <label> <command> [arg...]` | Run a command in this shell and compare its status |
| `assert_contains` | `<haystack> <needle> [label]` | Pass or fail on a substring |
| `assert_not_contains` | `<haystack> <needle> [label]` | Pass or fail on a missing substring |
| `assert_capture` | `<out> <err> <rc> -- <command> [arg...]` | Run a command in this shell and store stdout, stderr, and status |
| `bts_fixture` | `<var>` | Create a directory under `BTS_WORK` and assign its path |
| `bts_setup` | none; the file defines the function | Run once before the suites |
| `bts_teardown` | none; the file defines the function | Run once after the suites return |

`assert_eq` takes two or three arguments. A different count is a failure and does not compare. `assert_rc` requires an unsigned integer status (`00` is 0), a non-empty label, and a command. A bad call does not run the command. `assert_capture` requires three different variable names, then `--`, then a command. The first `--` is the separator. A later `--` is an argument.

Helpers record a failure and return 0, including a bad argument list. A later check in the same file still runs. The failure count is the result.

`assert_rc` and `assert_capture` run the command in the current shell, so assignments survive. Each call keeps its own label, expected status, command, and capture files. A nested call does not replace the outer ones. They turn errexit off for that command, then restore the caller's errexit bit. The command does not run with the caller's errexit. A command that turns errexit on and then fails aborts the process; that is a crash, not a captured status. The helpers do not use `||` around the command, which would hide that abort. Other options are left as the command left them. The runner enables `nounset` and `pipefail` for the file. An unset expansion aborts the process even when errexit is off. A pipeline is not a word list; put it in a function. `assert_rc` does not catch the command's output, so a byte it prints is a leak. `assert_capture` sends stdout and stderr to their own files and stores them, including empty output, whitespace, and trailing newlines. It records a pass only after both streams were read and all three variables were assigned. A failed open or read is a failed capture and does not assign. A non-zero status is the `rc` variable, not a failed capture. If either stream contains a NUL, the check fails, the message names the stream and the status, and the three variables are left unchanged. EOF from `read` is the end of a stream that has no NUL. It is not an error.

A capture or fixture destination is one plain scalar. It may be unset, and it may be exported. It is not a destination when it is readonly, an integer, upper or lower case, a nameref, an indexed or associative array, or traced. `PATH` and `HOME` are ordinary strings and are accepted. Shell special parameters are not destinations, including `IFS`, `PWD`, `OLDPWD`, `LINENO`, `REPLY`, `UID`, and the other `BASH_*`, `COMP_*`, and `READLINE_*` parameters. Two names that are namerefs of one variable are refused, because a nameref is not a destination. Different plain names are different variables. A refused destination does not run the command and does not create the fixture directory. The three capture names are checked again after the command returns. If the command turned one into an unsupported destination, none of the three values is stored. The command's own changes are left in place.

Do not assign `bts_config`, any name starting with `_bts_`, or any name starting with `BTS_`. Those are the runner. The file frame (`_bts_exec_path`, `_bts_fn`, `_bts_hook_rc`, `_bts_setup_rc`, and the assertion locals) is in that prefix and is visible to the test while it runs. Assigning one of those names changes the runner.

`bts_setup`, when the file defines it, runs once after the suite names are sorted and before the suites. A non-zero status records `bts_setup returned N` and skips the suites. `bts_teardown` then runs. It also runs when a suite returns non-zero. It does not run when the file has no `suite_*` function, when sorting fails, when the file calls `exit`, or when the process is killed. It is a normal call. It is not an EXIT trap, and `trap -p EXIT` stays the counts writer. Output from either hook is a leak. A non-zero teardown records `bts_teardown returned N` and is an assertion failure, not a crash. Both hooks run with errexit off, with the same restore rule as `assert_rc`.

`bts_fixture` creates a directory under the per-file `BTS_WORK` directory. The parent deletes that directory after the file, including when teardown did not run. Teardown is for resources outside it. `assert_capture` also stores its temporary files there.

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
- `exit` before the runner marks the file finished is `CRASH`. Passes already counted are kept when the EXIT trap still writes the counts. A trap that does not write them drops those passes. A normal return records success, then the file's EXIT handler still runs. The runner's counts writer does not replace that success record. Output from the handler is a leak. A handler that then exits 0 is finished. A handler that exits 1 is an assertion failure only when the counts recorded a failure. Any other status, including a signal, is `CRASH`. `bts_pass` and `bts_fail` in the handler update that success record. If the update cannot be written, the process exits 3 and the run is `CRASH`. The previous totals are dropped when the file has to be removed. Later suites in that file do not run after `exit`. `bts_teardown` does not run on that path.
- A counts file is one `passed` field, one `failed` field, and one `clean` field, and it contains no NUL. Each value is an unsigned integer from 0 through 9223372036854775807. `clean` is `0` or `1`. Any other line, a missing or duplicate field, a NUL, or a value outside that range is `CRASH` and is not used in arithmetic. A later increment that would pass that maximum does not wrap. Overflow, a counter that is not one of those integers, or a failed counts write is not `OK`. The largest accepted counter is kept. The next one is a crash.
- `SIGKILL` of a file is recorded as `CRASH` with status 137. The shell may also print `Killed` on stderr.

## License

[MIT](LICENSE)
