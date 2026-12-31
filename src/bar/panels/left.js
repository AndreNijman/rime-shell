// Panels that open from the bar's left side, and the three on the right that
// belong with them. One line each; panels/README.md says what the fields are.
var PANELS = {
    menu:     { kind: "left",  file: "MenuPanel.qml",     button: "barMark",     title: "Rime menu" },
    layout:   { kind: "left",  file: "LayoutPanel.qml",   button: "barLayout",   title: "Window layout" },
    windows:  { kind: "left",  file: "WindowsPanel.qml",  button: "barApp",      title: "Open windows" },
    tray:     { kind: "right", file: "TrayPanel.qml",     button: "barTray",     title: "Background apps" },
    update:   { kind: "right", file: "UpdatePanel.qml",   button: "barUpdate",   title: "Rime update" },
    keyboard: { kind: "right", file: "KeyboardPanel.qml", button: "barKeyboard", title: "Keyboard" }
};
