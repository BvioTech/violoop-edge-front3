import QtQuick
import EdgeFrontQt

// The rounded date/schedule pill on a task card: 67 px tall, fully round,
// muted 24 px label and a small calendar glyph. edge-front2's `_DatePill`;
// `fill` is the card-specific colour (opaque grey on a suggestion card,
// translucent black on a scheduled one).
Rectangle {
    id: root

    property string text: ""
    property color fill: Theme.colors.pillNeutral

    implicitWidth: pillRow.implicitWidth + 56
    implicitHeight: 67
    radius: Theme.radii.datePill
    color: fill

    Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: 18

        Canvas {
            id: calendar
            width: 28
            height: 28
            anchors.verticalCenter: parent.verticalCenter
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = Theme.colors.textMuted
                ctx.lineWidth = 2
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.rect(3, 6, 22, 19)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(3, 12)
                ctx.lineTo(25, 12)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(9, 3)
                ctx.lineTo(9, 8)
                ctx.moveTo(19, 3)
                ctx.lineTo(19, 8)
                ctx.stroke()
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: Theme.colors.textMuted
            font: Theme.type.bodyLarge
        }
    }
}
