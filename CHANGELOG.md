# Changelog

## Unreleased

- Runtime files live under `src/`. The entry is `bash src/main.sh`.
- A leak is any captured stdout or stderr byte, including a blank line, a trailing newline, and text shaped like a runner line.
- Discovery fails when `find` fails. Suite names run in `LC_ALL=C` order.
- A normal return records success even if the file replaced EXIT, and that trap cannot overwrite the record.

## 0.2.0

First published release. The runner comes from ThunderCast `bashTestSuite` 0.1.1.

- Development scripts no longer walk up to a monorepo root.
- Empty `bts_config` fields are assigned `""`, and the keys ShellCheck treated as variables are quoted. The values are unchanged.
- `dev/contract.bats` checks the runner from a separate process. Bats is not required to use BashProbe.
- `exit 0` before the file returns is `CRASH`, including after a pass. A counts field that is not an unsigned integer is `CRASH` and is not evaluated as a number.
- `declare -F` order on Bash 5.2 and 5.3 is alphabetical. That is unchanged. There is no per-file timeout.
- CI builds Bash 5.2.37 and 5.3.0 only after Chet Ramey's signature and the pinned SHA-256 both match.

Before 1.0.0, a minor version may change behaviour. The changelog will say so. Patch versions stay compatible. Tags are not moved.
