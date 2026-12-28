import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// The top of an app's page: its icon, its name and what it is.
Row {
    id: root
    property var app: null
    property string name: ""
    property string about: ""
    width: parent ? parent.width : 0; spacing: Phone.theme.px(18); bottomPadding: Phone.theme.px(PhoneLook.inset)
    AppArt { id: art; app: root.app; ground: PhoneLook.pageRaised; width: Phone.theme.px(92); height: width }
    Column {
        width: parent.width - art.width - parent.spacing; anchors.verticalCenter: art.verticalCenter; spacing: Phone.theme.px(PhoneLook.tight)
        Line { width: parent.width; text: root.name; size: PhoneLook.text.card; lineHeight: 1.05; maximumLineCount: 3; elide: Text.ElideRight; Accessible.role: Accessible.Heading; Accessible.name: text }
        Line { width: parent.width; visible: text !== ""; text: root.about; size: PhoneLook.text.small; quiet: true; maximumLineCount: 3; elide: Text.ElideRight }
        Tag { visible: root.app !== null && root.app.kind === "android"; text: "Android" }
    }
}
