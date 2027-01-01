#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-network-panel-test.sh: Wi-Fi, Bluetooth, VPN and hotspot in the new top
#  bar (tests/network-panel-test.qml), on a private headless labwc with a
#  pretend NetworkManager and BlueZ (tests/lib/fake-radios.py).
#
#  Joining (open, password, user name, hidden), leaving and forgetting; pairing
#  with a PIN, connecting, removing; tunnels and the kill switch; the hotspot's
#  name and password; the empty, off and no-adapter states; forty networks; the
#  tab row that stays while its marker travels; and no password or PIN on any
#  command line. Then some of it is broken.
#
#  Not covered: real radios, and the real nmcli's and bluetoothctl's answers.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
# shellcheck source=tests/lib/bar-suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/bar-suite.sh"
bar_begin network-panel
export FAKE_RADIOS="$HEADLESS_W/radios"; mkdir -p "$FAKE_RADIOS"
for n in nmcli bluetoothctl systemctl; do ln -sf "$bar_here/lib/fake-radios.py" "$HEADLESS_W/bin/$n"; done
for n in nmtui blueman-manager rfkill curl notify-send; do ln -sf "$HEADLESS_W/bin/_stub" "$HEADLESS_W/bin/$n"; done
bar_stage() {
    : > "$FAKE_RADIOS/log"
    rm -f "$HOME/.config/rime-shell/src/user_data/hotspot.json"
    python3 - "$FAKE_RADIOS" <<'PY'
import json, sys
d = sys.argv[1]
json.dump({
    "present": True, "radio": True, "active": "Home", "saved": ["Home", "Cafe: Corner"], "half": ["Cafe: Corner"], "adapter": True, "power": True, "slow": 0.2,
    "wifi": [{"ssid": "Home", "signal": 60, "pw": "h"}, {"ssid": "Cafe: Corner", "signal": 82, "pw": "right secret $1"},
             {"ssid": "Uni", "signal": 50, "pw": "uni:pass word", "user": "ada"}, {"ssid": "Guest", "signal": 30},
             {"ssid": "Attic", "signal": 40, "pw": "attic-secret", "hidden": True}],
    "vpn": [{"name": "Home VPN", "on": True}, {"name": f'Work "$(touch {d}/oops)"', "on": False}],
    "bt": [{"mac": "AA:BB:CC:00:00:01", "name": "Mouse", "paired": True, "on": True},
           {"mac": "AA:BB:CC:00:00:02", "name": "Buds", "paired": True, "on": False},
           {"mac": "AA:BB:CC:00:00:03", "name": "Speaker", "paired": False, "on": False},
           {"mac": "AA:BB:CC:00:00:04", "name": "Old keyboard", "paired": False, "on": False, "pin": "482913"}],
}, open(f"{d}/state.json", "w"))
PY
}
bar_shipped 40
[ ! -e "$FAKE_RADIOS/oops" ] || { echo "RESULT: network-panel: a VPN's name ran as a command"; exit 1; }
mutant "the password stands on the command line" src/services/network/WifiLogic.qml '            "--", ssid]
        root._ask(password)
    }

    function _ask' '            "--", ssid, password]
        root._ask(password)
    }

    function _ask'
mutant "a wrong password goes unsaid" src/services/network/WifiLogic.qml "root.refused = code !== 0 ? passProc._ssid : \"\"" ""
mutant "what a failed first try made stays" src/services/network/WifiLogic.qml '"drop \"$1\"; exit 4",
            "--", ssid]
        connectProc' '"exit 4",
            "--", ssid]
        connectProc'
mutant "a school network is not told the user name" src/services/network/WifiLogic.qml "802-1x.identity:%s\\\\n802" "802"
mutant "forgetting does not ask" src/bar/panels/WifiPage.qml 'net.forgetSsid = was ? "" : row.modelData' "net.forget(row.modelData)"
mutant "the marker does not stretch" src/bar/panels/PanelTabs.qml 'role: root._right ? "markerLead" : "markerTrail"' 'role: root._right ? "markerTrail" : "markerLead"'
mutant "it goes on asking when closed" src/bar/panels/PanelPage.qml "root.shown && root.panel.clock >= 90" "true"
mutant "a long list does not scroll" src/bar/panels/PanelList.qml "interactive: contentHeight > height + 1" "interactive: false"
bar_end
