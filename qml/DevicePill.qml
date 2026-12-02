import QtQuick
import EdgeFrontQt

// Top-right device pill from edge-front2's AppStatusHeader: the name the
// backend reports for this device, a cyan dot, and (when the caller makes
// it interactive) a chevron for "there is something behind this".
//
// The gradient is the exact two-stop vertical fill upstream uses
// (#4D1A1A1A → #660D0D0D) over the shared faint hairline; keeping it here
// means every surface that shows the device name looks the same.
Rectangle {
    id: root

    property string name: "Violoop ai"
    property bool interactive: false

    signal clicked()

    implicitWidth: contentRow.implicitWidth + 44
    implicitHeight: contentRow.implicitHeight + 24
    radius: Theme.radii.devicePill
    border.width: 1
    border.color: Theme.colors.borderFaint

    gradient: Gradient {
        GradientStop { position: 0; color: Theme.colors.devicePillTop }
        GradientStop { position: 1; color: Theme.colors.devicePillBottom }
    }

    Row {
        id: contentRow
        anchors.centerIn: parent
        spacing: 14

        Rectangle {
            width: 14
            height: 14
            radius: 7
            color: Theme.colors.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.name
            color: Theme.colors.text
            font: Theme.type.titleLarge
            elide: Text.ElideRight
        }

        Canvas {
            id: chevron
            visible: root.interactive
            width: 20
            height: 20
            anchors.verticalCenter: parent.verticalCenter
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = Theme.colors.text
                ctx.lineWidth = 2.5
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(4, 7)
                ctx.lineTo(10, 13)
                ctx.lineTo(16, 7)
                ctx.stroke()
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        onClicked: root.clicked()
    }
}
