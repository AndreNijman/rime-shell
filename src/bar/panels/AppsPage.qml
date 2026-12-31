import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import "../"
import "../../"
import "../icons.js" as Icons

// Every app that is playing, each with its own volume.
PanelPage {
    id: root
    readonly property var streams: Pipewire.nodes.values.filter(n => n.audio !== null && n.isStream)
    // What a stream is stands in its properties, which come once it is tracked.
    readonly property var playing: root.streams.filter(n => n.ready && (n.properties["media.class"] || "") === "Stream/Output/Audio")
    PwObjectTracker { objects: root.shown ? root.streams : [] }

    PanelNote {
        width: root.contentWidth; big: true
        visible: root.playing.length === 0
        text: "Nothing is playing"
    }
    PanelList {
        id: list
        visible: root.playing.length > 0
        width: root.contentWidth
        spacing: root.theme.px(8)
        most: Math.min(root.theme.px(420), root.room)
        Repeater {
            model: ScriptModel { values: root.playing }
            BarCard {
                id: app
                required property var modelData
                readonly property var  about: app.modelData ? app.modelData.properties : ({})
                readonly property var  audio: app.modelData ? app.modelData.audio : null
                readonly property string name: app.about["application.name"] || (app.modelData ? app.modelData.description || app.modelData.name : "") || "Unknown"
                readonly property string what: app.about["media.name"] || ""
                width: list.width
                pad: root.theme.px(10); gap: root.theme.px(2)
                Item {
                    width: parent.width; height: root.theme.px(24)
                    Image {
                        id: face
                        x: root.theme.px(7); anchors.verticalCenter: parent.verticalCenter
                        width: root.theme.px(18); height: width
                        source: Quickshell.iconPath(app.about["application.icon-name"] || app.about["application.process.binary"] || "", true)
                        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                        visible: status === Image.Ready
                    }
                    BarIcon { visible: !face.visible; x: face.x; anchors.verticalCenter: parent.verticalCenter; name: "music"; size: root.theme.px(18); color: Theme.textSecondary }
                    BarText {
                        x: root.theme.px(44); height: parent.height; width: Math.min(implicitWidth, parent.width - x)
                        id: title
                        k: root.theme.scale; text: app.name; textFormat: Text.PlainText; font.weight: Font.DemiBold; color: Theme.textPrimary; elide: Text.ElideRight
                    }
                    BarText {
                        visible: app.what !== "" && app.what !== app.name && width > root.theme.px(30)
                        x: title.x + title.width + root.theme.px(8); height: parent.height; width: parent.width - x
                        k: root.theme.scale; text: app.what; textFormat: Text.PlainText; font.pixelSize: root.theme.fs(12); font.weight: Font.Normal; color: Theme.textSecondary; elide: Text.ElideRight
                    }
                }
                BarSlider {
                    width: parent.width
                    label: app.name; active: app.audio !== null; mutable: active
                    muted: active && app.audio.muted
                    value: active ? app.audio.volume : 0
                    art: Icons.volume(value > 0.5 ? 2 : value > 0 ? 1 : 0, muted)
                    onMoved: v => { if (active) { app.audio.volume = v; if (app.audio.muted && v > 0) app.audio.muted = false } }
                    onMuteToggled: if (active) app.audio.muted = !app.audio.muted
                }
            }
        }
    }
}
