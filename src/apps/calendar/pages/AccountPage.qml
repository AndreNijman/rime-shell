import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// What it takes to add a calendar of one kind. Passwords go to the calendar service, which puts them in the phone's keyring.
AppPage {
    id: root
    property var app: null
    property string kind: "phone"
    property bool busy: false
    readonly property var about: ({
        google: { title: "Google", note: "Google's own page opens in the browser and asks for your password there. Calendar never sees it.", go: "Open Google's page" },
        icloud: { title: "iCloud", note: "iCloud wants a password made for this app, from account.apple.com under App-Specific Passwords.", go: "Add" },
        fastmail: { title: "Fastmail", note: "Fastmail wants a password made for this app, from its settings under Privacy & Security.", go: "Add" },
        caldav: { title: "Another server", note: "", go: "Add" },
        link: { title: "A link", note: "", go: "Add" },
        phone: { title: "On this phone", note: "", go: "Add" }
    })[root.kind]
    title: root.about.title
    readonly property bool login: ["icloud", "fastmail", "caldav"].includes(root.kind)
    onAppChanged: Qt.callLater(() => [server, user, name].find(f => f.visible).input.forceActiveFocus())
    // Google's answer arrives by way of the browser.
    Connections { target: root.app ? root.app.pages : null; enabled: root.shown; function onSaying(text) { root.busy = false; root.say(text, true) } }
    Connections { target: CalendarService; enabled: root.shown && root.kind === "google" && root.busy; function onAccountsChanged() { if (CalendarService.accounts.some(a => a.name === user.text.trim())) root.done(true, {}) } }

    readonly property bool full: [server, user, secret, name].every(f => !f.visible || f.text.trim() !== "")
    function done(ok, m) {
        root.busy = false
        if (!ok) { wrong.say(m.why); return }
        root.app.home(); root.app.go("CalendarsPage")
    }
    function send() {
        if (!root.full || root.busy) return
        wrong.say(""); root.app.rest()
        root.busy = true
        if (root.kind === "phone") CalendarService.ask("new_calendar", { name: name.text.trim() }, root.done)
        else if (root.kind === "link") CalendarService.ask("link", { address: server.text.trim(), name: name.text.trim() }, root.done)
        else if (root.login) CalendarService.ask("caldav", { server: root.kind === "caldav" ? server.text.trim() : root.kind, user: user.text.trim(), password: secret.text }, root.done)
        else CalendarService.ask("google_start", { user: user.text.trim() }, (ok, m) => { if (ok) Qt.openUrlExternally(m.address); else root.done(false, m) })
    }

    Column {
        width: parent.width; topPadding: root.theme.px(18); spacing: root.theme.px(PhoneLook.gap)
        Field { id: server; width: parent.width; visible: root.kind === "caldav" || root.kind === "link"; hint: root.kind === "link" ? "Its address" : "The server's address"; input.inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase; onAccepted: (user.visible ? user : name).input.forceActiveFocus() }
        Field { id: user; width: parent.width; visible: root.login || root.kind === "google"; hint: root.kind === "google" ? "Google address" : root.kind === "caldav" ? "Name" : "Email address"; input.inputMethodHints: Qt.ImhEmailCharactersOnly | Qt.ImhNoAutoUppercase; onAccepted: if (secret.visible) secret.input.forceActiveFocus(); else root.send() }
        Field { id: secret; width: parent.width; visible: root.login; secret: true; hint: "Password"; onAccepted: root.send() }
        Field { id: name; width: parent.width; visible: root.kind === "phone" || root.kind === "link"; hint: "What to call it"; onAccepted: root.send() }
        Wrong { id: wrong; of: secret.visible ? secret : user.visible ? user : server.visible ? server : name }
        Note { width: parent.width; visible: text !== ""; text: root.about.note }
    }
    bar: PillButton { width: parent.width; strong: true; enabled: root.full && !root.busy; label: root.busy ? (root.kind === "google" ? "Waiting for Google" : "Adding") : root.about.go; name: root.about.go; onTapped: root.send() }
}
