pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "agentstate.js" as AgentState
import "notifybus.js" as NotifyBus

// ─── AgentService ─────────────────────────────────────────────────────────────
// The shell's view of the Rime agent runtime (roadmap §2, §3, §7).
//
// The runtime owns every PTY, sandbox and project. This service only reads it
// and asks it to do things, through the `rime` CLI — never by talking to the
// control socket itself. Two reasons: the CLI is a stability surface that
// already handles a daemon which is absent or a protocol version that does not
// match, and duplicating the socket protocol in QML would mean two things to
// keep in step every time it changes.
//
// WHAT THIS IS NOT
//
// Not a replacement for the terminal. §3 is explicit that the graphical Agent
// Center is "a supervisor and navigator, not a replacement for the terminal",
// so every action here ends at the real TUI: clicking a session focuses its
// terminal, and a notification's primary action does the same. There is no
// prompt box, no output rendering and no way to type at an agent from the
// shell, on purpose — a second, worse terminal is not the goal.
//
// POLLING
//
// The control protocol has no push channel, so this polls, at two rates: fast
// while something is looking (a held ServiceRef), slow otherwise. It never
// stops, because a notification has to arrive when nothing is on screen — that
// is the whole point of one. But it runs `rime` only once the runtime has
// started in this session: before that, the answer is already known (see
// _tick).
// ──────────────────────────────────────────────────────────────────────────────

QtObject {
    id: root

    // ── What the runtime says ─────────────────────────────────────────────────
    property var sessions: []          // SessionInfo records, newest last
    property var requests: []          // pending privilege requests
    property bool daemonUp: false
    // False until the first poll returns, or until the first tick finds no
    // runtime directory (then it is known to be down without a poll; _tick).
    property bool everChecked: false

    readonly property int liveCount:
        sessions.filter(function(s) { return _isLive(s) }).length
    readonly property int attentionCount:
        sessions.filter(function(s) {
            return s.state === "waiting_for_user" || s.state === "permission_request"
        }).length + requests.length

    // ── Demand ────────────────────────────────────────────────────────────────
    // The shell's refcount convention: consumers declare
    //     ServiceRef { service: AgentService; active: root.onScreen }
    // and the service runs fast while at least one is held. `refCount` is the
    // name components/ServiceRef.qml expects — a service with its own
    // differently-named counter cannot be used with it, and a hand-rolled
    // counter at each call site is exactly the drift ServiceRef exists to stop.
    property int refCount: 0
    onRefCountChanged: if (refCount > 0) root._tick()

    // Settings → Misc → Agent features. Off, this service runs nothing at all:
    // no timer, no process, no notification, and an empty list for its readers.
    readonly property bool enabled: SettingsService.agentsEnabled
    onEnabledChanged: if (!enabled) root._standDown()
    function _standDown() {
        root._checking = false
        root._sessionProc.running = false
        root._requestProc.running = false
        root.sessions = []
        root.requests = []
        root.daemonUp = false
        root.everChecked = false
        root._lastState = ({})
        root._seenRequests = ({})
        root._retractEnded()     // nothing is true any more: its notifications go
    }

    // Unlike most services this one never stops while agent features are on.
    // Notifications have to arrive whether or not anything is on screen — "an agent finished while I
    // was in a browser" is the common case, not the edge one — so zero refs
    // means SLOW, not off. The cost at rest is one `rime agent list` and one
    // `rime request pending` every fifteen seconds once the runtime has
    // started in this session, and a file check every fifteen seconds before.
    readonly property int _interval: refCount > 0 ? 2000 : 15000

    function refresh() {
        if (!root.enabled) return
        if (!_sessionProc.running) { _sessionBuf = ""; _sessionProc.running = true }
        if (!_requestProc.running) { _requestBuf = ""; _requestProc.running = true }
    }

    // ── The runtime check ─────────────────────────────────────────────────────
    // `rime agent list` and `rime request pending` both only connect to the
    // runtime's control socket, which rime-agentd creates in its own directory,
    // $XDG_RUNTIME_DIR/rime-agentd, when it starts; nothing else creates that
    // directory. The runtime is opt-in, so on most machines it never starts,
    // and the shell ran both commands every fifteen seconds for an answer that
    // could only be "not running". Each tick now asks the file system first,
    // with no process: no directory records exactly what that failed poll
    // recorded (checked, runtime down, last lists kept), and a directory polls
    // as before. The directory outlives a stopped daemon (it goes with the
    // session's runtime directory), so after a stop the polls fail as they
    // always did. A daemon started later is seen on the next tick, as before.
    // The CLI still does all the talking: this only looks for a directory.
    // The directory the CLI uses: $XDG_RUNTIME_DIR, or /run/user/<uid> when
    // that is unset or empty (rime-agent-core paths::runtime_dir). The uid is
    // this process's real one, read once from /proc/self/status.
    property var _procStatus: FileView { path: "/proc/self/status"; blockLoading: true; printErrors: false }
    readonly property string _runtimeDir: {
        const dir = Quickshell.env("XDG_RUNTIME_DIR")
        if (dir) return dir + "/rime-agentd"
        const uid = String(root._procStatus.text()).match(/^Uid:\s+(\d+)/m)
        return uid ? "/run/user/" + uid[1] + "/rime-agentd" : ""
    }
    property bool _checking: false

    function _tick() {
        if (!root.enabled) return
        // Only if /proc/self/status could not be read: nothing to look for,
        // so it asks, as it always did.
        if (root._runtimeDir === "") { root.refresh(); return }
        root._checking = true
        root._runtimeDirFile.reload()
    }

    function _noRuntime() {
        root.everChecked = true
        root.daemonUp = false
    }

    property var _runtimeDirFile: FileView {
        path: root._runtimeDir
        printErrors: false
        // A directory is not a file, so "it is there" arrives as a failure too.
        onLoadFailed: function(error) {
            if (!root._checking) return
            root._checking = false
            if (error === FileViewError.FileNotFound) root._noRuntime()
            else root.refresh()
        }
        onLoaded: {
            if (!root._checking) return
            root._checking = false
            root.refresh()
        }
    }

    property string _sessionBuf: ""
    property string _requestBuf: ""

    property var _timer: Timer {
        interval: root._interval
        repeat:   true
        running:  root.enabled
        triggeredOnStart: true
        onTriggered: root._tick()
    }

    property var _sessionProc: Process {
        command: ["rime", "agent", "list", "--all", "--json"]
        running: false
        stdout: SplitParser { onRead: function(line) { root._sessionBuf += line } }
        onExited: function(code) {
            if (!root.enabled) return
            root.everChecked = true
            if (code !== 0) {
                // A non-zero exit is the daemon being absent, which is a normal
                // state (the runtime is opt-in). Keep the last known list
                // rather than blanking the page: a flicker to empty and back
                // reads as "my sessions were lost".
                root.daemonUp = false
                return
            }
            root.daemonUp = true
            try {
                var fresh = JSON.parse(root._sessionBuf)
                if (Array.isArray(fresh)) {
                    root._noticeChanges(fresh)
                    root.sessions = fresh
                    // After the assignment, never before: retraction asks what
                    // is true NOW, and `root.sessions` is the answer only once
                    // the fresh list is in it. Reading the previous list here
                    // would retract on last poll's truth, one tick late, every
                    // time.
                    root._retractEnded()
                    // Once, on the first successful poll. Makes the data path
                    // observable: without it a page that never polled looks
                    // exactly like a page with nothing to show, both in a bug
                    // report and to the smoke test.
                    if (!root._announced) {
                        root._announced = true
                        console.info("AgentService: runtime up,",
                                     fresh.length, "session(s)")
                    }
                }
            } catch (e) {
                // Malformed output is a bug, not a state. Say so once rather
                // than every two seconds.
                if (root._lastParseError !== String(e)) {
                    root._lastParseError = String(e)
                    console.warn("AgentService: cannot parse session list:", e)
                }
            }
        }
    }
    property string _lastParseError: ""
    property bool _announced: false

    property var _requestProc: Process {
        command: ["rime", "request", "pending", "--json"]
        running: false
        stdout: SplitParser { onRead: function(line) { root._requestBuf += line } }
        onExited: function(code) {
            if (code !== 0 || !root.enabled) return
            try {
                var fresh = JSON.parse(root._requestBuf)
                if (Array.isArray(fresh)) {
                    root._noticeRequests(fresh)
                    root.requests = fresh
                }
            } catch (e) { /* same reasoning as above */ }
        }
    }

    // ── Notifications ─────────────────────────────────────────────────────────
    // §3: "Notifications should take users back to the real TUI." Every one
    // therefore carries a Focus action that ends at the terminal.
    //
    // Fired on TRANSITIONS, not on state. Polling means the same state is seen
    // repeatedly, and a notification per poll is how a monitor gets muted — the
    // lesson from the modai watchdog, which re-fired a critical notification
    // every fifteen seconds because systemd kept restarting it after it exited
    // on "complete".
    //
    // ── AND ON TRANSITIONS ALONE WAS NOT ENOUGH (P1-022) ─────────────────────
    //
    // Six agents were running against this repository while this was written,
    // and a transition is a much noisier thing than it sounds. rimed's PTY
    // fallback promotes a session that has been silent for
    // IDLE_TO_WAITING_SECS = 10 to `waiting_for_user`, so an agent thinking
    // between two tool calls transitions into an attention state and back out
    // of it several times a minute. Worse, one event genuinely arrives twice:
    // an agent asking for a privilege decision shows up as a session state
    // here AND as a record in `rime request pending` a poll later, and both
    // paths raised their own notification about the same decision.
    //
    // notifybus.js decides what a person actually sees. Every notification
    // this file raises goes through it, keyed by WHAT THE NEWS IS ABOUT rather
    // than by which poll noticed it, so the two paths collide on purpose. See
    // that file for the three rules and why each exists.
    //
    // ── AND ONE SHARED Process COULD ONLY CARRY ONE OF THEM ──────────────────
    //
    // This used to funnel every notification through a single `Process`
    // running `notify-send --wait`, which does not exit until the notification
    // is dismissed or acted on. A Process holds AT MOST ONE PENDING COMMAND
    // and a new assignment overwrites it, which has two consequences, both
    // measured in tests/run-notify-spawn-test.sh against a real one rather
    // than reasoned about:
    //
    //   * two notifications raised in the SAME TICK — which is what the loop
    //     below does when two agents changed state since the last poll — run
    //     only the second. The first never starts.
    //   * everything raised while one is blocked is destroyed except the
    //     newest, and that one does not appear until somebody dismisses the
    //     notification blocking it.
    //
    // So six agents needing attention while nobody is at the desk produced one
    // notification, silently, with nothing logged and nothing failing. On the
    // machine this was written on, one of those `notify-send --wait` processes
    // had been blocked for four hours and fifty minutes on "Claude is waiting
    // for you".
    //
    // `Quickshell.execDetached` gives each notification its own process, so a
    // blocked one cannot swallow or delay the next. Nothing is read back from
    // it — the `sh -c` script dispatches its own action, which is the only
    // thing the exit status was ever used for.
    property var _lastState: ({})   // session id -> last state seen
    property var _seenRequests: ({})

    // notifybus.js's history: key -> { at, id, kind, body, open }. Written
    // here, read there. See notifybus.js for why an entry outlives its own
    // retraction.
    property var _seen: ({})

    function _noticeChanges(fresh) {
        var next = {}
        for (var i = 0; i < fresh.length; i++) {
            var s = fresh[i]
            next[s.id] = s.state
            var before = root._lastState[s.id]
            if (before === undefined) continue          // first sight, not a change
            if (before === s.state)   continue

            if (s.state === "waiting_for_user" || s.state === "permission_request") {
                root._notify(s, s.state === "permission_request"
                    ? "needs a permission decision"
                    : "is waiting for you", "critical")
            } else if (s.state === "complete") {
                root._notify(s, "finished", "normal")
            } else if (s.state === "failed") {
                root._notify(s, "failed", "critical")
            }
        }
        root._lastState = next
    }

    function _noticeRequests(fresh) {
        var next = {}
        for (var i = 0; i < fresh.length; i++) {
            var r = fresh[i]
            next[r.id] = true
            if (root._seenRequests[r.id]) continue
            root._notifyRequest(r)
        }
        root._seenRequests = next
    }

    // ── The one place a notification reaches the bus ──────────────────────────
    //
    // Everything below funnels through here so the dedup rule cannot be
    // bypassed by adding a caller. `script` is built by the caller because the
    // actions differ; this decides whether it runs at all, and with what
    // identity.
    // `build` is a function of (key, replaceId) rather than a template with
    // placeholders in it. A template would have to be substituted into after
    // the agent's own project name and reason were already in the string, and
    // substituting into a string that holds text the agent controls is how a
    // placeholder becomes an injection.
    function _raise(kind, subject, body, build) {
        var now = Date.now() / 1000
        var d = NotifyBus.decide(root._seen,
                                 { kind: kind, subject: subject, body: body }, now)
        if (!d.emit) return

        // The live id is the notification server's, not ours. This shell IS
        // that server, so NotificationService knows it; when some other daemon
        // holds the name it does not, and a replace id of 0 means a new
        // notification — the behaviour before any of this existed. Degrading
        // to the old behaviour is the right failure here.
        var replaceId = NotificationService.idForKey(d.key) || d.replaceId || 0

        Quickshell.execDetached(["sh", "-c", build(d.key, replaceId)])

        var h = root._seen
        h[d.key] = { at: now, id: replaceId, kind: kind, body: body, open: true }
        root._seen = h
    }

    // Close what has stopped being true, and forget what can no longer
    // suppress anything. Runs on every poll rather than on a transition,
    // because a condition ending is not always a transition anybody saw — a
    // session that exits while the shell was asleep simply is not in the list
    // any more.
    function _retractEnded() {
        var live = NotifyBus.liveKeys(root.sessions)
        // A pending privilege record keeps its own key alive. Without this the
        // notification would be retracted the moment the SESSION stopped
        // reporting `permission_request`, while the decision is still waiting.
        for (var i = 0; i < root.requests.length; i++)
            live.push(NotifyBus.key("permission", root._requestSubject(root.requests[i])))

        var gone = NotifyBus.retractions(root._seen, live)
        var h = root._seen
        for (var g = 0; g < gone.length; g++) {
            NotificationService.retract(gone[g])
            h[gone[g]].open = false
            h[gone[g]].id = 0
        }
        var old = NotifyBus.stale(h, Date.now() / 1000)
        for (var o = 0; o < old.length; o++) delete h[old[o]]
        if (gone.length > 0 || old.length > 0) root._seen = h
    }

    // A request filed from inside a session is news about that session, so it
    // shares the session's key — that is the collision that turns two
    // notifications about one decision into one. A request filed from outside
    // a session has nothing to collide with and keys on itself.
    function _requestSubject(req) {
        return (req && req.session !== null && req.session !== undefined)
            ? req.session : ("r" + (req ? req.id : "?"))
    }

    function _notify(session, what, urgency) {
        var who = displayName(session)
        var where = session.project_name || _basename(session.cwd)
        var kind = NotifyBus.kindForState(session.state)
        if (kind === null) return
        // --wait blocks until the notification is dismissed or an action is
        // chosen, and prints the chosen action id. That is why this runs
        // through `sh -c`: the action has to be dispatched after the wait
        // returns, and no single call can express "then".
        //
        // It also means retraction cleans up after itself: closing the
        // notification from the server ends the wait, so a retracted
        // notification's helper exits rather than lingering.
        root._raise(kind, session.id, who + " " + what,
            function(key, replaceId) {
                return 'a=$(notify-send --app-name "Rime Agents" --wait ' +
                    '--urgency ' + urgency + ' ' +
                    '--replace-id ' + Number(replaceId) + ' ' +
                    '--hint=string:x-rime-key:' + _q(key) + ' ' +
                    '--action focus=Focus\\ terminal --action logs=View\\ output ' +
                    _q(who + " " + what) + " " + _q(where) + ' 2>/dev/null); ' +
                    'case "$a" in ' +
                    '  focus) exec /usr/libexec/rime-agent-focus ' + Number(session.id) + ' ;; ' +
                    '  logs)  exec /usr/libexec/rime-agent-focus ' + Number(session.id) + ' ;; ' +
                    'esac'
            })
    }

    function _notifyRequest(req) {
        // A privilege request is not decided from a notification, and that is
        // deliberate: acting on it performs the operation with the user's own
        // authority, so it belongs in a terminal where the prompt and the
        // authentication are visible. The action opens that terminal.
        var op = "rime " + (req.verb === "install" || req.verb === "remove"
            ? req.verb + " " + (req.packages || []).join(" ")
            : req.verb)
        // The body is richer than the state change's, and that is the point:
        // when both paths report one decision, this one arrives second and
        // REWRITES the standing notification with the operation and the
        // reason. One notification, the better text. §P1-022's "enriched, not
        // duplicated" is that sentence.
        root._raise("permission", root._requestSubject(req), op,
            function(key, replaceId) {
                return 'a=$(notify-send --app-name "Rime Agents" --wait ' +
                    '--urgency critical ' +
                    '--replace-id ' + Number(replaceId) + ' ' +
                    '--hint=string:x-rime-key:' + _q(key) + ' ' +
                    '--action review=Review ' +
                    _q((req.agent || "An agent") + " requests privilege") + " " +
                    _q(op + "\n" + (req.reason || "")) + ' 2>/dev/null); ' +
                    '[ "$a" = review ] && exec /usr/libexec/rime-agent-review '
                    + Number(req.id)
            })
    }

    // Single-quote for `sh -c`. Embedded single quotes are closed, escaped and
    // reopened — the standard dance, spelled out because getting it wrong turns
    // an agent's own output into a shell injection.
    function _q(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    // ── Actions. All of them end at the runtime or the real terminal. ─────────
    property var _actionProc: Process { command: []; running: false }

    // The last session the user brought to the front THROUGH THE SHELL, "" if
    // none this login. Roadmap P1-023 routes push-to-talk to "the active
    // project or focused agent session" and needs a defensible answer to
    // "focused"; asking the compositor which toplevel has focus and matching it
    // back to a session id is guesswork across three compositors and several
    // terminals. This is not guesswork: the shell performed the focus itself,
    // so it knows. It is also the definition the indicator can state out loud
    // before the microphone opens, which is what §8.2's "explicit routing
    // target" actually asks for.
    //
    // Deliberately NOT cleared when the session exits. pushtotalk.js resolves
    // against the live list and refuses a dead target by name, which is a
    // better message than the refusal a blank id produces.
    property string lastFocusedId: ""

    function focusTerminal(id) {
        root.lastFocusedId = String(id)
        _actionProc.command = ["/usr/libexec/rime-agent-focus", String(id)]
        _actionProc.running = true
    }
    function reviewRequest(id) {
        _actionProc.command = ["/usr/libexec/rime-agent-review", String(id)]
        _actionProc.running = true
    }
    function pause(id)  { _act(["rime", "agent", "pause",  String(id)]) }
    function resume(id) { _act(["rime", "agent", "resume", String(id)]) }
    function kill(id)   { _act(["rime", "agent", "kill",   String(id)]) }
    // Name a session, or clear its name with "" (`rime agent rename`). The
    // same name the phone sets and `rime agent run --name` starts with; the
    // runtime keeps it. Returns "" when asked, or the sentence saying why the
    // name was refused before asking. `--` so a name that starts with a dash
    // is a name, not a flag.
    function rename(id, name) {
        var c = AgentState.checkName(name)
        if (!c.ok) return c.why
        _act(c.value === null
            ? ["rime", "agent", "rename", String(id), "--clear"]
            : ["rime", "agent", "rename", String(id), "--", c.value])
        return ""
    }
    // Forget a FINISHED session and delete its transcript (`rime agent rm`),
    // or every finished one (`rime agent prune`). The runtime refuses either
    // for a session that is still running, so a stale row cannot be used to
    // take a live one off the list.
    function dismiss(id)       { _act(["rime", "agent", "rm", String(id)]) }
    function dismissFinished() { _act(["rime", "agent", "prune"]) }
    // §3.4: "revocation control always visible". Immediate and unauthenticated
    // — giving up privilege is free, the same rule the Always Unrestricted
    // toggle follows for turning itself off. The runtime ends the session
    // afterwards if it was break-glass, because no_new_privs cannot be put
    // back on a running process; nothing here has to know that.
    function revokeGrant(id) {
        _act(["rime", "agent", "revoke-grant", String(id)])
    }
    function _act(cmd) {
        _actionProc.command = cmd
        _actionProc.running = true
        // Reflect it without waiting for the next tick.
        root.refresh()
    }

    // ── Display helpers ───────────────────────────────────────────────────────
    function _isLive(s) {
        return s.exit_code === null && s.exit_signal === null
    }
    function _basename(p) {
        if (!p) return ""
        var parts = String(p).replace(/\/+$/, "").split("/")
        return parts[parts.length - 1] || p
    }
    // The name a person calls it, not the adapter id. `.charAt(0).toUpperCase()`
    // produced "Opencode", and a notification that says Opencode while the
    // vendor says OpenCode is a small thing that makes the whole surface look
    // like it was not read. agentstate.js holds the table so the list, the rows
    // and the notifications cannot disagree.
    function _agentLabel(s) {
        return AgentState.agentName(s ? s.agent : "")
    }
    // What a notification or a row calls it: the session's name when it has
    // one (a person's, or the title the agent set), the adapter otherwise.
    function displayName(s) {
        return AgentState.sessionName(s) || _agentLabel(s)
    }

    readonly property var stateIcons: ({
        starting:           "󰚭",
        working:            "󰜎",
        waiting_for_user:   "󰅺",
        permission_request: "󰌾",
        complete:           "󰄬",
        failed:             "󰅚",
        exited:             "󰩈"
    })
    readonly property var stateLabels: ({
        starting:           "starting",
        working:            "working",
        waiting_for_user:   "waiting for you",
        permission_request: "needs permission",
        complete:           "complete",
        failed:             "failed",
        exited:             "exited"
    })

    function stateIcon(s)  { return root.stateIcons[s]  || "󰘦" }
    function stateLabel(s) { return root.stateLabels[s] || s }

    // Elapsed time, rendered the way a supervisor reads it: coarse and short.
    function elapsed(s) {
        if (!s || !s.started) return ""
        var end = _isLive(s) ? (Date.now() / 1000) : (s.last_activity || s.started)
        var secs = Math.max(0, Math.floor(end - s.started))
        if (secs < 60)   return secs + "s"
        if (secs < 3600) return Math.floor(secs / 60) + "m"
        var h = Math.floor(secs / 3600)
        var m = Math.floor((secs % 3600) / 60)
        return m > 0 ? h + "h " + m + "m" : h + "h"
    }
}
