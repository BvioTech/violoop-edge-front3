import QtQuick
import QtQuick.Controls
import EdgeFrontQt

// Dev-only gallery for the design system ported from edge-front2. Not a
// product page: it exists so the tokens and shared widgets can be inspected
// on the panel (and screenshotted by the smoke run) without waiting for the
// home/workbench pages to be rebuilt around them.
//
// Reachable from DevMenuPage's "设计系统" button.
Item {
    id: root

    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: gallery.implicitHeight + Theme.spacing.xxl

        Column {
            id: gallery
            x: Theme.spacing.screenHorizontal
            y: Theme.spacing.screenTop
            width: parent.width - Theme.spacing.screenHorizontal * 2
            spacing: 36

            Row {
                spacing: Theme.spacing.md

                PillButton {
                    text: "< 返回"
                    onClicked: nav.pop()
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "设计系统 · edge-front2"
                    color: Theme.colors.text
                    font: Theme.type.displaySmall
                }
            }

            Text {
                width: parent.width
                text: "颜色、字阶、间距、圆角和组件均取自 edge-front2 的 AppColors / AppSpacing / AppTheme；"
                      + "本页只用于核对，不参与业务。"
                color: Theme.colors.textMuted
                font: Theme.type.bodyMedium
                wrapMode: Text.WordWrap
            }

            // Palette ------------------------------------------------------
            Text { text: "颜色"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            Flow {
                width: parent.width
                spacing: 12

                Repeater {
                    model: [
                        { name: "background", c: Theme.colors.background },
                        { name: "card", c: Theme.colors.card },
                        { name: "surfaceTag", c: Theme.colors.surfaceTag },
                        { name: "border", c: Theme.colors.border },
                        { name: "borderStrong", c: Theme.colors.borderStrong },
                        { name: "borderCard", c: Theme.colors.borderCard },
                        { name: "text", c: Theme.colors.text },
                        { name: "textMuted", c: Theme.colors.textMuted },
                        { name: "accent", c: Theme.colors.accent },
                        { name: "accentDim", c: Theme.colors.accentDim },
                        { name: "attention", c: Theme.colors.attention },
                        { name: "ok", c: Theme.colors.ok },
                        { name: "warning", c: Theme.colors.warning },
                        { name: "warningText", c: Theme.colors.warningText },
                        { name: "warningStrong", c: Theme.colors.warningStrong },
                        { name: "neutral", c: Theme.colors.neutral },
                        { name: "pillNeutral", c: Theme.colors.pillNeutral },
                        { name: "pillScrim", c: Theme.colors.pillScrim },
                        { name: "eventGreen", c: Theme.colors.eventGreen },
                        { name: "eventBlue", c: Theme.colors.eventBlue },
                        { name: "eventPurple", c: Theme.colors.eventPurple },
                        { name: "calendarAxis", c: Theme.colors.calendarAxis }
                    ]

                    delegate: Column {
                        spacing: 6

                        Rectangle {
                            width: 148
                            height: 64
                            radius: 8
                            color: modelData.c
                            border.width: 1
                            border.color: Theme.colors.borderStrong
                        }
                        Text {
                            text: modelData.name
                            color: Theme.colors.textMuted
                            font: Theme.type.monoSmall
                        }
                    }
                }
            }

            // Type ramp ----------------------------------------------------
            Text { text: "字阶"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            Column {
                width: parent.width
                spacing: 10

                Repeater {
                    model: [
                        { label: "displayLarge 160/700", sample: "13:40", f: Theme.type.displayLarge },
                        { label: "headlineLarge 40/800", sample: "明天 09:00 站会", f: Theme.type.headlineLarge },
                        { label: "headlineMedium 36/700", sample: "明天 09:00 站会", f: Theme.type.headlineMedium },
                        { label: "headlineSmall 32/700", sample: "建议 · 日程", f: Theme.type.headlineSmall },
                        { label: "titleLarge 28/500", sample: "Violoop ai", f: Theme.type.titleLarge },
                        { label: "labelLarge 24/600", sample: "开始", f: Theme.type.labelLarge },
                        { label: "bodyLarge 24/400", sample: "今天 14:30", f: Theme.type.bodyLarge },
                        { label: "bodyMedium 18/400", sample: "正文 / body", f: Theme.type.bodyMedium },
                        { label: "bodySmall 16/400", sample: "次要信息 / muted", f: Theme.type.bodySmall },
                        { label: "labelMedium 14/500", sample: "标签", f: Theme.type.labelMedium },
                        { label: "mono 16", sample: "events: connected", f: Theme.type.mono },
                        { label: "monoSmall 13", sample: "{\"latencyMs\": 42}", f: Theme.type.monoSmall }
                    ]

                    delegate: Row {
                        width: gallery.width
                        spacing: Theme.spacing.md

                        Text {
                            width: 280
                            text: modelData.label
                            color: Theme.colors.textMuted
                            font: Theme.type.monoSmall
                        }
                        Text {
                            text: modelData.sample
                            color: Theme.colors.text
                            font: modelData.f
                            elide: Text.ElideRight
                            width: gallery.width - 280 - Theme.spacing.md
                        }
                    }
                }
            }

            // Spacing / radii ---------------------------------------------
            Text { text: "间距与圆角"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            Text {
                width: parent.width
                color: Theme.colors.textMuted
                font: Theme.type.bodyMedium
                text: "spacing: xs " + Theme.spacing.xs + " · sm " + Theme.spacing.sm
                      + " · md " + Theme.spacing.md + " · lg " + Theme.spacing.lg
                      + " · xl " + Theme.spacing.xl + " · xxl " + Theme.spacing.xxl
                      + "     radii: button " + Theme.radii.button + " · card " + Theme.radii.card
                      + " · taskCard " + Theme.radii.taskCard + " · carousel " + Theme.radii.carousel
                      + " · devicePill " + Theme.radii.devicePill
            }

            // Buttons ------------------------------------------------------
            Text { text: "按钮"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            Row {
                spacing: Theme.spacing.md

                PillButton { text: "确认"; variant: "filled" }
                PillButton { text: "取消" }
                PillButton { text: "禁用"; enabled: false }
            }

            GlowTab { label: "开始" }

            // Cards --------------------------------------------------------
            Text { text: "任务卡"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            TaskCard {
                width: gallery.width
                title: "明早 9 点站会，帮我准备上周的进展"
                dateText: "明天 09:00"
                actionLabel: "开始"
                tagLabel: "建议"
                actionColor: Theme.colors.accent
                datePillColor: Theme.colors.pillNeutral
            }

            TaskCard {
                width: gallery.width
                title: "每周一生成上周设备健康报告"
                dateText: "周一 08:00"
                actionLabel: "已排期"
                tagLabel: "日程"
                actionColor: Theme.colors.accentDim
                datePillColor: Theme.colors.pillScrim
                large: true
            }

            // Hidden tap target --------------------------------------------
            Text { text: "隐藏入口（1.5 秒内 5 连击）"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            Row {
                spacing: Theme.spacing.md

                HiddenTapTarget {
                    width: 240
                    height: 120
                    onTriggered: hiddenHint.text = "已触发（5 连击）"

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radii.taskCard
                        color: Theme.colors.card
                        border.width: 1
                        border.color: Theme.colors.borderCard

                        Text {
                            anchors.centerIn: parent
                            text: "点我 5 次"
                            color: Theme.colors.text
                            font: Theme.type.titleLarge
                        }
                    }
                }

                Text {
                    id: hiddenHint
                    anchors.verticalCenter: parent.verticalCenter
                    text: "未触发"
                    color: Theme.colors.textMuted
                    font: Theme.type.bodyMedium
                }
            }

            // Status glyphs ------------------------------------------------
            Text { text: "状态图标"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            Row {
                spacing: Theme.spacing.statusIconGap

                Repeater {
                    model: [
                        { kind: "wifi", level: 4, connected: true, mark: "" },
                        { kind: "wifi", level: 2, connected: true, mark: "" },
                        { kind: "wifi", level: 0, connected: false, mark: "" },
                        { kind: "cloud", level: 0, connected: true, mark: "check" },
                        { kind: "cloud", level: 0, connected: false, mark: "off" },
                        { kind: "hdmi", level: 0, connected: true, mark: "" },
                        { kind: "usbc", level: 0, connected: true, mark: "" },
                        { kind: "usb", level: 0, connected: true, mark: "" },
                        { kind: "cable", level: 0, connected: true, mark: "" }
                    ]

                    delegate: StatusGlyph {
                        kind: modelData.kind
                        level: modelData.level
                        connected: modelData.connected
                        mark: modelData.mark
                        tint: modelData.connected ? Theme.colors.accent : Theme.colors.err
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Device pill --------------------------------------------------
            Text { text: "设备胶囊"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            DevicePill { name: "Violoop ai" }

            // Glow backdrop ------------------------------------------------
            Text { text: "弧形光晕"; color: Theme.colors.text; font: Theme.type.headlineMedium }

            Rectangle {
                width: 620
                height: 260
                radius: Theme.radii.taskCard
                clip: true

                ArcGlowBackdrop {
                    anchors.fill: parent
                }
            }
        }
    }
}
