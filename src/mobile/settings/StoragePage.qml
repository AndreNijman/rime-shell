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
    readonly property var space: root.main ? Sys.space(root.main) : null
    readonly property var others: Sys.plugged(DiskService.disks)
    ServiceRef { service: DiskService; active: true }

    SetNote { visible: root.main === null; text: "Reading the storage" }
    SetFigure {
        visible: root.main !== null
        value: root.space ? root.space.value : 0
        of: root.space ? root.space.of + " used" : ""
        detail: root.space ? Math.round(100 * root.space.part) + "% full" : ""
        low: root.space !== null && root.space.part >= 0.95
    }
    SetMeter { visible: root.main !== null; value: root.space ? root.space.part : 0 }
    SetGroup {
        title: "Plugged in"; visible: root.others.length > 0
        Repeater {
            model: root.others
            SetRow { required property var modelData; readonly property var space: Sys.space(modelData.disk); tappable: false; label: modelData.name; end: space.value + " " + space.of }
        }
    }
}
