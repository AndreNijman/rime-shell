import QtQuick
import "../"
import "../../"

// Sound: what it comes out of, what listens, and every app that is playing.
BarPanel {
    id: root
    panelWidth: root.theme.px(360)

    PanelHead { id: head; width: root.contentWidth; text: "Sound" }
    PanelTabs {
        id: tabs
        width: root.contentWidth
        pages: true
        options: [{ key: "output", label: "Output" }, { key: "input", label: "Input" }, { key: "mixer", label: "Apps" }]
        current: Popups.audioPage || "output"
        onPicked: key => Popups.audioPage = key
    }
    PanelPages {
        width: root.contentWidth
        panel: root
        room: root.maxHeight - root.pad.top - root.pad.bottom - head.height - tabs.height - 2 * root.gap
        current: tabs.current
        pages: [{ key: "output", file: "SoundPage.qml" }, { key: "input", file: "SoundPage.qml" }, { key: "mixer", file: "AppsPage.qml" }]
    }
}
