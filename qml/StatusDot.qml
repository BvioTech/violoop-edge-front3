import QtQuick
import EdgeFrontQt

// Small colored status indicator reused across the status header, the
// factory-test landing list and the debug cards - equivalent in spirit to
// edge-front2's StatusDot widget (green/red/neutral verdict at a glance).
Rectangle {
    id: root
    // "ok" | "warn" | "error" | "neutral" | "pending"
    property string state: "neutral"
    width: 14
    height: 14
    radius: width / 2
    color: {
        switch (state) {
        case "ok": return Theme.colors.ok
        case "warn": return Theme.colors.warning
        case "error": return Theme.colors.err
        case "pending": return Theme.colors.neutral
        default: return Theme.colors.neutral
        }
    }
    border.color: Qt.darker(color, 1.3)
    border.width: 1
}
