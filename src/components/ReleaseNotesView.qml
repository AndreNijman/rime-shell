import QtQuick
import "../"
import "../services"
import "config"

// ReleaseNotesView — what a Rime release changed, read from what is already on
// this machine (ReleaseNotesService). The body of the "What's in this update"
// window: windows/ReleaseNotes.qml in the shell, a plain window in settings.qml.
//
// A ListView over flat rows, so forty releases cost what one screen of them
// does. All of it is drawn as plain text.
FocusScope {
    id: root
    property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    // The strip the window is dragged by.
    readonly property int headerHeight: theme.px(76)
    readonly property alias list: list
    signal closeRequested()

    readonly property int side: theme.px(32)
    readonly property string release: ReleaseNotesService.id
    readonly property string title: root.release !== "" ? "What's in Rime " + root.release : "What's new in Rime"
    readonly property string subtitle: ReleaseNotesService.from !== "" ? "Everything since " + ReleaseNotesService.from
                                     : root.release !== "" ? "" : "The latest releases"

    function takeFocus() { list.forceActiveFocus() }
    function toTop() { list.positionViewAtBeginning() }

    Keys.onEscapePressed: root.closeRequested()

    Text {
        id: heading
        anchors { left: parent.left; leftMargin: root.side; right: buttons.left; rightMargin: theme.px(16); top: parent.top
                  topMargin: root.subtitle !== "" ? theme.px(16) : theme.px(25) }
        text: root.title
        textFormat: Text.PlainText
        font.family: Theme.fontUi
        font.pixelSize: theme.fs(21)
        font.weight: 650
        color: Theme.textPrimary
        elide: Text.ElideRight
        Accessible.role: Accessible.Heading
        Accessible.name: text
    }
    Text {
        anchors { left: heading.left; right: heading.right; top: parent.top; topMargin: theme.px(45) }
        text: root.subtitle
        textFormat: Text.PlainText
        font.family: Theme.fontUi
        font.pixelSize: theme.fs(13)
        color: SettingsLook.dim
        elide: Text.ElideRight
    }
    Row {
        id: buttons
        anchors { right: parent.right; rightMargin: theme.px(20); top: parent.top; topMargin: theme.px(20) }
        spacing: theme.px(8)
        CfgButton {
            id: web
            objectName: "releaseNotesWeb"
            art: "link"; label: "On the web"; hint: "Open on rimeos.com"; ghost: true
            onClicked: if (ReleaseService.openUrl(ReleaseNotesService.url)) root.closeRequested()
        }
        CfgButton {
            id: closer
            objectName: "releaseNotesClose"
            art: SettingsLook.on ? "x" : ""; label: SettingsLook.on ? "" : "Close"; hint: "Close"; ghost: true
            onClicked: root.closeRequested()
        }
    }
    Rectangle {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: root.headerHeight - 1 }
        height: 1
        color: SettingsLook.line
        opacity: list.atYBeginning ? 0 : 1
    }

    ListView {
        id: list
        objectName: "releaseNotesList"
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; top: parent.top; topMargin: root.headerHeight }
        clip: true
        focus: true
        activeFocusOnTab: true
        boundsBehavior: Flickable.StopAtBounds
        // Rows are words: a screenful ahead is cheap, and nothing pops in.
        cacheBuffer: 600
        model: ReleaseNotesService.rows
        footer: Item { width: 1; height: theme.px(28) }
        Accessible.role: Accessible.List
        Accessible.name: root.title

        function by(y) { list.contentY = Math.max(list.originY, Math.min(list.originY + list.contentHeight - list.height, list.contentY + y)) }
        Keys.onPressed: event => {
            const page = list.height - theme.px(60)
            if (list.contentHeight <= list.height) return
            switch (event.key) {
            case Qt.Key_Down:     list.by(theme.px(60)); break
            case Qt.Key_Up:       list.by(-theme.px(60)); break
            case Qt.Key_PageDown: list.by(page); break
            case Qt.Key_Space:    list.by(event.modifiers & Qt.ShiftModifier ? -page : page); break
            case Qt.Key_PageUp:   list.by(-page); break
            case Qt.Key_Home:     list.positionViewAtBeginning(); break
            case Qt.Key_End:      list.positionViewAtEnd(); break
            default: return
            }
            event.accepted = true
        }

        delegate: Item {
            id: row
            required property var modelData
            readonly property string kind: modelData.type
            width: list.width
            height: words.y + words.height
            Accessible.role: row.kind === "change" ? Accessible.ListItem : Accessible.Heading
            Accessible.name: name.text + (about.text !== "" ? ". " + about.text : "")

            // Between two releases.
            Rectangle {
                visible: row.kind === "release" && !row.modelData.first
                x: root.side; width: parent.width - 2 * root.side; y: theme.px(26); height: 1
                color: SettingsLook.line
            }
            Column {
                id: words
                x: root.side
                y: row.kind === "release" ? (row.modelData.first ? theme.px(8) : theme.px(50)) : row.kind === "kind" ? theme.px(24) : theme.px(12)
                // A line of text stays readable on a wide window.
                width: Math.min(parent.width - 2 * root.side, theme.px(660))
                spacing: theme.px(4)
                Text {
                    visible: row.kind === "release"
                    width: parent.width
                    text: row.kind === "release" ? "Rime " + row.modelData.id + (row.modelData.date !== "" ? "  ·  " + row.modelData.date : "") : ""
                    textFormat: Text.PlainText
                    font.family: Theme.fontUi; font.pixelSize: theme.fs(12)
                    color: SettingsLook.dim
                }
                Text {
                    id: name
                    width: parent.width
                    text: row.modelData.title
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.family: Theme.fontUi
                    font.pixelSize: row.kind === "release" ? theme.fs(18) : row.kind === "kind" ? theme.fs(12) : theme.fs(14)
                    font.weight: row.kind === "release" ? 650 : Font.DemiBold
                    color: row.kind === "kind" ? SettingsLook.accent : Theme.textPrimary
                }
                Text {
                    id: about
                    visible: text !== ""
                    width: parent.width
                    text: row.modelData.summary
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    lineHeight: 1.18
                    font.family: Theme.fontUi; font.pixelSize: theme.fs(13)
                    color: SettingsLook.dim
                }
            }
        }

        // Where it is, while there is more than fits.
        Rectangle {
            visible: list.contentHeight > list.height
            parent: list
            anchors { right: parent.right; rightMargin: theme.px(5) }
            width: theme.px(4); radius: width / 2
            height: Math.max(theme.px(28), list.height * list.visibleArea.heightRatio)
            y: list.visibleArea.heightRatio < 1
               ? (list.height - height) * list.visibleArea.yPosition / (1 - list.visibleArea.heightRatio) : 0
            color: SettingsLook.thumb
        }
    }

    // Nothing here yet: said, never a blank window.
    Column {
        objectName: "releaseNotesWaiting"
        visible: !ReleaseNotesService.ready
        anchors { left: parent.left; right: parent.right; margins: root.side; verticalCenter: list.verticalCenter }
        spacing: theme.px(6)
        Text {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
            text: "The notes for this release aren't here yet"
            font.family: Theme.fontUi; font.pixelSize: theme.fs(15); font.weight: Font.DemiBold
            color: Theme.textPrimary
        }
        Text {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
            text: "They show up here by themselves as soon as they can be fetched."
            font.family: Theme.fontUi; font.pixelSize: theme.fs(13)
            color: SettingsLook.dim
        }
    }
}
