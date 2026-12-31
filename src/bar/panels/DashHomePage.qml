import QtQuick
import Quickshell.Widgets
import "../"
import "../../"

// What plays, the days ahead, and the timer, alarms and stopwatch.
PanelPage {
    id: root
    objectName: "dashHome"
    readonly property real fade: root.panel ? root.panel.fade : 1

    Item {
        width: root.width
        height: cards.height
        Item {
            id: cards
            readonly property real unit: (width - 2 * root.gap) / 3.1
            readonly property real tall: Math.max(root.theme.px(222), player.implicitHeight, month.implicitHeight, clock.implicitHeight)
            width: parent.width; height: tall
            opacity: root.fade
            HomePlayer {
                id: player
                width: cards.unit * 1.05; height: cards.tall
                live: root.shown
            }
            HomeMonth {
                id: month
                x: player.width + root.gap
                width: cards.unit; height: cards.tall
                live: root.shown
            }
            HomeClock {
                id: clock
                x: month.x + month.width + root.gap
                width: cards.unit * 1.05; height: cards.tall
                live: root.shown
            }
        }

        // The cover and the title lie on the player's card. They come from the
        // bar when the dashboard opens; going from page to page they are part
        // of the page.
        Item {
            id: carried
            anchors.fill: parent
            readonly property bool isBarPanel: true
            readonly property real clock: root._own
            readonly property var  entry: root.entry
            signal arriving()
            Connections { target: root; function onArriving() { if (root._own < 90) carried.arriving() } }
            BarPart {
                anchors.fill: parent
                Loader {
                    active: root.panel !== null
                    sourceComponent: Item {
                        DashFlyer {
                            id: cover
                            objectName: "dashCover"
                            panel: root.panel; slot: player.coverSlot; from: "barCover"
                            same: player.same
                            scale: 1 - 0.14 * cover.calm
                            opacity: player.has ? 1 - 0.25 * cover.calm : root.fade
                            property real rested: player.playing || !player.has || Motion.reduced ? 0 : 1
                            Behavior on rested { MotionMove { role: "state"; curve: Motion.defaultSpatial } }
                            readonly property real calm: cover.rested * cover.t
                            ClippingRectangle {
                                anchors.fill: parent
                                radius: root.theme.px(5 + 7 * cover.t)
                                color: Theme.surfaceHigh
                                BarIcon {
                                    anchors.centerIn: parent
                                    name: "music"; size: parent.width * (0.65 - 0.27 * cover.t); color: Theme.textSecondary
                                    visible: art.status !== Image.Ready
                                }
                                Image {
                                    id: art
                                    anchors.fill: parent
                                    source: player.art
                                    sourceSize: Qt.size(root.theme.px(152), root.theme.px(152))
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true; mipmap: true
                                }
                            }
                        }
                        DashFlyer {
                            id: name
                            objectName: "dashTitle"
                            panel: root.panel; slot: player.titleSlot; from: "barTitle"
                            same: player.same
                            opacity: player.has ? 1 : root.fade
                            // 13 in the bar, 15 here.
                            readonly property real size: 13 / 15 + 2 / 15 * name.t
                            BarText {
                                y: (parent.height - height * name.size) / 2
                                k: root.theme.scale
                                width: name.width / name.size + root.theme.px(3)   // the letters are not quite as wide at every size
                                scale: name.size; transformOrigin: Item.TopLeft
                                text: player.title; textFormat: Text.PlainText
                                font.pixelSize: root.theme.fs(15)
                                font.weight: name.t < 0.12 ? Font.Medium : Font.DemiBold
                                color: Theme.textPrimary; elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
