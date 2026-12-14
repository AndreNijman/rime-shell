#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-lock-capture-test.sh — a lock that waits for the arrival's picture.
#
#  Stages the REAL src/state/LockState.qml as a plain component (its
#  `pragma Singleton` stripped, nothing else touched) and runs
#  tests/lock-capture-test.qml under qmltestrunner on the offscreen platform.
#  check-lock-writes.sh pins the same rules statically; this runs them.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
runner=""
for c in qmltestrunner-qt6 qmltestrunner /usr/lib64/qt6/bin/qmltestrunner /usr/lib/qt6/bin/qmltestrunner; do
    command -v "$c" >/dev/null 2>&1 && { runner="$c"; break; }
done
[[ -n "$runner" ]] || { echo "SKIP: qmltestrunner not installed (qt6-qtdeclarative-devel)"; exit 0; }
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT INT TERM
grep -v '^pragma Singleton' "$root/src/state/LockState.qml" > "$stage/LockStateUnderTest.qml"
grep -q 'function lock()' "$stage/LockStateUnderTest.qml" || { echo "RESULT: LockState.qml did not stage"; exit 1; }
cp "$here/lock-capture-test.qml" "$stage/"
out="$(QT_QPA_PLATFORM=offscreen timeout 120 "$runner" -platform offscreen -input "$stage/lock-capture-test.qml" 2>&1)"
rc=$?
echo "$out" | grep -E -A3 '^(FAIL|Totals)|is not a type|Error' | head -40
grep -q 'is not a type\|module .* is not installed' <<<"$out" && { echo "RESULT: the component did not load"; exit 1; }
passed="$(sed -n 's/^Totals: \([0-9]*\) passed.*/\1/p' <<<"$out")"
[[ -n "$passed" && "$passed" -ge 10 ]] || { echo "RESULT: too few assertions ran (${passed:-0})"; exit 1; }
[[ $rc -eq 0 ]] || { echo "RESULT: failing assertions"; exit 1; }

# ── mutants: each must fail the ONE case aimed at it ─────────────────────────
# A mutant counts as killed only when qmltestrunner reports that case FAIL.
killed=0; missed=0
mutant() {   # mutant <label> <test function that must fail> <old> <new>
    local label="$1" target="$2"
    grep -v '^pragma Singleton' "$root/src/state/LockState.qml" > "$stage/LockStateUnderTest.qml"
    if ! python3 - "$stage/LockStateUnderTest.qml" "$3" "$4" <<'PY'
import sys
p, old, new = sys.argv[1:4]
s = open(p).read()
if s.count(old) != 1: sys.exit(3)
open(p, "w").write(s.replace(old, new, 1))
PY
    then echo "  FAIL  mutant '$label': the mutation did not apply"; missed=$((missed + 1)); return; fi
    local mout
    mout="$(QT_QPA_PLATFORM=offscreen timeout 120 "$runner" -platform offscreen -input "$stage/lock-capture-test.qml" 2>&1)"
    if grep -qE "^FAIL!  : ([a-z]+::)?LockCapture::$target\(\)" <<<"$mout"; then
        echo "  PASS  mutant '$label': killed by $target"; killed=$((killed + 1))
    else
        echo "  FAIL  mutant '$label': not killed by $target"
        grep '^FAIL!' <<<"$mout" | head -3 | sed 's/^/          /'
        missed=$((missed + 1))
    fi
}
mutant "a late release of the last lock takes the next curtain down" \
    test_a_late_release_of_the_last_lock_keeps_the_next_curtain \
    "root.locked && !root.unlocking && root._engaged) root.curtain = false" \
    "root.locked && !root.unlocking) root.curtain = false"
mutant "a new lock stays armed on the last lock's engagement" \
    test_a_late_release_of_the_last_lock_keeps_the_next_curtain \
    "        root.curtainArmed = false
    }" \
    "        if (!root.lockSecure) root.curtainArmed = false
    }"
mutant "a lock the compositor ended keeps its curtain" \
    test_a_lock_the_compositor_ended_takes_the_curtain_down \
    "if (root.lockSecure && root.locked) root._engaged = true" "if (false) root._engaged = true"
mutant "the first output to finish takes the curtain down" test_the_curtain_waits_for_every_output \
    "if (root._retraces === 0 && !root.locked) root.curtain = false" "if (!root.locked) root.curtain = false"
mutant "a count left over from an exit cut short" test_a_lock_mid_exit_starts_the_count_afresh \
    "        root._retraces = 0
" ""
[[ "$missed" -eq 0 ]] || { echo "RESULT: $missed mutant(s) not killed by their case"; exit 1; }
echo "RESULT: a fresh lock waits at most ~120 ms for its picture and always ends locked; a repeated request, a lock during the unlock release and a lock with no capture are immediate; a late or stale picture never appears; the curtain survives a late release of the last lock and waits for every output ($killed mutants killed)"
