import QtQuick
import "../../../"
import "../../"
import "../"
import "../../../components/config"

// Mouse, touchpad and keyboard in the new look (SettingsLook). InputService
// holds the settings, says which of them this session supports, and reads back
// what is in effect, as for the classic page.
Column {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    width: parent ? parent.width : 0

    // One setting. A control this session has no answer to is off and says why;
    // one that did not take says what the session kept instead.
    component Setting: CfgRow {
        id: it
        property string setting: ""
        property string says: ""
        readonly property bool kept: InputService.divergedFrom(it.setting)
        disabledReason: InputService.reasonFor(it.setting)
        description: it.kept ? "The session kept this at " + InputService.effectiveText(it.setting) + "." : it.says
    }
    component Flag: Setting {
        id: flag
        CfgSwitch {
            checked: InputService[flag.setting] === true
            onToggled: function (v) { InputService.set(flag.setting, v) }
        }
    }
    component Amount: Setting {
        id: amount
        property real from: 0
        property real to: 1
        property real step: 1
        property var format: null
        CfgSlider {
            from: amount.from; to: amount.to; step: amount.step; format: amount.format
            value: InputService[amount.setting]
            onMoved: function (v) { InputService.set(amount.setting, amount.step >= 1 ? Math.round(v) : v) }
        }
    }
    component Choice: Setting {
        id: choice
        property var options: []
        CfgSegmented {
            options: InputService.optionsFor(choice.setting, choice.options)
            value: InputService[choice.setting]
            onSelected: function (v) { InputService.set(choice.setting, v) }
        }
    }
    function times(v) { return v.toFixed(1) + "×" }
    function speed(v) { return Math.abs(v) < 0.005 ? "0" : (v > 0 ? "+" : "−") + Math.abs(v).toFixed(2) }
    readonly property var curves: [{ value: "adaptive", label: "Adaptive" }, { value: "flat", label: "Flat" }]

    CfgSection {
        title: ""
        shown: InputService.applying || InputService.lastNotes !== ""
        CfgRow {
            art: "info"
            label: InputService.applying ? "Applying…" : "Something was adjusted"
            plainText: true
            description: InputService.applying ? "Writing the settings for every session." : InputService.lastNotes
        }
    }

    CfgSection {
        title: "Touchpad"
        Flag { setting: "tap"; label: "Tap to click"; says: "Tap instead of pressing." }
        Flag { setting: "tapAndDrag"; label: "Tap and drag"; says: "Tap, then slide to drag."; shown: InputService.tap }
        Flag { setting: "dragLock"; label: "Drag lock"; says: "Lift your finger for a moment without letting go."; shown: InputService.tap && InputService.tapAndDrag }
        Choice { setting: "tapButtonMap"; label: "Two and three finger taps"; shown: InputService.tap
                 options: [{ value: "lrm", label: "Right, middle" }, { value: "lmr", label: "Middle, right" }] }
        Flag { setting: "naturalScroll"; label: "Natural scrolling"; says: "The page follows your fingers." }
        Choice { setting: "scrollMethod"; label: "Scroll with"
                 options: [{ value: "twofinger", label: "Two fingers" }, { value: "edge", label: "The edge" }, { value: "none", label: "Off" }] }
        Amount { setting: "scrollFactor"; label: "Scroll speed"; from: 0.1; to: 10; step: 0.1; format: root.times }
        Choice { setting: "clickMethod"; label: "Pressing"
                 says: InputService.clickMethod === "clickfinger" ? "Press anywhere. The number of fingers picks the button."
                     : InputService.clickMethod === "buttonAreas" ? "The bottom edge is split into left, middle and right." : "Pressing does nothing."
                 options: [{ value: "clickfinger", label: "Finger count" }, { value: "buttonAreas", label: "Button areas" }, { value: "none", label: "Off" }] }
        Amount { setting: "padSpeed"; label: "Pointer speed"; from: -1; to: 1; step: 0.05; format: root.speed }
        Choice { setting: "padAccelProfile"; label: "Acceleration"; options: root.curves
                 says: InputService.padAccelProfile === "flat" ? "The pointer moves exactly as far as your finger." : "Fast movements go further." }
        Flag { setting: "disableWhileTyping"; label: "Ignore while typing"; says: "Palms do not move the pointer." }
        Flag { setting: "threeFingerDrag"; label: "Three finger drag"; says: "Move windows with three fingers." }
        Flag { setting: "middleEmulation"; label: "Middle click with both buttons"; says: "Press left and right together." }
        Flag { setting: "leftHandedPad"; label: "Left handed"; says: "Swaps the left and right buttons." }
    }

    CfgSection {
        title: "Mouse"
        Flag { setting: "pointerNaturalScroll"; label: "Natural scrolling"; says: "Separate from the touchpad." }
        Amount { setting: "pointerScrollFactor"; label: "Scroll speed"; from: 0.1; to: 10; step: 0.1; format: root.times }
        Amount { setting: "pointerSpeed"; label: "Pointer speed"; from: -1; to: 1; step: 0.05; format: root.speed }
        Choice { setting: "pointerAccelProfile"; label: "Acceleration"; options: root.curves
                 says: InputService.pointerAccelProfile === "flat" ? "The pointer moves exactly as far as your hand. Best for games." : "Fast movements go further." }
        Flag { setting: "pointerMiddleEmulation"; label: "Middle click with both buttons" }
        Flag { setting: "leftHanded"; label: "Left handed"; says: "Swaps the left and right buttons." }
    }

    CfgSection {
        title: "Keyboard"
        CfgRow {
            label: "Layout"
            // Only the layouts the session has loaded: which those are is set
            // when you log in.
            description: KeyboardLayoutService.available ? "The same as the keyboard button in the bar."
                                                         : "Set at login. Changing it here is not supported yet."
            CfgSegmented {
                visible: KeyboardLayoutService.available
                options: KeyboardLayoutService.names.map((n, i) => ({ value: i, label: n }))
                value: KeyboardLayoutService.index
                onSelected: function (i) { KeyboardLayoutService.choose(i) }
            }
        }
        Amount { setting: "repeatRate"; label: "Repeat speed"; says: "Characters a second while a key is held."; from: 1; to: 100; format: v => Math.round(v) + " /s" }
        Amount { setting: "repeatDelay"; label: "Wait before repeating"; says: "How long a key is held first."; from: 100; to: 2000; step: 25; format: v => Math.round(v) + " ms" }
    }

    CfgSection {
        title: "Each device"
        CfgRow {
            shown: InputService.perDeviceReason !== "" || InputService.configurableDevices.length === 0
            art: "mouse"
            label: InputService.perDeviceReason !== "" ? "Not in this session" : "No devices found"
            description: InputService.perDeviceReason !== "" ? InputService.perDeviceReason
                                                             : "Rime could not read which mice and touchpads this computer has."
        }
        Repeater {
            model: InputService.perDeviceReason === "" ? InputService.configurableDevices.length : 0
            delegate: LookMore {
                id: dev
                required property int index
                readonly property var it: InputService.configurableDevices[dev.index] || ({ name: "", type: "" })
                readonly property var keys: InputService.deviceKeys[dev.it.type] || []
                readonly property bool own: InputService.deviceOverrides[dev.it.name] !== undefined
                readonly property bool pad: dev.it.type === "touchpad"
                function read(key, general) {
                    const v = InputService.deviceValue(dev.it.name, key)
                    return v !== undefined ? v : general
                }
                function write(key, v) { InputService.setDevice(dev.it.name, dev.it.type, key, v) }

                art: dev.it.type === "keyboard" ? "keyb" : dev.pad ? "focus" : "mouse"
                label: dev.it.name
                description: dev.own ? "Has its own settings" : "Follows the " + dev.it.type + " settings above"

                CfgRow {
                    shown: dev.keys.indexOf("enabled") >= 0
                    label: "Turned on"; description: "Turn it off without unplugging it."
                    CfgSwitch { checked: dev.read("enabled", true); onToggled: function (v) { dev.write("enabled", v) } }
                }
                CfgRow {
                    shown: dev.keys.indexOf("speed") >= 0
                    label: "Pointer speed"
                    CfgSlider { from: -1; to: 1; step: 0.05; format: root.speed
                        value: dev.read("speed", dev.pad ? InputService.padSpeed : InputService.pointerSpeed)
                        onMoved: function (v) { dev.write("speed", v) } }
                }
                CfgRow {
                    shown: dev.keys.indexOf("natural_scroll") >= 0
                    label: "Natural scrolling"
                    CfgSwitch { checked: dev.read("natural_scroll", dev.pad ? InputService.naturalScroll : InputService.pointerNaturalScroll)
                        onToggled: function (v) { dev.write("natural_scroll", v) } }
                }
                CfgRow {
                    shown: dev.keys.indexOf("left_handed") >= 0
                    label: "Left handed"
                    CfgSwitch { checked: dev.read("left_handed", dev.pad ? InputService.leftHandedPad : InputService.leftHanded)
                        onToggled: function (v) { dev.write("left_handed", v) } }
                }
                CfgRow {
                    label: "Follow the settings above again"
                    CfgButton { label: "Clear"; enabled: dev.own; onClicked: InputService.clearDevice(dev.it.name) }
                }
            }
        }
    }

    CfgSection {
        title: "In this session"
        CfgRow {
            label: "Settings in effect"
            description: InputService.capabilitiesFailed ? "This system cannot say what it supports, so nothing here is switched off."
                : InputService.compositor === "" ? "Rime could not tell which session is running, so nothing here is known to work."
                : !InputService.readBackReady ? "Reading what is in effect…"
                : InputService.diverged.length === 0 ? "Everything on this page is in effect in " + InputService.compositor + "."
                : (InputService.diverged.length === 1 ? "One setting is" : InputService.diverged.length + " settings are")
                  + " not what this page asked for. It is marked above."
            CfgButton { art: "up"; label: "Check again"; onClicked: InputService.refreshEffective() }
        }
        CfgRow {
            label: "Reset this page"
            description: InputService.anyChanged ? "Everything goes back to how Rime ships it." : "Everything is as Rime ships it."
            CfgButton { art: "undo"; label: "Reset"; enabled: InputService.anyChanged; onClicked: InputService.resetAll() }
        }
    }
}
