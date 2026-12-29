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
            const page = second.at > 0 ? second : first.at > 0 ? first : list
            if (y + it.height > page.seen || y < list.strip)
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
        x: root.aside(first.at)

        ThisPhone { width: parent.width; onTapped: PhoneSettings.page = "update" }
        Repeater {
            model: [0, 1, 2]
            SetGroup {
                id: group
                required property int modelData
                Repeater {
                    model: Pages.PAGES.filter(p => p.group === group.modelData)
                    SetRow {
                        required property var modelData
                        required property int index
                        lined: index > 0
                        sign: modelData.sign; label: modelData.title; arrow: true
                        end: root.says(modelData.id)
                        onTapped: PhoneSettings.page = modelData.id
                    }
                }
            }
        }

        middle: [
            Column {
                visible: list.searching
                // The best is just above the field, where the thumb is.
                x: list.side; width: parent.width - 2 * x; anchors.bottom: parent.bottom
                readonly property var hits: Pages.find(search.text).slice(0, Math.max(1, Math.floor((parent.height - root.theme.px(24)) / root.theme.px(64))))
                id: found
                SetGroup {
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
            }
        ]
        bar: [
            Field {
                id: search
                readonly property string placeholder: hint
                width: parent.width; search: true
                hint: "Search settings"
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
    // Each comes in on a spring, so that going back while it still comes turns it
    // round where it is, and what is under it gives way a little.
    function aside(over) { return Motion.reduced ? 0 : -Math.round(root.width * 0.24 * over) }
    component Over: SetPage {
        id: over
        readonly property real at: move.value
        width: root.width; height: root.height
        x: Motion.reduced ? 0 : Math.round(root.width * (1 - over.at))
        visible: over.showing !== ""
        onBack: PhoneSettings.back()
        function go(id, still) {
            if (id !== "") over.showing = id
            if (over.thrown !== 0) move.velocity = over.thrown
            over.thrown = 0
            move.target = id !== "" ? 1 : 0
            if (still) move.snap()
            if (!move.running && over.at === 0) over.showing = ""
        }
        property real thrown: 0
        property real caught: 0         // still on its way in when the finger came
        function hold(at) { move.hold(at) }
        function stay(speed) { move.run(1, speed) }
        Glide { id: move; role: "release"; onSettled: if (over.at === 0) over.showing = "" }
    }
    // Under a finger from the side: `part` of the way back.
    property Item _held: null
    function _front() { return PhoneSettings.page === second.showing ? second : PhoneSettings.page === first.showing ? first : null }
    function pull(part) {
        if (!root._held && (root._held = root._front())) root._held.caught = 1 - root._held.at
        if (root._held && root._held === root._front()) root._held.hold(Math.max(0, 1 - root._held.caught - part))
    }
    function letGo(go, speed) {
        const page = root._held
        root._held = null
        if (go) { if (page) page.thrown = -speed; PhoneSettings.back() }
        else if (page && page === root._front()) page.stay(-speed)
    }
    // A page that is not in front takes no taps, and looks no different for it.
    component Shield: MouseArea { property Item over; x: over.x; width: root.width; height: root.height }
    Shield { over: list; visible: PhoneSettings.page !== "" }
    Over {
        id: first
        x: Motion.reduced ? 0 : Math.round(root.width * (1 - first.at)) + root.aside(second.at)
        visible: first.showing !== "" && second.at < 1
    }
    Shield { over: first; visible: first.visible && PhoneSettings.page !== first.showing }
    Over { id: second }
    Shield { over: second; visible: second.visible && PhoneSettings.page !== second.showing }

    // A test that needs the whole window (HardwarePage).
    Loader {
        anchors.fill: parent
        active: PhoneSettings.page === "hardware" && HardwareState.test !== ""
        sourceComponent: HardwareTest {}
    }
}
