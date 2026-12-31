# A panel of the new top bar

A panel is one file here and one line in a list. The bar draws the black body,
opens and closes it, places the panel, brings its parts in and gives it the
keyboard. The panel says how wide it is and what is in it.

| List | Opens from | Kinds |
|---|---|---|
| `right.js` | an icon on the right | `right` |
| `left.js` | an icon on the left | `left` |
| `centre.js` | the clock | `sheet` (grows out of the plates) |
| `cards.js` | a shortcut or the desktop | `card` (falls to the middle), `point` (at the pointer) |

## The line

```js
var PANELS = {
    quick: { kind: "right", file: "QuickPanel.qml", button: "barQuick", title: "Quick settings" }
};
```

- The key is the one `state/BarState.qml` gives for the open flag in `Popups`
  (`quickOpen` is `quick`, `networkOpen` its page: `wifi`, `bluetooth`, `vpn`,
  `hotspot`). Shortcuts, IPC names and buttons keep setting the flag. A panel
  that has no flag of its own opens with `Popups.barPanel = "<key>"`.
- `record` is also opened by `ShellState.screenRecord` (setting up a recording),
  and closing it calls the setup off.
- `button` is the `objectName` of the icon it pours from. Leave it out for a
  sheet or a card.
- `keys: false`: it takes neither the keyboard nor a click beside it (the window
  switcher, whose keys belong to the compositor).
- A `point` opens where the pointer is, or in the middle of the output when a key
  opened it.
- Lines that name the same `file` share one instance. Going from one to the
  other changes its `key` and nothing arrives anew, so what they have in common
  stays where it is (the tabs of the network panels). Moving the marker and
  swapping the page is the panel's.
- With the line there, `PopupLayer` leaves out the classic popup of that key while a new style is on,
  so add the line when the panel does all the popup does.

Name the file in `qmldir` too, with every other `.qml` you add here.

## The file

```qml
import QtQuick
import "../"            // BarPanel, BarPart, BarCard, BarTile, BarSlider, BarText, BarIcon, BarGlyphButton
import "../state"       // BarState
import "../../"         // Theme, Popups, Motion
import "../../services"

BarPanel {
    id: root
    panelWidth: root.theme.px(320)

    BarCard {
        width: root.contentWidth
        BarSlider { width: parent.width; label: "Volume"; icon: "music"; value: 0.4; onMoved: v => {} }
    }
}
```

- `root.bar` is the output's bar and `root.body` the black round the panel. The
  bar's own pieces are found with `root.bar.part(name)`: `barTime`, `barCover`,
  `barTitle`.
- On closing all of a panel fades. With `ownFade: true` it does that itself, so
  that something can travel back to the bar. `steady: true` for a moment keeps a
  click beside the panel from closing it (it has just changed under the pointer).
- Children stand in a column, `gap` apart. Each one that should arrive on its
  own is a `BarPart` (`BarCard` and `BarTile` are); anything else is just there.
- Width from `contentWidth`, sizes from `theme.px()` and `theme.fs()`, colours
  from `Theme`. No colours of your own; status colours only for a status.
- `shown` is true while it is open: gate polling, scans and `ServiceRef` on it.
  `onOpened` and `onClosed` are for refreshing and for forgetting a half-typed
  password. The instance is kept between openings.
- `screenName` is the output it is on. Before opening another panel:
  `Popups.closeAll(); BarState.asked = root.screenName`, then the flag.
- The arrow keys go to the nearest thing that takes Tab focus, so give every
  control `RimePressable` or `activeFocusOnTab`, and an `Accessible.name`. Set
  `focusItem` if a text field should have the keys first. Escape is the bar's.
- `maxHeight` is what fits. Put a long list in a `Flickable` no taller than
  that leaves.
- A height that changes while it is open is followed by the body. Do not animate
  the panel's own height.
- Icons are in `icons.js` (24 grid, 1.75 stroke). Ask before adding there.

## The test

`tests/run-bar-panel-test.sh` opens every listed panel in the three styles and
checks place, keyboard, names, movement and that nothing runs after closing. A
panel's own behaviour gets its own suite: `tests/run-<name>-panel-test.sh` with
`tests/lib/bar-suite.sh`, and a step in `.github/workflows/ci.yml`.
