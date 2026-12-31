pragma Singleton
import QtQuick
import "../services"

// The dots in the new look's sidebar: a page that wants to be looked at. They
// only read what is already known; nothing is asked or polled for them.
QtObject {
    id: root
    readonly property string _update: UpdateStateService.indicator.kind
    // "" for none, "new", or "warn".
    function of(id) {
        if (id === "updates") return root._update === "" ? "" : root._update === "available" ? "new" : "warn"
        if (id === "recovery") return RecoveryService.checked && RecoveryService.needsAttention > 0 ? "warn" : ""
        return ""
    }
    function words(id) {
        if (id === "updates") return UpdateStateService.indicator.tooltip
        return id === "recovery" ? "needs attention" : ""
    }
}
