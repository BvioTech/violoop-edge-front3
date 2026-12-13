import QtQuick

// Minimalist left-pointing back arrow for full-screen dark views (such as the
// expanded 3D mascot screen). Drawn with Canvas for the same reason as
// StatusGlyph/PromptGlyph: Qt ships no icon font in this image, and Canvas
// keeps stroke weight and geometry identical on offscreen runs and the panel.
//
// Visual glyph sits centred inside a generous touch target (default 96 x 96)
// so it is effortless to tap on the touch panel without adding a visible box.
Item {
    id: root

    property color tint: theme.colors.accent
    property int iconSize: 68
    property real strokeWidth: 4.2

    signal clicked()

    implicitWidth: 116
    implicitHeight: 116
    opacity: touchArea.pressed ? 0.55 : 1.0

    onTintChanged: canvas.requestPaint()
    onIconSizeChanged: canvas.requestPaint()
    onStrokeWidthChanged: canvas.requestPaint()
    onVisibleChanged: {
        if (visible)
            canvas.requestPaint()
    }

    Canvas {
        id: canvas
        width: root.iconSize
        height: root.iconSize
        anchors.centerIn: parent

        onPaint: {
            const ctx = getContext("2d")
            const s = Math.min(width, height)
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = root.tint
            ctx.lineWidth = root.strokeWidth
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            const leftX = s * 0.16
            const rightX = s * 0.84
            const midY = s * 0.50
            const headX = s * 0.48
            const headHalfH = s * 0.30

            ctx.beginPath()
            ctx.moveTo(rightX, midY)
            ctx.lineTo(leftX, midY)
            ctx.stroke()

            ctx.beginPath()
            ctx.moveTo(headX, midY - headHalfH)
            ctx.lineTo(leftX, midY)
            ctx.lineTo(headX, midY + headHalfH)
            ctx.stroke()
        }
    }

    MouseArea {
        id: touchArea
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
