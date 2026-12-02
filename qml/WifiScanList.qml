import QtQuick

// Renders a wifi scan result list, agnostic to which REST call populated
// it - TestWifiPage uses `POST /wifi/factory-test/scan` (judged against a
// reference SSID), DebugWifiPage uses `GET /wifi/scan` (tap-to-fill into
// the connect form). Both just set `items` and handle `itemClicked`.
Column {
    id: root

    property var items: []
    signal itemClicked(var item)
    spacing: theme.spacing.sm

    Repeater {
        model: root.items
        delegate: Rectangle {
            width: root.width
            height: 88
            color: theme.colors.card
            border.width: 1
            border.color: theme.colors.border
            radius: theme.radii.button

            Row {
                anchors.fill: parent
                anchors.margins: theme.spacing.md
                spacing: theme.spacing.md

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.ssid !== undefined ? modelData.ssid : "(hidden)"
                    color: theme.colors.text
                    font: theme.type.devBodySmall
                    width: 360
                    elide: Text.ElideRight
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.signal !== undefined ? (modelData.signal + "%")
                        : modelData.rssi !== undefined ? (modelData.rssi + " dBm") : ""
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.security !== undefined ? modelData.security : ""
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.itemClicked(modelData)
            }
        }
    }
}
