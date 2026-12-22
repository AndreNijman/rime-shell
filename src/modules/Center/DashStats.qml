import QtQuick
import "../../"
import "../../components"
import "../../services/"

// Dashboard → Stats page.
//
// ── Gating ──────────────────────────────────────────────────────────────────
// `onScreen` must be driven by the OWNING WINDOW's visibility, not by this
// Item's own `visible`. An Item inside a hidden window still reports
// visible === true, so the previous `active: root.visible` bindings kept all six
// telemetry services polling for the rest of the session once the stats page had
// been selected even once — dashboard closed, screen off, session locked, it made
// no difference. That single binding was the largest idle cost in the shell.
//
// It defaults to false, deliberately: an unwired instantiation shows no data,
// which is immediately obvious, rather than silently draining the battery.
Item {
    id: root

    // Set by the owning window: "the stats page is genuinely in front of a user".
    property bool onScreen: false

    ServiceRef {
        service: CpuService
        active: root.onScreen
    }
    ServiceRef {
        service: MemService
        active: root.onScreen
    }
    ServiceRef {
        service: NetService
        active: root.onScreen
    }
    ServiceRef {
        service: DiskService
        active: root.onScreen
    }
    ServiceRef {
        service: GpuService
        active: root.onScreen
    }
    ServiceRef {
        service: CpuFreqService
        active: root.onScreen
    }
    ServiceRef {
        service: PowerProfileService
        active: root.onScreen
    }

    Column {
        anchors {
            fill: parent
            bottomMargin: 8
            topMargin: 8
        }
        spacing: 8

        // Speedometers
        Row {
            id: speedoRow

            width: parent.width
            anchors.topMargin: 4
            height: 160
            spacing: 8
            // A hybrid laptop's second GPU gets its own gauge.
            readonly property int cards: GpuService.dgpu.present ? 4 : 3
            readonly property real cardWidth: (width - spacing * (cards - 1)) / cards

            StatCard {
                width: speedoRow.cardWidth
                height: parent.height
                Speedometer {
                    anchors.centerIn: parent
                    label: "CPU"
                    percent: CpuService.usagePercent
                    centerText: CpuService.usagePercent + "%"
                    bottomText: CpuFreqService.curFreqStr
                    active: true
                    accentColor: Theme.active
                }
            }

            StatCard {
                width: speedoRow.cardWidth
                height: parent.height
                Speedometer {
                    anchors.centerIn: parent
                    label: "RAM"
                    percent: MemService.usagePercent
                    centerText: MemService.usagePercent + "%"
                    bottomText: MemService.usedStr + " / " + MemService.totalStr
                    active: true
                    // KEPT deliberately. These three gauges sit in one row and need
                    // to be told apart at a glance, so RAM and iGPU carry their own
                    // hue while CPU uses the accent. That makes them SERIES colours,
                    // and the shell has no series palette — mapping them onto
                    // Theme.subtext/iconFont would be a similar-looking token, not a
                    // correct one. Needs a designed 3-colour series, not a rename.
                    accentColor: "#cba6f7"
                }
            }

            StatCard {
                width: speedoRow.cardWidth
                height: parent.height
                Speedometer {
                    anchors.centerIn: parent
                    label: GpuService.dgpu.present ? "iGPU" : "GPU"
                    percent: GpuService.igpu.usagePercent
                    centerText: GpuService.igpu.usagePercent + "%"
                    bottomText: GpuService.igpu.curMhz
                    active: GpuService.available
                    accentColor: "#89dceb"   // KEPT — series colour, see the RAM gauge above
                }
            }
            StatCard {
                visible: GpuService.dgpu.present
                width: speedoRow.cardWidth
                height: parent.height
                Speedometer {
                    anchors.centerIn: parent
                    label: "dGPU"
                    percent: GpuService.dgpu.usagePercent
                    centerText: GpuService.dgpu.usagePercent + "%"
                    bottomText: GpuService.dgpu.asleep ? GpuService.dgpu.name : GpuService.dgpu.curMhz
                    active: GpuService.dgpu.hasUtil
                    // Runtime PM powered the card down; asking it would wake it.
                    offText: GpuService.dgpu.asleep ? "Asleep" : "Off"
                    accentColor: "#a6e3a1"   // KEPT — series colour, see the RAM gauge above
                }
            }
        }
        // Net + Power | Disks — ONE card, two top-aligned columns (UI/UX
        // Phase 17). They were three cards of the full height, each over 70 %
        // empty: the network rows centred in a narrow one, one disk bar with
        // the card's height below it, three pills stacked in the widest. The
        // empty space is now the disk list's room to grow, inside one card.
        StatCard {
            width: parent.width
            height: parent.height - speedoRow.height - parent.spacing
            padding: theme.spaceL

            Row {
                anchors.fill: parent
                spacing: theme.spaceXL

                Column {
                    width: Math.round((parent.width - parent.spacing) * 0.4)
                    spacing: theme.spaceXL
                    NetStatsPanel { width: parent.width; service: NetService }
                    PowerPanel    { width: parent.width; powerProfileService: PowerProfileService
                                    visible: !SettingsService.declutterShell }   // declutter-route: power-pills
                    // Declutter shell: the profile's home is Settings → Power
                    // (and the battery pane); here it is a line that goes there.
                    Loader {
                        width: parent.width
                        active: SettingsService.declutterShell   // declutter-route: power-pills
                        visible: active   // the Column spaces a visible empty one
                        sourceComponent: PowerLinkRow {}
                    }
                }
                DiskPanel {
                    width: parent.width - Math.round((parent.width - parent.spacing) * 0.4) - parent.spacing
                    height: parent.height
                    service: DiskService
                }
            }
        }
    }
}
