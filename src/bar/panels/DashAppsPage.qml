import QtQuick
import Quickshell
import "../"
import "../../"
import "../../components/controls"
import "../../services"
import "../../services/search.js" as Search

// Rime Search: apps as tiles, everything else as lines. What it finds and what
// a press does is LauncherSearch's, as in the classic Dashboard. An app keeps
// its own tile while one types, and the tiles that stay slide together.
PanelPage {
    id: root
    objectName: "dashApps"
    readonly property Item field: find.input

    LauncherSearch {
        id: launcher
        visible: false
        onScreen: root.shown
        summoned: root.shown
        // Tiles beside tiles and lines under lines, whichever has the best
        // match first, so that the arrows go through them as they stand.
        arrange: rows => {
            const apps = rows.filter(r => r.kind === "app"), rest = rows.filter(r => r.kind !== "app")
            return rows.length > 0 && rows[0].kind === "app" ? apps.concat(rest) : rest.concat(apps)
        }
        onShowRow: index => root.see(index)
        onCleared: find.text = ""
        onWantsKeys: find.input.forceActiveFocus(Qt.OtherFocusReason)
        onArrived: { root.roams = false; view.contentY = view.originY }
        onQueryChanged: { root.roams = false; root.typed = true; settle.restart() }
    }
    // One letter changes the results in several steps, some of them without a
    // single app: only the last one is shown, or every tile would be a new one.
    property var rows: []
    function _take() {
        const high = () => Math.ceil(root.apps / view.columns), was = root.appsFirst ? high() : -1
        root.rows = launcher.filtered
        if (root.typed && root.rest > 0 && was !== (root.appsFirst ? high() : -1)) root.linesMoved()
    }
    signal linesMoved()                  // the tiles have to slide past where the lines are now
    Connections { target: launcher; function onFilteredChanged() { Qt.callLater(root._take) } }
    Component.onCompleted: root._take()
    readonly property int  apps: root.rows.filter(r => r.kind === "app").length
    readonly property int  rest: root.rows.length - root.apps
    readonly property bool appsFirst: root.rows.length === 0 || root.rows[0].kind === "app"
    readonly property int  firstApp: root.appsFirst ? 0 : root.rest
    readonly property int  firstLine: root.appsFirst ? root.apps : 0
    property bool roams: false           // the arrows went into the results
    property bool typed: false           // the results are changing: new ones fade in
    readonly property bool marks: root.roams || launcher.query !== ""
    Timer { id: settle; interval: 450; onTriggered: root.typed = false }

    function see(i) {
        if (i < 0 || i >= root.rows.length) return
        if (root.rows[i].kind === "app") { view.positionViewAtIndex(i - root.firstApp, GridView.Contain); return }
        const lines = root.appsFirst ? view.footerItem : view.headerItem
        const it = lines ? lines.line(i - root.firstLine) : null
        if (!it) return
        const y = it.mapToItem(view.contentItem, 0, 0).y
        if (y < view.contentY) view.contentY = y
        else if (y + it.height > view.contentY + view.height) view.contentY = y + it.height - view.height
    }
    function go(dx, dy) {
        const n = root.rows.length, cols = view.columns
        if (n === 0) return
        let i = launcher.selIndex
        const isApp = i >= root.firstApp && i < root.firstApp + root.apps
        if (!root.marks) i = 0
        else if (dx) i += dx
        else if (isApp) {
            const at = i - root.firstApp, last = Math.floor((root.apps - 1) / cols)
            if (dy > 0) i = Math.floor(at / cols) < last ? Math.min(root.firstApp + root.apps - 1, i + cols) : root.appsFirst && root.rest > 0 ? root.firstLine : i
            else i = at >= cols ? i - cols : !root.appsFirst ? root.firstApp - 1 : i
        } else if (dy > 0) i = i + 1
        else i = root.appsFirst && i === root.firstLine && root.apps > 0 ? root.firstApp + Math.floor((root.apps - 1) / cols) * cols : i - 1
        root.roams = true
        launcher.selIndex = Math.max(0, Math.min(n - 1, i))
        root.see(launcher.selIndex)
    }

    BarPart {
        id: top
        width: root.width; height: root.theme.px(44)
        Rectangle { anchors.fill: parent; radius: root.theme.px(12); color: Theme.surfaceRaised }
        BarIcon { x: root.theme.px(14); anchors.verticalCenter: parent.verticalCenter; name: "search"; size: root.theme.px(18); color: Theme.textSecondary }
        Item {
            id: find
            property alias input: input
            property alias text: input.text
            anchors { fill: parent; leftMargin: root.theme.px(42); rightMargin: root.theme.px(14) }
            BarText { anchors.fill: parent; k: root.theme.scale; text: "Search apps, files and settings"; font.pixelSize: root.theme.fs(15); font.weight: Font.Normal; color: Theme.textTertiary; elide: Text.ElideRight; visible: input.text === "" && input.preeditText === "" }
            TextInput {
                id: input
                objectName: "appSearch"
                anchors.fill: parent
                verticalAlignment: TextInput.AlignVCenter
                activeFocusOnTab: true; clip: true; selectByMouse: true
                color: Theme.textPrimary
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(15)
                selectionColor: Qt.alpha(Theme.active, 0.35)
                Accessible.role: Accessible.EditableText
                Accessible.name: "Search apps, files and settings"
                Accessible.description: root.marks && launcher.selectedRow ? launcher.selectedRow.name : ""
                onTextChanged: {
                    launcher.query = text
                    launcher.selIndex = launcher.filtered.length > 0 ? 0 : -1
                    view.contentY = view.originY
                }
                function into(row) { input.text = row.payload; input.cursorPosition = input.text.length }
                Keys.onPressed: function (event) {
                    const ctrl = (event.modifiers & Qt.ControlModifier) !== 0, row = launcher.selectedRow, folder = launcher._isFolder(row)
                    InputModality.key(event)
                    event.accepted = true
                    switch (event.key) {
                    case Qt.Key_Down: root.go(0, 1); break
                    case Qt.Key_Up: root.go(0, -1); break
                    case Qt.Key_Right:
                        if (event.modifiers || input.cursorPosition < input.text.length) event.accepted = false
                        else root.go(1, 0)
                        break
                    case Qt.Key_Left:
                        if (event.modifiers || !root.roams || launcher.selIndex <= 0) event.accepted = false
                        else root.go(-1, 0)
                        break
                    case Qt.Key_Tab:
                        if (folder) input.into(row)
                        else event.accepted = false
                        break
                    case Qt.Key_Return:
                    case Qt.Key_Enter:
                        if (!ctrl && folder) input.into(row)
                        else launcher.press(ctrl ? "commit" : "enter", ctrl)
                        break
                    case Qt.Key_Escape:
                        if (launcher.previewInfo !== null) launcher.closePreview()
                        else if (input.text !== "") input.text = ""
                        else event.accepted = false
                        break
                    default: event.accepted = false
                    }
                }
            }
        }
    }

    GridView {
        id: view
        objectName: "appGrid"
        width: root.width
        readonly property real most: Math.min(root.theme.px(420), root.room - top.height - root.gap - hint.height - root.gap - (ask.visible ? ask.height + root.gap : 0))
        // Worked out from the count: contentHeight follows the tiles that have
        // been built, which follow the height (a binding loop).
        height: Math.min(Math.ceil(count / columns) * cellHeight, Math.max(root.theme.px(96), view.most))
        visible: root.rows.length > 0
        readonly property int columns: Math.max(2, Math.floor(width / root.theme.px(140)))
        cellWidth: Math.floor(width / columns); cellHeight: root.theme.px(102)
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height + 1
        clip: interactive
        cacheBuffer: Math.round(root.theme.px(210))
        // By id, so an app that stays keeps its tile.
        model: ScriptModel { values: root.rows.filter(r => r.kind === "app").map(r => Search.rowId(r)) }
        displaced: Transition { NumberAnimation { properties: "x,y"; duration: Motion.page; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel } }
        move: Transition { NumberAnimation { properties: "x,y"; duration: Motion.page; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardDecel } }

        delegate: Item {
            id: cell
            required property string modelData
            required property int index
            readonly property int at: root.firstApp + cell.index
            property var row: ({ name: "", icon: "", payload: "" })
            readonly property var _now: root.rows[cell.at]
            on_NowChanged: if (cell._now && Search.rowId(cell._now) === cell.modelData) cell.row = cell._now
            readonly property bool chosen: root.marks && launcher.selIndex === cell.at
            readonly property bool pinned: (cell.row.payload ?? "") !== "" && LauncherState.isPinned(cell.row.payload)
            width: view.cellWidth; height: view.cellHeight
            BarPart {
                id: tile
                anchors.fill: parent; anchors.margins: root.theme.px(3)
                Item {
                    id: inside
                    anchors.fill: parent
                    NumberAnimation { id: fresh; target: inside; property: "opacity"; from: 0; to: 1; duration: Motion.fadeIn }
                    Component.onCompleted: { cell._nowChanged(); if (root.typed) fresh.start() }
                    scale: press.pressed && !Motion.reduced ? 0.955 : 1
                    Behavior on scale { MotionMove { role: "pressOut"; curve: Motion.fastSpatial } }
                    Rectangle {
                        anchors.fill: parent; radius: root.theme.px(14)
                        color: Theme.surfaceOverlay
                        opacity: cell.chosen || over.hovered ? 1 : 0
                        Behavior on opacity { MotionFade { role: "hover" } }
                    }
                    Item {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: root.theme.px(12) }
                        width: root.theme.px(48); height: width
                        transform: Translate {
                            y: over.hovered && !Motion.reduced ? -root.theme.px(3) : 0
                            Behavior on y { MotionMove { role: "state"; curve: Motion.defaultSpatial } }
                        }
                        Image {
                            id: picture
                            anchors.fill: parent
                            source: IconService.source(cell.row.icon || "")
                            sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                        Rectangle {
                            anchors.fill: parent; radius: root.theme.px(13)
                            visible: (cell.row.icon ?? "") === "" || picture.status === Image.Error
                            color: Theme.surfaceHigh
                            BarText { anchors.centerIn: parent; k: root.theme.scale; text: String(cell.row.name).charAt(0).toUpperCase(); font.pixelSize: root.theme.fs(20); font.weight: Font.DemiBold; color: Theme.textPrimary }
                        }
                    }
                    BarText {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(6); bottomMargin: root.theme.px(11) }
                        horizontalAlignment: Text.AlignHCenter
                        k: root.theme.scale; text: cell.row.name; textFormat: Text.PlainText
                        color: Theme.textPrimary; elide: Text.ElideRight
                    }
                    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        id: press
                        objectName: "app:" + cell.row.name
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        Accessible.role: Accessible.Button
                        Accessible.name: cell.row.name + (cell.pinned ? ", pinned" : "")
                        Accessible.onPressAction: { launcher.selIndex = cell.at; launcher.press("enter", false) }
                        onEntered: launcher._pointerAt(press, press.mouseX, press.mouseY, cell.at)
                        onPositionChanged: e => launcher._pointerAt(press, e.x, e.y, cell.at)
                        onClicked: e => {
                            if (e.button === Qt.RightButton) { if ((cell.row.payload ?? "") !== "") LauncherState.togglePin(cell.row.payload); return }
                            launcher.selIndex = cell.at
                            launcher.press("enter", false)
                        }
                    }
                    BarGlyphButton {
                        anchors { right: parent.right; top: parent.top; margins: root.theme.px(4) }
                        implicitWidth: root.theme.px(24)
                        iconSize: root.theme.px(14)
                        icon: "pin"
                        visible: (cell.row.payload ?? "") !== "" && (cell.pinned || over.hovered || cell.chosen)
                        activeFocusOnTab: false; focusOnPress: false
                        color: cell.pinned ? Theme.active : Theme.textTertiary
                        label: (cell.pinned ? "Unpin " : "Pin ") + cell.row.name
                        onActivated: LauncherState.togglePin(cell.row.payload)
                    }
                }
            }
        }

        component Lines: Column {
            id: lines
            property bool here: false
            function line(i) { return all.itemAt(i) }
            NumberAnimation { id: late; target: lines; property: "opacity"; from: 0; to: 1; duration: Motion.page; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.standardAccel }
            Connections { target: root; function onLinesMoved() { if (lines.here && !Motion.reduced) late.restart() } }
            width: view.width
            topPadding: here && root.appsFirst && root.apps > 0 ? root.theme.px(6) : 0
            bottomPadding: here && !root.appsFirst && root.apps > 0 ? root.theme.px(6) : 0
            spacing: root.theme.px(2)
            Repeater {
                id: all
                // A count, not the rows: those are new at every letter.
                model: lines.here ? root.rest : 0
                Item {
                    id: one
                    required property int index
                    readonly property int at: root.firstLine + one.index
                    readonly property var row: root.rows[one.at] ?? ({ name: "", kind: "", klass: "safe" })
                    readonly property bool words: ["answer", "calculation", "hint"].includes(one.row.kind)
                    readonly property bool bad: one.row.klass === "destructive"
                    readonly property bool changes: one.row.klass === "changes"
                    readonly property bool chosen: root.marks && launcher.selIndex === one.at
                    width: lines.width; height: Math.max(root.theme.px(48), text.implicitHeight + root.theme.px(14))
                    Rectangle {
                        anchors.fill: parent; radius: root.theme.px(13)
                        color: one.bad ? Qt.alpha(Theme.danger, 0.16) : Theme.surfaceOverlay
                        opacity: one.chosen || hover.hovered ? 1 : 0
                        Behavior on opacity { MotionFade { role: "hover" } }
                    }
                    Rectangle {
                        id: chip
                        x: root.theme.px(9); anchors.verticalCenter: parent.verticalCenter
                        width: root.theme.px(32); height: width; radius: root.theme.px(10)
                        readonly property bool pictured: (one.row.icon ?? "") !== "" && image.status === Image.Ready
                        color: pictured ? "transparent" : Theme.surfaceHigh
                        Image {
                            id: image
                            anchors.fill: parent
                            source: (one.row.icon ?? "") !== "" ? IconService.source(one.row.icon) : ""
                            sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                            fillMode: Image.PreserveAspectFit; asynchronous: true
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: !chip.pictured
                            text: (one.row.glyph ?? "") !== "" ? one.row.glyph : String(one.row.name).charAt(0).toUpperCase()
                            font.pixelSize: root.theme.fs(16)
                            color: one.bad ? Theme.danger : one.changes ? Theme.warning : Theme.textSecondary
                        }
                    }
                    Column {
                        id: text
                        anchors { left: chip.right; leftMargin: root.theme.px(11); right: note.visible ? note.left : parent.right; rightMargin: root.theme.px(9); verticalCenter: parent.verticalCenter }
                        BarText {
                            width: parent.width; k: root.theme.scale; text: one.row.name; textFormat: Text.PlainText
                            font.weight: Font.DemiBold; color: Theme.textPrimary
                            wrapMode: one.words ? Text.Wrap : Text.NoWrap; elide: one.words ? Text.ElideNone : Text.ElideRight
                            maximumLineCount: one.words ? 8 : 1
                        }
                        BarText { width: parent.width; k: root.theme.scale; visible: text !== ""; text: one.row.detail ?? ""; textFormat: Text.PlainText; font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary; elide: Text.ElideRight }
                    }
                    BarText {
                        id: note
                        visible: one.bad || one.changes
                        anchors { right: parent.right; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter }
                        k: root.theme.scale; text: one.bad ? "Cannot be undone" : "Changes the system"
                        font.pixelSize: root.theme.fs(12); color: one.bad ? Theme.danger : Theme.warning
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    MouseArea {
                        id: hit
                        objectName: "result:" + one.row.name
                        anchors.fill: parent; hoverEnabled: true
                        Accessible.role: Accessible.Button
                        Accessible.name: one.row.name + ((one.row.detail ?? "") !== "" ? ", " + one.row.detail : "") + (note.visible ? ", " + note.text : "")
                        Accessible.onPressAction: { launcher.selIndex = one.at; launcher.press("enter", false) }
                        onEntered: launcher._pointerAt(hit, hit.mouseX, hit.mouseY, one.at)
                        onPositionChanged: e => launcher._pointerAt(hit, e.x, e.y, one.at)
                        onClicked: { launcher.selIndex = one.at; launcher.press("enter", false) }
                    }
                }
            }
        }
        header: Lines { here: !root.appsFirst }
        footer: Lines { here: root.appsFirst }
    }
    PanelNote {
        visible: root.rows.length === 0
        width: root.width; big: true
        text: launcher.query !== "" ? "Nothing found" : "No apps found"
    }

    // What a command would do, before it does it.
    BarCard {
        id: ask
        objectName: "searchPreview"
        readonly property var info: launcher.previewInfo
        readonly property bool bad: ask.info !== null && ask.info.klass === "destructive"
        visible: ask.info !== null
        width: root.width
        gap: root.theme.px(6)
        component Say: BarText { width: parent.width; k: root.theme.scale; font.weight: Font.Normal; color: Theme.textSecondary; wrapMode: Text.WordWrap; textFormat: Text.PlainText }
        Say { text: ask.info ? ask.info.title : ""; font.weight: Font.DemiBold; font.pixelSize: root.theme.fs(15); color: ask.bad ? Theme.danger : Theme.textPrimary }
        Say { text: ask.info ? ask.info.what : ""; color: Theme.textPrimary }
        Say { text: ask.info ? "Runs as: " + ask.info.permission : "" }
        Say { text: !ask.info ? "" : ask.info.undoes === "" ? "This cannot be undone." : "To undo: " + ask.info.undoes; color: ask.info && ask.info.undoes === "" ? Theme.danger : Theme.textSecondary }
        Rectangle {
            visible: ask.info !== null && ask.info.commandLine !== ""
            width: parent.width; height: command.implicitHeight + root.theme.px(14); radius: root.theme.px(9)
            color: Theme.surfaceHigh
            Say { id: command; x: root.theme.px(9); y: root.theme.px(7); width: parent.width - 2 * x; text: ask.info ? ask.info.commandLine : ""; font.family: "monospace"; font.pixelSize: root.theme.fs(12); color: Theme.textPrimary; wrapMode: Text.WrapAnywhere }
        }
        Say {
            visible: ask.info !== null && ask.info.resolves === true
            text: SearchService.resolveBusy ? "Checking which source Rime would use…" : SearchService.resolveText === "" ? "Rime found nothing by that name." : SearchService.resolveText
            font.family: "monospace"; font.pixelSize: root.theme.fs(12); wrapMode: Text.WrapAnywhere; maximumLineCount: 8; elide: Text.ElideRight
        }
        Row {
            spacing: root.theme.px(8); topPadding: root.theme.px(4)
            PanelButton { objectName: "searchRun"; text: "Run"; label: "Run, Control Enter"; tone: ask.bad ? "bad" : "go"; onActivated: launcher.press("button", false) }
            PanelButton { text: "Cancel"; label: "Cancel, Escape"; onActivated: { launcher.closePreview(); find.input.forceActiveFocus() } }
        }
    }
    BarPart {
        id: hint
        width: root.width; height: root.theme.px(18)
        BarText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, parent.width)
            k: root.theme.scale; text: "install …   ssh …   ~/ for files   > for commands   ? to ask"
            font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textTertiary; elide: Text.ElideRight
        }
    }
}
