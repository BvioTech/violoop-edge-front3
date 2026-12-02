import QtQuick
import QtQuick.Controls

// edge-front2's debug_page.dart: a scrollable stack of independent
// action/status cards, now on the design system's DevPage/ActionCard/
// DevButton. Endpoints and payloads are unchanged from the earlier pass
// (docs/progress.md); this is the view layer only.
DevPage {
    id: root

    title: "调试"
    onBack: nav.pop()

    property string authorizeResult: ""
    property real volumePercent: 0
    property string volumeResult: ""
    property string pushResult: ""
    property string replayResult: ""
    property string resourceResult: ""
    property string sshResult: ""
    property string factoryResetState: "idle" // idle | confirm | armed | failed | waiting

    Connections {
        target: restClient
        function onRequestSucceeded(path, statusCode, body) {
            if (path === "/sign/request-authorization") root.authorizeResult = body
            else if (path === "/audio/volume" && statusCode !== undefined) {
                try {
                    const obj = JSON.parse(body)
                    if (obj.percent !== undefined) root.volumePercent = obj.percent
                } catch (e) { /* POST ack without a percent field */ }
                root.volumeResult = body
            }
            else if (path === "/debug/push") root.pushResult = body
            else if (path === "/upgrade/debug/progress") root.replayResult = body
            else if (path === "/audio/factory-test/install" || path === "/audio/factory-test/cleanup") root.resourceResult = body
            else if (path === "/ssh/enable" || path === "/ssh/disable") root.sshResult = body
            else if (path === "/system/factory-reset") root.factoryResetState = "waiting"
        }
        function onRequestFailed(path, errorString) {
            if (path === "/system/factory-reset") root.factoryResetState = "failed"
        }
    }

    Connections {
        target: sseClient
        function onEventReceived(type, data) {
            if (type === "factory-reset:result")
                root.factoryResetState = "armed"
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

            ActionCard {
                width: parent.width
                title: "设备状态"
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "wifi=" + statusStore.wifiConnected + " hdmi=" + statusStore.hdmiConnected
                        + " usbHost=" + statusStore.usbHostConnected + " pairingSerial=" + statusStore.pairingSerialOpen
                }
                Row {
                    spacing: theme.spacing.md
                    DevButton { text: "触摸诊断"; onClicked: nav.push("DebugTouchPage.qml") }
                    DevButton { text: "WiFi 配置"; onClicked: nav.push("DebugWifiPage.qml") }
                }
            }

            ActionCard {
                width: parent.width
                title: "请求授权"
                DevButton {
                    text: "发起授权请求"
                    onClicked: {
                        root.authorizeResult = "请求中..."
                        restClient.postJson("/sign/request-authorization", "{}")
                    }
                }
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                    width: parent.width
                    text: root.authorizeResult
                }
            }

            ActionCard {
                width: parent.width
                title: "音量"
                Row {
                    spacing: theme.spacing.md
                    DevSlider {
                        from: 0
                        to: 100
                        value: root.volumePercent
                        onMoved: restClient.postJson("/audio/volume", JSON.stringify({percent: Math.round(value)}))
                    }
                    DevButton { text: "读取当前音量"; onClicked: restClient.get("/audio/volume") }
                }
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    text: root.volumeResult
                }
            }

            ActionCard {
                width: parent.width
                title: "调试推送 (debug/push)"
                DevButton {
                    text: "发送测试推送"
                    onClicked: {
                        root.pushResult = "发送中..."
                        restClient.postJson("/debug/push", JSON.stringify({title: "调试", body: "来自 Qt 调试页的测试推送"}))
                    }
                }
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                    width: parent.width
                    text: root.pushResult
                }
            }

            ActionCard {
                width: parent.width
                title: "升级进度回放 (upgrade/debug/progress)"
                Row {
                    spacing: theme.spacing.md
                    DevButton {
                        text: "开始回放"
                        onClicked: {
                            root.replayResult = "回放中..."
                            restClient.postJson("/upgrade/debug/progress?scenario=run", "{}")
                        }
                    }
                    DevButton {
                        text: "取消回放"
                        onClicked: restClient.postJson("/upgrade/debug/progress?scenario=cancel", "{}")
                    }
                }
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                    width: parent.width
                    text: root.replayResult
                }
            }

            ActionCard {
                width: parent.width
                title: "音频测试资源包"
                Row {
                    spacing: theme.spacing.md
                    DevButton {
                        text: "安装"
                        onClicked: restClient.postJson("/audio/factory-test/install", "{}")
                    }
                    DevButton {
                        text: "清理"
                        onClicked: restClient.postJson("/audio/factory-test/cleanup", "{}")
                    }
                }
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    text: root.resourceResult
                }
            }

            ActionCard {
                width: parent.width
                title: "SSH"
                Row {
                    spacing: theme.spacing.md
                    DevButton { text: "开启"; onClicked: restClient.postJson("/ssh/enable", "{}") }
                    DevButton { text: "关闭"; onClicked: restClient.postJson("/ssh/disable", "{}") }
                }
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    text: root.sshResult
                }
            }

            ActionCard {
                width: parent.width
                title: "恢复出厂设置"
                Text {
                    color: theme.colors.err
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                    width: parent.width
                    text: "注意: armed/rebootRequired 之后绝不能热重启（面板会黑屏锁死），必须物理断电重启。"
                }
                DevButton {
                    text: root.factoryResetState === "idle" ? "恢复出厂设置" : "状态: " + root.factoryResetState
                    enabled: root.factoryResetState === "idle" || root.factoryResetState === "confirm"
                    onClicked: {
                        if (root.factoryResetState !== "confirm") {
                            root.factoryResetState = "confirm"
                            return
                        }
                        restClient.postJson("/system/factory-reset", "{}")
                    }
                }
                Text {
                    visible: root.factoryResetState === "confirm"
                    color: theme.colors.warning
                    font: theme.type.devBodySmall
                    text: "再次点击确认执行恢复出厂设置"
                }
            }
        }
    }
}
