#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-tray-panel-test.sh: the background apps panel of the new top bar, on a
#  private headless labwc and a private session bus (tests/tray-panel-test.qml).
#
#  Two real tray items (tests/lib/fake-tray-item.py) with menus three deep. The
#  apps write down what reached them: a click, a choice. One then takes a menu
#  away that is open, and ends while its menu is open.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
if [ "${RIME_CAPTURE_BUS:-}" != private ]; then
    command -v dbus-run-session >/dev/null 2>&1 || { echo "SKIP: dbus-run-session is not installed"; exit 0; }
    exec env -u WAYLAND_DISPLAY -u DISPLAY dbus-run-session -- env RIME_CAPTURE_BUS=private "$0" "$@"
fi
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
BAR_WTYPE="$(command -v wtype)" || { echo "SKIP: wtype is not installed"; exit 0; }
export BAR_WTYPE
python3 -c 'import gi; gi.require_version("Gio", "2.0")' 2>/dev/null || { echo "SKIP: python3-gobject is not installed"; exit 0; }

trays=()
bar_stage() {    # fresh apps for every run
    [ ${#trays[@]} -eq 0 ] || kill "${trays[@]}" 2>/dev/null
    export BAR_RECORD="$HEADLESS_W/said"; : > "$BAR_RECORD"
    local icons="$HOME/.local/share/icons/hicolor"    # one icon this computer has
    mkdir -p "$icons/16x16/apps"
    printf '[Icon Theme]\nName=Hicolor\nComment=x\nDirectories=16x16/apps\n\n[16x16/apps]\nSize=16\nType=Fixed\n' > "$icons/index.theme"
    printf 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==' | base64 -d > "$icons/16x16/apps/rime-test.png"
    FAKE_TRAY=full FAKE_TRAY_WAIT=0.2 FAKE_TRAY_NAME="Chat, long name" python3 -u "$bar_here/lib/fake-tray-item.py" 2>/dev/null > >(grep --line-buffered -v REGISTERED >> "$BAR_RECORD") & BAR_TRAY_A=$!
    sleep 0.3
    FAKE_TRAY=full FAKE_TRAY_WAIT=0.2 FAKE_TRAY_NAME="Sync" python3 -u "$bar_here/lib/fake-tray-item.py" 2>/dev/null > >(grep --line-buffered -v REGISTERED >> "$BAR_RECORD") & BAR_TRAY_B=$!
    trays=("$BAR_TRAY_A" "$BAR_TRAY_B"); export BAR_TRAY_A BAR_TRAY_B
}

bar_begin tray-panel
trap '[ ${#trays[@]} -eq 0 ] || kill "${trays[@]}" 2>/dev/null; bar_cleanup' EXIT INT TERM
bar_shipped 21
mutant "a level forgets the one above it" src/bar/panels/TrayPanel.qml "id: levels
        model: root.way.length" "id: levels
        model: 0"
mutant "a choice does not reach the app" src/bar/panels/TrayPanel.qml "place.modelData.triggered()" ""
mutant "the menu of an app that ended stays" src/bar/panels/TrayPanel.qml "onItemsChanged: if (root.item && !root.items.includes(root.item)) root.reset()" ""
mutant "the body shrinks before a menu is there" src/bar/panels/TrayPanel.qml "stage.front.entries.length === 0 && !stage.front.slow ? root._held : " ""
bar_end
