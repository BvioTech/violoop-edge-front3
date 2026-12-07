import QtQuick

// Reusable debug-page card chrome: title + free-form content, no
// pass/fail footer (debug cards are action/result, not verdict-based -
// see ../pages/debug/DebugPage.qml). Mirrors the "~10 independent cards,
// each its own mini state machine" shape the Flutter debug_page.dart uses.
Rectangle {
    id: root
    property string title: ""
    // Optional verdict chip ("ok"|"passed", "error"|"failed", "pending", or "" to hide).
    property string status: ""
    // See TestPageFrame.qml's equivalent comment - aliased to .data so
    // inline Connections/Timer helpers work, not just visual Items.
    default property alias contentChildren: contentCol.data

    color: theme.colors.card
    border.color: theme.colors.borderCard
    radius: theme.radii.taskCard
    implicitHeight: contentCol.implicitHeight + theme.spacing.lg * 2

    Column {
        id: contentCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: theme.spacing.lg
        spacing: theme.spacing.md

        Row {
            width: parent.width
            spacing: theme.spacing.md

            Text {
                text: root.title
                color: theme.colors.text
                font: theme.type.devCaption
                width: parent.width - (statusPill.visible ? statusPill.width + theme.spacing.md : 0)
                wrapMode: Text.WordWrap
                anchors.verticalCenter: parent.verticalCenter
            }

            StatusPill {
                id: statusPill
                visible: root.status !== ""
                anchors.verticalCenter: parent.verticalCenter
                status: root.status === "ok" ? "passed"
                      : root.status === "error" ? "failed"
                      : root.status
            }
        }
    }
}
