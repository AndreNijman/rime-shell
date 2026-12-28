pragma Singleton
import QtQuick

// What was worked out for the wallpaper there is now (Backdrop.qml measures it):
// the lock is made anew each time, and has it from its first frame.
QtObject {
    id: root
    property string wall: ""
    property var edges: []
    function of(wall) { return root.wall === wall ? root.edges : [] }
    function keep(wall, edges) { root.edges = edges; root.wall = wall }
}
