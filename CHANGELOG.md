# Changelog

## Unreleased

## 0.3.0

- `assert_eq`, `assert_ne`, `assert_rc`, `assert_capture`, and `bts_fixture` record one result and return. `bts_setup` and `bts_teardown` are optional file hooks. Teardown runs only after the suites return. It is not an EXIT trap.
- Each `assert_rc` and `assert_capture` keeps its own arguments and capture files, so a nested call does not replace the outer label, status, or output. A destination must be a plain scalar. Readonly variables, arrays, namerefs, integers, case-changing variables, shell special parameters, and the runner's `_bts_*`, `BTS_*`, and `bts_config` names are refused before the command runs.
- A capture passes only when both streams were read and assigned. A read or open error is a failure and does not assign. A NUL still fails without assigning.
- Counters stop at 9223372036854775807. Overflow, a NUL in the counts file, or a failed counts write cannot finish as `OK`.
- `assert_capture` checks the three destinations again after the command. If one is no longer a plain scalar, none of the captured values is stored. Each `bts` run starts with a clear accounting flag.
- `assert_capture` keeps trailing newlines. A NUL in stdout or stderr fails the check and does not assign the variables. `assert_rc` and `assert_capture` run the command in this shell with errexit off, then restore the caller's errexit bit.
- `bts_pass` inside an EXIT handler updates the counts file, as `bts_fail` already did. A counts file must be exactly three addable unsigned fields with `clean` of 0 or 1. A failed refresh is a crash.
- Runtime files live under `src/`. The entry is `bash src/main.sh`.
- A leak is any captured stdout or stderr byte, including a blank line, a trailing newline, and text shaped like a runner line.
- Discovery fails when `find` fails. Suite names run in `LC_ALL=C` order.
- A normal return records success, then the file's EXIT handler still runs. The runner's counts writer does not replace that record. A nonempty capture is a leak even when it contains only a NUL. A failed suite sort fails the file.
- After that success record, exit status 0 is completion and exit status 1 is an assertion failure only when the counts file recorded one. Any other status, including a signal, is a crash. `bts_fail` inside the EXIT handler updates the counts file.

## 0.2.0

First published release. The runner comes from ThunderCast `bashTestSuite` 0.1.1.

- Development scripts no longer walk up to a monorepo root.
- Empty `bts_config` fields are assigned `""`, and the keys ShellCheck treated as variables are quoted. The values are unchanged.
- `dev/contract.bats` checks the runner from a separate process. Bats is not required to use BashProbe.
- `exit 0` before the file returns is `CRASH`, including after a pass. A counts field that is not an unsigned integer is `CRASH` and is not evaluated as a number.
- `declare -F` order on Bash 5.2 and 5.3 is alphabetical. That is unchanged. There is no per-file timeout.
- CI builds Bash 5.2.37 and 5.3.0 only after Chet Ramey's signature and the pinned SHA-256 both match.

Before 1.0.0, a minor version may change behaviour. The changelog will say so. Patch versions stay compatible. Tags are not moved.
