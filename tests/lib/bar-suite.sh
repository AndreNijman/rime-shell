# shellcheck shell=bash
# ─────────────────────────────────────────────────────────────────────────────
#  bar-suite.sh: what the new top bar's live suites share. Source it, then:
#
#     bar_begin NAME                 a private labwc; tests/NAME-test.qml is the suite
#     bar_shipped MIN                run it on the tree as it is: all pass, at least MIN
#     mutant LABEL FILE OLD NEW      run it on a copy with one thing broken: must fail
#     bar_end                        the RESULT line, and the status
#
#  The suite's QML stands in the shell's root while it runs, prints
#  "  PASS  …" / "  FAIL  …" lines and "NAME: passed=N failed=N" last, and quits.
#  A run is stopped after BAR_LIMIT seconds (300).
#  A mutant is run with BAR_QUICK=drift, or another style set in front of it.
#  A script error from src/bar counts as a failure. BAR_NO_MUTANTS=1 skips the
#  mutants. Without quickshell or a compositor it skips (status 0).
# ─────────────────────────────────────────────────────────────────────────────
bar_here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bar_root="$(cd "$bar_here/.." && pwd)"
# shellcheck source=tests/lib/headless.sh
. "$bar_here/lib/headless.sh"

bar_cleanup() { rm -f "$bar_root/.$bar_name-test.qml"; rm -rf "$bar_copies"; headless_cleanup; }
bar_begin() {
    bar_name="$1"; bar_bad=0; bar_caught=0; bar_passed=0
    headless_require quickshell python3
    bar_copies="$(mktemp -d)"
    trap bar_cleanup EXIT INT TERM
    headless_begin
    headless_start labwc 1920x1080 || exit 0
}

bar_run() {    # bar_run TREE, sets PASS FAIL BROKE and leaves the report in $HEADLESS_W/out
    local tree="$1" M ud="$HOME/.config/rime-shell/src/user_data" s
    # A suite that defines bar_stage DIR runs on a copy it has prepared.
    if declare -F bar_stage >/dev/null && [ "$tree" = "$bar_root" ]; then
        M="$(mktemp -d "$bar_copies/s.XXXX")"; cp -r "$bar_root/src" "$M/src"; tree="$M"
    fi
    if declare -F bar_stage >/dev/null; then bar_stage "$tree"; fi
    mkdir -p "$ud"; printf '{"reduceMotion":%s}' "${BAR_CALM:-false}" > "$ud/settings.json"
    headless_rime_palette dark
    cp "$bar_here/$bar_name-test.qml" "$tree/.$bar_name-test.qml"
    ( cd "$tree" && exec timeout "${BAR_LIMIT:-300}" quickshell -p "$tree/.$bar_name-test.qml" ) > "$HEADLESS_W/qs.log" 2>&1
    rm -f "$tree/.$bar_name-test.qml"
    sed -e 's/\x1b\[[0-9;]*m//g' -e 's/^[[:space:]]*WARN qml: //' "$HEADLESS_W/qs.log" > "$HEADLESS_W/out"
    s="$(grep -o "$bar_name: passed=[0-9]* failed=[0-9]*" "$HEADLESS_W/out" | tail -1)"
    PASS=0; FAIL=0; BROKE=0
    if [ -z "$s" ]; then BROKE=1; return; fi
    PASS="${s#*passed=}"; PASS="${PASS%% *}"; FAIL="${s##*failed=}"
    # A binding of the new bar that throws is a failure, whatever it leaves on screen.
    if grep -E "TypeError|ReferenceError|Unable to assign|Binding loop|Rime bar:" "$HEADLESS_W/out" | grep -E "src/bar/|BarHost|Rime bar:"; then FAIL=$((FAIL + 1)); fi
}

bar_shipped() {
    echo "== the shipped tree"
    bar_run "$bar_root"
    grep -E "^ *(PASS|FAIL) " "$HEADLESS_W/out"
    if [ "$BROKE" -ne 0 ] || [ "$FAIL" -ne 0 ] || [ "$PASS" -lt "$1" ]; then
        [ "$BROKE" -eq 0 ] || tail -40 "$HEADLESS_W/out"
        echo "RESULT: $bar_name: passed=$PASS failed=$FAIL broke=$BROKE (at least $1 expected)"; exit 1
    fi
    bar_passed=$PASS
    [ "${BAR_NO_MUTANTS:-0}" = 1 ] && { echo "RESULT: $bar_name: passed=$bar_passed failed=0 (mutants skipped)"; exit 0; }
    echo "== mutants (each must fail)"
}

mutant() {      # mutant LABEL FILE OLD NEW
    local M; M="$(mktemp -d "$bar_copies/m.XXXX")"; cp -r "$bar_root/src" "$M/src"
    python3 - "$M/$2" "$3" "$4" <<'PY' || { echo "  FAIL  '$1' did not apply"; bar_bad=$((bar_bad + 1)); return; }
import sys
p, old, new = sys.argv[1:4]
s = open(p, encoding="utf-8").read()
if s.count(old) != 1: sys.exit(3)
open(p, "w", encoding="utf-8").write(s.replace(old, new))
PY
    BAR_QUICK="${BAR_QUICK:-drift}" bar_run "$M"     # a suite may look at one style only then
    if [ "$BROKE" -eq 0 ] && [ "$FAIL" -gt 0 ]; then
        bar_caught=$((bar_caught + 1))
        echo "  PASS  '$1' is caught ($FAIL): $(grep -m1 -E '^ *FAIL' "$HEADLESS_W/out" | sed 's/^ *FAIL *//')"
    else echo "  FAIL  '$1' survived (broke=$BROKE)"; bar_bad=$((bar_bad + 1)); fi
    rm -rf "$M"
}

bar_end() {
    [ "$bar_bad" -eq 0 ] || { echo "RESULT: $bar_name: $bar_bad mutant(s) not caught"; exit 1; }
    echo "RESULT: $bar_name: passed=$bar_passed failed=0, $bar_caught mutants caught"
}
