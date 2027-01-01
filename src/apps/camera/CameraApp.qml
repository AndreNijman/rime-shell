import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Rime.Camera
import "../../"
import "../../mobile"
import "../kit"
import "camera.js" as Cam

// The Camera app: the live picture on a card, and under it, where a thumb is,
// the looks or the settings of the way of taking pictures that is chosen, those
// ways, and the shutter. The camera is let go of whenever nobody is looking.
FocusScope {
    id: app
    readonly property ThemeSet theme: Phone.theme
    property bool inFront: true
    readonly property alias camera: cam
    readonly property alias finder: finder
    readonly property alias options: options
    readonly property alias viewer: viewer
    readonly property bool film: cam.mode === "video"
    // Not bindings on the camera: they would change it while what is shown is still being worked out from it.
    onFilmChanged: Qt.callLater(() => { cam.hearing = app.film })
    readonly property bool moving: options.moving || viewer.moving || shape.running
    property string tray: "usual"       // or "looks", where they are not what is usual, "strength" or "shape"
    readonly property string aspect: app.film ? cam.filmAspect : cam.aspect
    readonly property real tall: Cam.ratio(app.aspect)
    // Such a picture takes the room of the looks too, and they come over it when they are asked for.
    readonly property bool big: app.tall > 1.51
    property int count: 0               // seconds until the photo

    function back() {
        if (options.open) options.close()
        else if (viewer.open) viewer.open = false
        else if (app.count > 0) app.count = 0
        else if (app.tray !== "usual") app.tray = "usual"
        else return false
        return true
    }
    function say(text) { words.text = text; notice.opacity = 1; hide.interval = 2200 + text.length * 45; hide.restart() }
    function go(mode) {
        if (cam.filming || app.count > 0 || mode === cam.mode) return
        // What was set for one picture ends there, by hand or by a touch.
        cam.shutter = 0; cam.iso = 0; cam.kelvin = 0; cam.distance = -1
        finder.around()
        Haptics.play("tick")
        app.tray = "usual"; cam.mode = mode
    }
    function press() {
        if (cam.filming) { Haptics.play("click"); return cam.stopFilm() }
        if (app.count > 0) { app.count = 0; return }
        if (!cam.ready || viewer.open || cam.progress >= 0 || lamp.busy) return
        options.close()
        if (app.tray === "shape") app.tray = "usual"
        if (keep.timer > 0) { app.count = keep.timer; return }
        app.take()
    }
    function take() { Haptics.play("click"); if (app.film) cam.startFilm(); else lamp.shoot() }
    // Opened with a file of looks.
    Component.onCompleted: if (Quickshell.env("RIME_CAMERA_LOOKS")) cam.addLooks(Quickshell.env("RIME_CAMERA_LOOKS"))
    Timer { interval: 1000; repeat: true; running: app.count > 0; onTriggered: { app.count--; if (app.count === 0) app.take(); else Haptics.play("tick") } }
    onInFrontChanged: if (!app.inFront) app.count = 0

    Camera {
        id: cam
        active: app.inFront && !viewer.open
        counting: keep.counts
        onTook: finder.blink()
        onFailed: why => app.say(why)
        onLooksAdded: what => {
            app.say(Cam.added(what))
            if (what.first !== "") { cam.strength = 1; cam.look = what.first; looks.find() }
            options.close(); app.tray = app.big || cam.mode === "long" || cam.mode === "pro" ? "looks" : "usual"
        }
        onNotAdded: why => { if (!options.open) app.say("Nothing was added: " + why + ".") }
        onSaved: (path, kind) => {
            if (kind === "film" || Cam.strange(path)) posters.again(path.split("/").pop())
            if (kind === "film" && cam.late > 0) app.say("Saved. " + cam.late + " pictures of it came too late.")
        }
    }
    // Kept from one day to the next. What is set by hand for one picture is not.
    Settings { id: keep; camera: cam }
    Lamp { id: lamp; camera: cam; film: app.film; flash: keep.flash }
    readonly property alias lamp: lamp
    FolderListModel {
        id: files
        folder: "file://" + cam.folder; nameFilters: Cam.PICTURES; showDirs: false; sortField: FolderListModel.Name; sortReversed: true
        // A folder that isn't there is not looked at again by itself.
    }
    Connections { target: cam; function onSaved() { if (files.count === 0) { files.folder = "file:///"; files.folder = "file://" + cam.folder } } }
    Posters { id: posters; folder: cam.folder }

    Shortcut { sequences: ["Alt+Left", "Back", "Escape"]; context: Qt.ApplicationShortcut; onActivated: app.back() }
    Shortcut { sequences: ["Space", "Return", "Camera"]; autoRepeat: false; onActivated: app.press() }

    Rectangle { anchors.fill: parent; color: PhoneLook.page }

    Item {
        id: page
        // A window on a desktop is wider than a phone; the app is not.
        readonly property real most: app.theme.px(480)
        width: Math.min(parent.width, most); height: parent.height; anchors.horizontalCenter: parent.horizontalCenter

        // ── Above the picture ───────────────────────────────────────────────
        Item {
            id: top
            z: 1
            width: parent.width; height: app.theme.px(56)
            Round {
                x: timer.x + timer.width + app.theme.px(2); anchors.verticalCenter: parent.verticalCenter; visible: lamp.helps && !cam.filming; height: app.theme.px(48); width: Math.max(height, implicitWidth); turn: cam.turn
                plain: !on_; on_: app.film ? lamp.light : keep.flash === "on"; glyph: "bolt"; label: app.film || keep.flash === "off" ? "" : keep.flash === "on" ? "On" : "Auto"
                name: app.film ? lamp.light ? "Light off" : "Light on" : "Flash, " + keep.flash
                onTapped: { Haptics.play("tick"); if (app.film) lamp.light = !lamp.light; else keep.flash = Cam.next(Cam.FLASHES, keep.flash) }
            }
            Round { id: timer; x: app.theme.px(PhoneLook.edge) - app.theme.px(6); anchors.verticalCenter: parent.verticalCenter; visible: !cam.filming; height: app.theme.px(48); turn: cam.turn; plain: true; glyph: "timer"; name: "Timer, " + (keep.timer > 0 ? keep.timer + " seconds" : "off"); label: keep.timer > 0 ? keep.timer : ""; width: implicitWidth
                    onTapped: { Haptics.play("tick"); keep.timer = Cam.next(Cam.TIMERS, keep.timer) } }
            Round { anchors { right: parent.right; rightMargin: app.theme.px(PhoneLook.edge); verticalCenter: parent.verticalCenter } visible: !cam.filming; plain: true; turn: cam.turn; glyph: "sliders"; name: "Settings"; width: implicitWidth; onTapped: options.about = "all" }
            Round {
                readonly property var is: (app.film ? Cam.FILM_SHAPES : Cam.PHOTO_SHAPES).find(s => s.value === app.aspect) || { name: app.aspect }
                anchors { right: parent.right; rightMargin: app.theme.px(PhoneLook.edge) + app.theme.px(56); verticalCenter: parent.verticalCenter } visible: !cam.filming && app.count === 0
                plain: app.tray !== "shape"; on_: app.tray === "shape"; turn: cam.turn; label: is.name; name: "Shape, " + is.name; width: Math.max(height, implicitWidth); height: app.theme.px(44)
                onTapped: { Haptics.play("tick"); app.tray = app.tray === "shape" ? "usual" : "shape" }
            }
            // How long the film is, or what is out of the ordinary.
            Rectangle {
                visible: cam.filming; anchors.centerIn: parent; width: long_.width + 2 * app.theme.px(18); height: app.theme.px(40); radius: height / 2; color: PhoneLook.block
                Line { id: long_; anchors.centerIn: parent; text: Cam.time(cam.filmed); weight: 600; color: PhoneLook.blockInk; font.features: ({ "tnum": 1 }) }
            }
            Line {
                visible: !cam.filming; anchors.centerIn: parent; size: PhoneLook.text.small; quiet: true
                text: [app.film && cam.lapse > 1 ? "Time lapse " + cam.lapse + "×" : app.film && cam.rate >= 120 && cam.quickest >= 120 ? "Slow motion, no sound" : "", !app.film && cam.raw !== "" ? "RAW" : "", cam.mode === "photo" && cam.ready && cam.now.dark ? "Dark: try Night" : ""].filter(s => s).join("  ·  ")
            }
        }

        // ── The picture ─────────────────────────────────────────────────────
        Item {
            id: room
            anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: tray.over ? modes.top : tray.top; bottomMargin: app.theme.px(PhoneLook.gap) }
        }
        Finder {
            id: finder
            readonly property real wide: Math.min(room.width - 2 * app.theme.px(PhoneLook.edge), room.height / app.tall)
            // It becomes another shape in one movement, and is there at once the first time.
            property real w: wide
            property real h: wide * app.tall
            Behavior on w { enabled: app._laid && !Motion.reduced; Soft { id: shape; duration: Motion.softTab } }
            Behavior on h { enabled: app._laid && !Motion.reduced; Soft { duration: Motion.softTab } }
            width: w; height: h
            x: (room.width - w) / 2; y: room.y + (Math.max(0, room.height - h)) / 2
            camera: cam; turn: cam.turn; grid: keep.grid; counts: keep.counts; zebra: keep.zebra; peaking: keep.peaking
            onSideways: by => app.go(Cam.beside(cam.mode, by))
            covered: tray.over && tray.visible ? Math.max(0, y + h - tray.y + app.theme.px(PhoneLook.gap)) : 0
            onMic: options.about = "mic"

            // The look's own button, where the row of them is not there anyway.
            PillButton {
                id: look
                visible: app.tray !== "looks" && app.tray !== "shape" && !cam.filming && cam.ready && (app.big || cam.mode === "long" || cam.mode === "pro")
                anchors { right: parent.right; bottom: parent.bottom; margins: app.theme.px(PhoneLook.edge) }
                // Above the zooms, where a narrow picture has no room beside them.
                anchors.bottomMargin: app.theme.px(PhoneLook.edge) + (finder.width < app.theme.px(340) ? app.theme.px(48 + PhoneLook.tight) : 0)
                height: app.theme.px(48); width: height; rotation: -cam.turn; fill: cam.look !== "" ? PhoneLook.pageButton : PhoneLook.page; ink: cam.look !== "" ? PhoneLook.pageButtonInk : PhoneLook.pageInk
                glyph: "looks"; name: "Looks"; onTapped: app.tray = "looks"
            }
            Text {
                anchors.centerIn: parent; visible: app.count > 0; text: app.count
                font.family: PhoneLook.font; font.weight: 600; font.pixelSize: app.theme.fs(140); color: PhoneLook.overPicture; style: Text.Outline; styleColor: PhoneLook.wordEdge
                rotation: -cam.turn
            }
        }

        // ── Under it: looks, or what this way of taking pictures needs ──────
        Rectangle {
            id: tray
            z: 1
            // Not over the picture while its shape is chosen: all of it is to be seen.
            readonly property bool over: app.big && tray.what !== "shape"
            readonly property string what: cam.filming || app.count > 0 ? "" : app.tray === "shape" ? "shape" : app.tray === "strength" ? "strength" : app.tray === "looks" ? "looks" : cam.mode === "pro" ? "pro" : cam.mode === "long" ? "long" : app.big ? "" : "looks"
            anchors { bottom: modes.top; bottomMargin: tray.over ? app.theme.px(PhoneLook.gap) : 0; left: parent.left; right: parent.right }
            height: app.theme.px(118) + (tray.what === "looks" ? looks.height - app.theme.px(92) : 0); color: tray.over ? PhoneLook.page : "transparent"
            visible: tray.what !== ""
            MouseArea { anchors.fill: parent }
            Looks {
                id: looks
                onVisibleChanged: Qt.callLater(() => { cam.tiles = looks.visible })
                Component.onCompleted: cam.tiles = looks.visible
                visible: tray.what === "looks"; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                camera: cam; liked: keep.liked
                onStrength: app.tray = "strength"
                onMore: options.about = "looks"
            }
            Column {
                visible: tray.what === "shape"; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: app.theme.px(PhoneLook.tight)
                Line { anchors.horizontalCenter: parent.horizontalCenter; text: app.film ? "Shape of films" : "Shape of photos"; size: PhoneLook.text.small; quiet: true }
                Choice { anchors.horizontalCenter: parent.horizontalCenter; options: app.film ? Cam.FILM_SHAPES : Cam.PHOTO_SHAPES; value: app.aspect; onChosen: v => { Haptics.play("tick"); if (app.film) cam.filmAspect = v; else cam.aspect = v } }
            }
            Manual { visible: tray.what === "pro"; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter } camera: cam }
            Column {
                visible: tray.what === "long"; anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                Choice { anchors.horizontalCenter: parent.horizontalCenter; options: [{ value: false, name: "Smooth water" }, { value: true, name: "Light trails" }]; value: cam.trails; onChosen: v => { Haptics.play("tick"); cam.trails = v } }
                Choice { anchors.horizontalCenter: parent.horizontalCenter; options: Cam.SECONDS.map(n => ({ value: n, name: n + (n === cam.seconds ? " s" : "") })); value: cam.seconds; onChosen: v => { Haptics.play("tick"); cam.seconds = v } }
            }
            Item {
                id: strong
                visible: tray.what === "strength"; anchors { fill: parent; leftMargin: app.theme.px(PhoneLook.edge); rightMargin: app.theme.px(PhoneLook.edge) }
                readonly property var look: cam.looks.find(l => l.id === cam.look) || { id: "", name: "", own: false }
                PillButton { id: done; anchors.verticalCenter: said.verticalCenter; small: true; label: "Done"; onTapped: app.tray = app.big || cam.mode === "long" || cam.mode === "pro" ? "looks" : "usual" }
                Line { id: said; y: app.theme.px(14); anchors { left: done.right; leftMargin: app.theme.px(PhoneLook.gap) } width: Math.max(0, strong.width - 2 * done.width - app.theme.px(76)); text: strong.look.name + ", " + Math.round(cam.strength * 100) + "%"; wrapMode: Text.NoWrap; elide: Text.ElideMiddle }
                PillButton {
                    readonly property bool on: keep.liked.includes(strong.look.id)
                    anchors { right: gone.visible ? gone.left : parent.right; rightMargin: gone.visible ? app.theme.px(PhoneLook.tight) : 0; verticalCenter: said.verticalCenter } small: true
                    glyph: on ? "hearted" : "heart"; name: on ? "Don't keep it under Liked" : "Keep it under Liked"; onTapped: { Haptics.play("tick"); keep.liked = Cam.like(keep.liked, strong.look.id) }
                }
                PillButton { id: gone; visible: strong.look.own; anchors { right: parent.right; verticalCenter: said.verticalCenter } small: true; glyph: "bin"; name: "Take this look away"; onTapped: { cam.removeLook(cam.look); app.tray = "usual" } }
                Ruler { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: app.theme.px(PhoneLook.tight) } name: "How strong the look is"; steps: Cam.STRENGTHS; value: cam.strength; onMoved: v => cam.strength = v }
            }
        }

        Item {
            id: modes
            z: 1
            width: parent.width; height: app.theme.px(48); anchors { bottom: foot.top }
            opacity: cam.filming || app.count > 0 ? 0 : 1; enabled: opacity > 0.5
            Behavior on opacity { NumberAnimation { duration: Motion.state } }
            Choice { anchors.horizontalCenter: parent.horizontalCenter; options: Cam.MODES.map(m => ({ value: m.id, name: m.name })); value: cam.mode; onChosen: v => app.go(v) }
        }

        // ── The shutter, the last picture, the other side ───────────────────
        Item {
            id: foot
            width: parent.width; height: app.theme.px(108); anchors.bottom: parent.bottom
            Shutter { anchors.centerIn: parent; film: app.film; going: cam.filming || app.count > 0; progress: cam.progress; enabled: cam.ready; onTapped: app.press() }
            Item {
                id: last
                anchors { left: parent.left; leftMargin: app.theme.px(PhoneLook.section); verticalCenter: parent.verticalCenter }
                width: app.theme.px(60); height: width
                visible: files.count > 0 && !cam.filming
                readonly property string file: files.count > 0 ? files.get(0, "fileName") : ""
                scale: open.pressed && !Motion.reduced ? 0.96 : 1
                Behavior on scale { Soft { duration: open.pressed ? Motion.softPress : Motion.softLift } }
                Rectangle { anchors.fill: parent; color: PhoneLook.pageRaised }
                Image {
                    anchors.fill: parent; rotation: -cam.turn
                    source: last.file === "" ? "" : Cam.film(last.file) || Cam.strange(last.file) ? posters.of(last.file) : "file://" + cam.folder + "/" + last.file
                    asynchronous: true; retainWhileLoading: true; autoTransform: true; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(240, 240)
                }
                Mask { corner: last.width / 2 }
                Rectangle { anchors { fill: parent; margins: -app.theme.px(4) } radius: width / 2; color: "transparent"; visible: cam.developing > 0; border { width: app.theme.px(2); color: PhoneLook.pageSecond } }
                Accessible.role: Accessible.Button; Accessible.name: "The last picture" + (cam.developing > 0 ? ", one is being made" : ""); Accessible.onPressAction: viewer.open = true
                MouseArea { id: open; anchors { fill: parent; margins: -app.theme.px(6) } onClicked: { app.count = 0; viewer.open = true } }
            }
            Round {
                anchors { right: parent.right; rightMargin: app.theme.px(PhoneLook.section); verticalCenter: parent.verticalCenter }
                height: app.theme.px(60); solid: true; turn: cam.turn; visible: !cam.filming; glyph: "flip"; name: cam.front ? "Use the back camera" : "Use the front camera"
                onTapped: { Haptics.play("tick"); if (!cam.front && cam.zoom < 1) cam.zoom = 1; cam.front = !cam.front }
            }
        }
    }
    property bool _laid: false
    Timer { interval: 300; running: true; onTriggered: app._laid = true }

    Rectangle {
        id: notice
        x: app.theme.px(PhoneLook.edge); y: app.theme.px(PhoneLook.tight); width: parent.width - 2 * x; height: words.height + 2 * app.theme.px(PhoneLook.pad); radius: app.theme.px(PhoneLook.corner.note)
        color: PhoneLook.pageHigh; opacity: 0; visible: opacity > 0; z: 2
        Behavior on opacity { NumberAnimation { duration: Motion.fadeIn } }
        Line { id: words; x: app.theme.px(PhoneLook.pad); y: x; width: parent.width - 2 * x }
        Timer { id: hide; onTriggered: notice.opacity = 0 }
        MouseArea { anchors.fill: parent; onClicked: notice.opacity = 0 }
        Accessible.role: Accessible.AlertMessage; Accessible.name: words.text
    }
    Viewer { id: viewer; anchors.fill: parent; files: files; posters: posters; onSay: w => app.say(w) }
    Options { id: options; anchors.fill: parent; camera: cam; keep: keep }
    // The flash of the camera in front: warm rather than blue, as skin is.
    Rectangle { anchors.fill: parent; visible: lamp.glow; color: "#fff4e6" }
}
