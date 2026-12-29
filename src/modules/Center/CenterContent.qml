import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Io
import "../../"
import "../../components"
import "../../services/home/."
import "../../services/terminals.js" as Terms
import "../../services/compositor/title.js" as Title
import "../../services/players.js" as Players

// CenterContent — scrollable dynamic island carousel.
//
// Active item order:
//   "title"     — always present (default)
//   "music"     — MPRIS player present
//   "timer"     — ClockState.timerRunning
//   "stopwatch" — ClockState.swRunning
//   "voice"     — push-to-talk is listening, transcribing or refusing (P1-023)
//   "touchpad"  — a paired phone is this computer's touchpad (TouchpadService)
//
// CenterNotchMonitor (internal QtObject) watches ClockState and
// handles urgent transitions:
//   • timer <= 30s remaining → force-scroll to timer, text blinks red
//   • stopwatch active → appears in carousel, scrolls if on title
//
// Cava bars: single Rectangle per bar, anchors.centerIn — grows
// symmetrically. No center rounding artefact. 5px wide.

Item {
	id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }   // P1-040: this output's sizes

	required property string screenName

	width:  theme.cNotchMinWidth
	height: 30

	// ── Required notch width for the current carousel item ────────────────────
	// TopBar.cWidth reads this so the notch always matches what is visible,
	// even if the user scrolls away from record_active while recording.
	readonly property int fw: theme.notchRadius
	readonly property int requiredWidth: theme.cNotchMinWidth
	// ── MPRIS ─────────────────────────────────────────────────────────────────
	// Music only, never a video (players.js, isMusic).
	// A computer player ahead of a phone's (players.js): the media keys act on
	// the computer's players first, and reach a phone's player only when the
	// computer has none (rime-os's rime-media-key, via src/scripts/media-key.sh).
	readonly property var    player:    Players.preferLocal(Players.music(Mpris.players.values))
	readonly property bool   isPlaying: player?.playbackState === MprisPlaybackState.Playing
	?? false
	readonly property string artUrl:    player?.trackArtUrl ?? ""

	// ── Focused window title ──────────────────────────────────────────────────
	// The notch shows the focused window's title as it is now, from
	// CompositorService on every compositor: the page in a browser tab, the
	// folder in a file manager. A window with no title shows its app's name.
	readonly property string activeTitle: Title.notchLabel(CompositorService.focusedTitle, root.activeApp)

	// The app's name, from its id (Hyprland's class, niri's app_id, labwc's
	// foreign-toplevel app id) and that app's desktop entry: "helium" ->
	// "Helium", "org.gnome.Nautilus" -> "Files". A known terminal is named from
	// terminals.js, and an app with no desktop entry shows its id.
	readonly property string activeApp: {
		const id = CompositorService.focusedAppName
		DesktopEntries.applications.values   // look again when the app list changes
		const e = (id && id !== "Desktop") ? DesktopEntries.heuristicLookup(id) : null
		const term = Terms.keyForAppId(id) !== "" ? Terms.displayName(id) : ""
		return Title.appLabel(id, e ? e.name : "", term)
	}

	// Tracking the focused window costs a hyprctl call per raw event on
	// Hyprland, so it is held only while this notch can actually be seen. A
	// fullscreen window unmaps the bar — during a game, that is the whole
	// session — and the old code kept querying anyway.
	ServiceRef {
		service: CompositorService.titleRef
		active:  !ShellState.fullscreenCovers(root.screenName)
	}

	// ── Dynamic item list ─────────────────────────────────────────────────────
	property var  _items:         ["title"]
	property int  _carouselIndex: 0
	readonly property real _itemStride: 45  // 30px height + 15px spacing

	function _rebuildItems(autoScrollType) {
		var currentType = (_items.length > _carouselIndex)
		? _items[_carouselIndex] : "title"

		var list = ["title"]
		if (root.player                    !== null) list.push("music")
		if (ClockState.timerStarted)                   list.push("timer")
		if (ClockState.swStarted)                      list.push("stopwatch")
		if (ShellState.screenRecord && !ScreenRecService.recording) list.push("record_setup")
		if (ScreenRecService.recording)           list.push("record_active")
		// P1-023's "microphone indicator visible", and the reason it is not
		// gated on micOpen alone: a REFUSAL has to be visible too, or a person
		// who has not configured the speech-to-text hook presses the key and
		// nothing whatsoever happens. indicatorLabel is "" only at idle, so one
		// string decides presence and supplies the text, and there is no second
		// copy of the phase table in here to drift from the reducer's.
		if (PushToTalkService.indicatorLabel !== "") list.push("voice")
		// A phone moving the pointer and typing here (rime-os contract §2.16):
		// on for as long as the daemon's input.json says live, with a Stop.
		if (TouchpadService.live) list.push("touchpad")

		root._items = list

		var idx = list.indexOf(currentType)
		if (idx < 0) idx = 0

		if (autoScrollType) {
			var nIdx = list.indexOf(autoScrollType)
			if (nIdx >= 0) {
				// Screen rec always takes priority — scroll regardless of where we are.
				// Other items only auto-scroll when coming from "title".
				var isScreenRec = (autoScrollType === "record_setup" ||
				autoScrollType === "record_active")
				// An open microphone gets the same override, and for a stronger reason
				// than a screen recording: push-to-talk is a TOGGLE because niri has no
				// release bind, so the failure it has to defend against is a hot mic the
				// user forgot. An indicator parked behind whatever they last scrolled to
				// would not defend against it.
				// And a phone that has started driving this computer: a person at the
				// keyboard must see it begin, wherever the carousel was.
				if (isScreenRec || autoScrollType === "voice" || autoScrollType === "touchpad"
				    || currentType === "title")
				idx = nIdx
			}
		}

		root._carouselIndex = idx
		carouselY.target = idx * root._itemStride
	}

	// Force-scroll to a specific type regardless of where the user is
	function _forceScrollTo(type) {
		var idx = root._items.indexOf(type)
		if (idx < 0) return
		root._carouselIndex = idx
		carouselY.target = idx * root._itemStride
	}

	onPlayerChanged: _rebuildItems(player !== null ? "music" : null)

	// ── State monitor — timer urgency + carousel transitions ─────────────────
	readonly property bool timerUrgent:
	ClockState.timerRunning && ClockState.timerLeft <= 30 && ClockState.timerLeft > 0

	Connections {
		target: ClockState

		function onTimerRunningChanged() {
			root._rebuildItems(ClockState.timerRunning ? "timer" : null)
		}

		function onSwStartedChanged() {
			root._rebuildItems(ClockState.swStarted ? "stopwatch" : null)
			root._forceScrollTo("stopwatch")
		}

		function onTimerLeftChanged() {
			if (ClockState.timerRunning && ClockState.timerLeft === 30 || ClockState.timerRunning && ClockState.timerLeft === 10)
			root._forceScrollTo("timer")
		}
		
		function onTimerStartedChanged() {
			root._rebuildItems(ClockState.timerStarted ? "timer" : null)
			root._forceScrollTo("timer")
		}
	}

	Connections {
		target: ShellState
		function onScreenRecordChanged() {
			if (ShellState.screenRecord && !ScreenRecService.recording)
			root._rebuildItems("record_setup")
			else if (!ShellState.screenRecord)
			root._rebuildItems(null)
		}
	}

	Connections {
		target: PushToTalkService
		// One signal, because one string decides both presence and text.
		function onIndicatorLabelChanged() {
			root._rebuildItems(PushToTalkService.indicatorLabel !== "" ? "voice" : null)
			if (PushToTalkService.micOpen) root._forceScrollTo("voice")
		}
	}

	Connections {
		target: TouchpadService
		function onLiveChanged() {
			root._rebuildItems(TouchpadService.live ? "touchpad" : null)
		}
	}
	// A bar made while a phone is already the touchpad (a screen plugged in,
	// the Shell started mid-session) shows it from the start.
	Component.onCompleted: if (TouchpadService.live) root._rebuildItems("touchpad")

	Connections {
		target: ScreenRecService
		function onRecordingChanged() {
			if (ScreenRecService.recording)
			root._rebuildItems("record_active")
			else
			root._rebuildItems(null)
		}
	}

	// ── Scroll debounce ───────────────────────────────────────────────────────
	property bool _scrollBusy: false
	Timer {
		id: scrollCooldown
		interval: 250
		onTriggered: root._scrollBusy = false
	}

	// ── Cava — shared via CavaService singleton ─────────────────────────────
	readonly property int _cavaBars: CavaService.barCount
	readonly property var _bars:     CavaService.bars

	// ── Carousel ──────────────────────────────────────────────────────────────
	Item {
		anchors.fill: parent

		opacity: Popups.dashboardOpen ? 0 : 1
		visible: opacity > 0
		Behavior on opacity { MotionFade {} }

		WheelHandler {
			acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
			onWheel: function(event) {
				// Block scroll only during setup (not during active recording)
				if (ShellState.screenRecord && !ScreenRecService.recording) return
				if (root._scrollBusy) return
				root._scrollBusy = true
				scrollCooldown.restart()

				var maxIdx = root._items.length - 1
				if (event.angleDelta.y < 0)
				root._carouselIndex = Math.min(maxIdx, root._carouselIndex + 1)
				else
				root._carouselIndex = Math.max(0, root._carouselIndex - 1)

				carouselY.target = root._carouselIndex * root._itemStride
			}
		}

		ListView {
			id: statusList
			anchors.fill: parent
			orientation:  ListView.Vertical
			spacing:      15
			clip:         true
			snapMode:     ListView.SnapOneItem
			interactive:  false

			// The carousel scrolls on a spring: a second scroll mid-travel bends
			// toward the next item instead of restarting (SpringFollower). Written
			// imperatively, not bound: a ListView writes its own contentY (a model
			// change, a snap), and a binding it overwrote would stop following.
			SpringFollower { id: carouselY; role: "page"; onValueChanged: statusList.contentY = value }

			model: root._items

			delegate: Item {
				required property string modelData
				required property int    index

				width:  theme.cNotchMinWidth
				height: 30

				// ── Title ──────────────────────────────────────────────────────
				Text {
					anchors.fill: parent
					visible:      modelData === "title"
					text:         root.activeTitle
					color:        Theme.text
					font.pixelSize: theme.fs(13)
					verticalAlignment:   Text.AlignVCenter
					horizontalAlignment: Text.AlignHCenter
					// leftPadding:  8u					rightPadding: 8
					elide:        Text.ElideRight
				}

				// ── Music ──────────────────────────────────────────────────────
				Item {
					id: musicItem
					anchors.fill: parent
					anchors.leftMargin: root.fw/2
					anchors.rightMargin: root.fw/2
					visible:      modelData === "music"

					// Tell CavaService whether these bars are actually on screen.
					// Declarative, so it cannot drift out of sync the way an
					// increment/decrement counter does. When the carousel is on
					// another card — or the whole bar is hidden for a fullscreen
					// window — cava has no reason to be running.
					Binding {
						target:   CavaService
						property: "centerWants"
						value:    musicItem.visible && root.visible
					}

					readonly property int artSize: 20
					readonly property int artPad:   7

					Item {
						x:    parent.artPad
						anchors.verticalCenter: parent.verticalCenter
						width:  parent.artSize
						height: parent.artSize

						Rectangle {
							anchors.fill:  parent
							radius:        width / 2
							color:         Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.18)
							border.color:  Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.38)
							border.width:  1
							visible:       root.artUrl === ""
							Text {
								anchors.centerIn: parent
								text:           "♪"
								font.pixelSize: theme.fs(9)
								color:          Theme.active
							}
						}

						// Round the album art by clipping rather than by masking.
						//
						// This was a `layer.enabled` Rectangle acting as a mask
						// plus a `layer.enabled` Image with a MultiEffect
						// sampling it: two offscreen framebuffers and a mask
						// texture, permanently allocated inside the bar, which
						// is a layer-shell surface that is mapped for the entire
						// session. Every one of the other 15 effect sites in the
						// shell is inside a popup and therefore transient; these
						// two were not.
						//
						// ClippingRectangle does the same rounding with a
						// shader-based clip and no render target, so the bar
						// stops carrying two FBOs to round a 20px thumbnail.
						ClippingRectangle {
							anchors.fill: parent
							radius:       width / 2
							color:        "transparent"
							visible:      root.artUrl !== ""

							Image {
								anchors.fill: parent
								source:       root.artUrl
								fillMode:     Image.PreserveAspectCrop
								smooth:       true
								cache:        true
							}
						}
					}

					Item {
						id: barsArea
						anchors {
							left:        parent.left
							leftMargin:  parent.artPad + parent.artSize + 5
							right:       parent.right
							rightMargin: 5
							top:         parent.top
							bottom:      parent.bottom
						}

						readonly property real _barW:       5
						readonly property real _barSpacing: Math.max(
							1,
							(width - _barW * root._cavaBars) / Math.max(1, root._cavaBars - 1))
							readonly property real _maxBarH:    height / 2

							Row {
								anchors.fill: parent
								spacing:      barsArea._barSpacing

								// model is the COUNT, not the array. CavaService replaces
								// `bars` with a new array 30 times a second, and a Repeater
								// cannot diff an array model — it destroyed and rebuilt all
								// 32 delegates every frame. Binding to a fixed count keeps
								// the delegates alive for the lifetime of the bar and lets
								// each one's height binding re-evaluate on its own, which is
								// what the scene graph is good at.
								//
								// The per-delegate `Behavior on height` is gone with it: a
								// 50 ms animation restarted every 33 ms never reached its
								// target, and cava already smooths via noise_reduction = 77.
								Repeater {
									model: root._cavaBars
									delegate: Item {
										required property int index
										width:  barsArea._barW
										height: barsArea.height
										readonly property real _amp:
											(root._bars[index] !== undefined ? root._bars[index] : 0) / 100.0
										Rectangle {
											anchors.centerIn: parent
											width:  barsArea._barW
											height: Math.max(2, parent._amp * barsArea._maxBarH * 2)
											radius: width / 2
											color:  Qt.rgba(
												Theme.active.r, Theme.active.g, Theme.active.b,
												0.28 + parent._amp * 0.72)
											}
										}
									}
								}
							}
						}

						// ── Timer ──────────────────────────────────────────────────────
						Item {
							anchors.fill: parent
							visible:      modelData === "timer"

							// Icon — left edge of notch
							Text {
								anchors {
									left:           parent.left
									leftMargin:     root.fw
									verticalCenter: parent.verticalCenter
								}
								text:           "󰔟"
								font.pixelSize: theme.fs(16)
								color:          root.timerUrgent ? Theme.danger : Theme.active
								Behavior on color { MotionColor { role: "state" } }
							}

							// Time display — centered in remaining space
							Text {
								id: timerText
								anchors {
									left:           parent.left
									leftMargin:     8
									right:          parent.right
									rightMargin:    8
									verticalCenter: parent.verticalCenter
								}
								text:           ClockState.timerDisplay
								font.pixelSize: theme.fs(15)
								font.weight:    Font.Bold
								font.family:    "JetBrains Mono"
								horizontalAlignment: Text.AlignHCenter
								color:          root.timerUrgent ? Theme.danger : Theme.text
								Behavior on color { MotionColor { role: "state" } }

								// Blink when urgent — opacity pulses 1 → 0.25 → 1
								SequentialAnimation on opacity {
									id: timerBlink
									running:  root.timerUrgent && Motion.ambient
									// Finish the current beat when gated off, so it rests at its
									// end value instead of freezing mid-fade (Reduce Motion mid-pulse).
									alwaysRunToEnd: true
									loops:    Animation.Infinite
									NumberAnimation { to: 0.25; duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
									NumberAnimation { to: 1.0;  duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
								}

								// Snap back to full opacity when blink stops
								Connections {
									target: timerBlink
									function onRunningChanged() {
										if (!timerBlink.running) timerText.opacity = 1.0
									}
								}
							}
							// Icon — right edge of notch
							Row{
								anchors {
									right:          parent.right
									rightMargin:    root.fw
									verticalCenter: parent.verticalCenter
								}
								spacing: root.fw

								Text {
									anchors {
										verticalCenter: parent.verticalCenter
									}
									text:           ClockState.timerRunning ? "󱫟" : "󱫡"
									font.pixelSize: theme.fs(16)
									color:          _timerPauseHov.hovered ? Theme.active : Theme.text
									HoverHandler { id: _timerPauseHov;  }
									MouseArea {
										anchors.fill: parent
										cursorShape: Qt.PointingHandCursor
										onClicked: ClockState.timerRunning = !ClockState.timerRunning
									}
								}
								Text {
									anchors {
										verticalCenter: parent.verticalCenter
									}
									text:			"󱫥"
									font.pixelSize: theme.fs(16)
									color:			_timerResetHov.hovered ? Theme.active : Theme.text
									HoverHandler { id: _timerResetHov; cursorShape: Qt.PointingHandCursor }
									MouseArea {
										anchors.fill: parent
										cursorShape: Qt.PointingHandCursor
										onClicked: {
											ClockState.requestTimerReset()
										}
									}
								}
							}
						}
						// ── Stopwatch ──────────────────────────────────────────────────
						Item {
							anchors.fill: parent
							visible:      modelData === "stopwatch"

							// Icon — left edge of notch
							Text {
								anchors {
									left:           parent.left
									leftMargin:     root.fw
									verticalCenter: parent.verticalCenter
								}
								text:           ""
								font.pixelSize: theme.fs(16)
								color:          Theme.active
							}

							// Running time — centered in remaining space
							Text {
								anchors {
									left:           parent.left
									leftMargin:     8
									right:          parent.right
									rightMargin:    8
									verticalCenter: parent.verticalCenter
								}
								text:           ClockState.swDisplay
								font.pixelSize: theme.fs(15)
								font.weight:    Font.Bold
								font.family:    "JetBrains Mono"
								horizontalAlignment: Text.AlignHCenter
								color:          Theme.text
							}
							// Icon — right edge of notch
							Row{
								anchors {
									right:          parent.right
									rightMargin:    root.fw
									verticalCenter: parent.verticalCenter
								}
								spacing: root.fw
								
								Text {
									anchors {
										verticalCenter: parent.verticalCenter
									}
									text:           ClockState.swRunning ? "󱫟" : "󱫡"
									font.pixelSize: theme.fs(16)
									color:          _pauseHov.hovered ? Theme.active : Theme.text
									HoverHandler { id: _pauseHov;  }
									MouseArea {
										anchors.fill: parent
										cursorShape: Qt.PointingHandCursor
										onClicked: {
										ClockState.swRunning = !ClockState.swRunning
										}
									}
								}
								Text {
									anchors {
										verticalCenter: parent.verticalCenter
									}
									text:			"󱫥"
									font.pixelSize: theme.fs(16)
									color:			_notchResetHov.hovered ? Theme.active : Theme.text
										
									HoverHandler { id: _notchResetHov; cursorShape: Qt.PointingHandCursor }
									MouseArea {
											anchors.fill: parent
											cursorShape: Qt.PointingHandCursor
											onClicked: {
												ClockState.requestStopwatchReset()
											}
										}
									}
							}
						}

						// ── Record setup — strip buttons + Record button ───────────────
						Item {
							anchors{
								fill: parent
								leftMargin: root.fw/2
								rightMargin: root.fw/2
							}
							
							visible:      modelData === "record_setup"

							Row {
								anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
								spacing: 6

								// ── Capture strip button ───────────────────────────────
								Item {
									anchors.verticalCenter: parent.verticalCenter
									width:  csRow.implicitWidth + 14
									height: 22

									Rectangle {
										anchors.fill: parent
										radius:       height / 2
										color: ScreenRecService.openStrip === "capture"
										? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.15)
										: csH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
										border.color: ScreenRecService.openStrip === "capture"
										? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.3)
										: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
										border.width: 1
										Behavior on color        { MotionColor { role: "state" } }
										Behavior on border.color { MotionColor { role: "state" } }
									}
									Row {
										id: csRow
										anchors.centerIn: parent
										spacing: 5
										Text {
											text: ScreenRecService.captureIcon
											font.pixelSize: theme.fs(13)
											color: ScreenRecService.openStrip === "capture"
											? Theme.active : Theme.textPrimary
											anchors.verticalCenter: parent.verticalCenter
											Behavior on color { MotionColor { role: "state" } }
										}
										Text {
											text: ScreenRecService.captureLabel
											font.pixelSize: theme.fs(11)
											color: ScreenRecService.openStrip === "capture"
											? Theme.active : Theme.textPrimary
											anchors.verticalCenter: parent.verticalCenter
											Behavior on color { MotionColor { role: "state" } }
										}
										Text {
											text: "▾"; font.pixelSize: theme.fs(8)
											color: Theme.textSecondary
											anchors.verticalCenter: parent.verticalCenter
										}
									}
									HoverHandler {
										id: csH
										onHoveredChanged: {
											if (hovered) {
												var pos = parent.mapToItem(null, 0, 0)
												ScreenRecService.popupTargetX = pos.x
												ScreenRecService.popupTargetWidth = parent.width

												ScreenRecService.openStrip = "capture"
												ScreenRecService.keepStripOpen()
											} else {
												ScreenRecService.scheduleStripClose()
											}
										}
									}
								}

								// ── Audio strip button ─────────────────────────────────
								Item {
									anchors.verticalCenter: parent.verticalCenter
									width:  asRow.implicitWidth + 14
									height: 22

									Rectangle {
										anchors.fill: parent
										radius:       height / 2
										color: ScreenRecService.openStrip === "audio"
										? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.15)
										: asH.hovered ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.04)
										border.color: ScreenRecService.openStrip === "audio"
										? Qt.rgba(Theme.active.r, Theme.active.g, Theme.active.b, 0.3)
										: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
										border.width: 1
										Behavior on color        { MotionColor { role: "state" } }
										Behavior on border.color { MotionColor { role: "state" } }
									}
									Row {
										id: asRow
										anchors.centerIn: parent
										spacing: 5
										Text {
											text: "🎙"; font.pixelSize: theme.fs(12)
											anchors.verticalCenter: parent.verticalCenter
										}
										Text {
											text: ScreenRecService.audioLabel
											font.pixelSize: theme.fs(11)
											color: ScreenRecService.openStrip === "audio"
											? Theme.active : Theme.textPrimary
											anchors.verticalCenter: parent.verticalCenter
											Behavior on color { MotionColor { role: "state" } }
										}
										Text {
											text: "▾"; font.pixelSize: theme.fs(8)
											color: Theme.textSecondary
											anchors.verticalCenter: parent.verticalCenter
										}
									}
									HoverHandler {
										id: asH
										onHoveredChanged: {
											if (hovered) {
												var pos = parent.mapToItem(null, 0, 0)
												ScreenRecService.popupTargetX = pos.x
												ScreenRecService.popupTargetWidth = parent.width

												ScreenRecService.openStrip = "audio"
												ScreenRecService.keepStripOpen()
											} else {
												ScreenRecService.scheduleStripClose()
											}
										}
									}
								}

								// Flexible spacer
								Item {
									anchors.verticalCenter: parent.verticalCenter
									height: 1
									width: parent.width
									- csRow.implicitWidth - 14
									- asRow.implicitWidth - 14
									- recBtnLabel.implicitWidth - 24
									- parent.spacing * 3
								}

								// ── Record button ──────────────────────────────────────
								Rectangle {
									anchors.verticalCenter: parent.verticalCenter
									width:  recBtnLabel.implicitWidth + 24
									height: 22
									radius: height / 2
									color:  recBtnH.hovered
									? Qt.rgba(0.9, 0.2, 0.2, 0.85)
									: Qt.rgba(0.8, 0.1, 0.1, 0.7)
									Behavior on color { MotionColor {} }
									Row {
										anchors.centerIn: parent
										spacing: 5
										Rectangle {
											width: 7; height: 7; radius: 4
											color: Theme.fixedLight
											anchors.verticalCenter: parent.verticalCenter
										}
										Text {
											id: recBtnLabel
											text: "Record"
											font.pixelSize: theme.fs(11); font.weight: Font.Medium
											color: Theme.fixedLight
											anchors.verticalCenter: parent.verticalCenter
										}
									}
									HoverHandler { id: recBtnH}
									MouseArea { anchors.fill: parent;cursorShape: Qt.PointingHandCursor; onClicked: ScreenRecService.startRecording() }
								}
							}
						}

						// ── Record active — ● (Left) | Timer + Cava (Center) | Trash + Stop (Right) ──
						Item {
							anchors{
								fill: parent
								leftMargin: root.fw/2
								rightMargin: root.fw/2
							}
							visible:      modelData === "record_active"

							// Left: dot + timer, anchored left
							Row {
								anchors {
									left:           parent.left
									leftMargin:    10
									verticalCenter: parent.verticalCenter
								}
								spacing: 7

								// Pulsing red dot
								// KEPT deliberately. The recording-indicator red, matching the
								// Qt.rgba(0.9,0.2,0.2,…) fills around it — a camera tally light,
								// not a danger state. Theme.danger would move it away from the
								// rest of the recording controls.
								Rectangle {
									width:  8; height: 8; radius: 4
									color:  "#ff4444"
									anchors.verticalCenter: parent.verticalCenter
									SequentialAnimation on opacity {
										running: ScreenRecService.recording && Motion.ambient
										// Finish the current beat when gated off, so it rests at its
										// end value instead of freezing mid-fade (Reduce Motion mid-pulse).
										alwaysRunToEnd: true
										loops:   Animation.Infinite
										NumberAnimation { to: 0.25; duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
										NumberAnimation { to: 1.0;  duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
									}
								}

								// Elapsed time
								Text {
									anchors.verticalCenter: parent.verticalCenter
									text:           ScreenRecService.elapsedDisplay
									font.pixelSize: theme.fs(13); font.weight: Font.Bold
									font.family:    "JetBrains Mono"
									color:          Theme.text
								}
							}

							// Center: cava
							Item {
								id: recCava
								anchors.centerIn: parent
								width:  44
								height: 20

								readonly property real _bw:   4
								readonly property real _sp:   Math.max(1, (width - _bw * 12) / 5)
								readonly property real _maxH: height / 2

								Row {
									anchors.fill: parent
									spacing:      recCava._sp

									Repeater {
										model: ScreenRecService.audioBars
										delegate: Item {
											required property int modelData
											width:  recCava._bw
											height: recCava.height
											readonly property real _amp: modelData / 100.0
											Rectangle {
												anchors.centerIn: parent
												width:  recCava._bw
												height: Math.max(2, _amp * recCava._maxH * 2)
												radius: width / 2
												color: ScreenRecService.audioMic || ScreenRecService.audioSystem
												? Qt.rgba(0.95, 0.3, 0.3, 0.30 + _amp * 0.70)
												: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
											}
										}
									}
								}
							}

							// Right: trash + stop, anchored right
							Row {
								anchors {
									right:          parent.right
									rightMargin:    10
									verticalCenter: parent.verticalCenter
								}
								spacing: root.fw/2

								// Discard button
								Rectangle {
									anchors.verticalCenter: parent.verticalCenter
									width: 22; height: 22; radius: 5
									color: recDiscardH.hovered
									? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)
									: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.05)
									Behavior on color { MotionColor {} }
									Text {
										anchors.centerIn: parent
										text:           "󰩺"
										font.pixelSize: theme.fs(11)
										color:          recDiscardH.hovered
										? Qt.rgba(1, 0.4, 0.4, 1.0)
										: Theme.textSecondary
										Behavior on color { MotionColor {} }
									}
									HoverHandler { id: recDiscardH }
									MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ScreenRecService.discardRecording() }
								}

								// Stop button
								Rectangle {
									anchors.verticalCenter: parent.verticalCenter
									width: 22; height: 22; radius: 5
									color: recStopH.hovered
									? Qt.rgba(0.9, 0.2, 0.2, 0.55)
									: Qt.rgba(0.8, 0.1, 0.1, 0.32)
									Behavior on color { MotionColor {} }
									Text {
										anchors.centerIn: parent
										text:           "⏹"
										font.pixelSize: theme.fs(10)
										// KEPT — a LIGHT red reading on the dark red fill above. It is a
										// fixed-contrast foreground, not the danger accent.
										color:          "#ff9999"
									}
									HoverHandler { id: recStopH }
									MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: ScreenRecService.stopRecording() }
								}
							}
						}

						// ── Voice / push-to-talk (roadmap P1-023, ROADMAP.md §8.2) ──────────────
						//
						// "Microphone indicator visible" and "target session explicit" are two of
						// P1-023's three acceptance criteria, and they are one widget: the text is
						// PushToTalkService.indicatorLabel, which the reducer builds as
						// "Listening → claude · rime-shell". The destination is named in the same
						// breath as the fact that the microphone is open, because an indicator that
						// says "recording" without saying where is the half that matters least.
						//
						// Nothing here re-derives a phase. The label comes from the reducer and the
						// dot pulses on micOpen, so this cannot disagree with the machine that
						// owns the microphone — which is the whole reason the state lives in a
						// reducer `node tests/push-to-talk-test.js` can drive.
						Item {
							anchors {
								fill: parent
								leftMargin: root.fw/2
								rightMargin: root.fw/2
							}
							visible:      modelData === "voice"

							Row {
								anchors.centerIn: parent
								spacing: 8

								// The tally light. It pulses only while the microphone is actually
								// open; while transcribing or explaining a refusal it holds still, so
								// "the mic is on" is never something the user has to infer from a
								// colour alone.
								//
								// Theme.danger and NOT the #ff4444 the screen recorder's dot above
								// uses. That literal is allowlisted in check-color-tokens.sh for a
								// reason that does not transfer: it sits among Qt.rgba(0.9,0.2,0.2)
								// recording fills and has to match them. This dot sits on its own, so
								// it can have the token — which follows the palette and, unlike a
								// fixed hex, is measured to clear 4.5:1 on every surface it is drawn
								// on (Colors.qml:93-99). A forgotten hot microphone is also the one
								// hazard this whole feature is designed around, which is what the
								// danger token is for.
								Rectangle {
									anchors.verticalCenter: parent.verticalCenter
									width:  8; height: 8; radius: 4
									color:  PushToTalkService.micOpen ? Theme.danger : Theme.subtext
									SequentialAnimation on opacity {
										running: PushToTalkService.micOpen && Motion.ambient
										// Finish the current beat when gated off, so it rests at its
										// end value instead of freezing mid-fade (Reduce Motion mid-pulse).
										alwaysRunToEnd: true
										loops:   Animation.Infinite
										NumberAnimation { to: 0.25; duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
										NumberAnimation { to: 1.0;  duration: Motion.pulseHalf; easing.type: Easing.InOutSine }
									}
								}

								// The reducer's own sentence, including which session the words are
								// going to. Elided rather than allowed to widen the notch without
								// limit: a project name can be arbitrarily long.
								Text {
									anchors.verticalCenter: parent.verticalCenter
									text:           PushToTalkService.indicatorLabel
									font.pixelSize: theme.fs(12); font.weight: Font.Medium
									color:          Theme.text
									elide:          Text.ElideRight
									maximumLineCount: 1
									width:          Math.min(implicitWidth, 240)
								}

								// Seconds left before the cap closes it, and only while it is open.
								// The cap is what makes a toggle defensible when niri cannot give us a
								// release bind; showing it is what stops the cap being a surprise.
								Text {
									anchors.verticalCenter: parent.verticalCenter
									visible:        PushToTalkService.micOpen
									text:           Math.ceil(PushToTalkService.remainingMs / 1000) + "s"
									font.pixelSize: theme.fs(11)
									font.family:    "JetBrains Mono"
									color:          Theme.subtext
								}
							}
						}

						// ── A phone as this computer's touchpad (rime-os contract §2.16) ──
						TouchpadNotice {
							anchors {
								fill: parent
								leftMargin: root.fw/2
								rightMargin: root.fw/2
							}
							visible: modelData === "touchpad"
						}

					} // delegate
				}
			}

			// ── Click to toggle dashboard ─────────────────────────────────────────────
			// TapHandler has lower implicit grab priority than child MouseAreas.
			// Clicks on Stop / Discard buttons are handled by their own MouseAreas
			// first and never reach here. Tapping empty notch space opens dashboard.
			TapHandler {
				onTapped: {
					// Do nothing during screen rec setup — ESC / cancel button handles it
					if (ShellState.screenRecord && !ScreenRecService.recording) return
					var next = !Popups.dashboardOpen || Popups.dashboardScreen !== root.screenName
					Popups.closeAll()
					if (next) Popups.dashboardScreen = root.screenName
					Popups.dashboardOpen = next
				}
			}
		}
