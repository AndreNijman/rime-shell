import QtQuick
import "../../"
import "../../mobile"

Text {
    property int size: 15
    property bool quiet: false
    property bool strong: false
    property bool numbers: false        // digits that don't move as they change
    color: quiet ? Look.second : Look.ink
    textFormat: Text.PlainText; elide: Text.ElideRight
    font.family: numbers ? Look.numbers : Look.font
    font.pixelSize: Phone.theme.fs(size); font.weight: strong ? Font.DemiBold : Font.Normal
    font.features: numbers ? { "tnum": 1 } : ({})
}
