import QtQuick
import QtQuick.Controls

// edge-front2's wifi_config_page.dart: general-purpose scan (POST
// /wifi/scan) + connect (POST /wifi/connect). Endpoints unchanged; the
// chrome is the shared DevPage and the form uses the design tokens.
DevPage {
    id: root

    title: "WiFi 配置"
    onBack: nav.pop()

    property var networks: []
    property string scanStatus: ""
    property string ssidField: ""
    property string passwordField: ""
    property string connectStatus: ""

    Connections {
        target: restClient
        function onRequestSucceeded(path, statusCode, body) {
            if (path === "/wifi/scan") {
                const obj = JSON.parse(body)
                root.networks = obj.networks || []
                root.scanStatus = "找到 " + (obj.count ?? root.networks.length) + " 个网络"
            } else if (path === "/wifi/connect") {
                const obj = JSON.parse(body)
                root.connectStatus = obj.ok ? ("已连接: " + obj.ssid + " ip=" + obj.ip) : ("失败: " + body)
            }
        }
        function onRequestFailed(path, errorString) {
            if (path === "/wifi/scan") root.scanStatus = "扫描失败: " + errorString
            else if (path === "/wifi/connect") root.connectStatus = "连接失败: " + errorString
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true

        Column {
            id: col
            width: parent.width
            spacing: theme.spacing.lg

            Row {
                spacing: theme.spacing.md
                DevButton {
                    text: "扫描"
                    onClicked: {
                        root.scanStatus = "扫描中..."
                        restClient.postJson("/wifi/scan", "{}")
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    text: root.scanStatus
                }
            }

            WifiScanList {
                width: parent.width
                items: root.networks
                onItemClicked: (item) => {
                    root.ssidField = item.ssid
                    ssidInput.text = item.ssid
                }
            }

            Row {
                spacing: theme.spacing.md

                TextField {
                    id: ssidInput
                    width: 400
                    height: 80
                    placeholderText: "SSID"
                    color: theme.colors.text
                    font: theme.type.devBody
                    placeholderTextColor: theme.colors.textMuted
                    leftPadding: theme.spacing.md
                    background: Rectangle {
                        color: theme.colors.card
                        radius: theme.radii.button
                        border.width: 1
                        border.color: theme.colors.borderStrong
                    }
                    onTextChanged: root.ssidField = text
                }

                TextField {
                    id: pwInput
                    width: 400
                    height: 80
                    placeholderText: "密码"
                    echoMode: TextInput.Password
                    color: theme.colors.text
                    font: theme.type.devBody
                    placeholderTextColor: theme.colors.textMuted
                    leftPadding: theme.spacing.md
                    background: Rectangle {
                        color: theme.colors.card
                        radius: theme.radii.button
                        border.width: 1
                        border.color: theme.colors.borderStrong
                    }
                    onTextChanged: root.passwordField = text
                }

                DevButton {
                    text: "连接"
                    onClicked: {
                        root.connectStatus = "连接中..."
                        restClient.postJson("/wifi/connect", JSON.stringify({ssid: root.ssidField, password: root.passwordField}))
                    }
                }
            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                color: theme.colors.textMuted
                font: theme.type.devBodySmall
                text: root.connectStatus
            }
        }
    }
}
