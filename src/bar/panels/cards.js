// Panels that open from nothing on the bar: cards and the desktop's menu. One line each; panels/README.md
// says what the fields are.
var PANELS = {
    overview:  { kind: "card", file: "OverviewPanel.qml", title: "Workspaces" },
    switcher:  { kind: "card", file: "SwitcherPanel.qml", title: "Switch window", keys: false },
    shortcuts: { kind: "card", file: "ShortcutsPanel.qml", title: "Keyboard shortcuts" },
    desktop:   { kind: "point", file: "DesktopPanel.qml", title: "Desktop menu" }
};
