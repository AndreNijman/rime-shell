import QtQuick
import "../../"
import "../../mobile"

Text {
    property int size: 15
    property bool quiet: false
    property bool strong: false
    property bool numbers: false        // digits that don't move as they change
    color: quiet ? Theme.textSecondary : Theme.textPrimary
    textFormat: Text.PlainText; elide: Text.ElideRight
    font.family: numbers ? Theme.fontMono : Theme.fontUi
    font.pixelSize: Phone.theme.fs(size); font.weight: strong ? Font.DemiBold : Font.Normal
    font.features: numbers ? { "tnum": 1 } : ({})
}
