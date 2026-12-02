import QtQuick

// Developer launcher for the otherwise-unreachable pages, styled after
// edge-front2's dev_menu_page.dart: DevScaffold with a list of launcher
// cards (title, one-line description, chevron).
DevPage {
    title: "开发者入口"
    onBack: nav.pop()

    Column {
        anchors.fill: parent
        spacing: theme.spacing.lg

        NavCard {
            width: parent.width
            title: "工厂测试"
            description: "逐项硬件自检：PING / 采集 / NPU / 灯条 / 风扇 等"
            onClicked: nav.push("TestLandingPage.qml")
        }
        NavCard {
            width: parent.width
            title: "调试"
            description: "设备状态、授权、SSH、触摸调试与 WiFi 配网"
            onClicked: nav.push("DebugPage.qml")
        }
        NavCard {
            width: parent.width
            title: "版本与更新"
            description: "查看版本信息并触发 OTA 升级"
            onClicked: nav.push("VersionPage.qml")
        }
        NavCard {
            width: parent.width
            title: "设计系统"
            description: "设计 token 与共享组件画廊，仅供开发/设计核对"
            onClicked: nav.push("DevDesignPage.qml")
        }
    }
}
