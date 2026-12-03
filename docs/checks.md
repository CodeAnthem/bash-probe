# Documentation checks

`bash dev/docs.sh` is separate from `bash dev/selftest.sh`. Continuous integration and the release workflow run both. `python3` runs the check. Python is a development tool. The runner does not use it.

## Static checks

These compare structured contracts with the source. Editing the prose does not require a change to the checker.

- A repository-relative link in the README, the reference, or the contributing guide resolves to a file.
- The reference `Call` table lists every public function except the runner log, and every row names one of those functions. A name only in the source is undocumented. A name only in the table is obsolete.
- Functions defined in `src/report/logger.sh` are the runner log. Their `Call` table is in the contributing guide, not in the reference.
- A fenced `bash` block that defines a `suite_*` function is run as a test file. The run uses a private temporary directory, a private `TMPDIR` and `HOME`, and an empty stdin. It does not open a terminal. A noninteractive run is not interactive verification.

## Manual review

Static validation does not establish semantic correctness. A person still has to decide whether the prose teaches the runner, whether a limitation is complete, and whether a contract change was approved. Interactive use is not executed here.
