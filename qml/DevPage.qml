import QtQuick

// Page chrome for the developer tool pages, from edge-front2's DevScaffold:
// a 2x back button, the displaySmall title at the dev scale (80 px), an
// unconstrained action row on the right, an optional verdict pill, and the
// page body with the shared screen margin.
//
// The product pages keep using the app-wide AppHeader above this; this band
// is the page's own header, same as the old per-page back/title rows it
// replaces.
Item {
    id: root

    property string title: ""
    // "passed" | "failed" | "pending"; empty hides the pill.
    property string status: ""

    signal back()

    // Page-specific action buttons, e.g. 刷新 / 重置全部 / 立即升级.
    default property alias content: body.data
    property alias actions: actionRow.data

    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 140

        DevButton {
            id: backButton
            anchors.left: parent.left
            anchors.leftMargin: theme.spacing.screenHorizontal
            anchors.verticalCenter: parent.verticalCenter
            text: "< 返回"
            onClicked: root.back()
        }

        Row {
            id: rightRow
            anchors.right: parent.right
            anchors.rightMargin: theme.spacing.screenHorizontal
            anchors.verticalCenter: parent.verticalCenter
            spacing: theme.spacing.md

            Row {
                id: actionRow
                spacing: theme.spacing.md
            }

            StatusPill {
                visible: root.status.length > 0
                status: root.status
            }
        }

        Text {
            anchors.left: backButton.right
            anchors.leftMargin: theme.spacing.lg
            anchors.right: rightRow.left
            anchors.rightMargin: theme.spacing.lg
            anchors.verticalCenter: parent.verticalCenter
            text: root.title
            color: theme.colors.text
            font: theme.type.devTitle
            elide: Text.ElideRight
        }
    }

    Item {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: theme.spacing.screenHorizontal
        anchors.rightMargin: theme.spacing.screenHorizontal
        anchors.bottomMargin: theme.spacing.lg
    }
}
