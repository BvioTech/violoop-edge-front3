import QtQuick
import EdgeFrontQt

// edge-front2's GlowTab ("Little Tab"): the primary action of the
// full-bleed flows — 574 x 88, 26 px radius, dark-teal body, 2 px teal
// hairline, and a cyan bloom welling up from the bottom edge. Ported with
// the same numbers so plan/recording screens can reuse it verbatim when
// those pages land.
Item {
    id: root

    property string label: ""
    property bool busy: false

    signal tapped()

    implicitWidth: 574
    implicitHeight: 88
    opacity: enabled ? 1.0 : 0.55

    Rectangle {
        id: body
        anchors.fill: parent
        radius: Theme.radii.glowTab
        color: Theme.colors.glowTabSurface
        border.width: 2
        border.color: Theme.colors.accentHairline
        clip: true

        // Radial bloom centred just below the bottom edge, hottest at the
        // bottom-centre and fading up and outward. A Canvas gradient (not
        // a linear Gradient) is what keeps the glow circular.
        Canvas {
            anchors.fill: parent
            onPaint: {
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                const g = ctx.createRadialGradient(
                    width / 2, height * 1.05, 0,
                    width / 2, height * 1.05, height * 1.7)
                g.addColorStop(0, "rgba(0, 158, 183, 0.80)")
                g.addColorStop(0.45, "rgba(0, 158, 183, 0.40)")
                g.addColorStop(1, "rgba(0, 158, 183, 0)")
                ctx.fillStyle = g
                ctx.fillRect(0, 0, width, height)
            }
        }

        Text {
            anchors.centerIn: parent
            visible: !root.busy
            text: root.label
            color: Theme.colors.text
            font: Theme.type.glowTabLabel
        }

        Item {
            id: spinner
            anchors.centerIn: parent
            width: 36
            height: 36
            visible: root.busy

            Canvas {
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.strokeStyle = Theme.colors.text
                    ctx.lineWidth = 3
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.arc(width / 2, height / 2, width / 2 - 2,
                            -Math.PI / 2, Math.PI)
                    ctx.stroke()
                }
            }

            RotationAnimator on rotation {
                running: root.busy
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled && !root.busy
        onClicked: root.tapped()
    }
}
