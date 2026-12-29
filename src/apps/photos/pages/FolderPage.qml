import QtQuick
import Rime.Photos
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../photos.js" as Pics

// One folder.
AppPage {
    id: root
    property var app: null
    property string folder: ""
    list: grid
    readonly property bool moving: grid.moving
    subtitle: library.ready ? Pics.many(library.count, "picture", "pictures") : ""
    Library { id: library; watching: root.shown; filter: ({ folder: root.folder }); gap: root.theme.px(4); line: root.theme.px(136); head: root.theme.px(58); width: root.width - 2 * root.theme.px(PhoneLook.edge) }
    middle: Grid {
        id: grid
        anchors.fill: parent
        library: library; app: root.app; spare: root.app && root.app.choosing ? root.theme.px(84) : 0
        header: Item {
            width: grid.width; height: name.height
            PageTitle { id: name; page: root; x: root.side; width: parent.width - 2 * x }
        }
    }
}
