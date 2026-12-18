import QtQuick

// Dev-only launcher that fires each global-prompt variant so the drawer can be
// previewed floating over a page, from edge-front2's PromptPreviewPage
// (lib/pages/dev/prompt_preview_page.dart). UI-only: the info/approval copy is
// the canned content of the three Figma frames (首页弹窗 / 首页弹窗2 /
// 需要审批的弹窗); the last three show the wording the device-driven prompts
// use.
DevPage {
    id: root

    title: "全局弹窗预览"
    onBack: nav.pop()

    // Seven variants no longer fit one screen at the dev scale; a Flickable
    // keeps the last ones reachable (front2's page is a ListView for the same
    // reason).
    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: list.implicitHeight

        Column {
            id: list
            width: parent.width
            spacing: theme.spacing.lg

            NavCard {
                width: parent.width
                title: "首页弹窗（单文件）"
                description: "info · 结果提示，单个附件"
                onClicked: promptStore.showPreview("info1")
            }
            NavCard {
                width: parent.width
                title: "首页弹窗2（多文件）"
                description: "info · 结果提示，附件列表（点卡片可展开/收起）"
                onClicked: promptStore.showPreview("infoMany")
            }
            NavCard {
                width: parent.width
                title: "首页弹窗2（展开）"
                description: "info · 附件列表展开后的高度与滚动边界"
                onClicked: promptStore.showPreview("infoManyExpanded")
            }
            NavCard {
                width: parent.width
                title: "需要审批的弹窗"
                description: "approval · 需点击 APPROVE 才能继续"
                onClicked: promptStore.showPreview("approval")
            }
            NavCard {
                width: parent.width
                title: "需要审批的弹窗（双按钮）"
                description: "approval · APPROVE / DECLINE 各自回调"
                onClicked: promptStore.showPreview("approvalTwo")
            }
            NavCard {
                width: parent.width
                title: "授权提示"
                description: "authorization · 查看文件操作和风险说明，不触发实际授权"
                onClicked: promptStore.showPreview("authorize")
            }
            NavCard {
                width: parent.width
                title: "按键提示"
                description: "keygen · 等待设备按钮，30 秒倒计时"
                onClicked: promptStore.showPreview("keygen")
            }
            NavCard {
                width: parent.width
                title: "恢复出厂已就绪"
                description: "factory-reset · armed 回执的引导文案"
                onClicked: promptStore.showPreview("factoryArmed")
            }
        }
    }
}
