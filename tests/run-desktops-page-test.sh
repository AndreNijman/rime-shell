#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-desktops-page-test.sh — Config → Desktops with GNOME installed, built
#  through PageRegistry in a real Quickshell (tests/desktops-page-test.qml).
#
#  It proves KDE Plasma can be installed beside GNOME: no refusal, the figures
#  of the system with both, no figure for a combination the catalogue has no
#  floor for, the exact argv the Install and Remove buttons run, and what the
#  CLI reported shown afterwards, on the row and under the list (here: both wait
#  for the restart, because another desktop's session is open).
#
#  `pkexec` is a stub first on PATH: it records its argv and prints what
#  `rime install kde` and (an older) `rime remove gnome` print in that case. Nothing runs as root and nothing
#  reads this machine's catalogue.
#
#  Headless: a private runtime dir, HOME and Wayland socket (tests/lib/
#  headless.sh). Skips cleanly without quickshell or a compositor.
# ─────────────────────────────────────────────────────────────────────────────
. "$(dirname "${BASH_SOURCE[0]}")/lib/private-bus.sh"   # the session bus is ours, not the desktop's
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"

headless_require quickshell

for f in src/services/config_tab/pages/DesktopsPage.qml src/services/desktops.js tests/fixtures/desktops/catalogue.json; do
    [ -f "$root/$f" ] || { echo "FAIL: this tree has no $f"; exit 1; }
done

staged="$root/.desktops-page-test.qml"
cleanup() {
    rm -f "$staged"
    headless_cleanup
}
trap cleanup EXIT INT TERM

headless_begin
headless_classic
W="$HEADLESS_W"
cp "$here/desktops-page-test.qml" "$staged"

ARGV="$W/pkexec-argv"
cat > "$W/bin/pkexec" <<STUB
#!/usr/bin/env bash
printf '%s\n' "\$*" > "$ARGV"
case "\$*" in
*"install kde")
    echo "rime: installing the plain-gnome-kde system (switched on for this machine: gnome, kde)"
    echo "rime: KDE Plasma is switched on for this machine; installing it from the release this machine runs" >&2
    echo "rime: alex's GNOME session is open, so the running system is not switched for KDE Plasma" >&2
    echo "rime: KDE Plasma is installed for the next restart. Restart, then choose KDE Plasma at the login screen." >&2
    ;;
*"remove gnome")
    # What an older rime printed (the outcome is not its last line).
    echo "rime: 2026.12.15 → 2026.12.15"
    echo "rime: this update installs for the next restart."
    echo "rime: alex's GNOME session is open, so GNOME is removed at the next restart (the session keeps the system it runs on)" >&2
    echo "rime: GNOME is removed from the next restart." >&2
    echo "rime: your files, and the settings this desktop kept in your home folder, are kept" >&2
    ;;
esac
exit 0
STUB
chmod +x "$W/bin/pkexec"

headless_start || exit 0

log="$W/page.log"
( cd "$root" && env \
    RIME_CATALOGUE="$here/fixtures/desktops/catalogue.json" \
    RIME_DT_ARGV="$ARGV" \
    QT_LOGGING_RULES="qml=true" \
    timeout 120 quickshell -p "$staged" ) > "$log" 2>&1
code=$?

grep -oE "(PASS|FAIL)  .*|passed=.*" "$log"
if [ "$code" -ne 0 ]; then
    echo "FAIL: the page test exited $code; its log:"
    tail -n 40 "$log"
    exit 1
fi
grep -q "passed=" "$log" || { echo "FAIL: the page test never reported"; tail -n 40 "$log"; exit 1; }
echo "ok: Config → Desktops installs a second desktop"
