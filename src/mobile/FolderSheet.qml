import QtQuick
import "../"

// A folder of the home screen, opened where the thumb is. Its name is a field.
Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property var place: MobileState.sheetApp
    readonly property var folder: root.place ? HomeLayout.at(root.place) : null
    readonly property bool whole: root.folder !== null && root.folder.apps !== undefined
    // Its last but one app went elsewhere: it is a folder no longer.
    onWholeChanged: if (!whole && MobileState.sheet === "folder") MobileState.closeSheet()
    spacing: root.theme.px(10)

    TextInput {
        id: name
        width: parent.width; height: Phone.touch
        verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: 24
        color: PhoneLook.panel.ink; selectionColor: PhoneLook.panel.on; selectedTextColor: PhoneLook.panel.inkOn
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.heading); font.weight: Font.DemiBold
        inputMethodHints: Qt.ImhNoPredictiveText
        cursorDelegate: Rectangle { width: root.theme.px(2); color: PhoneLook.panel.on; visible: name.activeFocus }
        Accessible.role: Accessible.EditableText
        Accessible.name: "Folder name"
        Component.onCompleted: if (root.whole) text = root.folder.name
        onEditingFinished: { if (root.whole && text.trim() !== root.folder.name) HomeLayout.rename(root.place, text.trim()) }
        onAccepted: focus = false
        Text { visible: name.text === "" && name.preeditText === ""; anchors.fill: parent; verticalAlignment: Text.AlignVCenter
               text: "Name this folder"; color: PhoneLook.panel.second; font: name.font }
    }
    Grid {
        id: grid
        width: parent.width; columns: 4; rowSpacing: root.theme.px(8)
        Repeater {
            model: root.whole ? root.folder.apps : []
            AppTile { required property var modelData; entry: modelData; ink: PhoneLook.ink; width: grid.width / 4; onOpened: MobileState.closeSheet() }
        }
    }
}
