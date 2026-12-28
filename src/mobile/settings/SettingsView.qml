import QtQuick
import "../"
import "../../"
import "pages.js" as Pages

// The list of pages, the page that is open over it, and the bar under a thumb:
// search on the list, the way back on a page.
FocusScope {
    id: root
    readonly property ThemeSet theme: Phone.theme
    focus: true

    // What the shell sends an app for a swipe in from the side, and a keyboard.
    Keys.onPressed: event => {
        const isBack = event.key === Qt.Key_Escape || event.key === Qt.Key_Back
                       || (event.key === Qt.Key_Left && (event.modifiers & Qt.AltModifier))
        if (!isBack) return
        if (search.text !== "") search.text = ""
        else PhoneSettings.back()
        event.accepted = true
    }

    function where(label) {
        const seek = it => {
            if (!it.visible || it.opacity === 0) return null
            if (it.label === label || it.placeholder === label) return it
            for (let i = it.children.length - 1; i >= 0; i--) {
                const got = seek(it.children[i])
                if (got) return got
            }
            return null
        }
        const it = seek(root)
        if (!it) return null
        if (PhoneSettings.page !== "" && HardwareState.test === "" && it.mapToItem(bar, 0, it.height).y > 0)
            flick.contentY = Math.min(flick.contentHeight - flick.height, it.mapToItem(body, 0, 0).y - flick.height / 3)
        return it.mapToItem(root, it.width / 2, it.height / 2)
    }

    // No field any more: the keyboard goes. Twice, because Qt judges a focus
    // change by what had the focus before it: after one, the compositor still
    // hears of a text field, and the keyboard stays up over nothing.
    Item { id: rest; focus: true; Item { id: rested } }
    function settle() { rest.forceActiveFocus(); rested.forceActiveFocus() }

    // 0 the list, 1 the page.
    property real at: 0
    property string showing: ""
    function turn() {
        // Before the old page goes: a field that dies with the focus leaves the
        // keyboard up. The scope itself would hand the focus back to the field.
        root.settle()
        if (PhoneSettings.page !== "") root.showing = PhoneSettings.page
        move.to = PhoneSettings.page !== "" ? 1 : 0
        move.restart()
    }
    Connections { target: PhoneSettings; function onPageChanged() { root.turn() } }
    Component.onCompleted: { PhoneSettings.view = root; root.showing = PhoneSettings.page; root.at = PhoneSettings.page !== "" ? 1 : 0 }
    NumberAnimation {
        id: move
        target: root; property: "at"; duration: Motion.page
        easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
        onFinished: if (root.at === 0) root.showing = ""
    }

    // ── The list ────────────────────────────────────────────────────────────
    Item {
        anchors { fill: parent; bottomMargin: bar.height }
        visible: root.at < 1
        opacity: 1 - root.at
        x: -root.width * 0.2 * root.at
        enabled: PhoneSettings.page === ""
        clip: true

        Flickable {
            anchors.fill: parent
            visible: search.text === ""
            contentHeight: list.implicitHeight
            // A short list ends at the thumb.
            topMargin: Math.max(0, height - contentHeight)
            Column {
                id: list
                width: parent.width
                Text {
                    x: Phone.edge; topPadding: root.theme.px(28); bottomPadding: root.theme.px(16)
                    text: "Settings"; color: Theme.textPrimary
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(32); font.weight: Font.DemiBold
                }
                Repeater {
                    model: Pages.PAGES
                    SetRow {
                        required property var modelData
                        width: list.width
                        glyph: modelData.glyph; label: modelData.title; detail: modelData.sub; tile: true
                        onTapped: PhoneSettings.page = modelData.id
                    }
                }
                Item { width: 1; height: root.theme.px(8) }
            }
        }

        // Found: the best one lowest, next to the thumb.
        ListView {
            id: found
            anchors.fill: parent
            visible: search.text !== ""
            verticalLayoutDirection: ListView.BottomToTop
            readonly property var hits: Pages.find(search.text)
            model: found.hits
            delegate: SetRow {
                required property var modelData
                width: found.width
                glyph: modelData.glyph; label: modelData.title; detail: modelData.where; tile: true
                onTapped: { const to = modelData.page; search.text = ""; PhoneSettings.page = to }
            }
            Text {
                anchors { bottom: parent.bottom; bottomMargin: root.theme.px(24); horizontalCenter: parent.horizontalCenter }
                visible: found.hits.length === 0
                text: "Nothing called that"; color: Theme.textSecondary
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(15)
            }
        }
    }

    // ── The page ────────────────────────────────────────────────────────────
    Item {
        id: sheet
        width: parent.width
        anchors { top: parent.top; bottom: bar.top }
        x: root.width * (1 - root.at)
        visible: root.showing !== ""
        enabled: PhoneSettings.page !== ""
        clip: true
        Rectangle { anchors.fill: parent; color: Theme.background }

        Flickable {
            id: flick
            anchors.fill: parent
            contentHeight: body.implicitHeight
            Column {
                id: body
                width: parent.width
                Text {
                    id: heading
                    x: Phone.edge; width: parent.width - 2 * Phone.edge; wrapMode: Text.Wrap
                    topPadding: root.theme.px(28); bottomPadding: root.theme.px(12)
                    text: Pages.page(root.showing)?.title ?? ""; color: Theme.textPrimary
                    font.family: PhoneLook.font; font.pixelSize: root.theme.fs(28); font.weight: Font.DemiBold
                }
                // A short page ends at the thumb, under its title at the top. One
                // that fills in later (`grows`) starts at the top, or its rows
                // would jump from under a finger.
                Item { width: 1; height: page.item?.grows ? 0 : Math.max(0, flick.height - heading.height - page.height - root.theme.px(24)) }
                Loader {
                    id: page
                    width: parent.width
                    source: Pages.page(root.showing)?.file ?? ""
                    onLoaded: flick.contentY = 0
                }
                Item { width: 1; height: root.theme.px(24) }
            }
            // A field that takes the keyboard is brought above it.
            onHeightChanged: Qt.callLater(flick.follow)
            function follow() {
                const f = root.Window.activeFocusItem
                if (!f || !f.cursorRectangle || f === search) return
                const y = f.mapToItem(body, 0, f.height + root.theme.px(72)).y
                if (y > contentY + height) contentY = Math.max(0, Math.min(contentHeight - height, y - height))
            }
        }
    }

    // ── Under the thumb ─────────────────────────────────────────────────────
    Rectangle {
        id: bar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: root.theme.px(68)
        color: Theme.background

        SetField {
            id: search
            anchors { left: parent.left; right: parent.right; leftMargin: Phone.edge; rightMargin: Phone.edge; verticalCenter: parent.verticalCenter }
            visible: opacity > 0; opacity: 1 - root.at
            enabled: PhoneSettings.page === ""
            placeholder: "Search settings"; round: true
            onAccepted: if (found.hits.length > 0) { const to = found.hits[0].page; text = ""; PhoneSettings.page = to }
        }
        TouchButton {
            anchors { left: parent.left; leftMargin: Phone.edge; verticalCenter: parent.verticalCenter }
            visible: root.at > 0; opacity: root.at
            enabled: PhoneSettings.page !== ""
            glyph: "󰁍"; label: "All settings"; name: "Back to all settings"; fill: Theme.surfaceRaised
            onTapped: PhoneSettings.back()
        }
    }

    // A test that needs the whole window (HardwarePage).
    Loader {
        anchors.fill: parent
        active: PhoneSettings.page === "hardware" && HardwareState.test !== ""
        sourceComponent: HardwareTest {}
    }
}
