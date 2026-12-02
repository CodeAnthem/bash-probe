# Agent notes

BashProbe runs native Bash `*_TEST.sh` files, one process per file. The public commands are `bts`, `bts_pass`, `bts_fail`, `bts_section`, `assert_eq`, `assert_ne`, `assert_rc`, `assert_contains`, `assert_not_contains`, `assert_capture`, and `bts_fixture`. A file may define `bts_setup` and `bts_teardown`. Teardown runs only after the suites return. Do not register it on EXIT.

Do not assign `bts_config`, `_bts_*`, or `BTS_*` from a test. Those names are the runner, including the locals of the file frame and of each assertion. A capture or fixture destination is a plain scalar, not a special parameter, an array, a nameref, or a variable with an attribute other than export.

- Read `README.md` before changing discovery, isolation, leak detection, the fail log, or terminal restore.
- Do not weaken a check to make a suite pass. A failing fixture must fail.
- Quiet success is `OK` on stderr and no stdout. Failure keeps the exit code and the fail log.
- Do not add a runtime dependency on Bats, ShellCheck, or Nix. Bats is only `tests/contract.bats`.
- Run `bash dev/selftest.sh`, `bash dev/shellcheck.sh`, and `bash dev/contract.sh` before a change is done. Report a real failure. Do not claim Bash 4.3 until that interpreter has executed the suite.
- ShellCheck warnings are fixed or commented at the site after reading the code. Do not add a global disable.
- Update `CHANGELOG.md` when behaviour changes. Do not move an existing tag.
- Keep commits and pull requests in this repository. Do not copy private planning notes or machine paths into the tree.
