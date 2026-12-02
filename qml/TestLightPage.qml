import QtQuick

// edge-front2's light_test_page.dart: a single 关闭 button, then, for each of
// red / green / blue, the operator lights bead 1/2/3 one at a time through
// POST /light/factory-test/pixel ({index, color:[r,g,b]}) and eyeballs each
// LED. The solid endpoint is not used: it lights the whole strip at once,
// which tells the operator nothing about individual beads.
//
// holdMs: 0 holds the colour until the next command instead of leaving it to
// the internal auto mode, so the bead stays lit while it is being inspected.
TestPageFrame {
    id: root

    testId: "light"
    title: "灯效测试"
    description: "先关闭灯带，再逐个点亮红/绿/蓝的 1/2/3 号灯珠，检查每颗 LED 的颜色。"

    property string resultText: ""
    property var pressed: []

    readonly property var colors: [
        { id: "red", label: "红灯", r: 255, g: 0, b: 0, swatch: theme.colors.lightRed },
        { id: "green", label: "绿灯", r: 0, g: 255, b: 0, swatch: theme.colors.lightGreen },
        { id: "blue", label: "蓝灯", r: 0, g: 0, b: 255, swatch: theme.colors.lightBlue }
    ]

    function setPixel(index, r, g, b, key) {
        pressed = pressed.concat([key])
        resultText = "正在点亮 " + key + "..."
        restClient.postJson("/light/factory-test/pixel",
                            JSON.stringify({index: index, color: [r, g, b], holdMs: 0}))
    }

    function off() {
        pressed = []
        resultText = "关闭中..."
        restClient.postJson("/light/factory-test/off")
    }

    // Leaving the page (back, or a verdict advancing to the next test) must
    // not leave the strip held at the last bead: holdMs 0 keeps it lit until
    // the next command by design.
    Component.onDestruction: restClient.postJson("/light/factory-test/off")

    Connections {
        target: restClient
        function onRequestSucceeded(path, statusCode, body) {
            if (path.indexOf("/light/factory-test/") === 0)
                resultText = body
        }
        function onRequestFailed(path, errorString) {
            if (path.indexOf("/light/factory-test/") === 0)
                resultText = "失败: " + errorString
        }
    }

    Column {
        width: parent.width
        spacing: theme.spacing.md

        DevButton {
            text: "关闭灯带"
            variant: "filled"
            background: theme.colors.pillNeutral
            foreground: theme.colors.text
            onClicked: root.off()
        }

        Repeater {
            model: root.colors
            delegate: Row {
                id: colorRow
                property var colorDef: modelData
                width: parent.width
                spacing: theme.spacing.md

                Repeater {
                    model: 3
                    delegate: DevButton {
                        width: (colorRow.width - 2 * colorRow.spacing) / 3
                        text: colorRow.colorDef.label + "开" + (index + 1)
                        variant: "filled"
                        background: root.pressed.indexOf(colorRow.colorDef.id + "-" + index) >= 0
                                    ? theme.colors.neutral : colorRow.colorDef.swatch
                        foreground: theme.colors.text
                        onClicked: root.setPixel(index, colorRow.colorDef.r, colorRow.colorDef.g,
                                                 colorRow.colorDef.b, colorRow.colorDef.id + "-" + index)
                    }
                }
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            color: theme.colors.textMuted
            font: theme.type.devBodySmall
            text: root.resultText
        }
    }
}
