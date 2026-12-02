import QtQuick

// The attachments region of a result prompt, from edge-front2's
// PromptAttachments. One file is a single card; several collapse into a
// peeking stack (the "首页弹窗2" look) that expands into the full list when
// tapped. The drawer reacts to the toggle: the mascot only fits under the
// collapsed form.
//
// `expanded` is owned by the drawer (it also gates the mascot); this item only
// reports taps through toggleRequested().
Item {
    id: root

    property var attachments: []
    property bool expanded: false

    signal toggleRequested()

    readonly property int total: attachments ? attachments.length : 0
    readonly property int peekCount: Math.min(total - 1, 3)
    readonly property bool many: total > 1

    implicitHeight: total <= 1 ? 88
                  : expanded ? total * 88 + (total - 1) * 16
                  : 88 + 8 + peekCount * 11

    // The front card: the only form for one file, the top of the stack
    // otherwise, and the first row when expanded.
    PromptAttachmentCard {
        visible: root.total > 0
        width: root.width
        fileName: root.total > 0 ? root.attachments[0] : ""
        position: 1
        total: root.total
    }

    // Collapsed form: narrowing translucent bars peeking out beneath the
    // front card, one per extra file (capped), so a larger result set reads as
    // a deeper pile.
    Repeater {
        model: root.many && !root.expanded ? root.peekCount : 0
        delegate: Rectangle {
            required property int index
            width: root.width - 32 - index * 16
            x: 16 + index * 16
            y: 82 + index * 11
            height: 22
            color: "#3DFFFFFF"
            opacity: [0.6, 0.34, 0.2][index]
            bottomLeftRadius: 20
            bottomRightRadius: 20
        }
    }

    // Expanded form: every file, the first one already drawn above.
    Column {
        visible: root.many && root.expanded
        y: 88 + 16
        spacing: 16

        Repeater {
            model: root.many && root.expanded ? root.total - 1 : 0
            delegate: PromptAttachmentCard {
                required property int index
                width: root.width
                fileName: root.attachments[index + 1]
                position: index + 2
                total: root.total
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.many
        onClicked: root.toggleRequested()
    }
}
