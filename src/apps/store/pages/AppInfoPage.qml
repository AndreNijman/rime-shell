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

    readonly property var reach: root.cost !== null && root.cost.reach !== undefined ? root.cost.reach : root.info.reach !== undefined ? root.info.reach : null

    function open() {
        const e = Store.entry(root.info)
        if (e) e.execute(); else root.say("It has no icon to open. Look for it in the app drawer.", true)
    }

    AppHead { app: root.info; name: root.title; about: root.info.summary }
    Line { width: parent.width; visible: root.missing !== ""; text: root.missing }

    // Its screenshots: a wide one whole and as wide as the page allows.
    ListView {
        id: pictures
        readonly property real most: root.width - 2 * leftMargin
        property var shapes: ({})           // of those that have come, by their place
        function tall(s, i) { const shape = shapes[i] || (s.width > 0 && s.height > 0 ? s.width / s.height : 0); return shape > 0 ? Math.min(root.theme.px(300), most / shape) : root.theme.px(300) }
        x: -root.side; width: root.width; height: Math.round(Math.max(0, ...model.map((s, i) => tall(s, i))))
        property int lost: 0                // not to be had, such as without a connection
        visible: count > lost
        orientation: ListView.Horizontal; spacing: root.theme.px(PhoneLook.gap); leftMargin: root.theme.px(PhoneLook.edge); rightMargin: leftMargin
        boundsBehavior: Flickable.StopAtBounds
        model: root.info.shots || []
        delegate: Item {
            id: place
            required property var modelData
            required property int index
            visible: picture.status !== Image.Error
            width: visible ? Math.min(pictures.most, pictures.height * picture.shape) : 0; height: pictures.height
            RoundClip {
                width: parent.width; height: Math.min(parent.height, width / picture.shape); radius: root.theme.px(PhoneLook.corner.note)
                Shot {
                    id: picture
                    anchors.fill: parent; shot: place.modelData; fine: Math.ceil(root.theme.px(300) * Screen.devicePixelRatio)
                    onStatusChanged: if (status === Image.Error) pictures.lost++
                    onShapeChanged: if (status === Image.Ready) pictures.shapes = Object.assign({}, pictures.shapes, { [place.index]: shape })
                }
                // A white one would have no end on a white page.
                Rectangle { anchors.fill: parent; radius: root.theme.px(PhoneLook.corner.note); color: "transparent"; border { width: 1; color: PhoneLook.pageDivider } }
            }
            Accessible.role: Accessible.Graphic; Accessible.name: "Picture " + (index + 1) + " of " + root.info.name
        }
    }

    Item { width: 1; height: root.theme.px(PhoneLook.gap); visible: pictures.visible }
    Facts {
        x: -root.side; width: root.width
        readonly property string made: root.info.developer || ""
        facts: [
            { label: "Size", value: root.here !== null ? Words.size(root.here.size) : Words.size(root.download) },
            { label: "Once installed", value: root.here === null && root.cost !== null ? Words.size(root.cost.space) : "" },
            { label: "Free on this phone", value: root.tooBig ? Words.size(Store.state.free) : "" },
            { label: "Screen", value: root.info.kind === "flathub" ? Words.fit(root.info.fit) : "" },
            { label: "Version", value: root.info.version || "" },
            { label: "Updated", value: Words.date(root.info.date) },
            { label: "Developer", value: made || (root.info.verified === true ? "Verified on Flathub" : "") },
            { label: "Checked", value: made && root.info.verified === true ? "Verified on Flathub" : "" },
            { label: "From", value: root.info["from"] || "" },
            { label: "Licence", value: root.info.free === false ? "Not open source" : "" },
            { label: "Website", value: Words.host(root.info.homepage), go: () => Qt.openUrlExternally(root.info.homepage) }
        ]
    }

    Uses { width: parent.width; reach: root.reach }
    Section { width: parent.width; visible: warned.visible; text: "What to know" }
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
        width: parent.width; visible: text !== ""; size: PhoneLook.text.small; quiet: true; lineHeight: 1.2
        maximumLineCount: about.all ? 10000 : 6; elide: Text.ElideRight
    }
    Item { width: 1; height: root.theme.px(PhoneLook.edge); visible: more.visible }
    PillButton { id: more; visible: about.visible && (about.truncated || about.all); small: true; outlined: true; label: about.all ? "Less" : "Read more"; onTapped: about.all = !about.all }

    AskSheet {
        id: sure
        parent: root
        Line { width: parent.width; size: PhoneLook.text.card; text: "Remove " + root.info.name + "?" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.small; text: root.info.kind === "android" ? "Android deletes everything it kept on this phone." : "Its settings and files can stay, in case you want it back." }
        Item { width: 1; height: 1 }
        PillButton { width: parent.width; visible: root.info.kind !== "android"; strong: true; label: "Remove, keep its data"; onTapped: { sure.open = false; Store.act("remove", root.info) } }
        PillButton { width: parent.width; danger: true; label: root.info.kind === "android" ? "Remove" : "Remove everything"; onTapped: { sure.open = false; Store.act("remove", root.info, { data: true }) } }
        PillButton { width: parent.width; outlined: true; label: "Keep it"; onTapped: sure.open = false }
    }
    bar: [
        Going { width: parent.width; app: root.info },
        PillButton { visible: root.now === "here" || root.now === "update"; width: root.theme.px(126); outlined: true; label: "Remove"; onTapped: sure.open = true },
        PillButton {
            visible: root.now === "" && root.missing === ""; width: parent.width; strong: !root.tooBig; enabled: !root.tooBig && (root.info.kind !== "android" || Store.android.there === "ready")
            // How big, when that is worth a thought.
            label: root.tooBig ? "Not enough room" : "Get" + (root.download > 1e8 ? ", " + Words.size(root.download) : ""); onTapped: Store.act("install", root.info)
        },
        PillButton { visible: root.now === "update"; width: parent.width - root.theme.px(126 + PhoneLook.gap); strong: true; label: "Update"; onTapped: Store.act("update", root.info) },
        PillButton { visible: root.now === "here" || root.now === "own"; width: root.now === "own" ? parent.width : parent.width - root.theme.px(126 + PhoneLook.gap); strong: true; label: "Open"; onTapped: root.open() }
    ]
}
