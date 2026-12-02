import QtQuick

// Reusable debug-page card chrome: title + free-form content, no
// pass/fail footer (debug cards are action/result, not verdict-based -
// see ../pages/debug/DebugPage.qml). Mirrors the "~10 independent cards,
// each its own mini state machine" shape the Flutter debug_page.dart uses.
Rectangle {
    id: root
    property string title: ""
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

        Text {
            text: root.title
            color: theme.colors.text
            font: theme.type.devCaption
            width: parent.width
            wrapMode: Text.WordWrap
        }
    }
}
