import QtQuick
import Quickshell
import "../../../"
import "../../"
import "../../../components/config"

// Permissions in the new look (SettingsLook): one card for each app, with who
// enforces each permission beside it. PermissionsService reads and changes
// them, as for the classic page.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0

    readonly property bool ok: PermissionsService.available
    readonly property int changeable: PermissionsService.apps.reduce((n, a) => n + a.controllable, 0)
    function many(n, one) { return n + " " + one + (n === 1 ? "" : "s") }
    function entry(id) { return DesktopEntries.applications.values && id !== "" ? DesktopEntries.heuristicLookup(id) : null }
    // One sentence out of the parts that say something.
    function said(parts) {
        return parts.map(p => String(p || "").trim()).filter(p => p !== "")
            .map(p => p.charAt(0).toUpperCase() + p.slice(1) + (/[.!?…]$/.test(p) ? "" : ".")).join(" ")
    }

    CfgSection {
        title: ""
        StatusHero {
            readonly property bool failed: PermissionsService.checked && !root.ok
            art:  failed ? "warn" : "eye"
            tint: failed ? "warn" : "blue"
            title: !PermissionsService.checked ? "Checking what each app can use…"
                 : failed ? "Permissions could not be read"
                 : PermissionsService.apps.length === 0 ? "No app has asked for anything yet"
                 : root.many(PermissionsService.apps.length, "app") + ", " + root.many(root.changeable, "permission") + " you can change"
            detail: !PermissionsService.checked ? "This takes a moment."
                  : failed ? root.said([PermissionsService.unavailableReason]) + " This does not mean that apps have no permissions."
                  : "Rime reads this from the system each time you open the page."
            CfgButton {
                label: PermissionsService.busy ? "Checking…" : "Check again"
                art: "up"
                turning: PermissionsService.busy
                enabled: !PermissionsService.busy
                onClicked: PermissionsService.refresh()
            }
        }
    }

    CfgSection {
        title: "Apps"
        bare: true
        shown: root.ok && PermissionsService.apps.length > 0
        Repeater {
            model: root.ok ? PermissionsService.apps.length : 0
            delegate: LookCard {
                id: card
                required property int index
                readonly property var app: PermissionsService.apps[card.index] || ({ id: "", rows: [], native: false, controllable: 0 })
                readonly property var entry: root.entry(card.app.id.replace(/^native:/, ""))
                readonly property string picture: IconService.forEntry(card.entry)

                LookMore {
                    label: card.entry && card.entry.name ? card.entry.name : card.app.id
                    description: (card.app.native ? "Installed outside a sandbox. " : "")
                        + root.many(card.app.rows.length, "permission") + ", "
                        + (card.app.controllable > 0 ? card.app.controllable + " you can change" : "none can be taken away here")
                    art: "grid"
                    lead: card.picture !== "" ? portrait : null
                    Component {
                        id: portrait
                        Image {
                            source: card.picture
                            sourceSize: Qt.size(root.theme.px(72), root.theme.px(72))
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }
                    }

                    Repeater {
                        model: card.app.rows.length
                        delegate: CfgRow {
                            id: perm
                            required property int index
                            readonly property var it: card.app.rows[perm.index] || ({})
                            readonly property var verbs: PermissionsService.controlsFor(perm.it)
                            label: perm.it.label || ""
                            plainText: true
                            status: SettingsLook.says(perm.it.headline || "")
                            statusTone: "dim"
                            description: root.said([perm.it.enforcerLabel, perm.it.originLabel, perm.it.caveat,
                                                    perm.verbs.length > 0 ? perm.it.timingLabel : perm.it.enforcerWhy])
                            Row {
                                visible: perm.verbs.length > 0
                                spacing: root.theme.px(8)
                                Repeater {
                                    model: perm.verbs.length
                                    delegate: CfgButton {
                                        required property int index
                                        readonly property var verb: perm.verbs[index] || ({ label: "", verb: "" })
                                        label: verb.label
                                        variant: verb.verb === "forget" ? "default" : "danger"
                                        enabled: !PermissionsService.busy
                                        Accessible.name: verb.label + ", " + perm.label + ", " + card.app.id
                                        onClicked: PermissionsService.revoke(perm.it, verb.verb)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    CfgSection {
        title: "Who enforces what"
        shown: root.ok
        CfgRow { art: "check"; label: "Desktop portal"; description: "Asks you the first time. You can take the permission back from one app at any time." }
        CfgRow { art: "lock"; label: "The app's sandbox"; description: "Built into the app. A change counts from the next time it starts." }
        CfgRow { art: "warn"; label: "Your login session"; description: "Every program you run has it, so it cannot be taken from one app alone." }
        CfgRow {
            label: "What this session can ask about"
            plainText: true
            description: PermissionsService.session.brokered.length > 0
                ? PermissionsService.session.brokered.map(n => n.replace("URI", "Address").replace(/([a-z])([A-Z])/g, (m, a, b) => a + " " + b.toLowerCase())).join(", ") + "."
                : root.said([PermissionsService.session.summary])
        }
    }
}
