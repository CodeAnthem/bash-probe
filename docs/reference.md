# Reference

`bash src/main.sh` runs the files and directories you pass. Source `src/main.sh` when you want the helpers in the current shell without starting a run.

The [shelf example](../examples/shelf/COVERAGE.md) uses every command below, including a failure, a crash, a leak, setup, teardown, and a value remembered across suites.

## Runner

```text
bts [-f] [--log PATH] [--selftest] [--debug] [PATH ...]
```

`-f` and `--format` print each result. Without them, a passing file is silent until the final `OK`. `--debug` prints suite debug lines. `--selftest` runs this repository's own `tests/` directory. `--log` sets the fail log.

| Exit | stderr | Fail log |
|------|--------|----------|
| 0 | `OK` | removed |
| 1 | `FAIL <n> <path>` | failures, leaks, and crashes |
| 2 | usage, or a path that cannot be used | none |

## Test files

A collected file is named `*_TEST.sh`. The runner sources it and calls each `suite_*` function that the file defined, in `LC_ALL=C` order. `suite_z` written above `suite_a` runs second.

`setup_TEST.sh` is not collected when you pass a directory, and it is not sourced for you. If `find` cannot search a directory, discovery fails.

The runner enables `nounset` and `pipefail` for the file. An unset expansion aborts the process even when errexit is off.

Do not assign `bts_config`, any name starting with `_bts_`, or any name starting with `BTS_`. Those belong to the runner. The file frame is visible while the file runs, including `_bts_exec_path`, `_bts_fn`, `_bts_hook_rc`, `_bts_setup_rc`, and the assertion locals. Assigning one of those names changes the runner.

## Results

| Call | Arguments | Effect |
|------|-----------|--------|
| `bts` | `[-f] [--log PATH] [--selftest] [--debug] [PATH ...]` | Run the given files and directories |
| `bts_pass` | `<label>` | Count a pass. Printed only with `-f` |
| `bts_fail` | `<label>` | Count a failure, append it to the fail log, print it with `-f` |
| `bts_section` | `<title>` | A group heading, printed only with `-f` |
| `assert_eq` | `<got> <want> [label]` | String equality. The default label is `equal` |
| `assert_ne` | `<got> <unwanted> [label]` | String inequality. The default label is `not equal` |
| `assert_contains` | `<haystack> <needle> [label]` | Pass when the needle is a substring |
| `assert_not_contains` | `<haystack> <needle> [label]` | Pass when the needle is absent |
| `assert_rc` | `<status> <label> <command> [arg...]` | Run a command in this shell and compare its status |
| `assert_capture` | `<out> <err> <rc> -- <command> [arg...]` | Run a command in this shell and store stdout, stderr, and status |
| `bts_fixture` | `<var>` | Create a directory under `BTS_WORK` and assign its path |

`assert_eq` takes two or three arguments. A different count fails and does not compare.

`assert_rc` needs an unsigned integer status (`00` is 0), a non-empty label, and a command. A bad call does not run the command. The command's own output is not captured, so a byte it prints is a leak. A pipeline is not a word list; put it in a function.

`assert_capture` needs three different variable names, then `--`, then a command. The first `--` is the separator. A later `--` is an argument. Stdout and stderr go to their own files and are stored as given, including empty output, whitespace, and trailing newlines. The check passes only after both streams were read and all three variables were assigned. A failed open or read fails the capture and does not assign. A non-zero status is stored in the `rc` variable. It is not, by itself, a failed capture. If either stream contains a NUL, the check fails, the message names the stream and the status, and the three variables stay as they were. End of file from `read` is the end of a stream that has no NUL. It is not an error.

Helpers record a failure and return 0, including a bad argument list. Later checks in the same file still run. The failure count is the result of the file.

`assert_rc` and `assert_capture` turn errexit off for the command, then restore the caller's errexit bit. The command does not run with the caller's errexit. A command that turns errexit on and then fails aborts the process. That is a crash, not a captured status. The helpers do not put `||` around the command, which would hide that abort. Other options stay as the command left them. Each call keeps its own label, expected status, command, and capture files. A nested call does not replace the outer ones.

## Destinations

A capture variable or a fixture variable is one plain scalar. It may be unset, and it may be exported. It is refused when it is readonly, an integer, upper or lower case, a nameref, an indexed or associative array, or traced. `PATH` and `HOME` are ordinary strings and are accepted. Shell special parameters are not destinations, including `IFS`, `PWD`, `OLDPWD`, `LINENO`, `REPLY`, `UID`, and the other `BASH_*`, `COMP_*`, and `READLINE_*` parameters.

Two names that are namerefs of one variable are refused, because a nameref is not a destination. Different plain names are different variables. A refused destination does not run the command and does not create the fixture directory.

The three capture names are checked again after the command returns. If the command turned one into an unsupported destination, none of the three values is stored. Changes the command made are left in place.

## Setup and teardown

`bts_setup`, when the file defines it, runs once after the suite names are sorted and before the suites. A non-zero status records `bts_setup returned N` and skips the suites. `bts_teardown` then runs.

`bts_teardown` also runs when a suite returns non-zero. It does not run when the file has no `suite_*` function, when sorting fails, when the file calls `exit`, or when the process is killed. It is a normal call. It is not an EXIT trap, and the EXIT trap remains the counts writer.

Output from either hook is a leak. A non-zero teardown records `bts_teardown returned N` and is an assertion failure, not a crash. Both hooks run with errexit off, with the same restore rule as `assert_rc`.

## Files and crashes

`bts_fixture` creates a directory under the per-file `BTS_WORK` directory. The parent deletes that directory after the file, including when teardown did not run. Use teardown for resources outside it. `assert_capture` stores its temporary files there too.

`exit` before the runner has marked the file finished is a crash. Passes already counted are kept when the EXIT trap still writes the counts. A trap that does not write them drops those passes. Later suites in that file do not run, and `bts_teardown` does not run.

A normal return records success, then the file's EXIT handler still runs. The runner's counts writer does not replace that success record. Output from the handler is a leak. A handler that then exits 0 is finished. A handler that exits 1 is an assertion failure only when the counts recorded a failure. Any other status, including a signal, is a crash. Bash before 5.2 does not report `kill` of the shell from an EXIT trap as a signal status. A signal delivered by another process is still that status. The verified 4.3 interpreter is 4.3.48; earlier 4.3 patches were not run. `bts_pass` and `bts_fail` in the handler update that success record. If the update cannot be written, the process exits 3 and the run is a crash. The previous totals are dropped when the file has to be removed.

A counts file is one `passed` field, one `failed` field, and one `clean` field, and it contains no NUL. Each value is an unsigned integer from 0 through 9223372036854775807. `clean` is `0` or `1`. Any other line, a missing or duplicate field, a NUL, or a value outside that range is a crash and is not used in arithmetic. A later increment that would pass that maximum does not wrap. Overflow, a counter that is not one of those integers, or a failed counts write is not `OK`. The largest accepted counter is kept. The next one is a crash.

`SIGKILL` of a file is a crash with status 137. The shell may also print `Killed` on stderr.

There is no per-file deadline. A file that does not return holds the run.
