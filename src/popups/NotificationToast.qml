import QtQuick
import Quickshell.Services.Notifications
import "../services/"
import "../"

// ─────────────────────────────────────────────────────────────────────────────
// NotificationToast — one notification at a time, under the right notch.
//
// A pane of RightPanel (RIGHT_POUR), which draws the body and reveals this at
// its finished layout; `showing` is what asks the bar's right clock to open for
// it (RightPanel pushes it to TopBar.rightToastShowing, per screen). The queue
// logic is unchanged from when this was its own window: one card, the rest
// queued, identity deciding whether a delivery is new.
//
// Two rules are new with the shared surface:
//   * it does not show while the network panel or the notification centre is
//     up (`blocked`) — the body is theirs — and a toast on screen when one of
//     them opens is dismissed; opening the centre drops the queue as well,
//     since the centre lists every one of them;
//   * the next queued toast waits for the surface to have finished closing
//     (`surfaceIdle`) rather than for a timer's guess at how long that takes.
//
// A notification that takes an inline reply gets a Reply button here, but no
// field: this pane takes no keyboard (RightPanel gives the surface the keys
// only for a pane the user opened, never for a toast, which arrives unasked).
// Reply opens the centre with that notification's field open and focused
// (Popups.replyToNotification); the centre opening retires the toast as it
// always does (`blocked`), and the notification stays.
// ─────────────────────────────────────────────────────────────────────────────
Item {
	id: root

	property ThemeSet theme: ThemeSet {}

	readonly property int toastWidth: theme.notificationToastWidth
	readonly property int fw: theme.notchRadius

	// The body's finished size (W1 - the notch radius the pour adds, and D1).
	width:  toastWidth + fw
	readonly property int bodyHeight: cardCol.y + cardCol.implicitHeight + 24

	// Set by RightPanel.
	property bool blocked:     false
	property bool surfaceIdle: true

	property bool showing:       false
	property var  current:       null
	property var  queue:         []
	property bool _advancePending: false

	// Called by LazyPopup right after this window is built. The notification
	// that caused the build was announced before this object existed, so take
	// it from the service rather than waiting for the next one to arrive.
	function applyOpenState() {
		if (root.current !== null) return
		const n = NotificationService.lastToast
		if (!n || !n.tracked) return
		if (root.queue.indexOf(n) !== -1) return
		root.startShow(n)
	}

	Connections {
		target: NotificationService
		function onNotificationAdded(n) {
			if (!n || !n.tracked) return
			// This window may have been built BY this very notification, in
			// which case applyOpenState already claimed it and the signal is a
			// second delivery of the same thing — it showed twice, five seconds
			// apart. Identity decides, so either path may run first.
			if (n === root.current || root.queue.indexOf(n) !== -1) return
			// The centre is open and lists it; a toast afterwards would repeat it.
			if (Popups.notificationsOpen) return
			if (root.current === null && !root.blocked && !root._advancePending) {
				root.startShow(n)
			} else {
				root.queue = [...root.queue, n]
			}
		}
	}

	// Do Not Disturb turned on: what is showing goes, and nothing queued follows.
	Connections {
		target: ShellState
		function onDndChanged() {
			if (!ShellState.dnd) return
			root.queue = []
			if (root.current !== null && !root._advancePending) root.startDismiss()
		}
	}

	function reply() {
		const n = root.current
		if (!n || !n.tracked || !n.hasInlineReply) return
		Popups.replyToNotification(n.id)
	}

	function startShow(n) {
		root.current       = n
		root.showing       = false
		slideInTimer.restart()
		Popups.notificationToastOpen = false
	}

	function startDismiss() {
		autoTimer.stop()
		slideInTimer.stop()
		root.showing = false
		Popups.notificationToastOpen = false
		root._advancePending = true
		root._advance()
	}

	// The next toast, once the surface this one was on has actually gone.
	function _advance() {
		if (!root._advancePending || !root.surfaceIdle || root.blocked) return
		root._advancePending = false
		// A queued notification its sender (or the centre) has closed since it
		// was queued is gone: it must not toast. Measured by
		// tests/visual/stress-matrix.sh — a burst of 12, closed at once by
		// their sender, went on toasting one by one for a minute.
		const live = root.queue.filter(function (q) { return q && q.tracked })
		if (live.length > 0) {
			root.queue = live.slice(1)
			root.startShow(live[0])
		} else {
			root.queue = []
			root.current = null
		}
	}
	onSurfaceIdleChanged: root._advance()
	onBlockedChanged: {
		if (root.blocked) {
			if (Popups.notificationsOpen) root.queue = []
			if (root.current !== null) root.startDismiss()
		} else {
			root._advance()
		}
	}

	Connections {
		target:               root.current
		ignoreUnknownSignals: true
		function onClosed() { if (root.current !== null && !root._advancePending) root.startDismiss() }
	}

	Timer {
		id:          slideInTimer
		interval:    30
		onTriggered: { root.showing = true; Popups.notificationToastOpen = true; autoTimer.restart() }
	}

	Timer {
		id:          autoTimer
		interval:    5000
		onTriggered: root.startDismiss()
	}

	// ── Card ───────────────────────────────────────────────────
	// At its finished size; RightPanel's body is the card's silhouette.
	Item {
		id:            card
		anchors.right: parent.right
		anchors.top:   parent.top
		width:         root.width
		height:        root.bodyHeight

		Rectangle {
			anchors {
				right:        parent.right
				top:          parent.top
				bottom:       parent.bottom
				topMargin:    12
				// Clear of the fillet the body melts into the strip with: at 12
				// the accent and the progress bar met in an L at that corner.
				bottomMargin: 22
				rightMargin:  10
			}
			width:  3
			radius: 2
			// The same urgency statement as NotificationList's card, deliberately:
			// one notification is shown by both, first as a toast and then in the
			// list. Since UI/UX Phase 17i the card marks Critical alone (a danger
			// tint) and Normal and Low not at all, so the toast does too: the bar
			// shows for Critical only. It used to draw for every notification, in
			// the accent for Normal, which the card no longer says.
			visible: !!root.current && root.current.urgency === NotificationUrgency.Critical
			color:   Theme.danger
		}

		// No fade of its own: the panel's content channel carries it in and out.
		Item {
			anchors.fill: parent
			Rectangle {
				id: progressBar
				anchors {
					right:       parent.right
					rightMargin: 26
					bottom:      cardCol.bottom
					bottomMargin: -10
				}
				height:  2
				radius:  1
				color:   Theme.active
				opacity: 0.5

				property bool running: false

				// Use toastWidth so the bar stays within the visible body, not the flare
				width: running ? 0 : root.toastWidth - 22
				Behavior on width {
					enabled: progressBar.running
					NumberAnimation { duration: 5000; easing.type: Easing.Linear }
				}

				Connections {
					target: root
					function onShowingChanged() {
						if (root.showing) {
							progressBar.running = false
							progressTick.restart()
						} else {
							progressBar.running = false
						}
					}
				}

				Timer {
					id:          progressTick
					interval:    16
					onTriggered: progressBar.running = true
				}
			}

			Column {
				id: cardCol
				anchors {
					left:       parent.left;  leftMargin:  14
					right:      parent.right; rightMargin: 14

				}
				spacing: 2
				bottomPadding: 10
				y: 10
				// No fixed height — sizes to content

				Row {
					id:      headerRow
					width:   parent.width
					height: 40
					spacing: 8

					Item {
						width:  16
						height: 16
						anchors.verticalCenter: parent.verticalCenter

						Image {
							id:           toastIcon
							anchors.fill: parent
							source: root.current
								? IconService.forNotification(root.current.appIcon, root.current.desktopEntry, root.current.appName)
								: ""
							fillMode:          Image.PreserveAspectFit
							smooth:            true
							visible:           status === Image.Ready
							sourceSize.width:  16
							sourceSize.height: 16
						}
						Rectangle {
							anchors.fill: parent
							radius:       width / 2
							color:        Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
							visible:      toastIcon.status !== Image.Ready
							Text {
								anchors.centerIn: parent
								text:           (root.current?.appName ?? "?").charAt(0).toUpperCase()
								color:          Theme.text
								font.pixelSize: theme.fs(9)
								font.bold:      true
							}
						}
					}

					Text {
						width:                  parent.width - 16 - 24 - parent.spacing * 2
						anchors.verticalCenter: parent.verticalCenter
						text:                   root.current?.appName ?? ""
						color:                  Theme.subtext
						font.pixelSize:         theme.fs(11)
						elide:                  Text.ElideRight
					}

					Item {
						width:  20
						height: 20
						anchors.verticalCenter: parent.verticalCenter
						Rectangle {
							anchors.fill: parent
							radius:       width / 2
							color:        xHover.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12) : "transparent"
							Behavior on color { MotionColor {} }
						}
						Text {
							anchors.centerIn: parent
							text:             "✕"
							color:            Theme.subtext
							font.pixelSize:   theme.fs(9)
						}
						HoverHandler { id: xHover }
						TapHandler   { onTapped: root.startDismiss() }
					}
				}

				Text {
					width:            parent.width
					text:             root.current?.summary ?? ""
					color:            Theme.text
					font.pixelSize:   theme.fs(13)
					font.bold:        true
					wrapMode:         Text.WordWrap
					maximumLineCount: 2
					elide:            Text.ElideRight
					visible:          text !== ""
				}

				Text {
					width:            parent.width
					text:             root.current?.body ?? ""
					color:            Theme.subtext
					font.pixelSize:   theme.fs(12)
					wrapMode:         Text.WordWrap
					maximumLineCount: 2
					elide:            Text.ElideRight
					textFormat:       Text.StyledText
					visible:          text !== ""
				}

				Row {
					spacing:    6
					topPadding: 2
					// inline-reply is not among the actions (a phone's message has
					// no other), so the row also stands for its Reply.
					visible:    (root.current?.actions?.length ?? 0) > 0 || !!root.current?.hasInlineReply

					Item {
						id:      replyBtn
						visible: !!root.current?.hasInlineReply
						width:   replyLbl.width + 20
						height:  24
						Accessible.role: Accessible.Button
						Accessible.name: replyLbl.text
						Accessible.onPressAction: if (!LockState.sealed) root.reply()
						Rectangle {
							anchors.fill: parent
							radius:       4
							color:        replyHover.hovered
							? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
							: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
							Behavior on color { MotionColor {} }
						}
						Text {
							id:               replyLbl
							anchors.centerIn: parent
							text:             (root.current?.inlineReplyPlaceholder ?? "") !== "" ? root.current.inlineReplyPlaceholder : "Reply"
							color:            Theme.text
							font.pixelSize:   theme.fs(11)
						}
						HoverHandler { id: replyHover }
						TapHandler   { onTapped: root.reply() }
					}

					Repeater {
						model: root.current?.actions ?? []
						delegate: Item {
							required property var modelData
							width:  actionLbl.width + 20
							height: 24
							Rectangle {
								anchors.fill: parent
								radius:       4
								color:        actHover.containsMouse
								? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.18)
								: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)
								Behavior on color { MotionColor {} }
							}
							Text {
								id:               actionLbl
								anchors.centerIn: parent
								text:             modelData?.text ?? ""
								color:            Theme.text
								font.pixelSize:   theme.fs(11)
							}
							HoverHandler { id: actHover }
							TapHandler {
								onTapped: {
									if (LockState.sealed) return
									modelData?.invoke()
									root.startDismiss()
								}
							}
						}
					}
				}
			}
		}
	}
}
