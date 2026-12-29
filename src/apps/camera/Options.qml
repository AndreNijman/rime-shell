import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import "../../"
import "../../mobile"
import "../kit"
import "camera.js" as Cam

// What is set now and then, on a card from the bottom that follows the finger.
// `about` is "all", "mic" or "looks".
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var camera: null
    property var keep: null
    property string about: ""
    readonly property bool open: root.about !== ""
    property string _shown: "all"
    onAboutChanged: { if (root.about !== "") { root._shown = root.about; view.contentY = root.about === "all" && root.camera.mode === "video" ? Math.min(films.y, Math.max(0, view.contentHeight - view.height)) : 0; slide.run(1) } else slide.run(0) }
    visible: slide.value > 0.002
    readonly property bool moving: slide.running
    readonly property bool fine: root.camera.finest > 1080 && root.camera.lines > 1080 && root.camera.filmAspect === "16:9"
    function close() { root.about = "" }

    Glide { id: slide; role: "release" }
    Rectangle { anchors.fill: parent; color: PhoneLook.veil; opacity: 0.6 * Math.max(0, Math.min(1, slide.value)); MouseArea { anchors.fill: parent; enabled: root.open; onClicked: root.close() } }
    Rectangle {
        id: card
        readonly property real over: root.theme.px(PhoneLook.corner.card)
        width: parent.width; height: Math.min(root.height * 0.82, top.height + column.implicitHeight + root.theme.px(PhoneLook.pad)) + over
        y: root.height - (height - over) * slide.value
        radius: over; color: PhoneLook.page
        MouseArea { anchors.fill: parent }
        Item {
            id: top
            width: parent.width; height: root.theme.px(64)
            Line { x: root.theme.px(PhoneLook.inset); anchors.verticalCenter: parent.verticalCenter; text: root._shown === "mic" ? "Microphone" : root._shown === "looks" ? "Looks" : "Camera"; size: PhoneLook.text.card }
            PillButton { anchors { right: parent.right; rightMargin: root.theme.px(PhoneLook.edge); verticalCenter: parent.verticalCenter } small: true; label: "Done"; onTapped: root.close() }
            DragHandler {
                target: null; xAxis.enabled: false
                onActiveTranslationChanged: if (active) slide.hold(Math.min(1, 1 - activeTranslation.y / Math.max(1, card.height - card.over)))
                onActiveChanged: if (!active) { if (centroid.velocity.y > 500 || slide.value < 0.6 && centroid.velocity.y > -200) root.close(); else slide.run(1) }
            }
        }
        Flickable {
            id: view
            anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: card.over }
            clip: true; contentHeight: column.implicitHeight + root.theme.px(PhoneLook.pad); boundsBehavior: Flickable.StopAtBounds; interactive: contentHeight > height
            Column {
                id: column
                x: root.theme.px(PhoneLook.inset); width: view.width - 2 * x

                // ── Everything ──────────────────────────────────────────────
                Column {
                    width: parent.width; visible: root._shown === "all"
                    component Pick: Item {
                        id: pick
                        property string label: ""
                        property alias options: words.options
                        property alias value: words.value
                        signal chosen(var value)
                        property string about: ""           // what the chosen one means
                        width: parent.width; height: root.theme.px(86) + (meaning.visible ? meaning.height + root.theme.px(PhoneLook.gap) : 0)
                        RowGround { id: ground }
                        Line { x: ground.end; y: root.theme.px(PhoneLook.edge); text: pick.label; wrapMode: Text.NoWrap }
                        Choice { id: words; x: ground.end; y: root.theme.px(84) - height; size: PhoneLook.text.small; onChosen: v => { Haptics.play("tick"); pick.chosen(v) } }
                        Line { id: meaning; visible: pick.about !== ""; x: ground.end; y: root.theme.px(80); width: parent.width - 2 * x; text: pick.about; size: PhoneLook.text.small; quiet: true }
                    }
                    Group {
                        width: parent.width
                        Pick { label: "Shape of photos"; options: Cam.PHOTO_SHAPES; value: root.camera.aspect; onChosen: v => root.camera.aspect = v }
                        Pick { label: "Phone is held"; options: [{ value: 0, name: "Upright" }, { value: 270, name: "On its left" }, { value: 90, name: "On its right" }]; value: root.camera.turn; onChosen: v => root.camera.turn = v }
                        Pick {
                            visible: root.camera.formats.length > 1; label: "Kind of photo"
                            options: Cam.FORMATS.filter(f => root.camera.formats.includes(f.value)); value: root.camera.formats.includes(root.camera.format) ? root.camera.format : "jpg"
                            about: (options.find(f => f.value === value) || { about: "" }).about; onChosen: v => root.camera.format = v
                        }
                        Pick { label: "Keep a RAW too"; options: Cam.RAWS; value: root.camera.raw; about: (options.find(f => f.value === value) || { about: "" }).about; onChosen: v => root.camera.raw = v }
                    }
                    Section { id: films; width: parent.width; text: "Video" }
                    Group {
                        width: parent.width
                        Pick { label: "Shape of films"; options: Cam.FILM_SHAPES; value: root.camera.filmAspect; onChosen: v => root.camera.filmAspect = v }
                        SwitchRow { width: parent.width; label: "Steady"; detail: root.fine ? "Not in 4K: there only the lens steadies" : "Takes the shake out, and a little off the edges"; on: root.camera.steady; onTapped: root.camera.steady = !root.camera.steady }
                        Pick { visible: root.camera.finest > 1080 && root.camera.filmAspect === "16:9"; label: "Size"; options: [{ value: 1080, name: "1080p" }, { value: 2160, name: "4K" }]; value: root.camera.lines; onChosen: v => root.camera.lines = v }
                        Pick { visible: !root.fine; label: "Pictures a second"; options: [{ value: 30, name: "30" }, { value: 60, name: "60" }].concat(root.camera.quickest >= 120 ? [{ value: 120, name: "Slow" }] : []); value: root.camera.rate; onChosen: v => root.camera.rate = v }
                        Pick { label: "Time lapse"; options: Cam.LAPSES.map(n => ({ value: n, name: n === 1 ? "Off" : n + "×" })); value: root.camera.lapse; onChosen: v => root.camera.lapse = v }
                        Row2 { width: parent.width; label: "Microphone"; end: root.camera.mic === "off" ? "Off" : root.camera.mic === "" ? "Usual" : (root.camera.mics.find(m => m.id === root.camera.mic) || { title: "Not connected" }).title; onTapped: { view.contentY = 0; root._shown = "mic" } }
                    }
                    Section { width: parent.width; text: "Looks" }
                    Group {
                        width: parent.width
                        Row2 { width: parent.width; label: "Add or remove looks"; end: root.camera.looks.filter(l => l.own).length || ""; onTapped: { view.contentY = 0; root._shown = "looks" } }
                    }
                    Section { width: parent.width; text: "On the picture" }
                    Group {
                        width: parent.width
                        SwitchRow { width: parent.width; label: "Lines in thirds"; on: root.keep.grid; onTapped: root.keep.grid = !root.keep.grid }
                        SwitchRow { width: parent.width; label: "How bright it is"; detail: "A chart from dark to light"; on: root.keep.counts; onTapped: root.keep.counts = !root.keep.counts }
                        SwitchRow { width: parent.width; label: "Stripes where it is too bright"; on: root.keep.zebra; onTapped: root.keep.zebra = !root.keep.zebra }
                        SwitchRow { width: parent.width; label: "Colour what is in focus"; on: root.keep.peaking; onTapped: root.keep.peaking = !root.keep.peaking }
                    }
                }

                // ── The microphone ──────────────────────────────────────────
                Column {
                    width: parent.width; visible: root._shown === "mic"
                    Group {
                        width: parent.width
                        Row2 { width: parent.width; opens: false; label: "The usual one"; mark: root.camera.mic === "" ? "check" : ""; onTapped: root.camera.mic = "" }
                        Repeater {
                            model: root.camera.mics
                            Row2 {
                                required property var modelData
                                width: parent.width; opens: false; label: modelData.title; detail: Cam.hears(modelData); mark: root.camera.mic === modelData.id ? "check" : ""
                                onTapped: root.camera.mic = modelData.id
                            }
                        }
                        Row2 { width: parent.width; opens: false; label: "None"; detail: "Films without sound"; mark: root.camera.mic === "off" ? "check" : ""; onTapped: root.camera.mic = "off" }
                    }
                    Note { width: parent.width; topPadding: root.theme.px(PhoneLook.gap); text: "A pair of earbuds that sends left and right by themselves records what you hear, where you hear it: listen with headphones." }
                    Section { width: parent.width; text: "Sound comes late" }
                    Group {
                        width: parent.width
                        SwitchRow { width: parent.width; label: "Match it by itself"; detail: Cam.matched(root.camera.mics, root.camera.mic, root.camera.lates); on: root.camera.matching; onTapped: root.camera.matching = !root.camera.matching }
                    }
                    Item {
                        width: parent.width; height: root.theme.px(96 + PhoneLook.gap)
                        Line { y: root.theme.px(PhoneLook.gap); anchors.horizontalCenter: parent.horizontalCenter; text: Cam.nearest(Cam.SHIFTS, root.camera.micShift).name; size: PhoneLook.text.heading }
                        Ruler { anchors.bottom: parent.bottom; width: parent.width; name: "How late the sound comes"; steps: Cam.SHIFTS; value: root.camera.micShift; onMoved: v => root.camera.micShift = v }
                    }
                    Line { width: parent.width; text: root.camera.matching ? "Only for what still sounds late to you. It comes on top of what is matched." : "The delay a microphone reports is taken off already. This is for one that reports it wrong."; size: PhoneLook.text.small; quiet: true }
                }

                // ── Looks from a file ───────────────────────────────────────
                Column {
                    width: parent.width; visible: root._shown === "looks"
                    Loader {
                        width: parent.width; active: root._shown === "looks" && root.visible
                        sourceComponent: Column {
                            id: own
                            readonly property var packs: Cam.packs(root.camera.looks, []).filter(p => p !== "")
                            property string leaving: ""         // the pack that is asked about
                            Connections { target: root.camera; function onNotAdded(wrong) { why.text = wrong.charAt(0).toUpperCase() + wrong.slice(1) + "." } }
                            FolderListModel { id: files; folder: "file://" + Quickshell.env("HOME") + "/Downloads"; nameFilters: ["*.cube", "*.CUBE", "*.zip", "*.ZIP"]; showDirs: false }
                            Group {
                                width: parent.width; visible: files.count > 0
                                Repeater {
                                    model: files
                                    Row2 {
                                        required property string fileName
                                        required property url fileUrl
                                        readonly property bool zip: /\.zip$/i.test(fileName)
                                        width: parent.width; opens: false; label: fileName.replace(/\.(cube|zip)$/i, ""); detail: zip ? "All the looks in this zip" : "In Downloads"; dim: root.camera.adding; ending: Symbol { glyph: "plus" }
                                        onTapped: if (!root.camera.adding) { why.text = "Reading it…"; root.camera.addLooks(fileUrl) }
                                    }
                                }
                            }
                            Line { id: why; topPadding: root.theme.px(PhoneLook.gap); width: parent.width; visible: text !== ""; size: PhoneLook.text.small }
                            Line { topPadding: root.theme.px(PhoneLook.gap); width: parent.width; quiet: files.count > 0; size: files.count > 0 ? PhoneLook.text.small : PhoneLook.text.row
                                   text: files.count > 0 ? "They go on photos and films as they are taken. A look made for log video is fitted to these pictures if its name says log." : "Save a look as a .cube file, or a whole .zip of them, in Downloads and it shows up here." }
                            Section { width: parent.width; text: "On this phone"; visible: own.packs.length > 0 }
                            Group {
                                width: parent.width; visible: own.packs.length > 0
                                Repeater {
                                    model: own.packs
                                    Row2 {
                                        id: pack
                                        required property string modelData
                                        readonly property int many: root.camera.looks.filter(l => l.pack === pack.modelData).length
                                        readonly property bool asked: own.leaving === pack.modelData
                                        width: parent.width; leads: false; label: pack.modelData; detail: pack.many === 1 ? "1 look" : pack.many + " looks"
                                        ending: PillButton {
                                            small: true; danger: true; anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                                            glyph: pack.asked ? "" : "bin"; label: pack.asked ? "Remove " + pack.many : ""; name: (pack.asked ? "Really remove " : "Remove ") + pack.modelData
                                            onTapped: if (pack.asked) { own.leaving = ""; root.camera.removePack(pack.modelData) } else own.leaving = pack.modelData
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
