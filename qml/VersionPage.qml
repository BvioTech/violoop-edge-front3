import QtQuick

// edge-front2's version_page.dart, backed by src/UpgradeStore (business
// rules unchanged). The view layer now uses the design system's DevPage,
// ActionCard and DevButton; content order still puts the progress card
// first, the only card anyone looks at during an OTA.
DevPage {
    id: root

    title: "版本与更新"
    onBack: nav.pop()

    Component.onCompleted: upgradeStore.start()
    Component.onDestruction: upgradeStore.stop()

    actions: [
        DevButton {
            text: "刷新"
            variant: "outlined"
            onClicked: upgradeStore.refreshAll()
        },
        DevButton {
            text: upgradeStore.triggering ? "触发中..." : "立即升级"
            enabled: !upgradeStore.triggering && !upgradeStore.upgrading
            onClicked: upgradeStore.trigger()
        }
    ]

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true

        Column {
            id: col
            width: parent.width
            spacing: theme.spacing.lg

            Text {
                visible: upgradeStore.triggerError.length > 0
                color: theme.colors.err
                font: theme.type.devBodySmall
                width: parent.width
                wrapMode: Text.WordWrap
                text: "触发失败: " + upgradeStore.triggerError
            }

            ActionCard {
                width: parent.width
                title: "升级进度"
                Text {
                    color: upgradeStore.unreachable ? theme.colors.warning : theme.colors.text
                    font: theme.type.devBody
                    text: upgradeStore.unreachable ? "升级中，设备暂时不可达（正在重连）..." : (upgradeStore.upgrading ? "升级进行中" : "空闲")
                }
                Text {
                    visible: upgradeStore.stalled
                    color: theme.colors.err
                    font: theme.type.devBodySmall
                    text: "进度已停滞 " + upgradeStore.progressAgeSeconds + " 秒"
                }
                Text {
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: {
                        const p = upgradeStore.progress
                        if (!p || Object.keys(p).length === 0) return "(无进度记录)"
                        let s = "阶段: " + (p.phase ?? "-") + "  进度: " + (p.percent ?? "-") + "%"
                        if (p.attempt && p.attempt > 1) s += "  (第 " + p.attempt + " 次尝试)"
                        if (p.currentPackage) s += "\n当前包: " + p.currentPackage
                        if (p.detail) s += "\n" + p.detail
                        if (p.error) s += "\n错误: " + p.error
                        return s
                    }
                }
                Repeater {
                    model: {
                        const p = upgradeStore.progress
                        return (p && p.plan) ? p.plan : []
                    }
                    delegate: Text {
                        color: theme.colors.textMuted
                        font: theme.type.devBodySmall
                        text: modelData.name + ": " + modelData.from + " → " + modelData.to
                    }
                }
            }

            ActionCard {
                width: parent.width
                title: "服务版本"
                Text {
                    color: theme.colors.text
                    font: theme.type.devBody
                    text: {
                        const v = upgradeStore.versions
                        const s = (v && v.service) ? v.service : {}
                        return "名称: " + (s.name ?? "-") + "  版本: " + (s.version ?? "-") + "  核心版本: " + (s.coreVersion ?? "-")
                    }
                }
            }

            ActionCard {
                width: parent.width
                title: "系统信息"
                Text {
                    color: theme.colors.text
                    font: theme.type.devBody
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: {
                        const v = upgradeStore.versions
                        const os = (v && v.os) ? v.os : {}
                        const mcu = (v && v.mcu) ? v.mcu : {}
                        return "OS: " + (os.prettyName ?? "-") + "\n构建: " + (os.buildInfo ?? "-") + "\nMCU 固件: " + (mcu.version ?? "-")
                    }
                }
            }

            ActionCard {
                width: parent.width
                title: "安装包"
                Column {
                    width: parent.width
                    spacing: theme.spacing.xs
                    Repeater {
                        model: {
                            const v = upgradeStore.versions
                            const pkgs = (v && v.packages) ? v.packages : {}
                            return Object.keys(pkgs).map((name) => ({name: name, info: pkgs[name]}))
                        }
                        delegate: Text {
                            color: modelData.info.installed ? theme.colors.textMuted : theme.colors.neutral
                            font: theme.type.devBodySmall
                            text: modelData.name + ": " + (modelData.info.installed ? modelData.info.version : "未安装")
                        }
                    }
                }
            }

            ActionCard {
                width: parent.width
                title: "升级单元状态"
                Text {
                    color: theme.colors.text
                    font: theme.type.devBody
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: {
                        const s = upgradeStore.status
                        if (!s || Object.keys(s).length === 0) return "(无数据)"
                        return "unit: " + (s.unit ?? "-") + "  activeState: " + (s.activeState ?? "-")
                            + "  subState: " + (s.subState ?? "-") + "\nresult: " + (s.result ?? "-")
                            + "  exitCode: " + (s.exitCode ?? "-") + "  stalled: " + (s.stalled ?? false)
                    }
                }
                Text {
                    visible: upgradeStore.statusError.length > 0
                    color: theme.colors.err
                    font: theme.type.devBodySmall
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "状态读取失败: " + upgradeStore.statusError
                }
            }
        }
    }
}
