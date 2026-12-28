import QtQuick
import "../../"

// How everything moves that a tap starts in an app: at once, and with a long,
// soft finish. Its length is one of Motion's soft ones.
NumberAnimation { duration: Motion.softRoom; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.soft }
