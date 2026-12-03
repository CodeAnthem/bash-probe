# Documentation checks

`bash dev/docs.sh` compares the public pages with the source. It checks:

- Repository-relative links in `README.md` and `docs/reference.md`.
- Every public test command is in `docs/reference.md`. A new `bts_` or `assert_` function must be added to that set or to the runner-log list in `CONTRIBUTING.md`.
- The README does not list the ordinary file utilities by name, and the user pages do not name Nix or NDS.
- The README quick start runs and passes.

A person still has to read the prose. The script cannot tell whether an example teaches the runner, whether a limitation is complete, or whether a contract change was approved.
