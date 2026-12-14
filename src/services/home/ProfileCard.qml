import QtQuick
import QtQuick.Effects
import Quickshell.Io
import "../../"
import "../../components"

// Profile card — circular avatar, username, window manager, uptime.

StatCard {
    id: root
    padding: 0

    property string avatarPath: ""

    property string _user:   ""
    property string _wm:     ""
    property string _uptime: ""

    Process {
        command: ["bash", "-c", "echo $USER"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                if (line.trim() !== "") root._user = line.trim()
            }
        }
    }

    Process {
        command: ["bash", "-c", "echo ${XDG_CURRENT_DESKTOP:-Hyprland}"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                if (line.trim() !== "") root._wm = line.trim()
            }
        }
    }

    // Uptime is read from /proc/uptime. It was `uptime -p` piped through four
    // seds, seven processes every minute for as long as the shell ran once the
    // Dashboard had opened (the page stays loaded). Now it is a file read, made
    // only while the card is on screen and again the moment it is shown.
    readonly property bool _live: visible && (root.Window.window ? root.Window.window.visible : false)
    on_LiveChanged: if (_live) uptimeFile.reload()

    // The text `uptime -p | sed …` printed with procps-ng 4.0.6: decades,
    // years and weeks spelled out, then d, h, and minutes always ("1h 0m",
    // "0m"). Each unit is taken whole from what the larger ones left.
    function _prettyUptime(seconds) {
        let s = Math.floor(seconds)
        const parts = []
        const units = [[315360000, " decade"], [31536000, " year"], [604800, " week"],
                       [86400, "d"], [3600, "h"]]
        for (const u of units) {
            const n = Math.floor(s / u[0])
            s -= n * u[0]
            if (n > 0)
                parts.push(n + u[1] + (u[1].charAt(0) === " " && n > 1 ? "s" : ""))
        }
        parts.push(Math.floor(s / 60) + "m")
        return parts.join(" ")
    }

    FileView {
        id: uptimeFile
        path: "/proc/uptime"
        onLoaded: {
            const secs = parseFloat(text())
            if (!isNaN(secs)) root._uptime = root._prettyUptime(secs)
        }
    }

    Timer {
        interval: 60000; running: root._live; repeat: true
        onTriggered: uptimeFile.reload()
    }

    Row {
        anchors {
            left:           parent.left;  leftMargin:  16
            right:          parent.right; rightMargin: 16
            verticalCenter: parent.verticalCenter
        }
        spacing: 18

        // Circular avatar
        Item {
            width: 72; height: 72
            anchors.verticalCenter: parent.verticalCenter

            Rectangle {
                id: avatarWell
                anchors.fill: parent
                radius: width / 2

                // The deep stop was a fixed #5082be while the near stop is the
                // accent, so the gradient only read as a gradient on a blue
                // wallpaper — on any other one it faded from the accent into an
                // unrelated blue. Darkening the accent keeps the intended
                // shading under every palette.
                readonly property color _deep: Qt.darker(Theme.active, 1.8)

                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.22) }
                    GradientStop { position: 1.0; color: Qt.rgba(avatarWell._deep.r, avatarWell._deep.g, avatarWell._deep.b, 0.14) }
                }
                border.color: Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b,0.22)
                border.width: 1
            }

            Rectangle {
                id: photoMask
                anchors.fill: parent
                radius: width / 2
                visible: false
                layer.enabled: true
            }

            Image {
                id: avatarImg
                anchors.fill: parent
                source:   root.avatarPath !== "" ? ("file://" + root.avatarPath) : ""
                fillMode: Image.PreserveAspectCrop
                smooth:   true
                // A path that does not load (a moved or unreadable picture)
                // shows the glyph below, not an empty circle.
                visible:  root.avatarPath !== "" && status === Image.Ready
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled:      true
                    maskSource:       photoMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin:  1.0
                }
            }

            Text {
                anchors.centerIn: parent
                text:           "󰀄"
                font.pixelSize: theme.fs(28)
                color:          Theme.active
                visible:        !avatarImg.visible
            }
        }

        // Text stats
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Text {
                text:           root._user
                font.pixelSize: theme.fs(17); font.weight: Font.DemiBold
                color:          Theme.active
            }

            Row {
                spacing: 8
                Text {
                    text: "󰣇"; font.pixelSize: theme.fs(12); color: Theme.active
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: root._wm; font.pixelSize: theme.fs(12)
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b,0.55)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                spacing: 8
                Text {
                    text: "󰔚"; font.pixelSize: theme.fs(12); color: Theme.active
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: root._uptime; font.pixelSize: theme.fs(12)
                    font.family: "JetBrains Mono"
                    color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b,0.55)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
