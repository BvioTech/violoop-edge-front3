import QtQuick
import EdgeFrontQt

// The coloured category tag flush with a task card's top-right corner:
// 78 px tall, 36 px side padding, deep-teal fill, rounded along the card's
// top-right and the tag's own bottom-left only — edge-front2's `_CornerTag`.
Rectangle {
    id: root

    property string label: ""

    implicitWidth: tagText.implicitWidth + 72
    implicitHeight: 78
    color: Theme.colors.surfaceTag

    topRightRadius: Theme.radii.cornerTag
    bottomLeftRadius: Theme.radii.cornerTag

    Text {
        id: tagText
        anchors.centerIn: parent
        text: root.label
        color: Theme.colors.text
        font: Theme.type.headlineSmall
    }
}
