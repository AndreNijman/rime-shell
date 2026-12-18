#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-surface-lifecycle-test.sh — the transient-surface state machine
#  (UI/UX roadmap v3, Phase 6).
#
#  Stages the REAL src/components/SurfaceLifecycle.qml and the real motion
#  system (tests/lib/theme-stub.sh's stage_motion) and runs
#  tests/surface-lifecycle-test.qml under qmltestrunner on the offscreen
#  platform: no compositor, no window on anybody's desk.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

runner=""
for c in qmltestrunner-qt6 qmltestrunner \
         /usr/lib64/qt6/bin/qmltestrunner /usr/lib/qt6/bin/qmltestrunner; do
    if command -v "$c" >/dev/null 2>&1; then runner="$c"; break; fi
done
[[ -n "$runner" ]] || { echo "SKIP: qmltestrunner not installed (qt6-qtdeclarative-devel)"; exit 0; }

work="$(mktemp -d)"
stage="$work/stage"
cleanup() { rm -rf "$work"; }
trap cleanup EXIT INT TERM
mkdir "$stage"

mkdir -p "$stage/components"
cp "$root/src/components/SurfaceLifecycle.qml" "$root/src/components/Spring.qml" "$stage/components/"
# The lifecycle resets the focus-ring modality when a surface opens
# (components/controls/InputModality), so the controls directory comes too.
cp -r "$root/src/components/controls" "$stage/components/controls"
# A FluidShape on a lifecycle's frame: its path builds are counted.
mkdir -p "$stage/shapes"
cp -r "$root/src/shapes/fluid" "$stage/shapes/fluid"
cp "$here/surface-lifecycle-test.qml" "$stage/"
: > "$stage/qmldir"

. "$here/lib/theme-stub.sh"
stage_motion "$stage" "$root" || { echo "RESULT: the staged motion system could not be built"; exit 1; }

run_suite() {   # run_suite [stage]
    QT_QPA_PLATFORM=offscreen timeout 120 "$runner" -platform offscreen \
        -input "${1:-$stage}/surface-lifecycle-test.qml" 2>&1
}
out="$(run_suite)"
rc=$?
echo "$out" | grep -E -A3 "^(PASS|FAIL|Totals)|QWARN|is not a type|Error" | grep -v "^PASS" | head -60

if grep -q 'is not a type\|module .* is not installed' <<<"$out"; then
    echo "RESULT: the staged lifecycle did not load"; exit 1
fi
passed="$(sed -n 's/^Totals: \([0-9]*\) passed.*/\1/p' <<<"$out")"
# How many test functions the suite has: a mutant's run must reach all of them.
ran() { sed -n 's/^Totals: \([0-9]*\) passed, \([0-9]*\) failed, \([0-9]*\) skipped.*/\1 \2 \3/p' | { read -r p f s && echo "$((p + f + s)) $f"; }; }
total="$(ran <<<"$out" | cut -d' ' -f1)"
[[ -n "$passed" && "$passed" -ge 10 ]] || { echo "RESULT: too few assertions ran (${passed:-0})"; exit 1; }
[[ $rc -eq 0 ]] || { echo "RESULT: failing assertions"; exit 1; }

# ── Can it fail? ─────────────────────────────────────────────────────────────
# Each mutant is applied to the staged lifecycle and must FAIL the suite (repo
# idiom: a mutant that did not apply is reported as such, never as caught).
#
# The suite is paced by its animations, not the CPU: 27 s a run on CI, mutants
# included, so six in a row were 160 s of waiting. Each mutant now runs on its
# own copy of the stage, at most one per CPU at a time, and the verdicts are
# printed in the order the mutants are listed. Caught means the suite ran all
# of its test functions, as many as the unmutated run, and at least one failed:
# a mutant whose run crashed, did not load (qmltestrunner then reports a single
# failure) or hit the timeout proves nothing about the assertions, and is
# reported as such rather than as caught.
selffail=0
nmut=0
jobs_max="$(nproc 2>/dev/null || echo 2)"
mutant() {   # mutant <label> <old> <new>
    nmut=$((nmut + 1))
    local m="$work/m$nmut"
    cp -r "$stage" "$m"
    printf '%s\n' "$1" > "$m.label"
    python3 - "$root/src/components/SurfaceLifecycle.qml" "$m/components/SurfaceLifecycle.qml" "$2" "$3" <<'PY' \
        || { echo "  FAIL self-test $1: the mutation did not apply" > "$m.verdict"; return; }
import sys
src, dst, old, new = sys.argv[1:5]
s = open(src).read()
if s.count(old) != 1: sys.exit(3)
open(dst, "w").write(s.replace(old, new, 1))
PY
    while [ "$(jobs -rp | wc -l)" -ge "$jobs_max" ]; do wait -n; done
    (
        out="$(run_suite "$m")"; rc=$?
        read -r n f < <(ran <<<"$out"; echo)
        if [ $rc -eq 0 ]; then
            echo "  FAIL self-test $1: the suite still passes"
        elif [ "${n:-0}" = "$total" ] && [ "${f:-0}" -ge 1 ]; then
            echo "  ok   self-test $1: caught"
        else
            echo "  FAIL self-test $1: the suite did not run to a verdict (rc $rc, ${n:-no} of $total tests ran), so nothing was caught"
        fi
    ) > "$m.verdict" &
}
# The control: the unmutated suite, run in the same batch as the mutants, so
# under the same load. A failure it shows is the load's, not a mutant's, and
# would otherwise count as a catch: it must pass, all of its tests, or no
# verdict in this batch is trusted.
cp -r "$stage" "$work/control"
(
    out="$(run_suite "$work/control")"; rc=$?
    read -r n f < <(ran <<<"$out"; echo)
    if [ $rc -eq 0 ] && [ "${n:-0}" = "$total" ] && [ "${f:-1}" = 0 ]; then
        echo "  ok   control: the unmutated suite passes in the batch (${n} tests)"
    else
        echo "  FAIL control: the unmutated suite did not pass in the batch (rc $rc, ${n:-no} of $total tests, ${f:-?} failed): the batch's verdicts are not trusted"
    fi
) > "$work/control.verdict" &
mutant "window hidden on close (not kept)" \
    'readonly property bool windowVisible: life.mapped
        || (life.keepWindow && life.parkable && life._everOpened)' \
    'readonly property bool windowVisible: life.mapped'
mutant "parked window keeps updating" \
    'readonly property bool windowUpdates: !life.parked || !life._parkFlushed' \
    'readonly property bool windowUpdates: true'
mutant "body released a frame late (no analytic handoff)" \
    'const tc = L.crossingTime(dt, life.openRelease)' 'const tc = -1'
mutant "lead released a frame late on close" \
    'const tc = B.crossingTime(dt, life.closeRelease)' 'const tc = -1'
mutant "a parked window keeps its focused field" \
    'if (f && f !== win.contentItem) { life._parkedFocus = f; f.focus = false }' \
    'if (f && f !== win.contentItem) { life._parkedFocus = f }'
mutant "frame republished when nothing moved" \
    'if (f.body === B.value' 'if (false && f.body === B.value'
wait
if [ -s "$work/control.verdict" ]; then
    cat "$work/control.verdict"
    grep -q '^  ok ' "$work/control.verdict" || selffail=1
else
    echo "  FAIL control: no verdict was recorded"; selffail=1
fi
for i in $(seq 1 "$nmut"); do
    if [ -s "$work/m$i.verdict" ]; then
        cat "$work/m$i.verdict"
        grep -q '^  ok ' "$work/m$i.verdict" || selffail=1
    else
        echo "  FAIL self-test $(cat "$work/m$i.label"): no verdict was recorded"; selffail=1
    fi
done
[[ $selffail -eq 0 ]] || { echo "RESULT: a mutant was not caught, or the control did not pass"; exit 1; }
echo "RESULT: the surface lifecycle maps, reverses and unmaps on completion; kept windows park, released channels start at the crossing, the path builds once a moved frame"
