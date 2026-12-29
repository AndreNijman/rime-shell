import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// Letting this phone into the owner's Google Photos, by a key that is only theirs. Google has no key to give out with an
// app that anybody may build, and a key of one's own needs no review and doesn't run out.
AppPage {
    id: root
    property var app: null
    readonly property var backup: root.app ? root.app.backup : null
    title: "Connect Google Photos"
    onShownChanged: if (root.shown && root._asked && root.backup && root.backup.linked) root.back()
    property bool _asked: false
    Connections { target: root.backup; function onConnectingChanged() { if (!root.backup.connecting && root.backup.said === "") { root._asked = true; done.restart() } } }
    // Once the state has been read again.
    Timer { id: done; interval: 300; repeat: true; onTriggered: if (root.backup.linked) { done.stop(); root.back() } }

    Step {
        n: 1; name: "Make a key"
        text: "On Google's page, choose Desktop app and download the key. It lands in Downloads as client_secret, and the phone keeps it in its keyring from then on."
        PillButton { small: true; label: "Open Google's page"; onTapped: root.backup.open("https://console.cloud.google.com/auth/overview/personal") }
    }
    Step {
        n: 2; name: "Turn on three services"
        text: "Press Enable for each, with the same project chosen at the top."
        Flow {
            width: parent.width; spacing: root.theme.px(PhoneLook.tight)
            Repeater {
                model: [["Photos", "photoslibrary"], ["Picker", "photospicker"], ["Drive", "drive"]]
                PillButton { required property var modelData; small: true; label: modelData[0]; onTapped: root.backup.open("https://console.cloud.google.com/apis/library/" + modelData[1] + ".googleapis.com") }
            }
        }
    }
    Step {
        n: 3; name: "Sign in"
        text: "Photos will send the pictures and films in your folders to your Google Photos, with the time and place that are in them. A file Google Photos doesn't take goes to a Google Drive folder. It reads how much storage is left.\n\nIt can't see the rest of your library, only what you pick. Nothing goes anywhere but to Google, and you can disconnect at any time."
        Line { width: parent.width; visible: text !== ""; text: root.backup ? root.backup.said : ""; Accessible.role: Accessible.AlertMessage; Accessible.name: text }
        Note { width: parent.width; visible: root.backup !== null && root.backup.connecting; text: "Google's page is open. Come back here when it says you're signed in." }
    }
    bar: PillButton {
        width: parent.width; strong: !waiting
        readonly property bool waiting: root.backup !== null && root.backup.connecting
        label: waiting ? "Stop" : "Sign in with Google"
        onTapped: if (waiting) root.backup.stop(); else root.backup.connect()
    }

    component Step: Column {
        id: step
        property int n: 1
        property string name: ""
        property string text: ""
        width: parent.width; spacing: root.theme.px(PhoneLook.gap)
        Section { width: parent.width; above: step.n === 1 ? 0 : PhoneLook.section; text: step.n + ". " + step.name }
        Line { width: parent.width; text: step.text; size: PhoneLook.text.small; lineHeight: 1.15 }
    }
}
