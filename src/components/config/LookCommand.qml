import QtQuick
import Quickshell
import "../../"

// A command to run in a terminal: selectable text and a button that copies it.
Rectangle {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }

    property string command: ""
    // For CfgRow: the width it would like, before anything elides.
    readonly property real naturalWidth: words.implicitWidth + theme.px(11 + 4 + 34)

    implicitWidth:  root.naturalWidth
    implicitHeight: theme.px(34)
    radius: theme.px(9)
    color:  SettingsLook.field

    Accessible.role: Accessible.StaticText
    Accessible.name: root.command

    TextEdit {
        id: words
        anchors { left: parent.left; leftMargin: theme.px(11); right: copy.left; verticalCenter: parent.verticalCenter }
        text: root.command
        readOnly: true
        selectByMouse: true
        activeFocusOnTab: false
        clip: true
        font.family: Theme.fontMono
        font.pixelSize: theme.fs(12)
        color: Theme.textPrimary
        selectionColor: Theme.accentContainer
        selectedTextColor: Theme.textOnAccentContainer
    }
    CfgButton {
        id: copy
        anchors { right: parent.right; rightMargin: theme.px(1); verticalCenter: parent.verticalCenter }
        ghost: true
        art:   done.running ? "check" : "copy"
        hint:  done.running ? "Copied" : "Copy the command"
        onClicked: { Quickshell.execDetached(["wl-copy", "--", root.command]); done.restart() }
        Timer { id: done; interval: 1400 }
    }
}
