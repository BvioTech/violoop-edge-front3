import QtQuick

// edge-front2's debug_touch_page.dart: raw multi-touch diagnostics
// (position, pressure, contact ellipse) rather than TestTouchPage's simple
// pass/fail trace. The header/chrome is the shared DevPage now; the pad and
// its readout are page-specific.
DevPage {
    id: root

    title: "触摸诊断"
    onBack: nav.pop()

    property int downCount: 0
    property int upCount: 0
    property int cancelCount: 0
    property var log: []

    function appendLog(line) {
        log = [line].concat(log).slice(0, 100)
    }

    Column {
        anchors.fill: parent
        spacing: theme.spacing.lg

        Text {
            width: parent.width
            color: theme.colors.textMuted
            font: theme.type.devBody
            text: "down=" + root.downCount + "  up=" + root.upCount + "  cancel=" + root.cancelCount
        }

        Rectangle {
            id: pad
            width: parent.width
            height: parent.height - y - logArea.height - theme.spacing.lg
            color: theme.colors.card
            border.width: 1
            border.color: theme.colors.border

            MultiPointTouchArea {
                id: touchArea
                anchors.fill: parent
                maximumTouchPoints: 10
                touchPoints: [
                    TouchPoint { id: p0 }, TouchPoint { id: p1 }, TouchPoint { id: p2 },
                    TouchPoint { id: p3 }, TouchPoint { id: p4 }, TouchPoint { id: p5 },
                    TouchPoint { id: p6 }, TouchPoint { id: p7 }, TouchPoint { id: p8 },
                    TouchPoint { id: p9 }
                ]
                onPressed: function (points) {
                    root.downCount += points.length
                    for (const p of points)
                        root.appendLog("down id=" + p.pointId + " @(" + p.x.toFixed(0) + "," + p.y.toFixed(0) + ") pressure=" + p.pressure.toFixed(2))
                }
                onReleased: function (points) {
                    root.upCount += points.length
                    for (const p of points)
                        root.appendLog("up id=" + p.pointId)
                }
                onCanceled: function (points) {
                    root.cancelCount += points.length
                    root.appendLog("cancel: " + points.length + " point(s)")
                }
            }

            Repeater {
                model: touchArea.touchPoints
                delegate: Item {
                    visible: modelData.pressed
                    x: modelData.x
                    y: modelData.y
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.max(24, modelData.ellipseDiameters.width)
                        height: Math.max(24, modelData.ellipseDiameters.height)
                        radius: width / 2
                        color: theme.colors.ok
                        opacity: 0.5
                    }
                    Text {
                        anchors.centerIn: parent
                        color: theme.colors.text
                        font.pixelSize: 24
                        text: "#" + modelData.pointId + "\np=" + modelData.pressure.toFixed(2)
                    }
                }
            }
        }

        ListView {
            id: logArea
            width: parent.width
            height: 200
            clip: true
            model: root.log
            delegate: Text {
                color: theme.colors.textMuted
                font: theme.type.devBodySmall
                text: modelData
            }
        }
    }
}
