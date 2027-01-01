import QtQuick
import Quickshell
import "../../../"
import "../../"
import "../../../components/config"

// Storage and recording in the new look (SettingsLook). `page` is DataPage,
// which opens folders for both looks.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0
    property var page: null
    Component.onCompleted: ClipboardService.load()

    readonly property string home: Quickshell.env("HOME") || ""
    function short(p) { return root.home !== "" && p.indexOf(root.home + "/") === 0 ? "~" + p.slice(root.home.length) : p }
    function called(mount) {
        return mount === "/" ? "System" : mount === "/home" || mount === "/var/home" ? "Home" : mount === "/boot" || mount === "/boot/efi" || mount === "/efi" ? "Start-up files"
             : mount.split("/").pop()
    }
    // What was typed is not a full path, so ScreenRecService keeps to its own.
    readonly property bool badFolder: SettingsService.recordingDir !== "" && ScreenRecService.saveDir === ScreenRecService.defaultDir
        && SettingsService.expandPath(SettingsService.recordingDir) !== ScreenRecService.defaultDir

    CfgSection {
        title: "Disks"
        CfgRow {
            visible: DiskService.disks.length === 0
            art: "disk"
            label: "Reading the disks…"
            description: "This takes a moment."
        }
        Repeater {
            model: DiskService.disks
            delegate: LookMeter {
                required property var modelData
                label: root.called(modelData.mount)
                detail: modelData.mount
                status: modelData.usedStr + " of " + modelData.totalStr + ", " + Math.round(modelData.usedPct) + "%"
                value: modelData.usedPct / 100
                tone: modelData.usedPct >= 80 ? "warn" : ""
            }
        }
    }
    CfgSection {
        title: "Memory"
        LookMeter {
            label: "In use"
            status: MemService.usedStr + " of " + MemService.totalStr + ", " + Math.round(MemService.usagePercent) + "%"
            value: MemService.usagePercent / 100
        }
    }
    CfgSection {
        title: "Clipboard"
        CfgRow {
            readonly property int n: ClipboardService.entries.length
            readonly property int pins: ClipboardService.pinned.length
            label: "Clipboard history"
            description: (n === 0 ? "Empty" : n + (n === 1 ? " entry kept" : " entries kept")) + "."
                + (pins > 0 ? " " + pins + (pins === 1 ? " pinned entry stays" : " pinned entries stay") + " when you clear it." : "")
            CfgButton {
                art: "trash"; label: "Clear"; variant: "danger"; confirm: "Clear it?"
                enabled: ClipboardService.entries.length > 0
                onClicked: ClipboardService.wipeHistory()
            }
        }
    }
    CfgSection {
        title: "Screen recordings"
        CfgRow {
            label: "Record the microphone"
            CfgSwitch { checked: ScreenRecService.audioMic; onToggled: function (v) { ScreenRecService.audioMic = v; ScreenRecService.saveConfig() } }
        }
        CfgRow {
            label: "Record what the computer plays"
            CfgSwitch { checked: ScreenRecService.audioSystem; onToggled: function (v) { ScreenRecService.audioSystem = v; ScreenRecService.saveConfig() } }
        }
        CfgRow {
            resettable: typeof SettingsService.isDefault === "function" && !SettingsService.isDefault("recordingDir")
            onResetClicked: SettingsService.reset("recordingDir")
            label: "Save recordings in"
            description: root.badFolder ? "That is not a full path, so recordings go to " + root.short(ScreenRecService.saveDir) + "."
                       : SettingsService.recordingDir === "" ? "The usual place" : root.short(ScreenRecService.saveDir)
            plainText: true
            Row {
                spacing: root.theme.px(8)
                CfgButton {
                    visible: SettingsService.recordingDir !== ""
                    art: "undo"; hint: "Back to the usual place"; ghost: true
                    onClicked: SettingsService.set("recordingDir", "")
                }
                CfgTextField {
                    fieldWidth: root.theme.px(230)
                    text: SettingsService.recordingDir
                    placeholder: "~/Videos/screen_recordings"
                    invalid: root.badFolder
                    Accessible.name: "Save recordings in"
                    onAccepted: function (t) { SettingsService.set("recordingDir", t.trim()) }
                    onEdited:   function (t) { SettingsService.set("recordingDir", t.trim()) }
                }
                CfgPickPath {
                    directory: true
                    start: ScreenRecService.saveDir
                    onPicked: function (p) { SettingsService.set("recordingDir", p) }
                }
                CfgButton { label: "Open"; onClicked: root.page.openDir(ScreenRecService.saveDir) }
            }
        }
    }
    CfgSection {
        title: "Folders"
        CfgRow {
            label: "Open a folder"
            description: "Settings, temporary files and wallpapers."
            Row {
                spacing: root.theme.px(8)
                CfgButton { label: "Settings";   onClicked: root.page.openPath("~/.config/rime-shell") }
                CfgButton { label: "Cache";      onClicked: root.page.openPath("~/.cache/rime-shell") }
                CfgButton { label: "Wallpapers"; onClicked: root.page.openPath(WallpaperService.wallpaperDir) }
            }
        }
    }
}
