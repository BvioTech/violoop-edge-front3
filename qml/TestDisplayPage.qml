import QtQuick

// edge-front2's display_test_page.dart: a full-screen sweep through
// 黑 → 白 → 红 → 绿 → 蓝 → 16-step grayscale, one frame per tap, so the
// operator can inspect every edge of the panel for dead pixels / tint /
// banding. The frames are drawn by AppShell's screenOverlay (inside the
// panel rotation, above the header); this page owns the sequence and the
// taps come back through screenOverlay.tapped.
TestPageFrame {
    id: root

    testId: "display"
    title: "显示测试"
    description: "全屏依次显示黑/白/红/绿/蓝和 16 级灰阶，点击屏幕切换到下一帧，最后一次点击退出。"

    property int frameIndex: 0

    readonly property var frames: [
        { name: "黑", color: "#000000" },
        { name: "白", color: "#ffffff" },
        { name: "红", color: "#ff0000" },
        { name: "绿", color: "#00ff00" },
        { name: "蓝", color: "#0000ff" },
        { name: "灰阶", color: "" }
    ]

    function showFrame(index) {
        const color = frames[index].color
        if (color === "")
            screenOverlay.showGrayscale()
        else
            screenOverlay.showColor(color)
    }

    function startSweep() {
        frameIndex = 0
        showFrame(0)
    }

    function advanceSweep() {
        if (frameIndex < frames.length - 1) {
            frameIndex += 1
            showFrame(frameIndex)
            return
        }
        screenOverlay.hide()
        frameIndex = 0
    }

    Connections {
        target: screenOverlay
        function onTapped() { root.advanceSweep() }
    }

    Component.onDestruction: screenOverlay.hide()

    Column {
        width: parent.width
        spacing: theme.spacing.lg

        DevButton {
            text: "开始全屏色块扫描"
            onClicked: root.startSweep()
        }

        Text {
            color: theme.colors.textMuted
            font: theme.type.devBodySmall
            width: parent.width
            wrapMode: Text.WordWrap
            text: "黑 → 白 → 红 → 绿 → 蓝 → 灰阶；每次点击切换一帧，最后一次点击退出。"
        }
    }
}
