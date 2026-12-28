import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "words.js" as Words

// What is being done to an app, or why it was not, at the bottom of its page.
Card {
    id: root
    property var app: null
    readonly property string now: Words.standing(root.app, Store.state)
    readonly property var job: Words.jobOf(root.app, Store.state)
    reach: 0
    visible: root.now === "job" || root.now === "failed"
    Item {
        width: parent.width; height: stop.height
        Line { anchors { left: parent.left; right: stop.left; rightMargin: Phone.theme.px(PhoneLook.gap); verticalCenter: parent.verticalCenter }
               text: Words.step(root.job) + (root.job && root.job.step === "downloading" && root.job.size > 0 ? " of " + Words.size(root.job.size) : "")
               strong: true; maximumLineCount: 2; elide: Text.ElideRight }
        PillButton { id: stop; anchors { right: parent.right; verticalCenter: parent.verticalCenter } small: true; label: root.now === "failed" ? "OK" : "Cancel"; onTapped: Store.act("cancel", root.app) }
    }
    Item { width: 1; height: Phone.theme.px(PhoneLook.tight); visible: root.now === "job" }
    Progress { width: parent.width; visible: root.now === "job"; value: root.job ? root.job.done : 0 }
    Line { width: parent.width; visible: root.now === "failed"; text: root.job ? root.job.error : ""; size: PhoneLook.text.small; quiet: true; maximumLineCount: 6; elide: Text.ElideRight }
    Item { width: 1; height: Phone.theme.px(PhoneLook.tight); visible: again.visible }
    PillButton { id: again; width: parent.width; visible: root.now === "failed"; strong: true; label: "Try again"
                 onTapped: Store.act(root.job.act, root.app, Object.assign(root.job.data ? { data: true } : {}, root.job.file ? { file: root.job.file } : {})) }
}
