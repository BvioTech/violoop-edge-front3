import QtQuick
import EdgeFrontQt

// One glyph of edge-front2's AppStatusHeader icon cluster, drawn with
// Canvas instead of an icon font: Flutter ships Material Icons, Qt does
// not, and the kiosk image cannot be relied on to have a symbol font that
// covers WiFi/HDMI/USB/cable. Canvas keeps the shapes identical on the
// desktop smoke run and on the panel.
//
// `kind` picks the shape, `tint` the state colour. The header computes the
// colour (accent / err / neutral / warning) exactly as
// edge-front2/lib/shared/widgets/app_scaffold.dart does; this item only
// draws.
Item {
    id: root

    // wifi | cloud | hdmi | usb | cable | usbc
    property string kind: "wifi"
    property color tint: Theme.colors.neutral
    property int glyphSize: 36
    // WiFi bars lit, 0..4 (signal 0-100 mapped by AppHeader).
    property int level: 4
    // WiFi slash when the association is gone.
    property bool connected: true
    // Cloud overlay: "" | "check" | "off".
    property string mark: ""

    implicitWidth: glyphSize
    implicitHeight: glyphSize

    onKindChanged: canvas.requestPaint()
    onTintChanged: canvas.requestPaint()
    onGlyphSizeChanged: canvas.requestPaint()
    onLevelChanged: canvas.requestPaint()
    onConnectedChanged: canvas.requestPaint()
    onMarkChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d")
            const s = Math.min(width, height)
            ctx.clearRect(0, 0, width, height)
            ctx.strokeStyle = root.tint
            ctx.fillStyle = root.tint
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            ctx.globalAlpha = 1

            switch (root.kind) {
            case "wifi": drawWifi(ctx, s); break
            case "cloud": drawCloud(ctx, s); break
            case "hdmi": drawHdmi(ctx, s); break
            case "usb": drawUsb(ctx, s); break
            case "cable": drawCable(ctx, s); break
            case "usbc": drawUsbc(ctx, s); break
            }
        }
    }

    // Four signal bars, mirroring Flutter's signal_wifi_N_bar glyph; the
    // bars above the current tier stay visible but faint, as in Material.
    function drawWifi(ctx, s) {
        const n = 4
        const barWidth = s * 0.115
        const gap = s * 0.07
        const baseY = s * 0.86
        const heights = [0.26, 0.44, 0.62, 0.80]
        const total = n * barWidth + (n - 1) * gap
        const x0 = (s - total) / 2 + barWidth / 2

        ctx.lineWidth = barWidth
        for (let i = 0; i < n; i++) {
            ctx.globalAlpha = i < root.level ? 1.0 : 0.22
            const x = x0 + i * (barWidth + gap)
            ctx.beginPath()
            ctx.moveTo(x, baseY)
            ctx.lineTo(x, baseY - s * heights[i])
            ctx.stroke()
        }
        ctx.globalAlpha = 1

        if (!root.connected) {
            ctx.lineWidth = s * 0.09
            ctx.beginPath()
            ctx.moveTo(s * 0.14, s * 0.14)
            ctx.lineTo(s * 0.86, s * 0.86)
            ctx.stroke()
        }
    }

    function drawCloud(ctx, s) {
        ctx.lineWidth = s * 0.07
        ctx.beginPath()
        ctx.moveTo(s * 0.26, s * 0.70)
        ctx.bezierCurveTo(s * 0.10, s * 0.70, s * 0.08, s * 0.48, s * 0.24, s * 0.45)
        ctx.bezierCurveTo(s * 0.22, s * 0.24, s * 0.50, s * 0.18, s * 0.60, s * 0.33)
        ctx.bezierCurveTo(s * 0.76, s * 0.22, s * 0.94, s * 0.36, s * 0.88, s * 0.55)
        ctx.bezierCurveTo(s * 0.98, s * 0.62, s * 0.93, s * 0.72, s * 0.78, s * 0.72)
        ctx.stroke()

        if (root.mark === "check") {
            ctx.lineWidth = s * 0.075
            ctx.beginPath()
            ctx.moveTo(s * 0.40, s * 0.56)
            ctx.lineTo(s * 0.48, s * 0.64)
            ctx.lineTo(s * 0.62, s * 0.46)
            ctx.stroke()
        } else if (root.mark === "off") {
            ctx.lineWidth = s * 0.08
            ctx.beginPath()
            ctx.moveTo(s * 0.18, s * 0.18)
            ctx.lineTo(s * 0.82, s * 0.82)
            ctx.stroke()
        }
    }

    // HDMI receptacle: wider at the top, tapering to the contacts, with the
    // two-row pin face hinting at the connector.
    function drawHdmi(ctx, s) {
        ctx.lineWidth = s * 0.07
        ctx.beginPath()
        ctx.moveTo(s * 0.10, s * 0.36)
        ctx.lineTo(s * 0.90, s * 0.36)
        ctx.lineTo(s * 0.82, s * 0.64)
        ctx.lineTo(s * 0.18, s * 0.64)
        ctx.closePath()
        ctx.stroke()

        ctx.lineWidth = s * 0.055
        const xs = [0.32, 0.44, 0.56, 0.68]
        for (let i = 0; i < xs.length; i++) {
            ctx.beginPath()
            ctx.moveTo(s * xs[i], s * 0.47)
            ctx.lineTo(s * xs[i], s * 0.56)
            ctx.stroke()
        }

        ctx.beginPath()
        ctx.moveTo(s * 0.44, s * 0.36)
        ctx.lineTo(s * 0.44, s * 0.30)
        ctx.lineTo(s * 0.56, s * 0.30)
        ctx.lineTo(s * 0.56, s * 0.36)
        ctx.stroke()
    }

    // USB trident, the same silhouette as Material's `usb`.
    function drawUsb(ctx, s) {
        ctx.lineWidth = s * 0.075
        ctx.beginPath()
        ctx.moveTo(s * 0.50, s * 0.16)
        ctx.lineTo(s * 0.50, s * 0.86)
        ctx.stroke()

        ctx.beginPath()
        ctx.moveTo(s * 0.39, s * 0.30)
        ctx.lineTo(s * 0.50, s * 0.16)
        ctx.lineTo(s * 0.61, s * 0.30)
        ctx.stroke()

        ctx.beginPath()
        ctx.arc(s * 0.50, s * 0.88, s * 0.065, 0, Math.PI * 2)
        ctx.fill()

        ctx.beginPath()
        ctx.moveTo(s * 0.50, s * 0.54)
        ctx.lineTo(s * 0.28, s * 0.40)
        ctx.stroke()
        ctx.beginPath()
        ctx.arc(s * 0.24, s * 0.37, s * 0.065, 0, Math.PI * 2)
        ctx.fill()

        ctx.beginPath()
        ctx.moveTo(s * 0.50, s * 0.44)
        ctx.lineTo(s * 0.72, s * 0.32)
        ctx.stroke()
        ctx.fillRect(s * 0.68, s * 0.24, s * 0.13, s * 0.13)
    }

    // Pairing serial: plug, cord, plug.
    function drawCable(ctx, s) {
        ctx.lineWidth = s * 0.07
        ctx.beginPath()
        ctx.rect(s * 0.08, s * 0.40, s * 0.24, s * 0.20)
        ctx.stroke()

        ctx.beginPath()
        ctx.moveTo(s * 0.32, s * 0.50)
        ctx.bezierCurveTo(s * 0.48, s * 0.50, s * 0.46, s * 0.66, s * 0.60, s * 0.66)
        ctx.bezierCurveTo(s * 0.72, s * 0.66, s * 0.70, s * 0.50, s * 0.82, s * 0.50)
        ctx.stroke()

        ctx.beginPath()
        ctx.rect(s * 0.66, s * 0.40, s * 0.26, s * 0.20)
        ctx.stroke()
    }

    // USB-C receptacle (VLA11's DP input): the rounded oval plus the inner
    // tongue, which is what makes it read as Type-C rather than USB-A.
    function drawUsbc(ctx, s) {
        ctx.lineWidth = s * 0.07
        capsule(ctx, s * 0.08, s * 0.38, s * 0.84, s * 0.24)
        ctx.stroke()

        ctx.lineWidth = s * 0.05
        capsule(ctx, s * 0.24, s * 0.45, s * 0.52, s * 0.10)
        ctx.stroke()
    }

    // Rounded rectangle with fully circular end caps, drawn from arcs so it
    // does not depend on Context2D.roundRect/ellipse being available in
    // this Qt build.
    function capsule(ctx, x, y, w, h) {
        const r = h / 2
        ctx.beginPath()
        ctx.moveTo(x + r, y)
        ctx.lineTo(x + w - r, y)
        ctx.arc(x + w - r, y + r, r, -Math.PI / 2, Math.PI / 2)
        ctx.lineTo(x + r, y + h)
        ctx.arc(x + r, y + r, r, Math.PI / 2, Math.PI * 1.5)
        ctx.closePath()
    }
}
