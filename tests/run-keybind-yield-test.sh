#!/usr/bin/env bash
# A default added in a later version yields to a combination the user already
# uses, and the generated keybind files never bind one combination twice.
#
# niri refuses a config with a duplicate bind ("duplicate keybind"), and a main
# config.kdl that includes the generated file fails with it, so a new default
# on a key the user had given to something else would take their whole niri
# config down at the next reload or login. On Hyprland both actions fire.
#
# tests/keybind-yield-test.qml checks the shipped KeybindService and Keybinds
# page against a keybinds.json that takes quick-toggle's default (SUPER+ALT+A)
# for the launcher and puts two actions on SUPER+ALT+Z. Then the KDL the service
# wrote is given to `niri validate` through an include, as a user's config.kdl
# loads it; with a line of it duplicated, the same validate must fail, which
# proves it can see the fault. niri missing skips that half, loudly.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

if ! command -v quickshell >/dev/null 2>&1; then
    printf 'SKIP  quickshell not installed\n'
    exit 0
fi

# The real niri, resolved before headless_begin puts its stubs first on PATH.
# Only `niri validate` runs, after the shell under test has exited, on files in
# the sandbox; the shell itself only ever sees the stub.
real_niri="$(command -v niri 2>/dev/null || true)"

staged="$root/.keybind-yield-test.qml"
cleanup() { rm -f "$staged"; headless_cleanup; }
trap cleanup EXIT INT TERM

headless_begin
headless_classic
headless_start || { echo "FAIL  the headless compositor did not start"; echo "passed=0 failed=1"; exit 1; }
sed 's#"\./src#"src#' "$here/keybind-yield-test.qml" > "$staged"

ud="$HOME/.config/rime-shell/src/user_data"
mkdir -p "$ud"
cat > "$ud/keybinds.json" <<'JSON'
{
  "dashboard-launcher": { "mods": "ALT + SUPER", "key": "A" },
  "clipboard-toggle":   { "mods": "SUPER + ALT", "key": "Z" },
  "wallpaper-toggle":   { "mods": "SUPER + ALT", "key": "Z" }
}
JSON

out="$(QT_LOGGING_RULES="qml=true" timeout 120 quickshell -p "$staged" 2>&1 || true)"
printf '%s\n' "$out" | grep -E "PASS|FAIL|passed=" | sed 's/\x1b\[[0-9;]*m//g' || true
if ! grep -q "passed=" <<<"$out"; then
    printf '%s\n' "$out" | tail -20
    echo "FAIL  the harness never reached its summary"
    exit 1
fi
passed="$(printf '%s\n' "$out" | grep -o 'passed=[0-9]*' | tail -1 | grep -o '[0-9]*')"
failed="$(printf '%s\n' "$out" | grep -o 'failed=[0-9]*' | tail -1 | grep -o '[0-9]*')"

ok()  { passed=$((passed + 1)); echo "  PASS  $1"; }
bad() { failed=$((failed + 1)); echo "  FAIL  $1"; }

kdl="$HOME/.config/rime-shell/RimeShellKeybinds.kdl"
if [ ! -s "$kdl" ]; then
    bad "the service wrote no KDL at $kdl"
elif [ -z "$real_niri" ]; then
    echo "  SKIP  niri is not installed here: the generated KDL was NOT validated by niri"
else
    printf 'include "%s"\n' "$kdl" > "$HEADLESS_W/config.kdl"
    if v="$("$real_niri" validate -c "$HEADLESS_W/config.kdl" 2>&1)"; then
        ok "niri validate accepts a config.kdl that includes the generated binds"
    else
        bad "niri validate refuses the generated binds: $(printf '%s' "$v" | tail -3 | tr '\n' ' ')"
    fi
    # The negative control: the same file with one bind written twice.
    lno="$(grep -n -m1 -E '^    (Mod\+Alt|Alt\+Mod)\+A ' "$kdl" | cut -d: -f1)"
    if [ -n "$lno" ]; then
        awk -v n="$lno" '{ print } NR == n { print }' "$kdl" > "$HEADLESS_W/dup.kdl"
        printf 'include "%s"\n' "$HEADLESS_W/dup.kdl" > "$HEADLESS_W/dup-config.kdl"
        if "$real_niri" validate -c "$HEADLESS_W/dup-config.kdl" >/dev/null 2>&1; then
            bad "niri validate accepted a duplicated bind, so its pass above proves nothing"
        else
            ok "niri validate refuses the same file with Mod+Alt+A written twice (the fault this prevents)"
        fi
    else
        bad "the generated KDL has no Mod+Alt+A bind to duplicate"
    fi
fi

errs="$(printf '%s\n' "$out" | sed 's/\x1b\[[0-9;]*m//g' | grep -E 'WARN|ERROR' | grep -E 'KeybindService\.qml|KeybindsPage\.qml|keybind-yield-test' | grep -v 'not written: its combination' || true)"
[ -z "$errs" ] && ok "no QML warnings from KeybindService or the Keybinds page" \
    || bad "QML warnings: $(printf '%s' "$errs" | head -3)"

echo "passed=$passed failed=$failed"
[ "$failed" = 0 ] && echo "RESULT: a new default gives way to the user's own combination" \
    || echo "RESULT: keybind yield is broken"
[ "$failed" = 0 ]
