import QtQuick

// The verdict chip in a dev page header, from edge-front2's DevScaffold
// `_StatusPill`: 通过 / 不通过 / 待测 in the semantic pill colours.
Rectangle {
    id: root

    // "passed" | "failed" | "pending" ("" hides it at the call site).
    property string status: "pending"

    readonly property bool passed: status === "passed"
    readonly property bool failed: status === "failed"

    implicitWidth: label.implicitWidth + theme.spacing.md * 2
    implicitHeight: label.implicitHeight + theme.spacing.sm * 2
    radius: theme.radii.button
    color: passed ? theme.colors.okPillBg
                  : failed ? theme.colors.errPillBg : theme.colors.pillNeutral

    Text {
        id: label
        anchors.centerIn: parent
        text: root.passed ? "通过" : root.failed ? "不通过" : "待测"
        color: root.passed ? theme.colors.okPillText
                           : root.failed ? theme.colors.errPillText : theme.colors.textMuted
        font: theme.type.devCaption
    }
}
