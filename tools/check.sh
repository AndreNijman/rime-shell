#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  check.sh: run the tests that cover what you changed.
#
#    tools/check.sh [FILE...]    default: everything that differs from origin/main
#      --explain    print what would run and why, run nothing
#      --all        every test in tests/
#      --jobs N     default 4; tests that open a compositor each get their own
#
#  A test is chosen when it changed, or when it names a changed file. Any QML or
#  src/*.js change also starts the whole shell (run-shell-ipc-test.sh). A changed
#  file that no test names, and any change under tests/lib or tests/fixtures,
#  selects every static check and unit test, plus that one. This is
#  for quick feedback: CI still runs everything.
#  Exit status 1 when a test fails. Skipped tests are listed, not counted as passed.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
explain=0 all=0 jobs=4 files=()
while [ $# -gt 0 ]; do
    case "$1" in
        --explain) explain=1 ;;
        --all) all=1 ;;
        --jobs) jobs="$2"; shift ;;
        -h | --help) sed -n '3,17p' "$0"; exit 0 ;;
        -*) echo "check: unknown option $1" >&2; exit 2 ;;
        *) files+=("$1") ;;
    esac
    shift
done
if [ ${#files[@]} = 0 ] && [ "$all" = 0 ]; then
    base="$(git merge-base origin/main HEAD)" || { echo "check: no origin/main to compare with" >&2; exit 2; }
    # --no-renames: a rename is a delete and an add, so tests naming the old path run.
    mapfile -t files < <({ git diff --name-only --no-renames "$base"; git ls-files --others --exclude-standard; } | sort -u)
fi

fast=(tests/check-*.sh tests/*-test.js)
every=("${fast[@]}" tests/run-*.sh)
declare -A why=()
if [ "$all" = 1 ]; then
    for t in "${every[@]}"; do why[$t]="--all"; done
else
    [ ${#files[@]} -gt 0 ] || { echo "check: nothing changed"; exit 0; }
    for f in "${files[@]}"; do
        hits=()
        case "$f" in
            tests/lib/* | tests/fixtures/*) ;;
            tests/*) [ ! -f "$f" ] || hits=("$f") ;;
        esac
        case "$f" in
            tests/lib/* | tests/fixtures/*) ;;
            *.md) [ ${#hits[@]} -gt 0 ] || continue ;;
            *) mapfile -t -O "${#hits[@]}" hits < <(grep -lwF -- "$(basename "$f")" "${every[@]}") ;;
        esac
        if [ ${#hits[@]} -gt 0 ]; then
            for t in "${hits[@]}"; do why[$t]="${why[$t]:-names} $f"; done
            case "$f" in *.qml | src/*.js) whole=tests/run-shell-ipc-test.sh; why[$whole]="${why[$whole]:-loads} $f" ;; esac
        else
            for t in "${fast[@]}" tests/run-shell-ipc-test.sh; do why[$t]="${why[$t]:-no test names} $f"; done
        fi
    done
fi
mapfile -t chosen < <(for t in "${every[@]}"; do [ -z "${why[$t]:-}" ] || echo "$t"; done)
echo "${#chosen[@]} of ${#every[@]} tests for ${#files[@]} changed files"
if [ "$explain" = 1 ]; then
    for t in "${chosen[@]}"; do echo "  $t: ${why[$t]}"; done
    exit 0
fi
[ ${#chosen[@]} -gt 0 ] || exit 0

logs="$(mktemp -d)"
trap 'rm -rf "$logs"' EXIT
one() {
    local t="$1" log start code
    log="$2/$(basename "$t").log" start="$(date +%s%3N)"
    case "$t" in *.js) node "$t" ;; *) bash "$t" ;; esac > "$log" 2>&1 < /dev/null
    code=$?
    local word=PASS
    [ "$code" = 0 ] || word=FAIL
    [ "$word" = FAIL ] || ! grep -q '^SKIP' "$log" || word=SKIP
    echo "$word $t $(($(date +%s%3N) - start)) ms"
    [ "$word" != FAIL ] || tail -25 "$log" | sed 's/^/    /'
    [ "$word" != SKIP ] || grep -m1 '^SKIP' "$log" | sed 's/^/    /'
    echo "$word" > "$log.result"
}
export -f one
printf '%s\0' "${chosen[@]}" | xargs -0 -P "$jobs" -I{} bash -c 'one "$1" "$2"' _ {} "$logs"
count() { cat "$logs"/*.result 2>/dev/null | grep -c "$1"; }
echo "passed $(count PASS), failed $(count FAIL), skipped $(count SKIP), of ${#chosen[@]}"
[ "$(count '')" = "${#chosen[@]}" ] && [ "$(count FAIL)" = 0 ]
