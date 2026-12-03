# Changelog

Before 1.0.0, a minor version may change behavior. Those changes are under Migration. A patch stays compatible with the minor it fixes. A published tag stays on the commit it was given.

## Unreleased

## 0.3.0

### Added

- `assert_eq`, `assert_ne`, `assert_rc`, `assert_contains`, `assert_not_contains`, `assert_capture`, and `bts_fixture`. Each records one result and returns.
- `bts_setup` and `bts_teardown`. Teardown runs after the suites return, including when a suite returns non-zero. It is an ordinary call, not an EXIT trap.

### Changed

- The runner lives under `src/`. Run `bash src/main.sh`.
- Any byte left on stdout or stderr fails the file. That includes a blank line, a trailing newline, and text shaped like a runner line.
- `suite_*` functions run in `LC_ALL=C` order. Discovery fails when `find` cannot search a directory.
- `assert_rc` and `assert_capture` run the command in the current shell. Errexit is off for that command and restored afterwards. Each call keeps its own label, status, and capture files, so a nested call does not replace the outer one.
- A capture keeps trailing newlines. It passes only after both streams were read and all three variables were assigned. A failed open or read does not assign. A NUL in either stream fails the check and leaves the three variables unchanged.
- A capture or fixture destination has to be one plain scalar. Readonly variables, arrays, namerefs, integers, case-changing variables, traced variables, and shell special parameters are refused before the command runs. The three capture names are checked again after the command. If one is no longer a plain scalar, none of the three values is stored.
- Counters stop at 9223372036854775807 and do not wrap. A counts file has to be one `passed` field, one `failed` field, and one `clean` field of 0 or 1, with no NUL. Anything else is a crash and is not used as a number.
- `bts_pass` and `bts_fail` inside an EXIT handler update the counts. A normal return records success, then the file's own EXIT handler still runs. The runner does not replace that success record. After it, exit 0 is completion. Exit 1 is an assertion failure only when the counts recorded one. Any other status, including a signal, is a crash.

### Migration

- Call `bash src/main.sh`. The runner is no longer `main.sh` at the repository root.
- A diagnostic, a blank line, or a trailing newline now fails the file. Record the result with `bts_pass`, `bts_fail`, or a helper.
- Suite order follows the function name, not the order in the file. `suite_z` written above `suite_a` runs second.
- Do not store a capture or a fixture path in a readonly variable, an array, a nameref, or a shell special parameter.

## 0.2.0

### Added

- First release. Run `*_TEST.sh` files one process at a time. A pass prints `OK`. A failure prints `FAIL` and leaves the reasons in a log.

### Changed

- `exit 0` before the file returns is a crash, including after a counted pass.
- A counts field that is not an unsigned integer is a crash and is not evaluated as a number.
- There is no deadline around a single file. A file that never returns holds the run.

### Migration

- Return from the suite. `exit 0` does not mean the file passed.
