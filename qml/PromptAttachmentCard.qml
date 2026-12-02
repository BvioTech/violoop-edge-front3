import QtQuick

// One result row in a prompt's attachment list, from edge-front2's
// _AttachmentCard: a frosted pill with a picture glyph, the file name and an
// `i / N` pager.
Rectangle {
    id: root

    property string fileName: ""
    property int position: 1
    property int total: 1

    implicitHeight: 88
    radius: 20
    color: "transparent"
    border.width: 1
    border.color: "#21FFFFFF"
    gradient: Gradient {
        GradientStop { position: 0; color: "#0FFFFFFF" }
        GradientStop { position: 1; color: "#1FFFFFFF" }
    }

    Row {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        spacing: 16

        PromptGlyph {
            kind: "image"
            glyphSize: 30
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            width: parent.width - 30 - 16 - 16 - pager.width
            text: root.fileName
            color: theme.colors.text
            font.pixelSize: 28
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            maximumLineCount: 1
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: pager
            text: root.position + " / " + root.total
            color: theme.colors.textMuted
            font.pixelSize: 22
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
