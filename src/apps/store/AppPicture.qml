import QtQuick

// The picture an app's maker drew for it, and nothing behind it.
Image {
    property var app: null
    readonly property string at: app ? app.icon : ""
    source: at === "" ? "" : at.startsWith("/") ? "file://" + at : at
    sourceSize: Qt.size(128, 128)
    smooth: true; mipmap: true
    asynchronous: true
    fillMode: Image.PreserveAspectFit
}
