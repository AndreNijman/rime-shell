import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "words.js" as Words

// One app in a list. All of it opens the app's page, where getting it shows
// what that costs.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var app: null
    property string detail: root.app ? root.app.summary : ""
    property string mark: root.app ? Words.mark(root.app, Store.state) : ""
    readonly property bool wide: root.app !== null && root.app.fit === "wide"
    signal tapped()

    height: root.theme.px(76)
    Accessible.role: Accessible.Button
    Accessible.name: (root.app ? root.app.name : "") + (root.app && root.app.kind === "android" ? ", Android app" : "") + (root.mark !== "" ? ", " + root.mark : "")
    Accessible.description: root.detail
    Accessible.onPressAction: root.tapped()

    scale: area.pressed && area.containsMouse ? Motion.pressScale : 1
    Behavior on scale { NumberAnimation { duration: Motion.pressIn } }
    Rectangle { anchors.fill: parent; radius: root.theme.px(22); color: Theme.textPrimary; opacity: area.pressed && area.containsMouse ? 0.08 : 0 }
    AppArt { id: art; app: root.app; width: root.theme.px(54); height: width; anchors { left: parent.left; leftMargin: root.theme.px(4); verticalCenter: parent.verticalCenter } }
    Column {
        anchors { left: art.right; leftMargin: root.theme.px(14); right: end.left; rightMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(2)
        Line { width: parent.width; text: root.app ? root.app.name : ""; size: 17; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        Line { width: parent.width; visible: text !== ""; text: root.detail; size: 14; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        Line { width: parent.width; visible: root.wide; text: Words.fit("wide"); size: 13; color: Theme.attention; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
    Line { id: end; anchors { right: parent.right; rightMargin: root.theme.px(8); verticalCenter: parent.verticalCenter }
           text: root.mark; size: 13; quiet: root.mark !== "Update"; color: root.mark === "Update" ? Theme.accentText : Theme.textSecondary; wrapMode: Text.NoWrap }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped() }
}
