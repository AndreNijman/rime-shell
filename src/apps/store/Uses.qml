import QtQuick
import "../kit"
import "../../mobile"

// What an app may use, once that is known.
Column {
    id: root
    property var reach: null
    visible: root.reach !== null && root.reach !== undefined
    Section { width: parent.width; text: "What it can use" }
    Group {
        id: many
        width: parent.width
        Repeater {
            model: root.reach === null || root.reach === undefined ? [] : root.reach.length > 0 ? root.reach : [{ what: "Its own files only" }]
            Row2 { required property var modelData; width: many.width; leads: false; label: modelData.what }
        }
    }
}
