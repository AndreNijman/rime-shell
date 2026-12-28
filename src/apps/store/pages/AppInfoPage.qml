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
    fromTop: true
    gap: root.theme.px(14)

    Component.onCompleted: Store.ask("app", { kind: root.card.kind, id: root.card.id }, (ok, m, e) => { if (ok) root.info = e.app; else root.missing = m })
    // What it takes is worth knowing only before it is there.
    readonly property bool pricing: root.info.kind === "flathub" && root.now === "" && root.missing === "" && Store.state.catalog === "ready"
    onPricingChanged: root.price()
    function price() { if (root.pricing) Store.ask("cost", { id: root.info.id }, (ok, m, e) => { if (ok) root.cost = e }) }
    readonly property real download: root.cost ? root.cost.download : root.info.download || 0
    readonly property bool tooBig: root.cost !== null && root.cost.space > Store.state.free

    function open() {
        const e = Store.entry(root.info)
        if (e) e.execute(); else root.say("It has no icon to open. Look for it in the app drawer.", true)
    }

    Row {
        width: parent.width; spacing: root.theme.px(16)
        AppArt { id: art; app: root.info; width: root.theme.px(84); height: width }
        Column {
            width: parent.width - art.width - parent.spacing; anchors.verticalCenter: parent.verticalCenter; spacing: root.theme.px(3)
            Line { width: parent.width; text: root.info.name || root.info.id; size: 24; strong: true; maximumLineCount: 2; elide: Text.ElideRight; Accessible.role: Accessible.Heading; Accessible.name: text }
            Line { width: parent.width; visible: text !== ""; text: root.info.developer || ""; size: 14; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
            Line { visible: root.info.verified === true; text: "Verified on Flathub"; size: 13; color: Theme.accentText }
        }
    }
    Line { width: parent.width; visible: text !== ""; text: root.info.summary; size: 17 }
    Line { width: parent.width; visible: root.missing !== ""; text: root.missing; quiet: true }
    Flow {
        width: parent.width; spacing: root.theme.px(8)
        Repeater {
            model: [root.info.kind === "android" ? "Android app" : "", root.info.kind === "flathub" ? Words.fit(root.info.fit) : "", Words.licence(root.info)].filter(t => t !== "")
            Rectangle {
                required property string modelData
                readonly property bool bad: modelData === Words.fit("wide")
                width: tag.implicitWidth + root.theme.px(24); height: root.theme.px(32); radius: height / 2; color: Theme.surfaceRaised
                Line { id: tag; anchors.centerIn: parent; text: parent.modelData; size: 13; color: parent.bad ? Theme.attention : Theme.textSecondary; wrapMode: Text.NoWrap }
            }
        }
    }
    ListView {
        id: pictures
        x: -Phone.edge; width: root.width; height: root.theme.px((root.info.shots || []).some(s => s.width === 0 || s.height > s.width) ? 300 : 210)
        visible: count > 0
        orientation: ListView.Horizontal; spacing: root.theme.px(10); leftMargin: Phone.edge; rightMargin: Phone.edge
        model: root.info.shots || []
        delegate: Rectangle {
            required property var modelData
            required property int index
            // Its own shape when that is known, and no wider than the page.
            width: Math.min(root.width - 2 * Phone.edge, modelData.width > 0 ? height * modelData.width / modelData.height : picture.status === Image.Ready ? height * picture.implicitWidth / picture.implicitHeight : height * 0.5)
            height: pictures.height; radius: root.theme.px(18); color: Theme.surfaceRaised; clip: true
            Image { id: picture; anchors.fill: parent; source: modelData.url; asynchronous: true; fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true }
            Accessible.role: Accessible.Graphic; Accessible.name: "Picture " + (index + 1) + " of " + root.info.name
        }
    }
    Line {
        id: about
        property bool all: false
        // Shortened, the paragraphs close up: an empty line would waste one of the six.
        text: about.all ? root.info.description || "" : (root.info.description || "").replace(/\n\n/g, "\n")
        width: parent.width; visible: text !== ""; size: 15; lineHeight: 1.15
        maximumLineCount: about.all ? 10000 : 6; elide: Text.ElideRight
    }
    TouchButton { visible: about.visible && (about.truncated || about.all); label: about.all ? "Less" : "Read more"; ink: Theme.accentText; leading: 0; onTapped: about.all = !about.all }

    Card {
        width: parent.width; visible: root.cost !== null && root.cost.reach !== undefined
        Line { width: parent.width; text: "What it can reach"; strong: true }
        Repeater {
            model: root.cost && root.cost.reach ? root.cost.reach : []
            Line { required property var modelData; width: parent.width; text: "• " + modelData.what; quiet: !modelData.strong; color: modelData.strong ? Theme.attention : Theme.textSecondary }
        }
        Line { width: parent.width; visible: root.cost !== null && root.cost.reach !== undefined && root.cost.reach.length === 0; quiet: true; text: "Only its own files. It can’t use the internet." }
    }
    Card {
        width: parent.width; visible: (root.info.warnings || []).length > 0
        Line { width: parent.width; text: "F-Droid warns that it"; strong: true }
        Repeater { model: Words.warnings(root.info.warnings); Line { required property string modelData; width: parent.width; text: "• " + modelData.charAt(0).toLowerCase() + modelData.slice(1); color: Theme.attention } }
    }
    Column {
        width: parent.width; spacing: root.theme.px(4); bottomPadding: root.theme.px(12)
        Line { width: parent.width; visible: text !== ""; quiet: true; size: 14
               text: [root.info.version ? "Version " + root.info.version : "", Words.date(root.info.date)].filter(t => t !== "").join(", ") }
        Line { width: parent.width; visible: root.here !== null && root.here.size > 0; quiet: true; size: 14; text: root.here ? "Takes up " + Words.size(root.here.size) : "" }
        Line { width: parent.width; visible: root.here === null && root.cost !== null && root.cost.space > 0; quiet: true; size: 14
               color: root.tooBig ? Theme.danger : Theme.textSecondary
               text: root.cost ? "Takes up " + Words.size(root.cost.space) + " with the parts it needs. " + Words.size(Store.state.free) + " free." : "" }
        TouchButton { visible: (root.info.homepage || "") !== "" && /^https?:/.test(root.info.homepage); label: "Its website"; ink: Theme.accentText; leading: 0; onTapped: Qt.openUrlExternally(root.info.homepage) }
    }

    AskSheet {
        id: sure
        parent: root
        Line { width: parent.width; size: 19; strong: true; text: "Remove " + root.info.name + "?" }
        Line { width: parent.width; quiet: true; text: root.info.kind === "android" ? "Android deletes everything it kept on this phone." : "Its settings and files can stay, in case you want it back." }
        Item { width: 1; height: root.theme.px(4) }
        PillButton { width: parent.width; visible: root.info.kind !== "android"; label: "Remove, keep its data"; onTapped: { sure.open = false; Store.act("remove", root.info) } }
        PillButton { width: parent.width; danger: true; label: root.info.kind === "android" ? "Remove" : "Remove everything"; onTapped: { sure.open = false; Store.act("remove", root.info, { data: true }) } }
        PillButton { width: parent.width; label: "Keep it"; onTapped: sure.open = false }
    }
    bar: [
        Column {
            width: parent.width; visible: root.now === "job" || root.now === "failed"; spacing: root.theme.px(8)
            Row {
                width: parent.width; spacing: root.theme.px(8)
                Column {
                    width: parent.width - stop.width - parent.spacing; anchors.verticalCenter: parent.verticalCenter; spacing: root.theme.px(8)
                    Line { width: parent.width; text: Words.step(root.job) + (root.job && root.job.step === "downloading" && root.job.size > 0 ? " of " + Words.size(root.job.size) : ""); size: 15; strong: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
                    Progress { width: parent.width; visible: root.now === "job"; value: root.job ? root.job.done : 0 }
                    Line { width: parent.width; visible: root.now === "failed"; text: root.job ? root.job.error : ""; size: 14; color: Theme.danger; maximumLineCount: 4; elide: Text.ElideRight }
                }
                PillButton { id: stop; anchors.verticalCenter: parent.verticalCenter; label: root.now === "failed" ? "OK" : "Cancel"; onTapped: Store.act("cancel", root.info) }
            }
        },
        PillButton {
            visible: root.now === "" && root.missing === ""; width: parent.width; strong: !root.tooBig; enabled: !root.tooBig && (root.info.kind !== "android" || Store.android.there === "ready")
            label: root.tooBig ? "Not enough room" : "Get" + (root.download > 0 ? ", " + Words.size(root.download) : ""); onTapped: Store.act("install", root.info)
        },
        PillButton { visible: root.now === "here" || root.now === "update"; width: (parent.width - parent.spacing) / 2; label: "Remove"; onTapped: sure.open = true },
        PillButton { visible: root.now === "update"; width: (parent.width - parent.spacing) / 2; strong: true; label: "Update"; onTapped: Store.act("update", root.info) },
        PillButton { visible: root.now === "here" || root.now === "own"; width: root.now === "own" ? parent.width : (parent.width - parent.spacing) / 2; strong: true; label: "Open"; onTapped: root.open() }
    ]
}
