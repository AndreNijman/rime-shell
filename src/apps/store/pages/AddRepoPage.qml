import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// Another repository in F-Droid's form: where it is, and the fingerprint of the
// key that signs its list. Many links have both in one.
AppPage {
    id: root
    property var app: null
    property bool asking: false
    readonly property bool whole: /fingerprint=[0-9a-f]/i.test(address.text)
    title: "Add a repository"
    function add() {
        if (root.asking || address.text.trim() === "") return
        root.asking = true; root.app.rest()
        Store.ask("repo_add", { address: address.text, fingerprint: root.whole ? "" : key.text }, (ok, m) => { root.asking = false; if (ok) root.back(); else wrong.say(m) })
    }
    Column {
        x: -root.theme.px(PhoneLook.inset - PhoneLook.edge); width: parent.width - 2 * x; spacing: root.theme.px(PhoneLook.gap)
        Field { id: address; width: parent.width; hint: "Address or link"; input.inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText; onAccepted: if (root.whole) root.add(); else key.input.forceActiveFocus() }
        Field { id: key; visible: !root.whole; width: parent.width; hint: "Fingerprint of its key"; input.inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText; onAccepted: root.add() }
    }
    Wrong { id: wrong; of: address }
    Note { width: parent.width; topPadding: root.theme.px(PhoneLook.edge); text: "Both are on the page of whoever runs it. Rime checks everything from it against that key, but what its apps do is up to them." }
    bar: PillButton { width: parent.width; strong: true; enabled: address.text.trim() !== "" && !root.asking; label: root.asking ? "Getting its list" : "Add"; onTapped: root.add() }
}
