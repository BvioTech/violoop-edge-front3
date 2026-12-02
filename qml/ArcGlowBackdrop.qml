import QtQuick
import EdgeFrontQt

// The voice-flow backdrop from edge-front2's `ArcGlowBackdrop`: two cyan
// crescent "light blades" on a near-black field, upper-left and
// lower-right. The Figma export rasterises the glow empty (non-flattening
// blur), so it is painted: a quadratic Bézier sampled into a tapered chain
// of soft radial stamps.
Rectangle {
    id: root

    color: Theme.colors.arcGlowBackground

    Canvas {
        anchors.fill: parent
        // Fractions of the paint box, identical to upstream's `_blades`.
        readonly property var blades: [
            [0.121, 0.407, 0.153, 0.231, 0.298, 0.231],
            [0.710, 0.704, 0.855, 0.704, 0.887, 0.519]
        ]

        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            for (let b = 0; b < blades.length; b++) {
                const blade = blades[b]
                drawBlade(ctx,
                          blade[0] * width, blade[1] * height,
                          blade[2] * width, blade[3] * height,
                          blade[4] * width, blade[5] * height)
            }
        }

        function drawBlade(ctx, x0, y0, x1, y1, x2, y2) {
            const steps = 110
            for (let i = 0; i <= steps; i++) {
                const t = i / steps
                const mt = 1 - t
                const x = mt * mt * x0 + 2 * mt * t * x1 + t * t * x2
                const y = mt * mt * y0 + 2 * mt * t * y1 + t * t * y2
                // 0 -> 1 -> 0 along the blade: fat in the middle, points at
                // both ends.
                const taper = Math.sin(t * Math.PI)
                if (taper <= 0.001)
                    continue

                const glowRadius = 22 * taper + 1
                const glow = ctx.createRadialGradient(x, y, 0, x, y, glowRadius)
                glow.addColorStop(0, "rgba(0, 158, 183, 0.18)")
                glow.addColorStop(1, "rgba(0, 158, 183, 0)")
                ctx.fillStyle = glow
                ctx.beginPath()
                ctx.arc(x, y, glowRadius, 0, Math.PI * 2)
                ctx.fill()

                const coreRadius = 6 * taper + 0.5
                const core = ctx.createRadialGradient(x, y, 0, x, y, coreRadius)
                core.addColorStop(0, "rgba(255, 255, 255, 0.35)")
                core.addColorStop(1, "rgba(255, 255, 255, 0)")
                ctx.fillStyle = core
                ctx.beginPath()
                ctx.arc(x, y, coreRadius, 0, Math.PI * 2)
                ctx.fill()
            }
        }
    }
}
