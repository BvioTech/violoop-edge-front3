import QtQuick

// The translucent one-line pill under the drawer's headline, from edge-front2's
// PromptSummaryPill: an optional leading glyph, centered text, an optional
// trailing glyph. The approval prompt uses it for the e-mail summary
// (mail + preview icons); the authorization prompt for the request
// description (shield).
Rectangle {
    id: root

    property string text: ""
    // "" | mail | eye | shield | touch | info | check | image
    property string leading: ""
    property string trailing: ""

    implicitHeight: Math.max(row.implicitHeight, 32) + 52
    radius: 26
    color: "#38FFFFFF"

    Row {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 32
        anchors.rightMargin: 32
        spacing: 18

        PromptGlyph {
            visible: root.leading.length > 0
            kind: root.leading
            glyphSize: 32
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            width: parent.width
                   - (root.leading.length > 0 ? 32 + row.spacing : 0)
                   - (root.trailing.length > 0 ? 30 + row.spacing : 0)
            text: root.text
            color: theme.colors.text
            font.pixelSize: 30
            font.weight: Font.Medium
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }

        PromptGlyph {
            visible: root.trailing.length > 0
            kind: root.trailing
            glyphSize: 30
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
