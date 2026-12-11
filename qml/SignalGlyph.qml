import QtQuick

// Compact dot-matrix signal glyph inspired by VioLoop-Box-UI's `.signal-display`
// (shown beside "主动建议" and proactive status headers).
Item {
    id: root

    property color accentColor: "#81D8D7"
    property color dimColor: "#2B3031"
    property bool pulsing: false

    implicitWidth: 38
    implicitHeight: 28

    // 7 x 5 symmetric rounded-eye / cloud-ring dot matrix matching the design.
    readonly property var mask: [
        0, 0, 1, 1, 1, 0, 0,
        0, 1, 0, 1, 0, 1, 0,
        1, 0, 1, 0, 1, 0, 1,
        0, 1, 0, 1, 0, 1, 0,
        0, 0, 1, 1, 1, 0, 0
    ]

    property real pulsePhase: 1.0
    SequentialAnimation on pulsePhase {
        running: root.pulsing && root.visible
        loops: Animation.Infinite
        NumberAnimation { to: 0.45; duration: 750; easing.type: Easing.InOutSine }
        NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
    }

    Grid {
        anchors.centerIn: parent
        columns: 7
        rows: 5
        columnSpacing: 3
        rowSpacing: 3

        Repeater {
            model: root.mask
            delegate: Rectangle {
                width: 3.2
                height: 3.2
                radius: 1.6
                color: modelData === 1 ? root.accentColor : root.dimColor
                opacity: modelData === 1
                    ? (root.pulsing ? root.pulsePhase : 0.92)
                    : 0.28
            }
        }
    }
}
