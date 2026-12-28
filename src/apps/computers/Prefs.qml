pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

// What this app remembers about how it is used. Nothing secret: the keys are
// the helper's, sealed.
Singleton {
    id: root
    property alias termSize: stored.termSize
    property alias padSpeed: stored.padSpeed
    property alias padNatural: stored.padNatural

    readonly property string _dir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/rime-computers"
    FileView {
        id: file
        path: root._dir + "/settings.json"
        printErrors: false
        blockLoading: true
        onAdapterUpdated: save.restart()
        JsonAdapter {
            id: stored
            property real termSize: 13
            property real padSpeed: 1
            property bool padNatural: true
        }
    }
    Timer { id: save; interval: 400; onTriggered: file.writeAdapter() }
}
