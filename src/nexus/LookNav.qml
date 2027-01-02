import QtQuick
import "../"
import "../components/controls"
import "../components/config"
import "../services/settings-index.js" as Index

// The new look's sidebar (SettingsLook): every page under its group, a search
// over all rows, and one marker that travels to the page chosen. The classic
// look has NavPane.
//
// Keys: one Tab stop for the search and one for the list. Up, Down, Home and
// End change the page; Right or Return goes to its first control. In the search
// Up and Down move through what was found, Return opens it and Escape clears.
Rectangle {
    id: root

    property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    required property string currentPage
    // The window is only now opening: the marker is at its page at once.
    property bool still: false

    signal pageSelected(string id)
    signal enterPage()

    color: SettingsLook.card
    topLeftRadius: PageRegistry.appMode ? 0 : theme.px(20)
    bottomLeftRadius: topLeftRadius

    property string query: ""
    property int    hit: 0
    readonly property bool searching: root.query.trim() !== ""
    readonly property var  found: root.searching ? Index.find(root.query, PageRegistry.pages) : []

    function focusSearch() { InputModality.keyboard = true; input.forceActiveFocus(); input.selectAll() }
    function takeFocus()   { list.forceActiveFocus() }
    // Escape takes one thing back at a time; false when there is nothing left.
    function goBack() {
        if (root.query === "") return false
        root.query = ""
        input.forceActiveFocus()
        return true
    }
    function choose(i) {
        const f = root.found[i]
        if (!f) return
        root.query = ""
        root.pageSelected(f.page)
        list.forceActiveFocus()
        if (f.jump !== "") NexusState.jumpTo(f.page, f.jump)
    }
    function step(by) {
        root.hit = Math.max(0, Math.min(root.found.length - 1, root.hit + by))
        hits.positionViewAtIndex(root.hit, ListView.Contain)
    }

    // ── Search ──────────────────────────────────────────────────────────────
    Rectangle {
        id: field
        anchors { left: parent.left; right: parent.right; top: parent.top
                  leftMargin: root.theme.px(14); rightMargin: root.theme.px(14); topMargin: root.theme.px(16) }
        height: root.theme.px(36)
        radius: root.theme.px(10)
        color: fieldHover.hovered ? Theme.surfaceSelected : SettingsLook.chip
        border.width: input.activeFocus ? 2 : 0
        border.color: SettingsLook.accent
        Behavior on color { MotionColor {} }
        HoverHandler { id: fieldHover; cursorShape: Qt.IBeamCursor }
        TapHandler { onTapped: input.forceActiveFocus() }

        LookIcon {
            id: glass
            name: "search"
            size: root.theme.px(16)
            color: SettingsLook.dim
            anchors { left: parent.left; leftMargin: root.theme.px(11); verticalCenter: parent.verticalCenter }
        }
        TextInput {
            id: input
            objectName: "navSearch"
            anchors { left: glass.right; leftMargin: root.theme.px(9); right: clear.left; verticalCenter: parent.verticalCenter }
            font.family: Theme.fontUi
            font.pixelSize: root.theme.fs(13.5)
            color: Theme.textPrimary
            selectionColor: Theme.accentContainer
            selectedTextColor: Theme.textOnAccentContainer
            selectByMouse: true
            clip: true
            activeFocusOnTab: true
            text: root.query
            Accessible.role: Accessible.EditableText
            Accessible.name: "Search settings"
            Accessible.description: root.searching && root.found.length > 0
                ? root.found[root.hit].title + ", " + root.found[root.hit].where : ""
            onTextEdited: { root.query = text; root.hit = 0; hits.positionViewAtBeginning() }
            Keys.onPressed: function (event) {
                InputModality.key(event)
                if (root.searching && event.key === Qt.Key_Down)    root.step(1)
                else if (root.searching && event.key === Qt.Key_Up) root.step(-1)
                else if (event.key === Qt.Key_Down)                 root.takeFocus()
                else if (root.searching && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) root.choose(root.hit)
                else if (event.key === Qt.Key_Escape && root.query !== "") root.query = ""
                else return
                event.accepted = true
            }
            Text {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text === ""
                text: "Search settings"
                font: input.font
                color: SettingsLook.dim
            }
        }
        CfgButton {
            id: clear
            anchors { right: parent.right; rightMargin: root.theme.px(2); verticalCenter: parent.verticalCenter }
            visible: root.query !== ""
            ghost: true
            art: "x"
            hint: "Clear the search"
            onClicked: { root.query = ""; input.forceActiveFocus() }
        }
    }

    Item {
        id: lists
        anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; topMargin: root.theme.px(10) }
        clip: true

        // ── The pages ───────────────────────────────────────────────────────
        Flickable {
            id: list
            anchors.fill: parent
            contentWidth: width
            contentHeight: col.height + root.theme.px(20)
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            enabled: !root.searching
            visible: opacity > 0
            opacity: root.searching ? 0 : 1
            Behavior on opacity { MotionFade {} }
            transform: Translate {
                y: root.searching ? -Motion.travel(8) : 0
                Behavior on y { MotionMove { role: "page" } }
            }

            activeFocusOnTab: true
            readonly property bool focusVisible: activeFocus
            Accessible.role: Accessible.PageTabList
            Accessible.name: "Settings pages"
            Keys.onPressed: function (event) {
                InputModality.key(event)
                if (root.stepKey(event.key)) event.accepted = true
            }

            NumberAnimation {
                id: slide
                target: list; property: "contentY"
                duration: SettingsLook.pageMove
                easing.type: Easing.BezierSpline; easing.bezierCurve: SettingsLook.glide
            }
            // Keeps the chosen page in view, whoever chose it.
            function reveal() {
                if (!root || typeof root._row !== "function") return   // asked for later, and the look was switched since
                const row = root._row(root.currentPage)
                if (!row || list.height <= 0) return
                const top = row.y
                if (top >= list.contentY + root.theme.px(30) && top + row.height <= list.contentY + list.height - root.theme.px(50)) return
                const to = Math.max(0, Math.min(Math.max(0, list.contentHeight - list.height), top - list.height / 2))
                slide.stop()
                if (root.still || slide.duration <= 0) list.contentY = to
                else { slide.to = to; slide.start() }
            }
            onHeightChanged: Qt.callLater(list.reveal)

            Rectangle {
                id: marker
                readonly property Item row: { rep.count; return root._row(root.currentPage) }
                visible: marker.row !== null
                x: root.theme.px(14)
                width: list.width - 2 * x
                y: marker.row ? marker.row.y + marker.row.rowY : 0
                Behavior on y {
                    enabled: !root.still && marker.placed
                    NumberAnimation {
                        duration: SettingsLook.markerMove
                        easing.type: Easing.BezierSpline; easing.bezierCurve: SettingsLook.glide
                    }
                }
                property bool placed: false
                Timer { interval: 60; running: marker.row !== null; onTriggered: marker.placed = true }
                height: root.theme.px(33)
                radius: root.theme.px(9)
                color: SettingsLook.marker
            }

            Column {
                id: col
                width: parent.width
                Repeater {
                    id: rep
                    model: PageRegistry.pages
                    delegate: Item {
                        id: slot
                        required property var modelData
                        required property int index
                        readonly property bool leads: slot.index === 0 || PageRegistry.pages[slot.index - 1].group !== slot.modelData.group
                        readonly property bool active: slot.modelData.id === root.currentPage
                        readonly property real rowY: slot.leads ? root.theme.px(35) : 0
                        width: parent ? parent.width : 0
                        height: slot.rowY + root.theme.px(33)

                        Text {
                            visible: slot.leads
                            x: root.theme.px(24)
                            height: root.theme.px(16)
                            y: slot.rowY - height - root.theme.px(5)
                            text: slot.modelData.group
                            verticalAlignment: Text.AlignVCenter
                            font.family: Theme.fontUi
                            font.pixelSize: root.theme.fs(12)
                            font.weight: Font.DemiBold
                            color: SettingsLook.low
                        }
                        Rectangle {
                            id: row
                            readonly property bool focusVisible: list.activeFocus && slot.active
                            x: root.theme.px(14); y: slot.rowY
                            width: slot.width - 2 * x
                            height: root.theme.px(33)
                            radius: root.theme.px(9)
                            color: hov.hovered && !slot.active ? Qt.alpha(Theme.textPrimary, 0.05) : "transparent"
                            Behavior on color { MotionColor {} }

                            readonly property string badge: Badges.of(slot.modelData.id)
                            Accessible.role: Accessible.PageTab
                            Accessible.name: words.text + (row.badge !== "" ? ", " + Badges.words(slot.modelData.id) : "")
                            Accessible.selectable: true
                            Accessible.selected: slot.active
                            Accessible.onPressAction: if (!LockState.sealed) root.pageSelected(slot.modelData.id)

                            LookIcon {
                                id: pic
                                anchors { left: parent.left; leftMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                                name: slot.modelData.art || "info"
                                size: root.theme.px(18)
                                color: slot.active ? SettingsLook.accent : words.color
                            }
                            Text {
                                id: words
                                anchors { left: pic.right; leftMargin: root.theme.px(11); right: dot.left; rightMargin: root.theme.px(6); verticalCenter: parent.verticalCenter }
                                text: slot.modelData.nav || slot.modelData.title
                                font.family: Theme.fontUi
                                font.pixelSize: root.theme.fs(13)
                                font.weight: slot.active ? Font.DemiBold : Font.Medium
                                color: slot.active || hov.hovered ? Theme.textPrimary : SettingsLook.dim
                                elide: Text.ElideRight
                                Behavior on color { MotionColor {} }
                            }
                            Rectangle {
                                id: dot
                                anchors { right: parent.right; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                                width: root.theme.px(7); height: width; radius: width / 2
                                color: row.badge === "warn" ? Theme.warning : SettingsLook.accent
                                scale: row.badge !== "" ? 1 : 0
                                Behavior on scale { MotionMove { role: "page" } }
                            }
                            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
                            MouseArea {
                                anchors.fill: parent
                                onPressed: { InputModality.pointer(); list.forceActiveFocus() }
                                onClicked: root.pageSelected(slot.modelData.id)
                            }
                            RimeFocusRing { target: row; anchors.margins: 0; radius: row.radius }
                        }
                    }
                }
            }
        }
        // The last rows fade out rather than being cut.
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            visible: list.visible && list.contentY < list.contentHeight - list.height - 1
            height: root.theme.px(34)
            bottomLeftRadius: root.bottomLeftRadius
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(SettingsLook.card, 0) }
                GradientStop { position: 1; color: SettingsLook.card }
            }
        }

        // ── What was found ──────────────────────────────────────────────────
        ListView {
            id: hits
            anchors.fill: parent
            anchors.leftMargin: root.theme.px(14)
            anchors.rightMargin: root.theme.px(14)
            bottomMargin: root.theme.px(16)
            boundsBehavior: Flickable.StopAtBounds
            enabled: root.searching
            visible: opacity > 0
            opacity: root.searching ? 1 : 0
            Behavior on opacity { MotionFade {} }
            transform: Translate {
                y: root.searching ? 0 : Motion.travel(8)
                Behavior on y { MotionMove { role: "page" } }
            }
            Accessible.role: Accessible.List
            Accessible.name: "Search results"
            // What is on its way out keeps its rows until it has gone.
            property var shown: []
            Connections {
                target: root
                function onFoundChanged() { if (root.searching) hits.shown = root.found }
            }
            model: hits.shown
            delegate: Rectangle {
                id: hitRow
                required property var modelData
                required property int index
                readonly property bool on: hitRow.index === root.hit
                width: ListView.view.width
                height: Math.max(root.theme.px(46), lines.implicitHeight + root.theme.px(12))
                radius: root.theme.px(9)
                color: hitRow.on || hitHover.hovered ? SettingsLook.marker : "transparent"
                Accessible.role: Accessible.ListItem
                Accessible.name: hitRow.modelData.title + ", " + hitRow.modelData.where
                Accessible.selected: hitRow.on
                Accessible.onPressAction: if (!LockState.sealed) root.choose(hitRow.index)
                LookIcon {
                    id: hitPic
                    anchors { left: parent.left; leftMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                    name: hitRow.modelData.art
                    size: root.theme.px(18)
                    color: SettingsLook.dim
                }
                Column {
                    id: lines
                    anchors { left: hitPic.right; leftMargin: root.theme.px(11); right: parent.right; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                    Text {
                        width: parent.width
                        text: hitRow.modelData.title
                        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13); font.weight: Font.DemiBold
                        color: Theme.textPrimary
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        width: parent.width
                        text: hitRow.modelData.where
                        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(12)
                        color: SettingsLook.dim
                        wrapMode: Text.WordWrap
                    }
                }
                HoverHandler { id: hitHover; cursorShape: Qt.PointingHandCursor }
                MouseArea { anchors.fill: parent; onPressed: InputModality.pointer(); onClicked: root.choose(hitRow.index) }
            }
            Text {
                visible: hits.count === 0
                width: hits.width
                topPadding: root.theme.px(28)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "Nothing found for “" + root.query.trim() + "”"
                textFormat: Text.PlainText
                font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13)
                color: SettingsLook.dim
            }
        }
    }

    function _row(id) {
        const pages = PageRegistry.pages
        for (let i = 0; i < pages.length; i++)
            if (pages[i].id === id) return rep.itemAt(i)
        return null
    }
    // One key's move, true when it is one of the list's.
    function stepKey(key) {
        const pages = PageRegistry.pages
        let i = pages.findIndex(p => p.id === root.currentPage)
        if      (key === Qt.Key_Down) i++
        else if (key === Qt.Key_Up)   i--
        else if (key === Qt.Key_Home) i = 0
        else if (key === Qt.Key_End)  i = pages.length - 1
        else if (key === Qt.Key_Right || key === Qt.Key_Return || key === Qt.Key_Enter) { root.enterPage(); return true }
        else return false
        i = Math.max(0, Math.min(pages.length - 1, i))
        if (pages[i].id !== root.currentPage) root.pageSelected(pages[i].id)
        return true
    }
    onCurrentPageChanged: Qt.callLater(list.reveal)
    Component.onCompleted: Qt.callLater(list.reveal)
}
