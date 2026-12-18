import QtQuick

// A footer action of the global prompt drawer, from edge-front2's
// DrawerActionButton (the Figma "Little Tab"): a near-black pill with the
// tone's accent blooming up from the bottom-centre and a soft outer glow for
// the primary action; a plain outline for the secondary one, so a pair reads
// as one lit choice and one quiet one.
Item {
    id: root

    property string label: ""
    property bool primary: true
    property color accent: theme.colors.accent

    readonly property bool pressed: pointer.pressed

    signal clicked()

    implicitWidth: 574
    implicitHeight: 88

    Rectangle {
        id: box
        anchors.fill: parent
        radius: 26
        color: "#1C1110"
        border.width: 1
        border.color: root.primary
                      ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.18)
                      : Qt.rgba(1, 1, 1, 0.24)
        clip: true

        // Light rising from the bottom-centre, wide and soft so it reads as a
        // glow along the bottom edge rather than a hot dot.
        Rectangle {
            visible: root.primary
            width: 480
            height: 190
            x: (parent.width - width) / 2
            y: parent.height - 96
            radius: width / 2
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0)
                }
                GradientStop {
                    position: 1
                    color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.62)
                }
            }
        }

        Text {
            anchors.centerIn: parent
            width: parent.width - 32
            text: root.label
            color: root.primary ? "#FFFFFFFF" : Qt.rgba(1, 1, 1, 0.78)
            font.pixelSize: 32
            font.weight: Font.ExtraBold
            font.letterSpacing: 0.5
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
