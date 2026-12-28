import QtQuick
import Quickshell
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../words.js" as Words

// One app: what it is, what it costs in space, what it may reach, and the one
// button for whatever comes next.
AppPage {
    id: root
    property var app: null
    property var card: ({ kind: "flathub", id: "", name: "", summary: "", icon: "", fit: "", "with": "" })
    property var info: root.card
    property var cost: null
    property string missing: ""
    readonly property string now: Words.standing(root.info, Store.state)
    readonly property var job: Words.jobOf(root.info, Store.state)
    readonly property var here: (root.info.kind === "android" ? Store.android.installed || {} : Store.state.installed)[root.info.id] || null
    title: root.info.name || root.info.id
    large: false

    Component.onCompleted: Store.ask("app", { kind: root.card.kind, id: root.card.id }, (ok, m, e) => { if (ok) root.info = e.app; else root.missing = m })
    // What it takes is worth knowing only before it is there.
    readonly property bool pricing: root.info.kind === "flathub" && root.now === "" && root.missing === "" && Store.state.catalog === "ready"
    onPricingChanged: root.price()
    function price() { if (root.pricing) Store.ask("cost", { id: root.info.id }, (ok, m, e) => { if (ok) root.cost = e }) }
    readonly property real download: root.cost ? root.cost.download : root.info.download || 0
    readonly property bool tooBig: root.cost !== null && root.cost.space > Store.state.free

    readonly property var reach: root.cost !== null && root.cost.reach !== undefined ? root.cost.reach : null

    function open() {
        const e = Store.entry(root.info)
        if (e) e.execute(); else root.say("It has no icon to open. Look for it in the app drawer.", true)
    }

    Row {
        width: parent.width; spacing: root.theme.px(18); bottomPadding: root.theme.px(24)
        AppArt { id: art; app: root.info; width: root.theme.px(92); height: width }
        Column {
            width: parent.width - art.width - parent.spacing; anchors.verticalCenter: art.verticalCenter; spacing: root.theme.px(3)
            Line { width: parent.width; text: root.title; title: true; size: PhoneLook.text.cover; lineHeight: 1.05; maximumLineCount: 3; elide: Text.ElideRight; Accessible.role: Accessible.Heading; Accessible.name: text }
            Line { width: parent.width; visible: text !== ""; text: root.info.summary; size: PhoneLook.text.plain; quiet: true; maximumLineCount: 3; elide: Text.ElideRight }
        }
    }
    Line { width: parent.width; visible: root.missing !== ""; text: root.missing }

    // Its screenshots: a wide one whole and as wide as the page allows.
    ListView {
        id: pictures
        readonly property real most: root.width - 2 * root.side
        property var shapes: ({})           // of those that have come, by their place
        function tall(s, i) { const shape = shapes[i] || (s.width > 0 && s.height > 0 ? s.width / s.height : 0); return shape > 0 ? Math.min(root.theme.px(300), most / shape) : root.theme.px(300) }
        x: -root.side; width: root.width; height: Math.round(Math.max(0, ...model.map((s, i) => tall(s, i))))
        property int lost: 0                // not to be had, such as without a connection
        visible: count > lost
        orientation: ListView.Horizontal; spacing: root.theme.px(11); leftMargin: root.side; rightMargin: root.side
        boundsBehavior: Flickable.StopAtBounds
        model: root.info.shots || []
        delegate: Item {
            id: place
            required property var modelData
            required property int index
            visible: picture.status !== Image.Error
            width: visible ? Math.min(pictures.most, pictures.height * picture.shape) : 0; height: pictures.height
            RoundClip {
                width: parent.width; height: Math.min(parent.height, width / picture.shape); radius: root.theme.px(PhoneLook.corner.inner)
                Shot {
                    id: picture
                    anchors.fill: parent; shot: place.modelData; fine: Math.ceil(root.theme.px(300) * Screen.devicePixelRatio)
                    onStatusChanged: if (status === Image.Error) pictures.lost++
                    onShapeChanged: if (status === Image.Ready) pictures.shapes = Object.assign({}, pictures.shapes, { [place.index]: shape })
                }
                // A white one would have no end on a white page.
                Rectangle { anchors.fill: parent; radius: root.theme.px(PhoneLook.corner.inner); color: "transparent"; border { width: 1; color: PhoneLook.pageDivider } }
            }
            Accessible.role: Accessible.Graphic; Accessible.name: "Picture " + (index + 1) + " of " + root.info.name
        }
    }

    Item { width: 1; height: root.theme.px(14); visible: pictures.visible }
    Group {
        width: parent.width
        Fact {
            width: parent.width; label: "Size"
            value: root.here !== null ? Words.size(root.here.size) : Words.size(root.download)
            note: root.here !== null || root.cost === null || !(root.cost.space > 0) ? "" : Words.size(root.cost.space) + " once it is installed"
        }
        Fact { width: parent.width; label: "Room"; wrong: true; value: root.tooBig ? "Only " + Words.size(Store.state.free) + " is free" : "" }
        Fact { width: parent.width; label: "Screen"; wrong: root.info.fit === "wide"; value: root.info.kind === "flathub" ? Words.fit(root.info.fit) : "" }
        Fact { width: parent.width; label: "Uses"; value: Words.uses(root.reach) }
        Fact {
            width: parent.width; label: "Developer"
            readonly property string who: root.info.developer || ""
            value: who || (root.info.verified === true ? "Verified on Flathub" : ""); note: who && root.info.verified === true ? "Verified on Flathub" : ""
        }
        Fact { width: parent.width; label: "Version"; value: [root.info.version || "", Words.date(root.info.date)].filter(t => t !== "").join(", ") }
        Fact { width: parent.width; label: "From"; value: root.info.kind === "android" ? "F-Droid" : ""; note: "Runs in Android" }
        Fact { width: parent.width; label: "Licence"; value: root.info.free === false ? "Not open source" : "" }
        Fact { width: parent.width; label: "Website"; leads: true; value: Words.host(root.info.homepage); onTapped: Qt.openUrlExternally(root.info.homepage) }
    }

    Section { width: parent.width; visible: many.visible; text: "What it can use" }
    Group {
        id: many
        width: parent.width; visible: root.reach !== null && root.reach.length > 3
        Repeater { model: many.visible ? root.reach : []; Row2 { required property var modelData; width: many.width; leads: false; label: modelData.what } }
    }
    Section { width: parent.width; visible: warned.visible; text: "F-Droid’s warnings" }
    Group {
        id: warned
        width: parent.width; visible: (root.info.warnings || []).length > 0
        Repeater { model: Words.warnings(root.info.warnings); Row2 { required property string modelData; width: warned.width; leads: false; label: modelData } }
    }

    Section { width: parent.width; visible: about.visible; text: "About" }
    Line {
        id: about
        property bool all: false
        // Shortened, the paragraphs close up: an empty line would waste one of the six.
        text: all ? root.info.description || "" : (root.info.description || "").replace(/\n\n/g, "\n")
        width: parent.width; visible: text !== ""; size: 16; quiet: true; lineHeight: 1.15
        maximumLineCount: about.all ? 10000 : 6; elide: Text.ElideRight
    }
    PillButton { visible: about.visible && (about.truncated || about.all); plain: true; label: about.all ? "Less" : "Read more"; onTapped: about.all = !about.all }

    AskSheet {
        id: sure
        parent: root
        Line { width: parent.width; size: PhoneLook.text.title; weight: 700; text: "Remove " + root.info.name + "?" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.entry; text: root.info.kind === "android" ? "Android deletes everything it kept on this phone." : "Its settings and files can stay, in case you want it back." }
        Item { width: 1; height: root.theme.px(6) }
        PillButton { width: parent.width; visible: root.info.kind !== "android"; strong: true; label: "Remove, keep its data"; onTapped: { sure.open = false; Store.act("remove", root.info) } }
        PillButton { width: parent.width; danger: true; label: root.info.kind === "android" ? "Remove" : "Remove everything"; onTapped: { sure.open = false; Store.act("remove", root.info, { data: true }) } }
        PillButton { width: parent.width; plain: true; label: "Keep it"; onTapped: sure.open = false }
    }
    bar: [
        Column {
            id: going
            readonly property real edge: root.side - root.theme.px(16)      // to where the page's words start
            width: parent.width; visible: root.now === "job" || root.now === "failed"
            Item {
                x: going.edge; width: parent.width - 2 * x; height: root.theme.px(42)
                Line { anchors { left: parent.left; right: stop.left; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter }
                       text: Words.step(root.job) + (root.job && root.job.step === "downloading" && root.job.size > 0 ? " of " + Words.size(root.job.size) : "")
                       weight: 700; maximumLineCount: 2; elide: Text.ElideRight }
                PillButton { id: stop; anchors { right: parent.right; verticalCenter: parent.verticalCenter } plain: true; label: root.now === "failed" ? "OK" : "Cancel"; onTapped: Store.act("cancel", root.info) }
            }
            Progress { x: going.edge; width: parent.width - 2 * x; visible: root.now === "job"; value: root.job ? root.job.done : 0 }
            Line { x: going.edge; width: parent.width - 2 * x; visible: root.now === "failed"; text: root.job ? root.job.error : ""; size: PhoneLook.text.plain; maximumLineCount: 6; elide: Text.ElideRight }
            Item { width: 1; height: root.theme.px(14) }
            PillButton { width: parent.width; visible: root.now === "failed"; strong: true; label: "Try again"; onTapped: Store.act(root.job.act, root.info, root.job.data ? { data: true } : {}) }
        },
        PillButton { visible: root.now === "here" || root.now === "update"; width: root.theme.px(110); plain: true; height: root.theme.px(54); label: "Remove"; onTapped: sure.open = true },
        PillButton {
            visible: root.now === "" && root.missing === ""; width: parent.width; strong: !root.tooBig; enabled: !root.tooBig && (root.info.kind !== "android" || Store.android.there === "ready")
            // How big, when that is worth a thought.
            label: root.tooBig ? "Not enough room" : "Get" + (root.download > 1e8 ? ", " + Words.size(root.download) : ""); onTapped: Store.act("install", root.info)
        },
        PillButton { visible: root.now === "update"; width: parent.width - root.theme.px(120); strong: true; label: "Update"; onTapped: Store.act("update", root.info) },
        PillButton { visible: root.now === "here" || root.now === "own"; width: root.now === "own" ? parent.width : parent.width - root.theme.px(120); strong: true; label: "Open"; onTapped: root.open() }
    ]
}
