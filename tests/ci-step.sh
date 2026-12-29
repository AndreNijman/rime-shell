#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  ci-step.sh: what ci.yml runs a parallel step's script with.
#
#      shell: bash tests/ci-step.sh sh -e {0}
#
#  The steps of a job used to run one after the other in one checkout, and some
#  suites depend on that: the mutate-* pairs edit the tree they test, and many
#  run-* suites stage a file in src/. So a step here gets a copy of the checkout
#  to itself, deleted afterwards, and a slot: at most CI_SLOTS steps run at a
#  time, because a suite that waits "up to five seconds" for a window has to get
#  a processor within them. A step waiting for a slot is not running yet; the
#  last line says how long each took.
#
#  The exit status is the script's own. It is also written to
#  $RUNNER_TEMP/ci-steps/, where tests/ci-steps-report.py counts it: a step that
#  left no status is a step that did not finish. The output is kept beside it, for
#  the report to repeat in one piece: a job's downloaded log mixes the steps that
#  ran together.
#
#  CI_PRIVATE_HOME=1 gives the step an empty HOME as well.
# ─────────────────────────────────────────────────────────────────────────────
set -u
slots="${CI_SLOTS:-4}"
base="${RUNNER_TEMP:?}/ci-steps"
mkdir -p "$base"

# The slot is an flock on a file, so one held by a step that was killed is free.
t0=$(date +%s%N)
slot=""
until [ -n "$slot" ]; do
    for ((i = 1; i <= slots; i++)); do
        exec 9>"$base/slot.$i"
        if flock -n 9; then slot=$i; break; fi
    done
    [ -n "$slot" ] || sleep 0.1
done

work="$(mktemp -d /tmp/ci.XXXXXX)" || exit 1
trap 'rm -rf "$work"' EXIT
cp -a . "$work/tree" || { echo "ci-step: the checkout could not be copied"; exit 1; }
cd "$work/tree" || exit 1
if [ "${CI_PRIVATE_HOME:-0}" = 1 ]; then mkdir "$work/home"; export HOME="$work/home"; fi

t1=$(date +%s%N)
log="$base/${GITHUB_ACTION:?}.log"
exec 8> >(exec tee "$log" 9>&-)
tee=$!
"$@" >&8 2>&1 8>&- 9>&-
rc=$?
t2=$(date +%s%N)
exec 8>&-
# The last lines, unless something the script left behind still holds the pipe.
for ((i = 0; i < 50; i++)); do kill -0 "$tee" 2>/dev/null || break; sleep 0.1; done
times > "$work/times"   # not in a $( ): a subshell has no children to count
cpu="$(tail -n 1 "$work/times" | awk '{ for (i = 1; i <= 2; i++) { split($i, t, "m"); s += t[1] * 60 + t[2] } printf "%.1f", s }')"
ran="$(awk -v a="$t1" -v b="$t2" 'BEGIN { printf "%.1f", (b - a) / 1e9 }')"
waited="$(awk -v a="$t0" -v b="$t1" 'BEGIN { printf "%.1f", (b - a) / 1e9 }')"
echo "ci-step: exit $rc after ${ran} s, ${cpu} s of processor time, ${waited} s waiting for a slot"
printf '%s\t%s\t%s\t%s\t%s\n' "$rc" "$ran" "$cpu" "$waited" "${t1}" > "$base/${GITHUB_ACTION:?}.status"
exit "$rc"
