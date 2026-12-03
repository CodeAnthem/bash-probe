#!/usr/bin/env bash
# Exercise the shelf and the runner. A passing demonstration is only one case.
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd -- "${here}/../.." && pwd)"
interp="${BASH:-bash}"
runner="${root}/src/main.sh"
fail() {
    printf 'verify: %s\n' "$*" >&2
    exit 1
}

run_case() {
    local mark="$1" log="$2"
    shift 2
    SHELF_MARK="$mark" "$interp" "$runner" --log "$log" "$@"
}

printf 'verify: shelf program\n' >&2
work="$(mktemp -d)"
export SHELF_DIR="${work}/notes"
"$interp" "${here}/shelf.sh" add alpha hello
"$interp" "${here}/shelf.sh" add beta world
[[ "$("$interp" "${here}/shelf.sh" get alpha)" == "hello" ]] || fail "get alpha"
list="$("$interp" "${here}/shelf.sh" list)"
[[ "$list" == *$'\n'*alpha*$'\n'* || "$list" == alpha*$'\n'*beta ]] || fail "list=$list"
set +e
"$interp" "${here}/shelf.sh" add 'a/b' hello >"${work}/out" 2>"${work}/err"
usage_rc=$?
"$interp" "${here}/shelf.sh" get absent >"${work}/miss.out" 2>"${work}/miss.err"
miss_rc=$?
set -e
[[ "$usage_rc" -eq 2 ]] || fail "usage rc=$usage_rc"
grep -q 'usage' "${work}/err" || fail "usage text"
[[ "$miss_rc" -eq 1 ]] || fail "missing rc=$miss_rc"
grep -q 'missing' "${work}/miss.err" || fail "missing text"
[[ -s "${SHELF_DIR}/alpha" ]] || fail "note was not written"
printf 'secret\n' >"${work}/secret"
set +e
"$interp" "${here}/shelf.sh" get ../secret >"${work}/trav.out" 2>"${work}/trav.err"
trav_rc=$?
"$interp" "${here}/shelf.sh" get . >"${work}/dot.out" 2>"${work}/dot.err"
dot_rc=$?
"$interp" "${here}/shelf.sh" get .. >"${work}/dotdot.out" 2>"${work}/dotdot.err"
dotdot_rc=$?
"$interp" "${here}/shelf.sh" add .. stolen >"${work}/add.out" 2>"${work}/add.err"
add_rc=$?
set -e
[[ "$trav_rc" -eq 2 && "$dot_rc" -eq 2 && "$dotdot_rc" -eq 2 && "$add_rc" -eq 2 ]] || fail "name rc trav=$trav_rc dot=$dot_rc dotdot=$dotdot_rc add=$add_rc"
[[ "$(cat "${work}/trav.out")" != *secret* ]] || fail "get read outside the shelf"
[[ "$(cat "${work}/secret")" == "secret" ]] || fail "add wrote outside the shelf"

printf 'verify: passing suite\n' >&2
mark="$(mktemp -d)"
log="${work}/pass.log"
set +e
pass_err="$(run_case "$mark" "$log" "${here}/shelf_TEST.sh" 2>&1 >/dev/null)"
pass_rc=$?
set -e
[[ "$pass_rc" -eq 0 ]] || fail "pass rc=$pass_rc err=$pass_err"
[[ "$pass_err" == OK || "$pass_err" == $'OK\n' ]] || fail "pass stderr=$(printf '%q' "$pass_err")"
[[ ! -e "$log" ]] || fail "pass left a fail log"
[[ -f "${mark}/teardown" ]] || fail "teardown did not run"
extra="$(cat "${mark}/extra")"
[[ ! -e "$extra" ]] || fail "teardown left the extra directory"

printf 'verify: formatted run\n' >&2
mark_f="$(mktemp -d)"
set +e
format_err="$(run_case "$mark_f" "${work}/format.log" -f "${here}/shelf_TEST.sh" 2>&1 >/dev/null)"
format_rc=$?
set -e
[[ "$format_rc" -eq 0 ]] || fail "format rc=$format_rc"
[[ "$format_err" == *store* ]] || fail "section was not printed"
[[ "$format_err" == *OK* ]] || fail "format did not finish OK"

printf 'verify: assertion failure\n' >&2
log="${work}/fail.log"
set +e
fail_err="$(SHELF_MARK="$mark" "$interp" "$runner" --log "$log" "${here}/shelf_fail_TEST.sh" 2>&1 >/dev/null)"
fail_rc=$?
set -e
[[ "$fail_rc" -eq 1 ]] || fail "assertion rc=$fail_rc err=$fail_err"
[[ "$fail_err" == "FAIL "*"$log" || "$fail_err" == "FAIL "*"$log"$'\n' ]] || fail "assertion stderr=$(printf '%q' "$fail_err")"
grep -q 'wrong value' "$log" || fail "fail log missed the label"
grep -q 'one is not two' "$log" || fail "fail log missed assert_eq"
grep -q 'counted' "$log" && fail "pass was written into the fail log"

printf 'verify: crash\n' >&2
mark_c="$(mktemp -d)"
log="${work}/crash.log"
set +e
crash_err="$(run_case "$mark_c" "$log" "${here}/shelf_crash_TEST.sh" 2>&1 >/dev/null)"
crash_rc=$?
set -e
[[ "$crash_rc" -eq 1 ]] || fail "crash rc=$crash_rc err=$crash_err"
grep -q 'CRASH rc=9' "$log" || fail "crash log=$(cat "$log")"
[[ ! -e "${mark_c}/teardown" ]] || fail "teardown ran after exit"

printf 'verify: leak\n' >&2
log="${work}/leak.log"
set +e
leak_err="$(SHELF_MARK="$mark" "$interp" "$runner" --log "$log" "${here}/shelf_leak_TEST.sh" 2>&1 >/dev/null)"
leak_rc=$?
set -e
[[ "$leak_rc" -eq 1 ]] || fail "leak rc=$leak_rc err=$leak_err"
grep -q 'LEAK' "$log" || fail "leak log=$(cat "$log")"

printf 'verify: setup failure\n' >&2
mark_s="$(mktemp -d)"
log="${work}/setup.log"
set +e
setup_err="$(run_case "$mark_s" "$log" "${here}/shelf_setup_TEST.sh" 2>&1 >/dev/null)"
setup_rc=$?
set -e
[[ "$setup_rc" -eq 1 ]] || fail "setup rc=$setup_rc err=$setup_err"
grep -q 'bts_setup returned 3' "$log" || fail "setup log=$(cat "$log")"
grep -q 'suite ran' "$log" && fail "skipped suite ran"
[[ -f "${mark_s}/teardown" ]] || fail "teardown did not run after setup failed"

printf 'verify: discovery skips setup_TEST.sh\n' >&2
scan="$(mktemp -d)"
printf '#!/usr/bin/env bash\nsuite_ok() { bts_pass "discovered"; }\n' >"${scan}/ok_TEST.sh"
printf '#!/usr/bin/env bash\nsuite_no() { bts_fail "collected"; }\n' >"${scan}/setup_TEST.sh"
mark_d="$(mktemp -d)"
log="${work}/scan.log"
set +e
scan_err="$(run_case "$mark_d" "$log" "$scan" 2>&1 >/dev/null)"
scan_rc=$?
set -e
[[ "$scan_rc" -eq 0 ]] || fail "scan rc=$scan_rc err=$scan_err log=$(cat "$log" 2>/dev/null || true)"

rm -rf -- "$work" "$mark" "$mark_f" "$mark_c" "$mark_s" "$mark_d" "$scan"
printf 'verify: ok\n' >&2
