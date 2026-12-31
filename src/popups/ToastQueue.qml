import QtQuick
import "../services/"
import "../"

// Which notification is up as a toast, and for how long. What draws it is made
// of this: NotificationToast.qml under the classic bar's right notch,
// bar/BarMessage.qml out of the new bars' clock.
Item {
	id: root

	// Set by whatever shows it.
	property bool off:         false    // the other bar's toast is the one in use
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
		if (root.off || root.current !== null) return
		const n = NotificationService.lastToast
		if (!n || !n.tracked) return
		if (root.queue.indexOf(n) !== -1) return
		root.startShow(n)
	}

	Connections {
		target: NotificationService
		function onNotificationAdded(n) {
			if (root.off || !n || !n.tracked) return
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
}
