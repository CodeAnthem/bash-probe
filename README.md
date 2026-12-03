# BashProbe

[![lines of code](https://raw.githubusercontent.com/CodeAnthem/bash-probe/images/loc.svg)](https://github.com/CodeAnthem/bash-probe)
[![CI](https://github.com/CodeAnthem/bash-probe/actions/workflows/ci.yml/badge.svg)](https://github.com/CodeAnthem/bash-probe/actions/workflows/ci.yml)
[![latest release](https://img.shields.io/github/v/release/CodeAnthem/bash-probe)](https://github.com/CodeAnthem/bash-probe/releases/latest)
[![Bash](https://img.shields.io/badge/Bash-shell-4EAA25?logo=gnu-bash&logoColor=white)](https://www.gnu.org/software/bash/)
[![last commit](https://img.shields.io/github/last-commit/CodeAnthem/bash-probe)](https://github.com/CodeAnthem/bash-probe/commits/main)
[![MIT](https://img.shields.io/github/license/CodeAnthem/bash-probe)](LICENSE)

BashProbe runs Bash test files. Each `*_TEST.sh` file is a separate process. A clean run prints `OK`. A failure prints `FAIL`, the number of failures, and the path of a log that lists them. Output the test did not record is a failure. The terminal is restored after every file.

## Features

- Tests stay Bash. An assertion runs in the test's shell, so a variable it sets is still there for the next check.
- One file is one process. A crashed file does not take the next file with it.
- A byte left on stdout or stderr fails the file, including a blank line.
- The default report is one line. Pass `-f` to print every check.

## Quick start

```bash
git clone https://github.com/CodeAnthem/bash-probe.git
cd bash-probe
bash src/main.sh path/to/feature_TEST.sh
```

A test file defines one or more `suite_*` functions. Save this as `lookup_TEST.sh` and run `bash src/main.sh lookup_TEST.sh`.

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

Suites run in `LC_ALL=C` order. In this file, `suite_lookup` runs before `suite_temp`. A passing run prints:

```text
OK
```

A failed check prints the failure count and the log path:

```text
FAIL 1 .bashTestSuite.fail.log
```

## Writing a test

Record a result with `bts_pass` or `bts_fail`, or with one helper. A helper records one result and returns, so later checks in the file still run. Join conditions with `if`. Do not put a helper on the right-hand side of `&&` or `||`.

| Call | Use |
|------|-----|
| [`assert_eq`](docs/reference.md), [`assert_ne`](docs/reference.md) | Compare two strings |
| [`assert_contains`](docs/reference.md), [`assert_not_contains`](docs/reference.md) | Look for a substring |
| [`assert_rc`](docs/reference.md) | Run a command in this shell and check its status |
| [`assert_capture`](docs/reference.md) | Run a command and keep its output and status |
| [`bts_fixture`](docs/reference.md) | Create a temporary directory for this file |
| [`bts_section`](docs/reference.md) | A heading, printed only with `-f` |

Define `bts_setup` to run once before the suites, and `bts_teardown` to run once after they return. Teardown also runs when a suite returns non-zero. It does not run when the file calls `exit`.

Arguments, exit codes, and the cases that count as a crash are in the [reference](docs/reference.md).

## Example

[Shelf](examples/shelf/shelf.sh) stores one note per file. [examples/shelf/verify.sh](examples/shelf/verify.sh) runs the program and the runner. The suite passes. Separate files are an assertion failure, a crash, a leak, and a setup failure, and the script checks each of those results. The picture is a rendering of the formatted passing run.

![Formatted shelf suite](examples/shelf/recordings/suite.png)

## Compared with Bats

[Bats](https://github.com/bats-core/bats-core) isolates each test, speaks TAP, and includes a large set of helpers. BashProbe isolates each file, fails when a test prints something it did not record, and keeps each assertion in the test's shell.

Use BashProbe when the code under test is Bash and the checks should see its variables. Use Bats when you want TAP.

## Requirements

Bash and the usual file utilities.

| Bash | |
|------|--|
| 4.3.48 | Verified. Latest 4.3 patch. Earlier 4.3 patches were not run. |
| 4.4.23 | Verified. Latest 4.4 patch. |
| 5.0.18 | Verified. Latest 5.0 patch. |
| 5.1.16 | Verified. Latest 5.1 patch. |
| 5.2.37 | Verified. Latest 5.2 patch. |
| 5.3.0 | Verified. |
| 5.3.20 | Verified. Latest upstream release. |
| Older than 4.3 | Unsupported |

4.3.48 is the only 4.3 patch the suite has executed. An earlier 4.3 patch is not a verified interpreter.

Bash before 5.2 does not report `kill` of the shell from an EXIT trap as a signal status. A signal delivered by another process is still that status, including before 5.2. The runner records the status Bash returns.

## Documentation

| | |
|---|---|
| [Reference](docs/reference.md) | Commands, results, and limits |
| [Contributing](CONTRIBUTING.md) | How to test a change |
| [Changelog](CHANGELOG.md) | Changes between versions |

## License

[MIT](LICENSE)
