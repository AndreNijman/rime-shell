import QtQuick
import "../"
import "../components"
import "../components/controls"
import "../services/search.js" as Search

// NavPane — the page list down the left of the Nexus window.
//
// Built from PageRegistry, so it never drifts from the pages that actually
// exist. Selection is by page id, not index, so reordering the registry cannot
// silently change which page a keybind opens.
//
// ── One selection, travelling (UI/UX roadmap v3 Phase 7 / 13) ───────────────
// Each row used to own an active tint and cross-fade it, so the selection
// vanished from one row and reappeared on another. Now one pill — tint and
// accent bar together — travels to the chosen row on the selection beat
// (emphasizedDecel); the rows draw only their hover, and the label colour
// changes at once on the state beat so the choice reads before the pill
// lands. It arms after its first placement, so a Nexus that opens does not
// slide its pill in from the top.
Item {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes


    required property string currentPage

    signal pageSelected(string id)

    // ── Declutter shell ──────────────────────────────────────────────────────
    // Twelve rows, no section labels (a gap between groups instead), the two
    // pairing pages as one Devices row, and the pages a person rarely opens
    // in an Advanced group, folded, at the bottom. A search field in place of
    // the heading lists matching pages and settings (search.js's SETTINGS
    // index, the launcher's) and opens one at that control. Every page is
    // still in PageRegistry.pages, so `nexus open firewall`, SUPER+C and the
    // launcher reach them all; opening an Advanced page unfolds the group.
    // Not in Rime Settings (the app has no Shell to declutter).
    readonly property bool declutter: SettingsService.declutterShell && !PageRegistry.appMode   // declutter-route: settings-sidebar
    readonly property var advancedIds: ["gaming", "firewall", "agents", "recovery", "blueprint", "misc"]
    property bool _advOpen: false
    readonly property bool advancedShown: root._advOpen || root.advancedIds.indexOf(root.currentPage) >= 0
    property string query: ""
    readonly property bool searching: root.declutter && root.query.trim() !== ""   // declutter-route: settings-sidebar
    property int _hit: 0
    onDeclutterChanged: { root._advOpen = false; root.query = "" }

    readonly property var _navModel: {
        const out = []
        let last = null, devices = false
        for (const p of PageRegistry.pages) {
            if (root.advancedIds.indexOf(p.id) >= 0) continue
            let e = Object.assign({}, p)
            if (p.id === "remote-pair" || p.id === "remote-devices") {
                if (devices) continue
                devices = true
                e = Object.assign({}, PageRegistry.pageFor("remote-devices") || p,
                                  { title: "Devices", alsoFor: ["remote-pair", "remote-devices"] })
            }
            e.gapBefore = last !== null && e.group !== last
            last = e.group
            out.push(e)
        }
        const adv = PageRegistry.pages.filter(p => root.advancedIds.indexOf(p.id) >= 0)
        if (adv.length > 0) {
            out.push({ id: "", header: true, title: "Advanced", icon: "󰘦", gapBefore: true,
                       count: adv.length })
            if (root.advancedShown)
                for (const p of adv) out.push(Object.assign({}, p, { advanced: true }))
        }
        return out
    }

    // Pages by title and subtitle, settings by name and keywords, best first.
    readonly property var _results: {
        const term = root.query.trim()
        if (!root.declutter || term === "") return []   // declutter-route: settings-sidebar
        const hits = []
        for (const p of PageRegistry.pages) {
            const sc = Search.scoreFields(p.title, p.subtitle || "", term)
            if (sc > 0) hits.push({ sc: sc, e: Object.assign({}, p, { control: "", detail: "" }) })
        }
        for (const r of Search.SETTINGS) {
            const p = PageRegistry.pageFor(r.page)
            if (!p) continue
            const sc = Search.scoreFields(r.name, r.keywords, term)
            if (sc > 0) hits.push({ sc: sc, e: Object.assign({}, p, { title: r.name, control: r.jump !== undefined ? r.jump : r.name, detail: p.title }) })
        }
        hits.sort((a, b) => b.sc - a.sc)
        return hits.slice(0, 12).map(h => h.e)
    }

    // What the list shows: the registry as it was, or the decluttered rows,
    // or the search's results.
    readonly property var list: root.searching ? root._results   // declutter-route: settings-sidebar
                              : root.declutter ? root._navModel : PageRegistry.pages   // declutter-route: settings-sidebar
    function _isCurrent(e, i) {
        if (root.searching) return i === root._hit   // declutter-route: settings-sidebar
        return e.id === root.currentPage || (e.alsoFor !== undefined && e.alsoFor.indexOf(root.currentPage) >= 0)
    }
    function _choose(e) {
        if (e.header) { root._advOpen = !root.advancedShown; return }
        if (root.searching) {   // declutter-route: settings-sidebar
            root.query = ""
            root.pageSelected(e.id)
            NexusState.jumpTo(e.id, e.control)
            return
        }
        root.pageSelected(e.id)
    }
    // The pages the arrows step through: every row that is a page.
    readonly property var _pageRows: root.list.filter(e => !e.header)

    implicitWidth: 240

    // ── Keyboard (UI/UX roadmap v3 Phase 21) ─────────────────────────────────
    // One Tab stop for the whole list, like a tab list: Up and Down move the
    // selection a page at a time (reveal() keeps it in view), Home and End jump
    // to the ends. Its rows were pointer-only; a row clicked never takes focus,
    // so the ring on the pill is keyboard-only by construction.
    activeFocusOnTab: true
    readonly property bool focusVisible: root.activeFocus
    Accessible.role: Accessible.PageTabList
    Accessible.name: "Settings pages"
    function _stepTo(i) {
        const list = root._pageRows
        if (list.length === 0) return
        i = Math.max(0, Math.min(list.length - 1, i))
        if (list[i].id !== root.currentPage) root.pageSelected(list[i].id)
    }
    function _index() {
        const list = root._pageRows
        for (let i = 0; i < list.length; i++) if (root._isCurrent(list[i], -1)) return i
        return 0
    }
    // While searching, the arrows move through the results as they do in the
    // field, from the one marked, and Return opens it; they used to step the
    // page from the first row.
    function _stepHit(i) {
        const n = root._results.length
        if (n > 0) root._hit = Math.max(0, Math.min(n - 1, i))
    }
    Keys.onPressed: function(event) {
        InputModality.key(event)
        if (root.stepKey(event.key)) event.accepted = true
    }
    // One key's move, true when the key is one of the list's (a function so a
    // test can press it without a keyboard).
    function stepKey(key) {
        if (root.searching) {   // declutter-route: settings-sidebar
            if      (key === Qt.Key_Down) root._stepHit(root._hit + 1)
            else if (key === Qt.Key_Up)   root._stepHit(root._hit - 1)
            else if (key === Qt.Key_Home) root._stepHit(0)
            else if (key === Qt.Key_End)  root._stepHit(root._results.length - 1)
            else if ((key === Qt.Key_Return || key === Qt.Key_Enter) && root._results.length > 0)
                root._choose(root._results[root._hit])
            else return false
            return true
        }
        if      (key === Qt.Key_Down) root._stepTo(root._index() + 1)
        else if (key === Qt.Key_Up)   root._stepTo(root._index() - 1)
        else if (key === Qt.Key_Home) root._stepTo(0)
        else if (key === Qt.Key_End)  root._stepTo(root._pageRows.length - 1)
        else return false
        return true
    }

    // Scrolls, and is clipped to the window. The list is sixteen pages and
    // growing; as a bare Column it simply ran past the bottom of the Settings
    // window on a short screen, drawing "Pair a device" … "Misc" over whatever
    // was underneath and leaving them half off the card.
    // The heading stays put (UI/UX Phase 17): it was the first item in the
    // scrolled column, so a long page list scrolled it away (Keybinds) or out
    // of sight entirely (Misc). The page title's role, as the page's own title.
    Item {
        id: navHeader
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: root.theme.px(56)
        Text {
            visible: !root.declutter   // declutter-route: settings-sidebar
            anchors {
                left: parent.left
                leftMargin: root.theme.px(20)
                verticalCenter: parent.verticalCenter
                verticalCenterOffset: root.theme.px(5)
            }
            text: "Settings"
            color: Theme.textPrimary
            font.pixelSize: root.theme.typePageTitle
            font.weight: Font.DemiBold
        }

        // Declutter shell: the search field where the heading was.
        Loader {
            active: root.declutter   // declutter-route: settings-sidebar
            anchors {
                left: parent.left; right: parent.right
                leftMargin: root.theme.px(10); rightMargin: root.theme.px(10)
                verticalCenter: parent.verticalCenter
                verticalCenterOffset: root.theme.px(5)
            }
            height: root.theme.px(32)
            sourceComponent: Rectangle {
                id: field
                radius: root.theme.radiusM
                color: Theme.surfaceHigh
                border.width: 1
                border.color: input.activeFocus ? Theme.accentText : Theme.outlineSoft
                Text {
                    id: lens
                    anchors { left: parent.left; leftMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                    text: "󰍉"
                    font.pixelSize: root.theme.fs(13)
                    color: Theme.iconDefault
                }
                TextInput {
                    id: input
                    objectName: "navSearch"
                    anchors { left: lens.right; leftMargin: root.theme.px(8); right: parent.right
                              rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
                    font.pixelSize: root.theme.typeBody
                    color: Theme.textPrimary
                    clip: true
                    selectByMouse: true
                    activeFocusOnTab: true
                    text: root.query
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Search settings"
                    onTextEdited: { root.query = text; root._hit = 0 }
                    Keys.onPressed: function (event) {
                        InputModality.key(event)
                        const n = root._results.length
                        if (event.key === Qt.Key_Down && n > 0)      root._hit = Math.min(n - 1, root._hit + 1)
                        else if (event.key === Qt.Key_Up && n > 0)   root._hit = Math.max(0, root._hit - 1)
                        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && n > 0)
                            root._choose(root._results[root._hit])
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
                        color: Theme.textTertiary
                    }
                }
            }
        }
    }

    Flickable {
        id: flick
        anchors { top: navHeader.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        contentWidth: width
        contentHeight: col.height + root.theme.px(20)
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        // Keep the selected page in view when something other than a click
        // selects it — a keybind or a deep link to a page near the bottom.
        function reveal() {
            // Not before the list has a height: run then, "keep the selected
            // row in view" scrolled it to the bottom of a 0 px viewport, and
            // the offset stuck once the list was laid out — Nexus opened with
            // its current page (and the header) scrolled out of sight above.
            if (flick.height <= 0) return
            const list = root.list
            for (let i = 0; i < list.length; i++) {
                if (!root._isCurrent(list[i], i)) continue
                const item = pages.itemAt(i)
                if (!item) return
                const pad = root.theme.px(10)
                // The slot's top, so a group's first page brings its heading.
                const top = col.y + item.y
                const bottom = col.y + item.y + item.row.y + item.row.height
                if (top < flick.contentY)
                    flick.contentY = Math.max(0, top - pad)
                else if (bottom > flick.contentY + flick.height)
                    flick.contentY = Math.min(flick.contentHeight - flick.height, bottom - flick.height + pad)
                return
            }
        }

    // The shared selection. A sibling of the Column, not in it: the Column
    // would position it as a row.
    Rectangle {
        id: sel
        readonly property Item target: {
            // itemAt() is null until the Repeater has built the row and does
            // not notify when it has; `count` does, so the pill finds its row
            // on the first open instead of only after the first page change.
            if (pages.count === 0) return null
            const list = root.list
            for (let i = 0; i < list.length; i++)
                if (root._isCurrent(list[i], i)) return pages.itemAt(i)
            return null
        }
        // The slot's row, and where it sits in the list: below its group label.
        readonly property Item targetRow: sel.target ? sel.target.row : null
        property bool _placed: false
        visible: sel.target !== null
        x: col.x
        // On springs that keep their velocity through a second page change
        // mid-travel (SpringFollower: exact at any refresh rate).
        y: selY.value
        width: col.width
        height: selH.value
        SpringFollower { id: selY; live: sel._placed
                         target: sel.targetRow ? col.y + sel.target.y + sel.targetRow.y : 0 }
        SpringFollower { id: selH; live: sel._placed
                         target: sel.targetRow ? sel.targetRow.height : 0 }
        radius: theme.radiusM
        color: Theme.surfaceSelected
        onTargetChanged: if (sel.target && !sel._placed) armTimer.restart()
        Timer { id: armTimer; interval: 0; onTriggered: sel._placed = true }
        RimeFocusRing { target: root; targetRadius: sel.radius }

        // Active marker: a bar rather than only a tint, so the selected page
        // is still obvious at low contrast or with a pale accent.
        Rectangle {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            width: theme.px(3)
            height: parent.height * 0.55
            radius: width
            color: Theme.active
        }
    }

    Column {
        id: col

        x: root.theme.px(10)
        y: root.theme.px(2)
        width: flick.width - root.theme.px(20)
        spacing: theme.px(2)

        Repeater {
            id: pages
            model: root.list

            // A slot per page: the group's section label above the first page
            // of each group (UI/UX Phase 19b), then the row. The pill and the
            // keep-in-view logic target the ROW (slot.row), so the selection
            // never covers a heading.
            delegate: Item {
                id: slot

                required property var modelData
                required property int index
                readonly property bool firstOfGroup: !root.declutter && (slot.index === 0   // declutter-route: settings-sidebar
                    || PageRegistry.pages[slot.index - 1].group !== slot.modelData.group)
                readonly property Item row: row
                // Above the row: its group's label, or under Declutter shell a
                // gap where a group starts.
                readonly property real lead: root.declutter   // declutter-route: settings-sidebar
                    ? (slot.modelData.gapBefore && !root.searching ? root.theme.px(8) : 0)   // declutter-route: settings-sidebar
                    : (slot.firstOfGroup ? groupLabel.height : 0)

                width: parent.width
                height: slot.lead + row.height

                SectionLabel {
                    id: groupLabel
                    visible: slot.firstOfGroup
                    width: parent.width
                    // CfgSection's slot: 18 for the first, 30 after, the text
                    // 6 above the rows; inset to the rows' icon column.
                    height: slot.firstOfGroup ? root.theme.px(slot.index === 0 ? 18 : 30) : 0
                    verticalAlignment: Text.AlignBottom
                    bottomPadding: root.theme.px(6)
                    leftPadding: root.theme.px(14)
                    text: slot.modelData.group || ""
                }

                Rectangle {
                    id: row

                    readonly property var modelData: slot.modelData
                    y: slot.lead

                    readonly property bool active: root._isCurrent(row.modelData, slot.index)
                    readonly property bool header: row.modelData.header === true
                    readonly property bool focusVisible: row.activeFocus
                    Accessible.role: row.header ? Accessible.Button : Accessible.PageTab
                    Accessible.name: row.header
                        ? "Advanced, " + row.modelData.count + " pages, " + (root.advancedShown ? "shown" : "hidden")
                        : row.modelData.title + (row.modelData.detail ? ", " + row.modelData.detail : "")
                    Accessible.selectable: !row.header
                    Accessible.selected: row.active
                    // The Advanced row is a Tab stop of its own; the pages are
                    // the list's one stop, stepped with the arrows.
                    activeFocusOnTab: row.header
                    Keys.onPressed: function (event) {
                        InputModality.key(event)
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            root._choose(row.modelData)
                            event.accepted = true
                        }
                    }

                    width: parent.width
                    // 36, not 44: sixteen pages nearly fit the sheet without
                    // scrolling (brief §E "Nav rows", §F.8).
                    height: theme.controlComfortable
                    radius: theme.radiusM
                    // Hover only; the selection is the shared pill above.
                    color: !row.active && hov.hovered
                           ? Theme.surfaceHover(Theme.background) : "transparent"

                    Behavior on color { MotionColor {} }

                    Text {
                        id: icon
                        anchors {
                            left: parent.left
                            leftMargin: theme.px(14)
                            verticalCenter: parent.verticalCenter
                        }
                        text: row.modelData.icon
                        color: row.active ? Theme.accentText : Theme.iconDefault
                        font.pixelSize: theme.fs(15)
                        Behavior on color { MotionColor { role: "state" } }
                    }

                    Text {
                        anchors {
                            left: icon.right
                            leftMargin: theme.px(11)
                            right: parent.right
                            rightMargin: rowTail.item ? rowTail.item.width + theme.px(16) : theme.px(8)
                            verticalCenter: parent.verticalCenter
                        }
                        text: row.modelData.title
                        // Selection is fill and colour, never bold (brief §C.4).
                        color: row.active ? Theme.textPrimary : Theme.textSecondary
                        font.pixelSize: theme.fs(12)
                        elide: Text.ElideRight
                        Behavior on color { MotionColor { role: "state" } }
                    }

                    // Declutter shell: the Advanced row's fold, and in a
                    // search the page a setting is on.
                    Loader {
                        id: rowTail
                        active: row.header || (row.modelData.detail !== undefined && row.modelData.detail !== "")
                        anchors { right: parent.right; rightMargin: theme.px(10); verticalCenter: parent.verticalCenter }
                        sourceComponent: Text {
                            text: row.header ? (root.advancedShown ? "󰅀" : "󰅂") : row.modelData.detail
                            font.pixelSize: row.header ? theme.fs(13) : theme.typeCaption
                            color: Theme.textTertiary
                        }
                    }
                    Loader {
                        active: row.header
                        anchors.fill: parent
                        sourceComponent: RimeFocusRing { target: row; targetRadius: row.radius }
                    }

                    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }

                    MouseArea {
                        anchors.fill: parent
                        onPressed: InputModality.pointer()
                        onClicked: root._choose(row.modelData)
                    }
                }
            }
        }
    }
    }

    onCurrentPageChanged: {
        // Reached by a deep link or the arrows, an Advanced page unfolds its
        // group and it stays unfolded.
        if (root.advancedIds.indexOf(root.currentPage) >= 0) root._advOpen = true
        Qt.callLater(flick.reveal)
    }
    Component.onCompleted: Qt.callLater(flick.reveal)
    Connections {
        target: flick
        function onHeightChanged() { Qt.callLater(flick.reveal) }
    }
}
