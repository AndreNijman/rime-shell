import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "../../"
import "../../apps/kit"
import "../../components"
import "../../services"
import "pages.js" as Pages
import "system.js" as Sys

// The first page, the page that is open over it, and the one that is open over
// that. Search is under the thumb on the first; a swipe in from the side is the
// way back on the others.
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
            if (it.label === label || it.placeholder === label || (it.name === label && it.tapped)) return it
            for (let i = it.children.length - 1; i >= 0; i--) {
                const got = seek(it.children[i])
                if (got) return got
            }
            return null
        }
        const it = seek(root)
        if (!it) return null
        const v = second.at > 0 ? second.view : first.at > 0 ? first.view : list.view
        let inside = false
        for (let p = it.parent; p; p = p.parent) if (p === v.contentItem) inside = true
        if (inside && HardwareState.test === "") {
            const y = it.mapToItem(v, 0, 0).y
            if (y + it.height > v.height || y < list.strip)
                v.contentY = Math.max(0, Math.min(v.contentHeight - v.height, it.mapToItem(v.contentItem, 0, 0).y - v.height / 3))
        }
        return it.mapToItem(root, it.width / 2, it.height / 2)
    }

    // No field any more: the keyboard goes. Twice, because Qt judges a focus
    // change by what had the focus before it: after one, the compositor still
    // hears of a text field, and the keyboard stays up over nothing.
    Item { id: rest; focus: true; Item { id: rested } }
    function settle() { rest.forceActiveFocus(); rested.forceActiveFocus() }

    function turn(still) {
        // Before the old page goes: a field that dies with the focus leaves the
        // keyboard up. The scope itself would hand the focus back to the field.
        root.settle()
        const to = Pages.chain(PhoneSettings.page)
        first.go(to[0] ?? "", still); second.go(to[1] ?? "", still)
    }
    Connections { target: PhoneSettings; function onPageChanged() { root.turn(false) } }
    Component.onCompleted: { PhoneSettings.view = root; root.turn(true) }

    // ── The first page ──────────────────────────────────────────────────────
    AppPage {
        id: list
        width: parent.width; height: parent.height
        readonly property bool searching: search.text !== ""
        title: "Settings"; backable: false
        fixed: list.searching; bare: list.searching
        visible: first.at < 1
        x: -root.width * 0.2 * first.at
        enabled: PhoneSettings.page === ""

        ThisPhone { width: parent.width; onTapped: PhoneSettings.page = "update" }
        Repeater {
            model: Pages.PAGES.filter(p => !p.under)
            SetRow {
                required property var modelData
                required property int index
                lined: index > 0
                whole: index > 0 && Pages.PAGES[index - 1].group !== modelData.group
                sign: modelData.sign; label: modelData.title; arrow: true
                end: root.says(modelData.id)
                onTapped: PhoneSettings.page = modelData.id
            }
        }

        middle: [
            Column {
                visible: list.searching
                // The best is just above the field, where the thumb is.
                x: list.side; width: parent.width - 2 * x; anchors.bottom: parent.bottom
                readonly property var hits: Pages.find(search.text).slice(0, Math.max(1, Math.floor((parent.height - root.theme.px(12)) / root.theme.px(58))))
                id: found
                Repeater {
                    model: found.hits.slice().reverse()
                    SetRow {
                        required property var modelData
                        required property int index
                        lined: index > 0
                        sign: modelData.sign; label: modelData.title; end: modelData.where; arrow: true
                        onTapped: { const to = modelData.page; search.text = ""; PhoneSettings.page = to }
                    }
                }
                SetNote { visible: found.hits.length === 0; text: "Nothing called that" }
            }
        ]
        bar: [
            SetField {
                id: search
                width: parent.width
                glyph: "search"; placeholder: "Search settings"
                onAccepted: if (found.hits.length > 0) { const to = found.hits[0].page; text = ""; PhoneSettings.page = to }
            }
        ]
    }
    // What is true of a page now, where that is what it is opened to see.
    function says(id) {
        switch (id) {
        case "network": return Radios.wifi === null ? "" : !Radios.wifiOn ? "Off" : Radios.network ? Radios.network.name : ""
        case "devices": return Radios.bluetooth === null ? "" : !Radios.bluetoothOn ? "Off" : Radios.headset ? Radios.headset.name : ""
        case "display": return WallpaperService.mode === "dark" ? "Dark" : "Light"
        case "battery": return PhoneBattery.present ? PhoneBattery.percent + "%" : ""
        case "storage": { const d = Sys.mainDisk(DiskService.disks); if (!d) return ""; const s = Sys.space(d); return s.value + " " + s.of }
        }
        return ""
    }
    // Read once, as the page is first seen.
    ServiceRef { service: DiskService; active: list.visible && DiskService.disks.length === 0 }

    // ── The pages over it ───────────────────────────────────────────────────
    component Over: SetPage {
        id: over
        property real at: 0
        width: root.width; height: root.height
        x: root.width * (1 - over.at)
        visible: over.showing !== ""
        onBack: PhoneSettings.back()
        function go(id, still) {
            if (id !== "") over.showing = id
            move.stop()
            if (still) { over.at = id !== "" ? 1 : 0; if (id === "") over.showing = ""; return }
            if (over.at === (id !== "" ? 1 : 0)) return
            move.to = id !== "" ? 1 : 0
            move.restart()
        }
        NumberAnimation {
            id: move
            target: over; property: "at"; duration: Motion.page
            easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecel
            onFinished: if (over.at === 0) over.showing = ""
        }
    }
    Over {
        id: first
        x: root.width * (1 - first.at) - root.width * 0.2 * second.at
        visible: first.showing !== "" && second.at < 1
        enabled: PhoneSettings.page === first.showing
    }
    Over { id: second; enabled: PhoneSettings.page === second.showing }

    // A test that needs the whole window (HardwarePage).
    Loader {
        anchors.fill: parent
        active: PhoneSettings.page === "hardware" && HardwareState.test !== ""
        sourceComponent: HardwareTest {}
    }
}
