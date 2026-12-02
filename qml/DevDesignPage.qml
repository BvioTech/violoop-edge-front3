import QtQuick
import QtQuick.Controls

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
        contentHeight: gallery.implicitHeight + theme.spacing.xxl

        Column {
            id: gallery
            x: theme.spacing.screenHorizontal
            y: theme.spacing.screenTop
            width: parent.width - theme.spacing.screenHorizontal * 2
            spacing: 36

            Row {
                spacing: theme.spacing.md

                PillButton {
                    text: "< 返回"
                    onClicked: nav.pop()
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "设计系统 · edge-front2"
                    color: theme.colors.text
                    font: theme.type.displaySmall
                }
            }

            Text {
                width: parent.width
                text: "颜色、字阶、间距、圆角和组件均取自 edge-front2 的 AppColors / AppSpacing / AppTheme；"
                      + "本页只用于核对，不参与业务。"
                color: theme.colors.textMuted
                font: theme.type.bodyMedium
                wrapMode: Text.WordWrap
            }

            // Palette ------------------------------------------------------
            Text { text: "颜色"; color: theme.colors.text; font: theme.type.headlineMedium }

            Flow {
                width: parent.width
                spacing: 12

                Repeater {
                    model: [
                        { name: "background", c: theme.colors.background },
                        { name: "card", c: theme.colors.card },
                        { name: "surfaceTag", c: theme.colors.surfaceTag },
                        { name: "border", c: theme.colors.border },
                        { name: "borderStrong", c: theme.colors.borderStrong },
                        { name: "borderCard", c: theme.colors.borderCard },
                        { name: "text", c: theme.colors.text },
                        { name: "textMuted", c: theme.colors.textMuted },
                        { name: "accent", c: theme.colors.accent },
                        { name: "accentDim", c: theme.colors.accentDim },
                        { name: "attention", c: theme.colors.attention },
                        { name: "ok", c: theme.colors.ok },
                        { name: "warning", c: theme.colors.warning },
                        { name: "warningText", c: theme.colors.warningText },
                        { name: "warningStrong", c: theme.colors.warningStrong },
                        { name: "neutral", c: theme.colors.neutral },
                        { name: "pillNeutral", c: theme.colors.pillNeutral },
                        { name: "pillScrim", c: theme.colors.pillScrim },
                        { name: "eventGreen", c: theme.colors.eventGreen },
                        { name: "eventBlue", c: theme.colors.eventBlue },
                        { name: "eventPurple", c: theme.colors.eventPurple },
                        { name: "calendarAxis", c: theme.colors.calendarAxis }
                    ]

                    delegate: Column {
                        spacing: 6

                        Rectangle {
                            width: 148
                            height: 64
                            radius: 8
                            color: modelData.c
                            border.width: 1
                            border.color: theme.colors.borderStrong
                        }
                        Text {
                            text: modelData.name
                            color: theme.colors.textMuted
                            font: theme.type.monoSmall
                        }
                    }
                }
            }

            // Type ramp ----------------------------------------------------
            Text { text: "字阶"; color: theme.colors.text; font: theme.type.headlineMedium }

            Column {
                width: parent.width
                spacing: 10

                Repeater {
                    model: [
                        { label: "displayLarge 160/700", sample: "13:40", f: theme.type.displayLarge },
                        { label: "headlineLarge 40/800", sample: "明天 09:00 站会", f: theme.type.headlineLarge },
                        { label: "headlineMedium 36/700", sample: "明天 09:00 站会", f: theme.type.headlineMedium },
                        { label: "headlineSmall 32/700", sample: "建议 · 日程", f: theme.type.headlineSmall },
                        { label: "titleLarge 28/500", sample: "Violoop ai", f: theme.type.titleLarge },
                        { label: "labelLarge 24/600", sample: "开始", f: theme.type.labelLarge },
                        { label: "bodyLarge 24/400", sample: "今天 14:30", f: theme.type.bodyLarge },
                        { label: "bodyMedium 18/400", sample: "正文 / body", f: theme.type.bodyMedium },
                        { label: "bodySmall 16/400", sample: "次要信息 / muted", f: theme.type.bodySmall },
                        { label: "labelMedium 14/500", sample: "标签", f: theme.type.labelMedium },
                        { label: "mono 16", sample: "events: connected", f: theme.type.mono },
                        { label: "monoSmall 13", sample: "{\"latencyMs\": 42}", f: theme.type.monoSmall }
                    ]

                    delegate: Row {
                        width: gallery.width
                        spacing: theme.spacing.md

                        Text {
                            width: 280
                            text: modelData.label
                            color: theme.colors.textMuted
                            font: theme.type.monoSmall
                        }
                        Text {
                            text: modelData.sample
                            color: theme.colors.text
                            font: modelData.f
                            elide: Text.ElideRight
                            width: gallery.width - 280 - theme.spacing.md
                        }
                    }
                }
            }

            // Spacing / radii ---------------------------------------------
            Text { text: "间距与圆角"; color: theme.colors.text; font: theme.type.headlineMedium }

            Text {
                width: parent.width
                color: theme.colors.textMuted
                font: theme.type.bodyMedium
                text: "spacing: xs " + theme.spacing.xs + " · sm " + theme.spacing.sm
                      + " · md " + theme.spacing.md + " · lg " + theme.spacing.lg
                      + " · xl " + theme.spacing.xl + " · xxl " + theme.spacing.xxl
                      + "     radii: button " + theme.radii.button + " · card " + theme.radii.card
                      + " · taskCard " + theme.radii.taskCard + " · carousel " + theme.radii.carousel
                      + " · devicePill " + theme.radii.devicePill
            }

            // Buttons ------------------------------------------------------
            Text { text: "按钮"; color: theme.colors.text; font: theme.type.headlineMedium }

            Row {
                spacing: theme.spacing.md

                PillButton { text: "确认"; variant: "filled" }
                PillButton { text: "取消" }
                PillButton { text: "禁用"; enabled: false }
            }

            GlowTab { label: "开始" }

            // Cards --------------------------------------------------------
            Text { text: "任务卡"; color: theme.colors.text; font: theme.type.headlineMedium }

            TaskCard {
                width: gallery.width
                title: "明早 9 点站会，帮我准备上周的进展"
                dateText: "明天 09:00"
                actionLabel: "开始"
                tagLabel: "建议"
                actionColor: theme.colors.accent
                datePillColor: theme.colors.pillNeutral
            }

            TaskCard {
                width: gallery.width
                title: "每周一生成上周设备健康报告"
                dateText: "周一 08:00"
                actionLabel: "已排期"
                tagLabel: "日程"
                actionColor: theme.colors.accentDim
                datePillColor: theme.colors.pillScrim
                large: true
            }

            // Hidden tap target --------------------------------------------
            Text { text: "隐藏入口（1.5 秒内 5 连击）"; color: theme.colors.text; font: theme.type.headlineMedium }

            Row {
                spacing: theme.spacing.md

                HiddenTapTarget {
                    width: 240
                    height: 120
                    onTriggered: hiddenHint.text = "已触发（5 连击）"

                    Rectangle {
                        anchors.fill: parent
                        radius: theme.radii.taskCard
                        color: theme.colors.card
                        border.width: 1
                        border.color: theme.colors.borderCard

                        Text {
                            anchors.centerIn: parent
                            text: "点我 5 次"
                            color: theme.colors.text
                            font: theme.type.titleLarge
                        }
                    }
                }

                Text {
                    id: hiddenHint
                    anchors.verticalCenter: parent.verticalCenter
                    text: "未触发"
                    color: theme.colors.textMuted
                    font: theme.type.bodyMedium
                }
            }

            // Status glyphs ------------------------------------------------
            Text { text: "状态图标"; color: theme.colors.text; font: theme.type.headlineMedium }

            Row {
                spacing: theme.spacing.statusIconGap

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
                        tint: modelData.connected ? theme.colors.accent : theme.colors.err
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Device pill --------------------------------------------------
            Text { text: "设备胶囊"; color: theme.colors.text; font: theme.type.headlineMedium }

            DevicePill { name: "Violoop ai" }

            // Glow backdrop ------------------------------------------------
            Text { text: "弧形光晕"; color: theme.colors.text; font: theme.type.headlineMedium }

            Rectangle {
                width: 620
                height: 260
                radius: theme.radii.taskCard
                clip: true

                ArcGlowBackdrop {
                    anchors.fill: parent
                }
            }
        }
    }
}
