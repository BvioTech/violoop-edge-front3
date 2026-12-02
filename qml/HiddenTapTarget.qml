import QtQuick

// The hidden developer entry edge-front2 puts on the home mascot: five taps
// within 1.5 s, then fire once and reset the streak. A pause longer than
// the window resets the count, so a stray tap now and then can never
// accumulate into the entry.
//
// Children go into the pass-through host item; the MouseArea sits above
// them, so the whole visible mascot is the hit target.
Item {
    id: root

    property int requiredTaps: 5
    property int windowMs: 1500
    property int tapCount: 0

    signal triggered()

    default property alias contentData: host.data

    Item {
        id: host
        anchors.fill: parent
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            root.tapCount += 1
            resetTimer.restart()
            if (root.tapCount >= root.requiredTaps) {
                root.tapCount = 0
                resetTimer.stop()
                root.triggered()
            }
        }
    }

    Timer {
        id: resetTimer
        interval: root.windowMs
        onTriggered: root.tapCount = 0
    }
}
