import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../words.js" as Words

// A repository the person added.
AppPage {
    id: root
    property var app: null
    property string repo: ""
    readonly property var r: (Store.android.repos || []).find(r => r.id === root.repo) || null
    title: root.r ? root.r.name : ""
    onRChanged: if (root.r === null) root.back()

    Group {
        width: parent.width
        SwitchRow { width: parent.width; label: "Use its apps"; detail: root.r ? Words.repo(root.r) : ""; on: root.r !== null && root.r.on; onTapped: Store.ask("repo", { id: root.repo, on: !root.r.on }, root.told) }
        Row2 { width: parent.width; leads: false; label: "Address"; detail: root.r ? root.r.address : "" }
    }
    Note { width: parent.width; topPadding: root.theme.px(PhoneLook.edge); text: "Apps you got from it stay on the phone when you remove it." }
    bar: PillButton { width: parent.width; outlined: true; label: "Remove"; onTapped: Store.ask("repo_remove", { id: root.repo }, (ok, m) => { if (!ok) root.say(m, true) }) }
}
