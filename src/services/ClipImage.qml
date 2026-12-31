import QtQuick
import Quickshell.Io

// A picture from the clipboard's history, written out once so that it can be
// shown: `path` is empty until it is there.
QtObject {
    id: root
    property string entryId: ""
    property bool   isImage: false
    property string path: ""
    property Process _decode: Process {
        onRunningChanged: if (!running) root.path = "/tmp/clip_prev_" + root.entryId
    }
    Component.onCompleted: {
        if (!root.isImage || root.entryId === "") return
        root._decode.command = ["bash", "-c",
            "cliphist decode '" + root.entryId + "' > '/tmp/clip_prev_" + root.entryId + "' 2>/dev/null"]
        root._decode.running = true
    }
}
