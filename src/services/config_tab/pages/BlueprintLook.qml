import QtQuick
import "../../../"
import "../"
import "../../../components/config"
import "../../../components/controls"

// Blueprint in the new look (SettingsLook). BlueprintService holds the edits,
// writes the file and asks for the comparison, as on today's page.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0

    readonly property var  svc: BlueprintService
    readonly property bool editable: root.svc.available && root.svc.draft !== null
    readonly property bool empty: root.svc.loaded && root.svc.source === ""
    readonly property var  plan: root.svc.plan
    readonly property var  apps: root.svc.listOf("apps", "install")
    readonly property var  langs: root.svc.listOf("development", "languages")
    readonly property var  _names: ({ "": "Not managed", "hyprland": "Hyprland", "c": "C", "cpp": "C++", "javascript": "JavaScript",
                                      "typescript": "TypeScript", "monochrome": "Mono", "niri": "niri", "labwc": "labwc", "opencode": "OpenCode" })
    function _name(id) {
        if (root._names[id] !== undefined) return root._names[id]
        const t = String(id).replace(/-/g, " ")
        return t.charAt(0).toUpperCase() + t.slice(1)
    }
    function _choices(list) { return [""].concat(list).map(v => ({ value: v, label: root._name(v) })) }
    function _cap(s) { return SettingsLook.says(s) }
    function _home(p) { return String(p).replace(/^\/(var\/)?home\/[^\/]+\//, "~/") }

    // Every difference as one row: what it is, and what Apply would do about it.
    readonly property var differences: {
        const p = root.plan, out = []
        if (!p || !p.ok) return out
        const put = (list, art, word, tone, line) => { for (const e of list) out.push({ art: art, word: word, tone: tone, line: line(e), label: root._cap(e.desired || e.current || e.what) }) }
        const moved = e => root._cap(e.what) + (e.current && e.desired ? ": " + e.current + " → " + e.desired : "")
        put(root.svc.planAdds, "plus", "Added", "ok", moved)
        for (const e of root.svc.planEdits) out.push({ art: "undo", word: "Changed", tone: "", label: root._cap(e.what), line: e.current && e.desired ? e.current + " → " + e.desired : e.desired || e.current || "" })
        put(root.svc.planRemovals, "trash", "Removed", "warn", e => moved(e) + ". Add it above to keep it.")
        put(p.root, "term", "Needs a terminal", "warn", e => moved(e) + (root.svc.kindOf(e) === "remove" ? ". It would be removed for everyone." : ""))
        put(p.blocked, "x", "Not possible", "dim", e => root._cap(e.blocked || e.what))
        put(p.unknown, "info", "Not recognised", "dim", e => root._cap(e.what) + ". This Rime does not know it, so it leaves it alone.")
        return out
    }
    readonly property int doable: root.svc.planAdds.length + root.svc.planEdits.length + root.svc.planRemovals.length

    CfgSection {
        title: ""
        shown: root.svc.loaded && !root.svc.available
        CfgRow {
            art: "plan"
            label: "Blueprints are not available here"
            description: root._cap(root.svc.unavailableReason)
            plainText: true
            CfgButton { art: "up"; label: "Try again"; onClicked: root.svc.refresh() }
        }
    }
    CfgSection {
        title: ""
        shown: !root.svc.loaded
        CfgRow { art: "plan"; label: "Reading the blueprint…"; description: "This takes a moment." }
    }

    CfgSection {
        title: ""
        shown: root.editable
        StatusHero {
            readonly property string label: "Blueprint"
            art: "plan"
            tint: "blue"
            title: root.empty ? "No blueprint yet" : "This computer has a blueprint"
            detail: root.empty ? "Choose only what Rime should look after. What you leave alone stays yours, and Rime does not touch it."
                               : "It lists the desktop and apps that belong here, and can set up another computer the same way."
        }
        CfgRow {
            art: "info"
            label: "Two steps"
            description: "Save writes your edits to the file. Apply, further down, then changes the computer."
        }
    }

    CfgSection {
        title: "Desktop"
        note: "\"Not managed\" means Rime leaves it alone. A managed setting is put back when something changes it."
        shown: root.editable
        CfgRow {
            label: "Session"
            description: "Which one you get when you log in."
            effect: "relogin"
            wide: true
            CfgSegmented {
                options: root._choices(root.svc.compositors)
                value: root.svc.fieldOf("desktop", "compositor")
                onSelected: function (v) { root.svc.stage("desktop", "compositor", v) }
            }
        }
        CfgRow {
            label: "Colours"
            description: "How the Shell picks its colours from the wallpaper."
            wide: true
            CfgSegmented {
                options: root._choices(root.svc.themes)
                value: root.svc.fieldOf("desktop", "theme")
                onSelected: function (v) { root.svc.stage("desktop", "theme", v) }
            }
        }
    }

    CfgSection {
        title: "Coding assistant"
        shown: root.editable && SettingsService.agentsEnabled
        CfgRow {
            label: "Which one to use"
            description: "The one that answers when you do not name one."
            wide: true
            CfgSegmented {
                options: root._choices(root.svc.agents)
                value: root.svc.fieldOf("agent", "default")
                onSelected: function (v) { root.svc.stage("agent", "default", v) }
            }
        }
        CfgRow {
            label: "How much it can reach"
            description: "Unrestricted is your whole account. Project is the folder you started it in. Strict is that folder without a network."
            wide: true
            CfgSegmented {
                options: root._choices(root.svc.sandboxes)
                value: root.svc.fieldOf("agent", "sandbox")
                onSelected: function (v) { root.svc.stage("agent", "sandbox", v) }
            }
        }
    }

    CfgSection {
        title: "Apps"
        shown: root.editable
        CfgRow {
            label: "Add an app"
            description: "By name, like firefox, or by Flatpak id. A downloaded .rpm does not work on another computer."
            CfgTextField {
                id: app
                fieldWidth: root.theme.px(240)
                placeholder: "firefox"
                onAccepted: function (t) { if (t.trim() !== "") { root.svc.addItem("apps", "install", t.trim()); app.text = "" } }
            }
        }
        CfgRow {
            visible: root.apps.length === 0
            art: "grid"
            label: "No apps listed"
            description: "Rime does not look after the apps on this computer."
        }
        Repeater {
            model: root.apps
            delegate: CfgRow {
                required property var modelData
                label: String(modelData)
                plainText: true
                CfgButton { label: "Remove"; onClicked: root.svc.removeItem("apps", "install", modelData) }
            }
        }
    }

    CfgSection {
        title: "Programming languages"
        shown: root.editable
        CfgRow {
            label: "Languages this computer should have"
            description: "Written down and checked, not installed."
            wide: true
            Flow {
                id: tags
                readonly property real naturalWidth: root.theme.px(700)
                spacing: root.theme.px(8)
                Repeater {
                    model: root.svc.languages
                    delegate: RimePressable {
                        id: tag
                        required property var modelData
                        readonly property bool on: root.langs.indexOf(tag.modelData) >= 0
                        width: word.implicitWidth + root.theme.px(26)
                        height: root.theme.px(34)
                        radius: root.theme.px(9)
                        Accessible.role: Accessible.CheckBox
                        Accessible.checkable: true
                        Accessible.checked: tag.on
                        Accessible.name: root._name(tag.modelData)
                        onActivated: tag.on ? root.svc.removeItem("development", "languages", tag.modelData)
                                            : root.svc.addItem("development", "languages", tag.modelData)
                        Rectangle {
                            anchors.fill: parent
                            radius: tag.radius
                            color: tag.on ? (tag.hovered ? SettingsLook.accentHover : SettingsLook.accent)
                                          : tag.hovered ? SettingsLook.buttonHover : SettingsLook.button
                            Behavior on color { MotionColor { role: "state" } }
                        }
                        Text {
                            id: word
                            anchors.centerIn: parent
                            text: root._name(tag.modelData)
                            font.family: Theme.fontUi
                            font.pixelSize: root.theme.fs(13)
                            font.weight: Font.DemiBold
                            color: tag.on ? SettingsLook.accentInk : SettingsLook.dim
                        }
                        RimeFocusRing { target: tag }
                    }
                }
            }
        }
    }

    CfgSection {
        title: "Gaming"
        shown: root.editable
        CfgRow {
            label: "This should be a gaming computer"
            description: "Checked, never changed for you. The edition of Rime you installed decides it."
            CfgSegmented {
                options: [{ value: "", label: "Not managed" }, { value: "yes", label: "Yes" }, { value: "no", label: "No" }]
                value: { const v = root.svc.fieldOf("gaming", "enabled"); return v === "" ? "" : v ? "yes" : "no" }
                onSelected: function (v) { root.svc.stage("gaming", "enabled", v === "" ? null : v === "yes") }
            }
        }
    }

    CfgSection {
        title: "Not saved yet"
        shown: root.svc.available && root.svc.dirty
        CfgRow {
            visible: root.svc.eraseWarning
            art: "warn"
            tone: "warn"
            label: "Everything is cleared"
            description: "Saving stops Rime looking after this computer."
        }
        Repeater {
            model: root.svc.pending
            delegate: CfgRow {
                required property var modelData
                label: root._cap(modelData.what)
                plainText: true
                status: modelData.before + " → " + modelData.after
                statusTone: "dim"
            }
        }
    }

    CfgSection {
        title: "What Apply would do"
        shown: root.editable && !root.empty
        CfgRow {
            readonly property int n: root.differences.length
            label: root.svc.planning ? "Comparing…"
                 : root.plan === null ? "Not compared yet"
                 : !root.plan.ok ? "The comparison did not work"
                 : n === 0 ? "This computer matches the blueprint"
                 : n + (n === 1 ? " difference, " : " differences, ") + root.doable + " that Apply can settle"
            plainText: true
            description: root.plan !== null && !root.plan.ok ? root._cap(root.plan.error)
                : root.svc.dirty ? "Compared with the saved file. Your new edits are not in it yet."
                : "The computer is checked afresh every time."
            Row {
                spacing: root.theme.px(8)
                CfgButton { label: "Dry run"; enabled: !root.svc.planning; onClicked: root.svc.preview() }
                CfgButton { label: "Compare"; enabled: !root.svc.planning; onClicked: root.svc.compare() }
            }
        }
        Repeater {
            model: root.differences
            delegate: CfgRow {
                required property var modelData
                art: modelData.art
                label: modelData.label
                plainText: true
                description: modelData.line
                status: modelData.word
                statusTone: modelData.tone
            }
        }
        CfgRow {
            visible: !!root.plan && root.plan.ok && root.plan.root.length > 0
            label: "For the rest"
            description: "Rime does not ask for your password here. Run this in a terminal."
            LookCommand { command: "sudo rime apply" }
        }
        CfgRow {
            label: root.svc.applying ? "Applying…" : "Make this computer match"
            description: root.svc.dirty ? "Save first. Apply reads the file, not this page."
                                        : "Makes the changes above that need no password, then checks again."
            CfgButton {
                variant: "accent"
                label: root.svc.applying ? "Applying…" : "Apply"
                enabled: !root.svc.applying && !root.svc.dirty
                onClicked: root.svc.apply()
            }
        }
        CfgRow {
            visible: root.svc.applyError !== ""
            art: "warn"
            tone: "bad"
            label: "It did not work"
            description: root.svc.applyError
            plainText: true
        }
        CfgRow {
            visible: root.svc.applyOutput !== "" && !root.svc.applying
            art: "check"
            tone: "ok"
            label: "What happened"
            description: root.svc.applyOutput
            plainText: true
        }
    }

    CfgSection {
        title: "The file"
        shown: root.svc.available && root.svc.loaded
        CfgRow {
            label: root.svc.draft === null ? "The file could not be read" : root.empty ? "No file yet" : root._home(root.svc.source)
            description: root._cap(root.svc.saveMessage !== "" && root.svc.saveError === "" ? root.svc.saveMessage
                       : root.empty ? root.svc.saveNotice : "A normal text file. Change it in any editor, then reload it here.")
            plainText: true
            CfgButton { art: "up"; label: "Reload"; onClicked: root.svc.refresh() }
        }
        Item {
            visible: root.svc.toml !== ""
            width: parent.width
            height: file.implicitHeight + root.theme.px(26)
            Rectangle { width: parent.width; height: 1; color: SettingsLook.line }
            TextEdit {
                id: file
                y: root.theme.px(13)
                width: parent.width
                text: root.svc.toml.trim()
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                activeFocusOnTab: false
                wrapMode: TextEdit.WrapAnywhere
                font.family: Theme.fontMono
                font.pixelSize: root.theme.fs(12)
                color: Theme.textPrimary
                selectionColor: Theme.accentContainer
                selectedTextColor: Theme.textOnAccentContainer
                Accessible.name: "The blueprint file"
            }
        }
        CfgRow {
            label: "What Rime applied last"
            description: "Kept in " + root._home(root.svc.paths.applied_state || "~/.local/state/rime/blueprint-state.toml")
                       + ". Only Apply writes it, so the comparison stays honest."
            plainText: true
        }
    }
}
