import QtQuick

// Brings in Rime.Guard through SessionGuard.qml. A missing module must not cost
// the desktop or its lock screen (I18nBootstrap.qml has the reasons), so it is a
// named error in the log instead, and the packages refuse to build without it.
QtObject {
    id: root
    property var guard: null

    // Before any window exists, so none is published before it is known what may be.
    function start() {
        const c = Qt.createComponent("SessionGuard.qml")
        if (c.status === Component.Ready) root.guard = c.createObject(root)
        if (root.guard === null)
            console.error("rime-guard: NOT ACTIVE, the Rime.Guard module did not load:", c.errorString().trim())
    }
}
