import QtQuick
import QtQuick.Effects

// What is in a black body, revealed by it: while the body moves (`cut`) the
// content is cut to its very outline (`by`), so it runs on under the curves.
// At rest the body is as big as the content and there is no layer and no mask.
// Keep the size still while it moves: the texture is as big as this is.
Item {
    id: root
    required property Item by            // the outline; it and this have one parent, the shape at 0, 0
    required property bool cut

    clip: !root.cut
    layer.enabled: root.cut
    layer.effect: MultiEffect {
        autoPaddingEnabled: false
        maskEnabled: true
        maskThresholdMin: 0.5; maskSpreadAtMin: 1
        maskSource: outline
    }
    ShaderEffectSource {
        id: outline
        parent: root.parent
        width: root.width; height: root.height
        sourceItem: root.cut ? root.by : null
        sourceRect: Qt.rect(root.x, root.y, root.width, root.height)
        visible: false
    }
}
