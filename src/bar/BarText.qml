import QtQuick
import "../"

// The bar's text: one face, one size, figures of one width.
Text {
    required property real k
    font.family: Theme.fontUi
    font.pixelSize: Math.round(13 * k)
    font.weight: Font.Medium
    font.features: { "tnum": 1 }
    verticalAlignment: Text.AlignVCenter
    // Subpixel smoothing has nothing to blend with on a clear window and leaves
    // coloured edges on the wallpaper. Text with a style is smoothed in grey;
    // this style paints nothing.
    style: Text.Raised
    styleColor: "transparent"
}
