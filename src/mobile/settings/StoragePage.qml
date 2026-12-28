import QtQuick
import "../"
import "../../"
import "../../components"
import "../../services"
import "system.js" as Sys

Column {
    id: root
    width: parent ? parent.width : 0
    readonly property var main: Sys.mainDisk(DiskService.disks)
    readonly property var others: DiskService.disks.filter(d => d !== root.main && !/^\/boot/.test(d.mount))
    ServiceRef { service: DiskService; active: true }

    SetNote { visible: root.main === null; text: "Reading the storage" }
    SetFigure {
        visible: root.main !== null
        value: root.main ? parseInt(root.main.usedStr) : 0
        of: root.main ? Sys.unit(root.main.usedStr, root.main.totalStr) + " used" : ""
        detail: root.main ? root.main.usedPct + "% full" : ""
        low: root.main !== null && root.main.usedPct >= 95
    }
    SetMeter { visible: root.main !== null; value: root.main ? root.main.usedPct / 100 : 0 }
    SetGroup {
        title: "Also in this phone"; visible: root.others.length > 0
        Repeater {
            model: root.others
            SetRow { required property var modelData; tappable: false; label: modelData.mount; end: modelData.usedStr + " of " + modelData.totalStr }
        }
    }
}
