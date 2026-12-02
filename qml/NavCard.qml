import QtQuick

// Launcher / test-list card for the dev pages, from edge-front2's
// `_LauncherCard` (dev menu) and test_page's `_NavCard`: title, optional
// description, optional verdict dot, and a chevron, on the shared card
// surface. 2x dev scale: 24 px padding, 36 px title, 32 px description.
Rectangle {
    id: root

    property string title: ""
    property string description: ""
    // "" | "ok" | "error" | "pending" -- see StatusDot.
    property string status: ""

    signal clicked()

    implicitHeight: content.implicitHeight + theme.spacing.lg * 2
    radius: theme.radii.taskCard
    color: theme.colors.card
    border.width: 1
    border.color: theme.colors.borderCard

    Row {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: theme.spacing.lg
        anchors.rightMargin: theme.spacing.lg
        spacing: theme.spacing.md

        StatusDot {
            visible: root.status.length > 0
            width: 18
            height: 18
            state: root.status
            anchors.verticalCenter: parent.verticalCenter
        }

        Column {
            width: content.width - (root.status.length > 0 ? 18 + content.spacing : 0)
                   - 24 - content.spacing
            spacing: theme.spacing.xs

            Text {
                width: parent.width
                text: root.title
                color: theme.colors.text
                font: theme.type.devCaption
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: root.description.length > 0
                text: root.description
                color: theme.colors.textMuted
                font: theme.type.devBodySmall
                wrapMode: Text.WordWrap
            }
        }

        Canvas {
            width: 24
            height: 24
            anchors.verticalCenter: parent.verticalCenter
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                ctx.strokeStyle = theme.colors.textMuted
                ctx.lineWidth = 3
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.beginPath()
                ctx.moveTo(8, 4)
                ctx.lineTo(16, 12)
                ctx.lineTo(8, 20)
                ctx.stroke()
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
