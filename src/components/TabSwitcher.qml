import QtQuick
import "../"
import "controls"

// Unified tab switcher — horizontal or vertical.
//
// orientation: "horizontal" (default) — Row, fills parent width, tabs spaced equally
//              "vertical"             — Column, fills parent height, tabs spaced equally
//
// Horizontal: icon + label pill, bottom divider. Used by Dashboard.
// Vertical:   icon-only solid pill. Used by ArchMenu, and icon + label by the
//             Config tab.
//
// Model: [{ key: string, icon: string, label?: string, spoken?: string,
//           action?: bool }]
// label is optional — drawn beside the icon when present. spoken is what a
// screen reader says for an icon-only tab (a label would be drawn; this is not).
// action: drawn exactly as a tab — its own equal slot, the same pill, glyph,
// label and hover — but it is not a place: it is never the selected one,
// clicking it emits actionTriggered(key) instead of pageChanged, the arrows,
// the wheel and Home/End step over it, and it is a Tab stop of its own after
// the list (Return or Space fires it). The Dashboard's Settings is one.
//
// Sizing contract:
//   Horizontal — parent MUST set width.  implicitHeight is Theme.px(40).
//   Vertical   — parent MUST set height. implicitWidth  is Theme.px(40).
//
// ─────────────────────────────────────────────────────────────────────────────
//  What goes wrong here, and what stops it
//
//  Every size in this file used to be a literal calibrated against a 1080p
//  panel — a 40px bar, a 60px row, a 24px pill padding — while every font in it
//  went through Theme.fs() and grew with the scale factor. Text that grows
//  inside a box that does not is the whole of P0-017, and it showed up twice:
//
//   1. The horizontal pill was as wide as its own icon and label and nothing
//      capped it, so once the text outgrew a sixth of the bar the pills grew
//      into each other. On the launcher page, which is the narrow one, that is
//      every scale factor from 1.35 up.
//
//   2. The vertical column spread its rows with
//          spacing = (height - n * 60) / (n - 1)
//      which is NEGATIVE as soon as the rows do not fit, and negative spacing
//      in a Column is rows drawn on top of each other. Nine settings pages in a
//      381px column at scale 1.0 — the default dashboard on a 1080p desk —
//      overlapped by 19.9px each. That is the reported bug.
//
//  So: the box is scaled like the text, the pill can never be wider than the
//  slot it sits in, the labels come off the whole bar together when the widest
//  of them stops fitting, and a row is never shorter than a thing you can hit.
//  tests/run-nav-geometry-test.sh measures all of it as Qt lays it out.
// ─────────────────────────────────────────────────────────────────────────────

Item {
	id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

	// ── Keyboard (UI/UX roadmap v3 Phase 21) ─────────────────────────────────
	// The tab-list pattern: the whole switcher is ONE Tab stop, and inside it
	// the arrows along its axis move the selection — as the wheel already did —
	// with Home and End for the ends. A tab chosen with the pointer never takes
	// focus, so the ring below is keyboard-only by construction. It was
	// pointer-only, and it is the tab bar of the Dashboard, the network panel,
	// the audio pane and the settings column.
	activeFocusOnTab: root.model.length > 1
	readonly property bool focusVisible: root.activeFocus
	Accessible.role: Accessible.PageTabList

	// The places: every entry that is not an action. The arrows, the wheel and
	// Home/End move among these only — stepping onto an action would fire it.
	readonly property var _places: {
		var out = []
		for (var i = 0; i < root.model.length; i++)
			if (!root.model[i].action) out.push(i)
		return out
	}
	function _stepTo(k) {
		var p = root._places, n = p.length
		if (n === 0) return
		k = ((k % n) + n) % n
		var key = root.model[p[k]].key
		if (key !== root.currentPage) root.pageChanged(key)
	}
	Keys.onPressed: function(event) {
		InputModality.key(event)
		if (root.stepKey(event.key)) event.accepted = true
	}
	// One key's move, true when the key is one of the list's. A function of
	// its own so a test can press it without a keyboard.
	function stepKey(key) {
		var horizontal = root.orientation === "horizontal"
		// A mirrored (right-to-left) row runs the other way under the arrows.
		var flip = horizontal && root.LayoutMirroring.enabled ? -1 : 1
		var next = horizontal ? Qt.Key_Right : Qt.Key_Down
		var prev = horizontal ? Qt.Key_Left  : Qt.Key_Up
		var i = root._places.indexOf(root.currentIndex)
		if (i < 0) {
			// The selection is on an action slot (Declutter shell's More,
			// selected while one of its pages is open) or on nothing: step to
			// the place beside that slot, not from the first place.
			var after = 0
			while (after < root._places.length && root._places[after] < root.currentIndex) after++
			if      (key === next) { root._stepTo(flip > 0 ? after : after - 1); return true }
			else if (key === prev) { root._stepTo(flip > 0 ? after - 1 : after); return true }
			i = 0
		}
		if      (key === next)        root._stepTo(i + flip)
		else if (key === prev)        root._stepTo(i - flip)
		else if (key === Qt.Key_Home) root._stepTo(0)
		else if (key === Qt.Key_End)  root._stepTo(root._places.length - 1)
		else return false
		return true
	}


	property var    model:       []
	property string currentPage: ""
	property string orientation: "horizontal"   // "horizontal" | "vertical"

	signal pageChanged(string key)
	signal actionTriggered(string key)

	// ── Default page & reset ──────────────────────────────────────────────────
	// defaultPage auto-resolves to the first model entry.
	// Call reset() from the popup's close handler to restore it off-screen.
	property string defaultPage: root._places.length > 0 ? model[root._places[0]].key : ""

	function reset() {
		pageChanged(defaultPage)
	}

	implicitWidth:  orientation === "vertical"   ? theme.px(40) : 0
	implicitHeight: orientation === "horizontal" ? theme.px(40) : 0

	// ── Shared tokens ─────────────────────────────────────────────────────────
	// A pointer target below about 24 logical pixels is a miss waiting to
	// happen. Scaled, because a pixel at scale 2 is half the size of one at 1.
	readonly property int minTouch: theme.px(24)

	// ── Horizontal metrics ────────────────────────────────────────────────────
	readonly property int  hIconSize:  theme.fs(14)
	readonly property int  hLabelSize: theme.fs(12)
	readonly property int  hIconGap:   theme.px(6)   // between icon and label
	readonly property int  hGutter:    theme.px(4)   // between neighbouring pills
	readonly property int  hPadMax:    theme.px(9)   // pill padding, each side
	readonly property int  hPadMin:    theme.px(4)   // below this, drop the labels

	readonly property real hSlotWidth:
		root.model.length > 0 ? root.width / root.model.length : root.width

	// The room a pill may occupy without touching its neighbour. Everything
	// below is clamped to it, which is what makes an overlap unrepresentable
	// rather than unlikely.
	readonly property real hSlotRoom: Math.max(0, root.hSlotWidth - root.hGutter)

	// ── Measuring the widest tab ──────────────────────────────────────────────
	// The labels are kept or dropped for the WHOLE bar — a row where "Home" is
	// spelt out and "Agents" is a bare icon reads as a rendering fault — so the
	// decision needs the widest tab, not each tab's own width. Qt has no
	// aggregate binding over a Repeater, so the probes bump a counter that the
	// aggregate reads as a dependency.
	//
	// Probes rather than FontMetrics.advanceWidth(): the icons are private-use
	// glyphs that arrive through font fallback, and advanceWidth() would measure
	// them in the primary family, where they are not.
	property int _measureTick: 0

	readonly property real hWidestLabelled: {
		root._measureTick               // a probe finished measuring
		root.hIconSize; root.hLabelSize // the probes are about to change
		var m = 0
		for (var i = 0; i < probes.count; i++) {
			var p = probes.itemAt(i)
			if (p)
				m = Math.max(m, p.labelledWidth)
		}
		return m
	}

	readonly property bool hShowLabels:
		root.orientation === "horizontal"
		&& root.hWidestLabelled > 0
		&& root.hWidestLabelled + 2 * root.hPadMin <= root.hSlotRoom

	// ── Stacked labels (opt-in) ───────────────────────────────────────────────
	// Where labels beside the icons do not fit, a bar that sets this draws
	// each label UNDER its icon, a size smaller, before giving the labels up.
	// The Clock card's four tabs at 1366x768 are the case: a 65 px slot, and
	// "Stopwatch" beside its icon needs 88. The Dashboard's own tab bar leaves
	// it off. Needs a bar about 40 px tall (the default).
	property bool stackFallback: false
	readonly property int hStackLabelSize: theme.fs(11)
	readonly property real hWidestStacked: {
		root._measureTick
		root.hIconSize; root.hStackLabelSize
		var m = 0
		for (var i = 0; i < probes.count; i++) {
			var p = probes.itemAt(i)
			if (p)
				m = Math.max(m, p.stackedWidth)
		}
		return m
	}
	readonly property bool hStackLabels:
		root.stackFallback
		&& root.orientation === "horizontal"
		&& !root.hShowLabels
		&& root.hWidestStacked > 0
		&& root.hWidestStacked + 2 * root.hPadMin <= root.hSlotRoom

	Item {
		id: probeHost
		visible: false
		Repeater {
			id: probes
			model: root.orientation === "horizontal" ? root.model : []
			delegate: Item {
				readonly property real labelledWidth:
					pIcon.implicitWidth
					+ (pLabel.text !== "" ? root.hIconGap + pLabel.implicitWidth : 0)
				readonly property real iconWidth: pIcon.implicitWidth
				readonly property real stackedWidth:
					Math.max(pIcon.implicitWidth, pLabelS.text !== "" ? pLabelS.implicitWidth : 0)

				onLabelledWidthChanged: root._measureTick++
				onStackedWidthChanged:  root._measureTick++
				Component.onCompleted:  root._measureTick++

				Text {
					id: pIcon
					text: modelData.icon
					font.pixelSize: root.hIconSize
				}
				Text {
					id: pLabel
					text: modelData.label ?? ""
					font.pixelSize: root.hLabelSize
					// Measured at the weight the ACTIVE tab uses, which is the
					// wider of the two. Sizing off Normal would let the tab the
					// user selected grow past the slot it was measured into.
					font.weight: Font.Medium
				}
				Text {
					id: pLabelS
					text: modelData.label ?? ""
					font.pixelSize: root.hStackLabelSize
					font.weight: Font.Medium
				}
			}
		}
	}

	// ── Scroll cooldown ───────────────────────────────────────────────────────
	property bool scrollBusy: false

	Timer {
		id: scrollCooldown
		interval: 300
		repeat:   false
		onTriggered: root.scrollBusy = false
	}

	// Cycling pages is navigation, not editing a value, which is why P0-020 left
	// this one in place. It stands down for the one case where the wheel has
	// somewhere better to go: a settings column with more rows than room, where
	// the user means "show me the ones below".
	//
	// The comment sits above the handler rather than inside it because
	// tests/check-wheel-value.sh pairs an onWheel with the WheelHandler within
	// six lines of it, and a comment in between makes them two sites.
	WheelHandler {
		acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
		enabled: !vFlick.interactive
		onWheel: function(event) {
			if (root.scrollBusy) return
			root.scrollBusy = true
			scrollCooldown.restart()
			var keys = root._places.map(function(i) { return root.model[i].key })
			var idx  = keys.indexOf(root.currentPage)
			if (event.angleDelta.y < 0)
			idx = (idx + 1) % keys.length
			else
			idx = (idx - 1 + keys.length) % keys.length
			root.pageChanged(keys[idx])
		}
	}

	// ── HORIZONTAL layout — Row ───────────────────────────────────────────────
	// ── The selection: ONE object that travels ─────────────────────────────
	// Tabs used to each own an active background and cross-fade it, so the
	// selection disappeared from one tab and reappeared on another. Now a single
	// pill moves to the chosen tab's pill geometry (x and width, on the
	// selection token), and the tabs draw only their hover. The label colour
	// changes at once, on the state token, so the choice reads before the pill
	// lands. Under Reduce Motion the pill is simply there.
	readonly property int currentIndex: {
		var m = root.model
		for (var i = 0; i < m.length; i++)
			if (m[i].key === root.currentPage || root._standsFor(m[i])) return i
		return -1
	}
	// An action may stand for pages that have no slot of their own (the
	// Dashboard's More under Declutter shell: `activeFor`), and is the
	// selected slot while one of them is the page.
	function _standsFor(entry) {
		return entry.activeFor !== undefined && entry.activeFor.indexOf(root.currentPage) >= 0
	}
	// Behaviours on the pill are armed only after it has been placed once, so
	// the first time a switcher appears the pill is where it belongs rather
	// than sliding in from x = 0.
	property bool _pillPlaced: false
	Timer { id: pillArm; interval: 1; onTriggered: root._pillPlaced = true }

	Rectangle {
		id: hSel
		readonly property Item cur: {
			hRep.count
			return root.currentIndex >= 0 ? hRep.itemAt(root.currentIndex) : null
		}
		visible: root.orientation === "horizontal" && cur !== null
		// On springs that keep their velocity when the tab is changed again
		// mid-travel (SpringFollower: exact at any refresh rate).
		x:      hSelX.value
		width:  hSelW.value
		SpringFollower { id: hSelX; live: root._pillPlaced
		                 target: hSel.cur ? hSel.cur.x + (hSel.cur.width - hSel.cur.pillW) / 2 : 0 }
		SpringFollower { id: hSelW; live: root._pillPlaced
		                 target: hSel.cur ? hSel.cur.pillW : 0 }
		height: hSel.cur ? hSel.cur.pillH : Math.max(0, root.height - theme.px(8))
		y:      (root.height - height) / 2
		radius: height / 2
		// The one selected tint the shell uses (the nav and open pills').
		color:  Theme.surfaceSelected
		onCurChanged: if (cur && !root._pillPlaced) pillArm.restart()
		RimeFocusRing { target: root; targetRadius: hSel.radius }
	}

	Row {
		id: hRow
		anchors.fill: parent
		visible: root.orientation === "horizontal"

		Repeater {
			id: hRep
			model: root.orientation === "horizontal" ? root.model : []

			delegate: Item {
				id: hTab
				readonly property bool isAction: modelData.action === true
				readonly property bool isActive: (!isAction && root.currentPage === modelData.key)
				                                 || root._standsFor(modelData)
				Accessible.role: isAction ? Accessible.Button : Accessible.PageTab
				Accessible.name: modelData.spoken || modelData.label || modelData.key
				Accessible.selectable: !isAction
				Accessible.selected: isActive
				Accessible.onPressAction: if (isAction) root.actionTriggered(modelData.key)
				// An action is a Tab stop of its own, after the list's one.
				activeFocusOnTab: isAction
				readonly property bool focusVisible: activeFocus
				readonly property real radius: hBg.radius
				Keys.onPressed: function (event) {
					InputModality.key(event)
					if (isAction && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
					                 || event.key === Qt.Key_Space)) {
						root.actionTriggered(modelData.key)
						event.accepted = true
					}
				}

				width:  root.hSlotWidth
				height: hRow.height

				// What this tab wants to draw, at the bar's current verbosity.
				readonly property real contentWidth: root.hStackLabels
					? Math.max(hIconS.implicitWidth, hLabelS.implicitWidth)
					: hIcon.implicitWidth
					  + (hLabel.visible ? root.hIconGap + hLabel.implicitWidth : 0)

				// Padding gives way before the content does, and the content
				// gives way before the slot does. Only a slot too narrow for a
				// bare icon reaches the clip, and then the clip is the honest
				// answer: half a glyph beats two tabs on top of each other.
				readonly property real pad:
					Math.max(0, Math.min(root.hPadMax,
					                     (root.hSlotRoom - contentWidth) / 2))

				// This tab's pill extent, which the shared selection takes.
				readonly property real pillW: hBg.width
				readonly property real pillH: hBg.height

				// Pill background
				Rectangle {
					id: hBg
					anchors.centerIn: parent
					width:  Math.min(root.hSlotRoom, hTab.contentWidth + 2 * hTab.pad)
					// The stacked form is two lines: the pill takes their height,
					// up to the slot's, so its clip cuts neither.
					height: root.hStackLabels
					        ? Math.min(parent.height, Math.max(parent.height - theme.px(8), hStack.implicitHeight))
					        : Math.max(0, parent.height - theme.px(8))
					radius: height / 2
					clip:   true

					// Hover only; the selection is the shared pill behind.
					// A tint of the palette's own text colour, so it reads on a light palette too.
					color: !hTab.isActive && hHov.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07) : "transparent"

					Behavior on color { MotionColor { role: "state" } }

					// Icon + label, drawn INSIDE the pill so the clip above is
					// the last word on where a glyph may land.
					Row {
						anchors.centerIn: parent
						visible: !root.hStackLabels
						spacing: hLabel.visible ? root.hIconGap : 0

						Text {
							id: hIcon
							text:           modelData.icon
							font.pixelSize: root.hIconSize
							anchors.verticalCenter: parent.verticalCenter
							color: hTab.isActive
							? Theme.active
							: (hHov.hovered ? Theme.textPrimary : Theme.textSecondary)
							Behavior on color { MotionColor { role: "state" } }
						}

						Text {
							id: hLabel
							visible:        root.hShowLabels && modelData.label !== undefined
							text:           modelData.label ?? ""
							font.pixelSize: root.hLabelSize
							font.weight:    hTab.isActive ? Font.Medium : Font.Normal
							anchors.verticalCenter: parent.verticalCenter
							color: hTab.isActive
							? Theme.active
							: (hHov.hovered ? Theme.textPrimary : Theme.textSecondary)
							Behavior on color { MotionColor { role: "state" } }
						}
					}

					// The stacked form: the icon over its label (stackFallback),
					// inside the pill like the Row, so the same clip holds it.
					Column {
						id: hStack
						anchors.centerIn: parent
						visible: root.hStackLabels
						spacing: 0
						Text {
							id: hIconS
							anchors.horizontalCenter: parent.horizontalCenter
							text:           modelData.icon
							font.pixelSize: root.hIconSize
							color: hIcon.color
						}
						Text {
							id: hLabelS
							anchors.horizontalCenter: parent.horizontalCenter
							text:           modelData.label ?? ""
							font.pixelSize: root.hStackLabelSize
							font.weight:    hTab.isActive ? Font.Medium : Font.Normal
							color: hIcon.color
						}
					}
				}


				// An action's keyboard ring, on its pill (the pill clips, so the
				// ring sits beside it rather than in it).
				Item { anchors.fill: hBg; RimeFocusRing { target: hTab } }

				HoverHandler { id: hHov; cursorShape: Qt.PointingHandCursor }
				// Fills the SLOT, not the pill. A tab whose pill has shrunk to
				// an icon is still clicked anywhere in its sixth of the bar.
				MouseArea {
					anchors.fill: parent
					onPressed:    InputModality.pointer()
					onClicked:    hTab.isAction ? root.actionTriggered(modelData.key)
					                            : root.pageChanged(modelData.key)
				}
			}
		}
	}

	// Bottom divider — horizontal only
	Rectangle {
		visible:        root.orientation === "horizontal"
		anchors.bottom: parent.bottom
		anchors.left:   parent.left
		anchors.right:  parent.right
		height:         1
		color:          Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
	}

	// ── VERTICAL metrics ──────────────────────────────────────────────────────
	readonly property int vRowPreferred: theme.px(60)
	readonly property int vRowMin:       Math.max(root.minTouch, theme.px(30))
	readonly property int vGap:          theme.px(4)
	readonly property int vLeftPad:      theme.px(16)
	readonly property int vIconGap:      theme.px(12)

	// A row is as tall as its share of the column, between a floor you can still
	// hit and the 60px it has always been. Only the floor is new: the old code
	// pinned the height at 60 and spread whatever was left over as spacing, so
	// nine rows in a 381px column asked for -19.9px of spacing and Qt obliged.
	readonly property int vRowHeight: {
		var n = root.model.length
		if (n <= 0)
			return root.vRowPreferred
		var fit = Math.floor((root.height - (n - 1) * root.vGap) / n)
		return Math.max(root.vRowMin, Math.min(root.vRowPreferred, fit))
	}

	// Slack still goes into the gaps, so a switcher with room to spare looks
	// exactly as it did — three audio tabs down the side of the popup are spread
	// over the whole height, not bunched in the middle. What is new is the floor
	// under it, which is where the overlap used to come from.
	readonly property int vSpacing: {
		var n = root.model.length
		if (n <= 1)
			return 0
		var slack = root.height - n * root.vRowHeight
		return Math.max(root.vGap, Math.floor(slack / (n - 1)))
	}

	readonly property int vContentHeight:
		root.model.length > 0
			? root.model.length * root.vRowHeight
			  + (root.model.length - 1) * root.vSpacing
			: 0

	// ── VERTICAL layout — Column in a Flickable ───────────────────────────────
	// The Flickable is the deliberate answer to "more rows than room": below the
	// floor the list scrolls instead of compressing further. It is inert — not
	// interactive, not clipping anything — whenever everything fits, which is
	// every default configuration.
	Flickable {
		id: vFlick
		anchors.fill: parent
		visible: root.orientation === "vertical"
		contentWidth:  width
		contentHeight: root.vContentHeight
		interactive:   root.orientation === "vertical"
		               && root.vContentHeight > root.height
		boundsBehavior: Flickable.StopAtBounds
		clip: interactive

		Rectangle {
			id: vSel
			readonly property Item cur: {
				vRep.count
				return root.currentIndex >= 0 ? vRep.itemAt(root.currentIndex) : null
			}
			visible: root.orientation === "vertical" && cur !== null
			x:      vCol.x
			width:  vCol.width
			y:      vSelY.value
			SpringFollower { id: vSelY; live: root._pillPlaced
			                 target: vSel.cur ? vCol.y + vSel.cur.y : 0 }
			height: root.vRowHeight
			radius: theme.cornerRadius * 2
			// A tint and an accent foreground, like every other selection in
			// the shell — the solid accent fill this column used was the
			// heaviest object on screen for the least important state.
			color:  Theme.surfaceSelected
			onCurChanged: {
				if (cur && !root._pillPlaced) pillArm.restart()
				// A selection moved by the keyboard stays in view. Only then: on
				// open the column keeps its scroll where it was (nav-geometry
				// measures the rows from the top of an unscrolled column).
				if (cur && vFlick.interactive && root.activeFocus) {
					var top = vCol.y + cur.y
					if (top < vFlick.contentY) vFlick.contentY = top
					else if (top + cur.height > vFlick.contentY + vFlick.height)
						vFlick.contentY = top + cur.height - vFlick.height
				}
			}
			RimeFocusRing { target: root; targetRadius: vSel.radius }
		}

		Column {
			id: vCol
			width:   vFlick.width
			spacing: root.vSpacing
			// Centred while there is slack, so a short list keeps the balanced
			// look it had; pinned to the top once it scrolls, because a
			// centred list you can scroll starts halfway through itself.
			y: vFlick.interactive
			   ? 0
			   : Math.max(0, (root.height - root.vContentHeight) / 2)

			readonly property bool hasLabels:
				root.model.length > 0 &&
				root.model[0].label !== undefined &&
				root.model[0].label !== ""

			Repeater {
				id: vRep
				model: root.orientation === "vertical" ? root.model : []

				delegate: Rectangle {
					id: vTab
					readonly property bool isActive: modelData.action !== true && root.currentPage === modelData.key

					Accessible.role: Accessible.PageTab
					Accessible.name: modelData.spoken || modelData.label || modelData.key
					Accessible.selectable: true
					Accessible.selected: isActive

					width:  vCol.width
					height: root.vRowHeight
					radius: theme.cornerRadius * 2
					clip:   true

					color: !vTab.isActive && vHov.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : "transparent"

					Behavior on color { MotionColor { role: "state" } }

					// Icon-only (no label)
					Text {
						visible:          !vCol.hasLabels
						anchors.centerIn: parent
						text:             modelData.icon
						font.pixelSize:   theme.fs(16)
						color: vTab.isActive ? Theme.active : Theme.text
						Behavior on color { MotionColor { role: "state" } }
					}

					// Icon + label row
					Row {
						visible: vCol.hasLabels
						anchors {
							left:           parent.left
							right:          parent.right
							leftMargin:     root.vLeftPad
							rightMargin:    root.vLeftPad
							verticalCenter: parent.verticalCenter
						}
						spacing: root.vIconGap

						Text {
							id: vIcon
							text:           modelData.icon
							font.pixelSize: theme.fs(15)
							anchors.verticalCenter: parent.verticalCenter
							color: vTab.isActive
								? Theme.active
								: (vHov.hovered ? Theme.textPrimary : Theme.textSecondary)
							Behavior on color { MotionColor { role: "state" } }
						}

						Text {
							// "Layout & Behavior" is wider than a 30% column at
							// any scale, and an unbounded Text would draw it
							// straight out of the pane.
							width: Math.max(0, vTab.width - 2 * root.vLeftPad
							                   - vIcon.implicitWidth - root.vIconGap)
							elide: Text.ElideRight
							text:           modelData.label ?? ""
							font.pixelSize: theme.fs(12)
							font.weight:    vTab.isActive ? Font.Medium : Font.Normal
							anchors.verticalCenter: parent.verticalCenter
							color: vTab.isActive
								? Theme.active
								: (vHov.hovered ? Theme.textPrimary : Theme.textSecondary)
							Behavior on color { MotionColor { role: "state" } }
						}
					}

					HoverHandler { id: vHov; cursorShape: Qt.PointingHandCursor }
					MouseArea {
						anchors.fill: parent
						onPressed:    InputModality.pointer()
						onClicked:    modelData.action === true ? root.actionTriggered(modelData.key)
						                                        : root.pageChanged(modelData.key)
					}

					// An icon-only tab says what it is on hover. Built only
					// while pointed at, so a column of tabs holds no windows.
					// A tab with no name to give (neither spoken nor a label)
					// gets none rather than its internal key. Loaded by URL:
					// BarTooltip is a Quickshell window, and naming the type
					// here would make this file need Quickshell to load at
					// all (qmltestrunner, keyboard-nav-test, has none).
					Loader {
						readonly property string tipText: modelData.spoken || modelData.label || ""
						active: !vCol.hasLabels && vHov.hovered && tipText !== ""
						onActiveChanged: {
							if (active)
								setSource(Qt.resolvedUrl("BarTooltip.qml"),
								          { target: vTab, leftOf: true, text: tipText, shown: true })
							else
								source = ""
						}
					}
				}
			}
		}
	}
}
