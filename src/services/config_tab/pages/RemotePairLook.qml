import QtQuick
import "../../../"
import "../../"
import "../../../components"
import "../../../components/config"

// Pair a device in the new look (SettingsLook).
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0
    readonly property bool live: RemotePairingService.offerLive
    readonly property bool busy: RemotePairingService.pairing
    readonly property bool failed: RemotePairingService.pairError !== ""

    CfgSection {
        title: ""
        Item {
            width: parent.width
            height: Math.max(root.theme.px(276), words.implicitHeight + root.theme.px(40))
            Rectangle {
                id: paper
                x: root.theme.px(4)
                anchors.verticalCenter: parent.verticalCenter
                width: root.theme.px(236); height: width
                radius: root.theme.px(14)
                color: Theme.fixedLight
                // The last code stays, faint, until the next: it holds nothing
                // any more, and the box does not go empty.
                QrCode {
                    id: code
                    anchors.centerIn: parent
                    width: root.theme.px(220); height: width
                    payload: RemotePairingService.payload
                    opacity: root.live ? 1 : 0.07
                    Behavior on opacity { MotionFade {} }
                }
                Text {
                    anchors.centerIn: parent
                    opacity: root.live ? 0 : 1
                    text: root.busy ? "Making a code…" : root.failed ? "No code" : "This code has expired"
                    font.family: Theme.fontUi
                    font.pixelSize: root.theme.fs(13.5)
                    font.weight: Font.DemiBold
                    color: Theme.fixedDark
                    Behavior on opacity { MotionFade {} }
                }
            }
            Column {
                id: words
                anchors { left: paper.right; leftMargin: root.theme.px(28); right: parent.right; verticalCenter: parent.verticalCenter }
                Text {
                    text: "Scan this with your phone"
                    bottomPadding: root.theme.px(8)
                    font.family: Theme.fontUi; font.pixelSize: root.theme.fs(16); font.weight: Font.DemiBold
                    color: Theme.textPrimary
                }
                Repeater {
                    model: ["1.  Install Rime Remote on the phone.", "2.  Choose “Add a computer”.", "3.  Point the camera at the code."]
                    delegate: Text {
                        required property string modelData
                        text: modelData
                        width: words.width
                        wrapMode: Text.WordWrap
                        bottomPadding: root.theme.px(5)
                        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13.5)
                        color: SettingsLook.dim
                    }
                }
                Text {
                    topPadding: root.theme.px(11)
                    visible: !root.failed || root.live
                    text: root.live ? RemotePairingService.countdown : "0:00"
                    font.family: Theme.fontUi; font.pixelSize: root.theme.fs(40); font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    color: Theme.textPrimary
                    Accessible.role: Accessible.StaticText
                    Accessible.name: "Time left"
                }
                Text {
                    width: words.width
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: root.live ? "This much time is left. The code works for one device."
                        : root.busy ? "Asking for a new code." : root.failed ? SettingsLook.says(RemotePairingService.pairError)
                        : "Ask for a new code to pair a device."
                    font.family: Theme.fontUi; font.pixelSize: root.theme.fs(12.5)
                    color: SettingsLook.dim
                }
                Item { width: 1; height: root.theme.px(16) }
                CfgButton {
                    label: root.busy ? "Making a code…" : "New code"
                    art: "up"
                    turning: root.busy
                    enabled: !root.busy
                    onClicked: RemotePairingService.requestCode()
                }
            }
        }
    }

    CfgSection {
        title: "What is in the code"
        CfgRow { art: "lock"; label: "This computer's public key"; description: "The phone remembers it, so no other computer can pretend to be this one. The relay in between cannot read what passes through it." }
        CfgRow { art: "globe"; label: "Where to find this computer"; description: "Its addresses on your network, and a relay for when you are away." }
        CfgRow { art: "check"; label: "No files and no password"; description: "After three minutes, or after one device has used it, the code is worthless." }
    }
}
