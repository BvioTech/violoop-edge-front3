import QtQuick

// The small glyphs the global prompt drawer uses, drawn with Canvas for the
// same reason as StatusGlyph: edge-front2 gets them from Flutter's Material
// Icons, Qt has no icon font in this image, and the shapes must look the same
// in the desktop smoke run and on the panel.
//
// `kind` picks the shape, `tint` the colour. Sizes are in logical pixels; the
// drawing scales with the item.
Item {
    id: root

    // mail | eye | shield | touch | info | check | image
    property string kind: "info"
    property color tint: "#FFFFFFFF"
    property int glyphSize: 32

    implicitWidth: glyphSize
    implicitHeight: glyphSize

    onKindChanged: canvas.requestPaint()
    onTintChanged: canvas.requestPaint()
    onGlyphSizeChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d")
            const s = Math.min(width, height)
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = root.tint
            ctx.fillStyle = root.tint
            ctx.lineWidth = Math.max(1.5, s * 0.075)
            ctx.lineCap = "round"
            ctx.lineJoin = "round"

            switch (root.kind) {
            case "mail":
                ctx.strokeRect(s * 0.1, s * 0.24, s * 0.8, s * 0.56)
                ctx.beginPath()
                ctx.moveTo(s * 0.1, s * 0.24)
                ctx.lineTo(s * 0.5, s * 0.56)
                ctx.lineTo(s * 0.9, s * 0.24)
                ctx.stroke()
                break
            case "eye":
                ctx.beginPath()
                ctx.ellipse(s * 0.5, s * 0.5, s * 0.42, s * 0.25, 0, 0, Math.PI * 2)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(s * 0.5, s * 0.5, s * 0.12, 0, Math.PI * 2)
                ctx.fill()
                break
            case "shield":
                ctx.beginPath()
                ctx.moveTo(s * 0.5, s * 0.06)
                ctx.lineTo(s * 0.86, s * 0.2)
                ctx.lineTo(s * 0.86, s * 0.5)
                ctx.quadraticCurveTo(s * 0.86, s * 0.78, s * 0.5, s * 0.94)
                ctx.quadraticCurveTo(s * 0.14, s * 0.78, s * 0.14, s * 0.5)
                ctx.lineTo(s * 0.14, s * 0.2)
                ctx.closePath()
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(s * 0.34, s * 0.5)
                ctx.lineTo(s * 0.46, s * 0.62)
                ctx.lineTo(s * 0.68, s * 0.36)
                ctx.stroke()
                break
            case "touch":
                // A fingertip with two press ripples.
                ctx.beginPath()
                ctx.arc(s * 0.5, s * 0.6, s * 0.13, 0, Math.PI * 2)
                ctx.fill()
                ctx.beginPath()
                ctx.arc(s * 0.5, s * 0.6, s * 0.26, -2.3, 2.3)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(s * 0.5, s * 0.6, s * 0.39, -2.1, 2.1)
                ctx.stroke()
                break
            case "check":
                ctx.beginPath()
                ctx.arc(s * 0.5, s * 0.5, s * 0.42, 0, Math.PI * 2)
                ctx.stroke()
                ctx.beginPath()
                ctx.moveTo(s * 0.3, s * 0.52)
                ctx.lineTo(s * 0.44, s * 0.66)
                ctx.lineTo(s * 0.7, s * 0.38)
                ctx.stroke()
                break
            case "image":
                ctx.strokeRect(s * 0.1, s * 0.16, s * 0.8, s * 0.68)
                ctx.beginPath()
                ctx.moveTo(s * 0.18, s * 0.74)
                ctx.lineTo(s * 0.38, s * 0.48)
                ctx.lineTo(s * 0.54, s * 0.68)
                ctx.lineTo(s * 0.64, s * 0.56)
                ctx.lineTo(s * 0.82, s * 0.74)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(s * 0.68, s * 0.36, s * 0.07, 0, Math.PI * 2)
                ctx.fill()
                break
            default: // "info"
                ctx.beginPath()
                ctx.arc(s * 0.5, s * 0.5, s * 0.42, 0, Math.PI * 2)
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(s * 0.5, s * 0.32, s * 0.055, 0, Math.PI * 2)
                ctx.fill()
                ctx.beginPath()
                ctx.moveTo(s * 0.5, s * 0.46)
                ctx.lineTo(s * 0.5, s * 0.7)
                ctx.stroke()
                break
            }
        }
    }
}
