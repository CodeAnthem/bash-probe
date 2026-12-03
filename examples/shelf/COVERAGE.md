# Shelf coverage

`bash examples/shelf/verify.sh` is the check. It runs the program and the runner. The passing suite is not the whole check.

| API or behavior | Where | What the check requires |
|---|---|---|
| `bts` | every runner invocation | status, stderr, and the fail log |
| `bts_pass` | `shelf_TEST.sh` | the formatted run prints the pass; the fail log does not contain `counted` |
| `bts_fail` | `shelf_fail_TEST.sh` | status 1 and `wrong value` in the log |
| `bts_section` | `shelf_TEST.sh` with `-f` | stderr contains `store` |
| `assert_eq` | stored text, and the intentional mismatch | `hello` matches; `one is not two` is a failure |
| `assert_ne` | the other note | `goodbye` is rejected |
| `assert_rc` | add, and the file that remains | status 0, and the command runs in the test shell |
| `assert_contains` | text, usage, missing | the captured streams contain those words |
| `assert_not_contains` | get stderr | `missing` is absent on a hit |
| `assert_capture` | get, list, usage, missing | stdout, stderr, and status are stored |
| `bts_fixture` | the shelf directory | the note is written there |
| `bts_setup` | pass and `shelf_setup_TEST.sh` | a setup failure records `bts_setup returned 3` and skips the suite |
| `bts_teardown` | pass, setup failure, crash | the marker exists after a return, and not after `exit 9` |
| same shell | `suite_store_again` | it reads the name stored by `suite_store` |
| crash | `shelf_crash_TEST.sh` | the log contains `CRASH rc=9` |
| leak | `shelf_leak_TEST.sh` | the log contains `LEAK` |
| discovery | a directory with `setup_TEST.sh` | that file is not collected; the other file passes |
| the program | add, list, get | the file is written; a slash name exits 2; a missing note exits 1; `.`, `..`, and a slash are rejected for both get and add, and a neighbour file is left unchanged |

Do not point the runner at this directory. The failure, crash, leak, and setup files are supposed to fail. The verification script runs them one at a time and checks the failure.

[suite.txt](recordings/suite.txt) is the formatted passing run. [suite.png](recordings/suite.png) is a rendering of that run. [shelf.txt](recordings/shelf.txt) is the program's own output.
