import QtQuick
import Quickshell
import Quickshell.Io
import "../../../"
import "../../"
import "../../../components"
import "../../../components/config"

// Config → Data & Storage
//   • Live disk usage bars (df every 15s via DiskService)
//   • Memory in use (MemService)
//   • Clipboard history wipe (ClipboardService)
//   • Screen-recording audio capture toggles (ScreenRecService)
//   • Quick "open folder" shortcuts (xdg-open)
CfgScroll {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes


    // Criterion 1. Live, but NOT through SettingsService — the toggles here
    // write to ScreenRecService and the button acts on the clipboard
    // store. There is no shared error to report, so
    // the page declares the state and nothing else rather than borrowing
    // another service's failure.
    lifecycle: "live"

    // Set by SettingsHost (Nexus): "the Data & Storage page is genuinely on screen".
    // These two services used to be instantiated here with `active: true`
    // hardcoded, which meant a `df` every 15s and a `cat /proc/meminfo` every 2s
    // from shell startup to logout — for a config sub-page most users open once.
    property bool onScreen: false

    ServiceRef {
        service: DiskService
        active: root.onScreen
    }
    ServiceRef {
        service: MemService
        active: root.onScreen
    }

    property var _openProc: Process { command: []; running: false }
    // A folder the user chose: passed as an argument, never spliced into the
    // script (openPath below is for this page's own fixed ~/… literals).
    function openDir(abs) {
        _openProc.command = ["bash", "-c", 'mkdir -p -- "$1" && { xdg-open "$1" >/dev/null 2>&1 & disown; }', "--", abs]
        _openProc.running = false
        _openProc.running = true
    }
    function openPath(p) {
        _openProc.command = ["bash", "-c", "xdg-open " + p + " & disown"]
        _openProc.running = false
        _openProc.running = true
    }

    Loader {
        width: parent.width
        visible: active
        active: SettingsLook.on
        sourceComponent: Component { DataLook { page: root } }
    }
    Loader {
        width: parent.width
        visible: active
        active: !SettingsLook.on
        sourceComponent: Component {
            Column {
                width: parent ? parent.width : 0
                spacing: root.contentSpacing

                // ── Disks ─────────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Disks"
                    first: true

                    Text {
                        width:          parent.width
                        visible:        DiskService.disks.length === 0
                        text:           "Reading disks…"
                        color:          Theme.textTertiary
                        font.pixelSize: theme.fs(11)
                    }

                    Column {
                        width:   parent.width
                        spacing: 6

                        Repeater {
                            model: DiskService.disks
                            delegate: DiskBar {
                                required property var modelData
                                width:    parent.width
                                height:   40
                                source:   modelData.source
                                mount:    modelData.mount
                                usedPct:  modelData.usedPct
                                usedStr:  modelData.usedStr
                                totalStr: modelData.totalStr
                            }
                        }
                    }
                }

                // ── Memory ────────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Memory"

                    CfgRow {
                        label:     "In use"
                        hoverable: false
                        Text {
                            text:           MemService.usedStr + " / " + MemService.totalStr
                            font.family:    Theme.fontMono
                            font.pixelSize: theme.fs(11)
                            color:          Theme.active
                        }
                    }
                }

                // ── Clipboard ─────────────────────────────────────────────────────────────
                CfgSection {
                    title: "Clipboard"

                    CfgRow {
                        label:       "History"
                        description: ClipboardService.entries.length + " entries stored"
                        CfgButton {
                            variant: "danger"
                            label:   "Clear"
                            icon:    "󰩺"
                            onClicked: ClipboardService.wipeHistory()
                        }
                    }
                }

                // ── Screen recording ──────────────────────────────────────────────────────
                CfgSection {
                    title: "Screen recording"

                    CfgRow {
                        label: "Capture microphone"
                        CfgSwitch {
                            checked: ScreenRecService.audioMic
                            onToggled: function(v) {
                                ScreenRecService.audioMic = v
                                ScreenRecService.saveConfig()
                            }
                        }
                    }
                    CfgRow {
                        label: "Capture system audio"
                        CfgSwitch {
                            checked: ScreenRecService.audioSystem
                            onToggled: function(v) {
                                ScreenRecService.audioSystem = v
                                ScreenRecService.saveConfig()
                            }
                        }
                    }
                    // Where recordings are saved (SettingsService.recordingDir; "" = the
                    // default). ScreenRecService.saveDir is what will actually be used, so
                    // the description says so when a typed value is not a usable path.
                    CfgRow {
                        resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("recordingDir")
                        onResetClicked: SettingsService.reset("recordingDir")
                        label:       "Recordings folder"
                        description: {
                            const home = Quickshell.env("HOME") || ""
                            const shown = ScreenRecService.saveDir.indexOf(home + "/") === 0
                                          ? "~" + ScreenRecService.saveDir.slice(home.length) : ScreenRecService.saveDir
                            if (SettingsService.recordingDir === "") return shown + " (default)"
                            if (ScreenRecService.saveDir === ScreenRecService.defaultDir
                                    && SettingsService.expandPath(SettingsService.recordingDir) !== ScreenRecService.defaultDir)
                                return "Not a full path; recordings go to " + shown
                            return shown
                        }
                        Row {
                            spacing: 8
                            CfgTextField {
                                text:        SettingsService.recordingDir
                                placeholder: "~/Videos/screen_recordings"
                                onAccepted:  function(t) { SettingsService.set("recordingDir", t.trim()) }
                                onEdited:    function(t) { SettingsService.set("recordingDir", t.trim()) }
                            }
                            CfgPickPath {
                                directory: true
                                start:     ScreenRecService.saveDir
                                onPicked:  function(p) { SettingsService.set("recordingDir", p) }
                            }
                            CfgButton {
                                label:   "Open"
                                icon:    "󰝰"
                                onClicked: root.openDir(ScreenRecService.saveDir)
                            }
                        }
                    }
                    CfgRow {
                        resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("recordingDir")
                        onResetClicked: SettingsService.reset("recordingDir")
                        label:       "Recordings folder"
                        description: "Return to the shipped default: ~/Videos/screen_recordings"
                        CfgButton {
                            label: "Reset"
                            icon:  "↺"
                            onClicked: SettingsService.set("recordingDir", "")
                        }
                    }
                }

                // ── Open folders ──────────────────────────────────────────────────────────
                CfgSection {
                    title: "Open folders"

                    // A Flow, not a Row. Three buttons whose widths come from Theme.fs()
                    // text fit across the dashboard's narrow Config pane at scale 1.0 and
                    // pushed the third one out of it from 1.5x upward.
                    Item {
                        width:  parent.width
                        height: folders.implicitHeight + 8
                        Flow {
                            id: folders
                            y:       4
                            width:   parent.width
                            spacing: 8
                            CfgButton { label: "Config";     icon: "󰉋"; onClicked: root.openPath("~/.config/rime-shell") }
                            CfgButton { label: "Cache";      icon: "󰉋"; onClicked: root.openPath("~/.cache/rime-shell") }
                            CfgButton { label: "Wallpapers"; icon: "󰉋"; onClicked: root.openPath(WallpaperService.wallpaperDir) }
                        }
                    }
                }

                Item { width: parent.width; height: 10 }
            }
        }
    }
}
