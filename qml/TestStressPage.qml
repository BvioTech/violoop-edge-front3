import QtQuick
import QtQuick.Controls

// Full soak-mode stress & combined burn-in (老化) factory-test page, ported from
// edge-front2's lib/pages/test/stress_page.dart. Backed by C++ `stressStore`
// (`/system/factory-test/aging/*` and `/system/factory-test/stress/*`, 2s poll).
DevPage {
    id: root

    title: i18n.stressTitle
    onBack: nav.pop()

    Component.onCompleted: stressStore.loadInitial()
    Component.onDestruction: stressStore.deactivate()

    function formatEndedAt(ms) {
        if (!ms)
            return ""
        const d = new Date(ms)
        function pad2(v) { return v < 10 ? "0" + v : "" + v }
        return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate())
            + " " + pad2(d.getHours()) + ":" + pad2(d.getMinutes()) + ":" + pad2(d.getSeconds())
    }

    function endReasonLabel(reason, raw) {
        if (reason === "stopped")
            return i18n.stressEndStopped
        if (reason === "interrupted")
            return i18n.stressEndInterrupted
        return (i18n.zh ? "未知：" : "Unknown: ") + (raw || "—")
    }

    function subsystemLabel(sub) {
        if (sub.missing)
            return i18n.stressSubNotInRun
        if (!sub.terminal && !sub.alive)
            return i18n.stressSubStopped
        if (sub.restarts > 0)
            return i18n.zh ? ("重启 " + sub.restarts + " 次") : ("Restarts: " + sub.restarts)
        if ((sub.errors || 0) > 0)
            return i18n.zh ? ("错误 " + sub.errors + " 次") : ("Errors: " + sub.errors)
        if (sub.terminal && !sub.finishedClean)
            return i18n.stressSubStopped
        return i18n.stressSubHealthy
    }

    function subsystemColor(sub) {
        if (sub.missing)
            return theme.colors.textMuted
        if (!sub.terminal && !sub.alive)
            return theme.colors.err
        if (sub.restarts > 0 || (sub.errors || 0) > 0 || (sub.error && sub.error.length > 0)
            || (sub.terminal && !sub.finishedClean))
            return theme.colors.err
        return theme.colors.ok
    }

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: col.implicitHeight + theme.spacing.xl
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            width: parent.width
            spacing: theme.spacing.lg

            Text {
                width: parent.width
                text: i18n.stressIntro
                color: theme.colors.textMuted
                font: theme.type.devBodySmall
                wrapMode: Text.WordWrap
            }

            // Live / Last-Run status panel (always reachable, including runs
            // adopted on mount from another visit).
            Rectangle {
                visible: stressStore.running || stressStore.hasStatus || stressStore.errorText.length > 0
                width: parent.width
                implicitHeight: statusCol.implicitHeight + theme.spacing.lg * 2
                radius: theme.radii.card
                color: theme.colors.card
                border.width: 2
                border.color: theme.colors.accent

                Column {
                    id: statusCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: theme.spacing.lg
                    spacing: theme.spacing.md

                    Row {
                        width: parent.width
                        spacing: theme.spacing.md

                        Text {
                            width: parent.width - statusDot.width - theme.spacing.md
                            text: stressStore.running ? i18n.stressRunning : i18n.stressLastRun
                            color: theme.colors.accent
                            font: theme.type.devCaption
                        }

                        StatusDot {
                            id: statusDot
                            anchors.verticalCenter: parent.verticalCenter
                            state: stressStore.statusOk ? "ok" : "error"
                        }
                    }

                    // Key-value breakdown for live or finished run.
                    Column {
                        width: parent.width
                        spacing: theme.spacing.sm
                        visible: stressStore.running || stressStore.hasRecord

                        Row {
                            visible: !stressStore.running && stressStore.hasRecord
                            width: parent.width
                            spacing: theme.spacing.md
                            Text {
                                width: 240
                                text: i18n.stressFieldEndReason
                                color: theme.colors.textMuted
                                font: theme.type.devBodySmall
                            }
                            Text {
                                width: parent.width - 240 - theme.spacing.md
                                text: root.endReasonLabel(stressStore.endReason, stressStore.rawEndReason)
                                color: stressStore.endReason === "stopped" ? theme.colors.ok : theme.colors.err
                                font: theme.type.devBodySmall
                                wrapMode: Text.WordWrap
                            }
                        }

                        Row {
                            visible: stressStore.elapsedText.length > 0
                            width: parent.width
                            spacing: theme.spacing.md
                            Text {
                                width: 240
                                text: i18n.stressFieldElapsed
                                color: theme.colors.textMuted
                                font: theme.type.devBodySmall
                            }
                            Text {
                                text: stressStore.elapsedText
                                color: theme.colors.text
                                font: theme.type.devBodySmall
                            }
                        }

                        Row {
                            visible: !stressStore.running && stressStore.endedAtMs > 0
                            width: parent.width
                            spacing: theme.spacing.md
                            Text {
                                width: 240
                                text: i18n.stressFieldEndedAt
                                color: theme.colors.textMuted
                                font: theme.type.devBodySmall
                            }
                            Text {
                                text: (stressStore.endedAtApprox ? "≈ " : "") + root.formatEndedAt(stressStore.endedAtMs)
                                color: theme.colors.text
                                font: theme.type.devBodySmall
                            }
                        }

                        Row {
                            visible: stressStore.socTempText.length > 0
                            width: parent.width
                            spacing: theme.spacing.md
                            Text {
                                width: 240
                                text: i18n.stressFieldTemp
                                color: theme.colors.textMuted
                                font: theme.type.devBodySmall
                            }
                            Text {
                                text: stressStore.socTempText
                                color: theme.colors.text
                                font: theme.type.devBodySmall
                            }
                        }

                        Row {
                            visible: stressStore.socTempMaxText.length > 0
                            width: parent.width
                            spacing: theme.spacing.md
                            Text {
                                width: 240
                                text: i18n.stressFieldTempMax
                                color: theme.colors.textMuted
                                font: theme.type.devBodySmall
                            }
                            Text {
                                text: stressStore.socTempMaxText
                                color: theme.colors.text
                                font: theme.type.devBodySmall
                            }
                        }

                        Repeater {
                            model: stressStore.subsystems
                            delegate: Row {
                                required property var modelData
                                width: statusCol.width
                                spacing: theme.spacing.md
                                Text {
                                    width: 240
                                    text: modelData.name
                                    color: theme.colors.textMuted
                                    font: theme.type.devBodySmall
                                }
                                Column {
                                    width: parent.width - 240 - theme.spacing.md
                                    spacing: 4
                                    Text {
                                        width: parent.width
                                        text: root.subsystemLabel(modelData)
                                        color: root.subsystemColor(modelData)
                                        font: theme.type.devBodySmall
                                    }
                                    Text {
                                        visible: modelData.error !== undefined && modelData.error.length > 0
                                        width: parent.width
                                        text: modelData.error || ""
                                        color: theme.colors.err
                                        font: theme.type.devBodySmall
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        visible: !stressStore.running && !stressStore.hasRecord && stressStore.hasStatus
                        width: parent.width
                        text: i18n.stressNoHistory
                        color: theme.colors.textMuted
                        font: theme.type.devBodySmall
                    }

                    DevButton {
                        visible: stressStore.running
                        text: stressStore.stopping ? i18n.stressStopping : i18n.stressStop
                        variant: "filled"
                        background: theme.colors.err
                        foreground: theme.colors.text
                        enabled: !stressStore.stopping && !stressStore.probing
                        onClicked: stressStore.stop()
                    }

                    Text {
                        visible: stressStore.errorText.length > 0
                        width: parent.width
                        text: stressStore.errorText
                        color: theme.colors.err
                        font: theme.type.devBodySmall
                        wrapMode: Text.WordWrap
                    }
                }
            }

            // 1. Combined Burn-in (老化测试)
            ActionCard {
                width: parent.width
                title: i18n.stressCardAging
                status: stressStore.cardVerdicts["aging"] || ""
                Text {
                    width: parent.width
                    text: i18n.stressCardAgingDesc
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                }
                DevButton {
                    text: stressStore.runningKey === "aging"
                        ? (stressStore.stopping ? i18n.stressStopping : i18n.stressStop)
                        : (stressStore.starting ? i18n.stressStarting : i18n.stressStart)
                    variant: "filled"
                    background: stressStore.runningKey === "aging" ? theme.colors.err : theme.colors.accent
                    foreground: stressStore.runningKey === "aging" ? theme.colors.text : theme.colors.background
                    enabled: stressStore.runningKey === "aging"
                        ? !stressStore.stopping && !stressStore.probing
                        : (!stressStore.running && !stressStore.starting && !stressStore.probing)
                    onClicked: stressStore.runningKey === "aging" ? stressStore.stop() : stressStore.startAging()
                }
            }

            // 2. CPU Stress
            ActionCard {
                width: parent.width
                title: i18n.stressCardCpu
                status: stressStore.cardVerdicts["stress-cpu"] || ""
                Text {
                    width: parent.width
                    text: i18n.stressCardCpuDesc
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                }
                DevButton {
                    text: stressStore.runningKey === "stress-cpu"
                        ? (stressStore.stopping ? i18n.stressStopping : i18n.stressStop)
                        : (stressStore.starting ? i18n.stressStarting : i18n.stressStart)
                    variant: "filled"
                    background: stressStore.runningKey === "stress-cpu" ? theme.colors.err : theme.colors.accent
                    foreground: stressStore.runningKey === "stress-cpu" ? theme.colors.text : theme.colors.background
                    enabled: stressStore.runningKey === "stress-cpu"
                        ? !stressStore.stopping && !stressStore.probing
                        : (!stressStore.running && !stressStore.starting && !stressStore.probing)
                    onClicked: stressStore.runningKey === "stress-cpu"
                        ? stressStore.stop()
                        : stressStore.startStress("stress-cpu", JSON.stringify({
                              subsystems: ["cpu"],
                              cpu: { vmWorkers: 0, matrixWorkers: 0 }
                          }))
                }
            }

            // 3. Memory Stress
            ActionCard {
                width: parent.width
                title: i18n.stressCardMem
                status: stressStore.cardVerdicts["stress-mem"] || ""
                Text {
                    width: parent.width
                    text: i18n.stressCardMemDesc
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                }
                DevButton {
                    text: stressStore.runningKey === "stress-mem"
                        ? (stressStore.stopping ? i18n.stressStopping : i18n.stressStop)
                        : (stressStore.starting ? i18n.stressStarting : i18n.stressStart)
                    variant: "filled"
                    background: stressStore.runningKey === "stress-mem" ? theme.colors.err : theme.colors.accent
                    foreground: stressStore.runningKey === "stress-mem" ? theme.colors.text : theme.colors.background
                    enabled: stressStore.runningKey === "stress-mem"
                        ? !stressStore.stopping && !stressStore.probing
                        : (!stressStore.running && !stressStore.starting && !stressStore.probing)
                    onClicked: stressStore.runningKey === "stress-mem"
                        ? stressStore.stop()
                        : stressStore.startStress("stress-mem", JSON.stringify({
                              subsystems: ["cpu"],
                              cpu: { workers: 0, vmWorkers: 1, matrixWorkers: 0 }
                          }))
                }
            }

            // 4. CPU + Memory Combined
            ActionCard {
                width: parent.width
                title: i18n.stressCardCpuMem
                status: stressStore.cardVerdicts["stress-cpu-mem"] || ""
                Text {
                    width: parent.width
                    text: i18n.stressCardCpuMemDesc
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                }
                DevButton {
                    text: stressStore.runningKey === "stress-cpu-mem"
                        ? (stressStore.stopping ? i18n.stressStopping : i18n.stressStop)
                        : (stressStore.starting ? i18n.stressStarting : i18n.stressStart)
                    variant: "filled"
                    background: stressStore.runningKey === "stress-cpu-mem" ? theme.colors.err : theme.colors.accent
                    foreground: stressStore.runningKey === "stress-cpu-mem" ? theme.colors.text : theme.colors.background
                    enabled: stressStore.runningKey === "stress-cpu-mem"
                        ? !stressStore.stopping && !stressStore.probing
                        : (!stressStore.running && !stressStore.starting && !stressStore.probing)
                    onClicked: stressStore.runningKey === "stress-cpu-mem"
                        ? stressStore.stop()
                        : stressStore.startStress("stress-cpu-mem", JSON.stringify({
                              subsystems: ["cpu"],
                              cpu: { vmWorkers: 1, matrixWorkers: 1 }
                          }))
                }
            }

            // 5. Storage I/O Stress
            ActionCard {
                width: parent.width
                title: i18n.stressCardIo
                status: stressStore.cardVerdicts["stress-io"] || ""
                Text {
                    width: parent.width
                    text: i18n.stressCardIoDesc
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                }
                Row {
                    width: parent.width
                    spacing: theme.spacing.md
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "blockSize:"
                        color: theme.colors.textMuted
                        font: theme.type.devBodySmall
                    }
                    TextField {
                        id: ioBlockSizeField
                        width: 180
                        text: "4k"
                        font: theme.type.devBodySmall
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "rwmixread %:"
                        color: theme.colors.textMuted
                        font: theme.type.devBodySmall
                    }
                    TextField {
                        id: ioRwMixField
                        width: 140
                        text: "70"
                        inputMethodHints: Qt.ImhDigitsOnly
                        font: theme.type.devBodySmall
                    }
                }
                DevButton {
                    text: stressStore.runningKey === "stress-io"
                        ? (stressStore.stopping ? i18n.stressStopping : i18n.stressStop)
                        : (stressStore.starting ? i18n.stressStarting : i18n.stressStart)
                    variant: "filled"
                    background: stressStore.runningKey === "stress-io" ? theme.colors.err : theme.colors.accent
                    foreground: stressStore.runningKey === "stress-io" ? theme.colors.text : theme.colors.background
                    enabled: stressStore.runningKey === "stress-io"
                        ? !stressStore.stopping && !stressStore.probing
                        : (!stressStore.running && !stressStore.starting && !stressStore.probing)
                    onClicked: {
                        if (stressStore.runningKey === "stress-io") {
                            stressStore.stop()
                        } else {
                            const parsedMix = parseInt(ioRwMixField.text.trim(), 10)
                            const rwMix = isNaN(parsedMix) ? 70 : Math.max(0, Math.min(100, parsedMix))
                            stressStore.startStress("stress-io", JSON.stringify({
                                subsystems: ["io"],
                                io: {
                                    sizeMB: 256,
                                    blockSize: ioBlockSizeField.text.trim() || "4k",
                                    rwmixread: rwMix
                                }
                            }))
                        }
                    }
                }
            }

            // 6. NPU Stress
            ActionCard {
                width: parent.width
                title: i18n.stressCardNpu
                status: stressStore.cardVerdicts["stress-npu"] || ""
                Text {
                    width: parent.width
                    text: i18n.stressCardNpuDesc
                    color: theme.colors.textMuted
                    font: theme.type.devBodySmall
                    wrapMode: Text.WordWrap
                }
                Row {
                    width: parent.width
                    spacing: theme.spacing.md
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "concurrency (1-16):"
                        color: theme.colors.textMuted
                        font: theme.type.devBodySmall
                    }
                    TextField {
                        id: npuConcField
                        width: 140
                        text: "1"
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: IntValidator { bottom: 1; top: 16 }
                        font: theme.type.devBodySmall
                    }
                }
                DevButton {
                    text: stressStore.runningKey === "stress-npu"
                        ? (stressStore.stopping ? i18n.stressStopping : i18n.stressStop)
                        : (stressStore.starting ? i18n.stressStarting : i18n.stressStart)
                    variant: "filled"
                    background: stressStore.runningKey === "stress-npu" ? theme.colors.err : theme.colors.accent
                    foreground: stressStore.runningKey === "stress-npu" ? theme.colors.text : theme.colors.background
                    enabled: stressStore.runningKey === "stress-npu"
                        ? !stressStore.stopping && !stressStore.probing
                        : (!stressStore.running && !stressStore.starting && !stressStore.probing)
                    onClicked: {
                        if (stressStore.runningKey === "stress-npu") {
                            stressStore.stop()
                        } else {
                            const parsedConc = parseInt(npuConcField.text.trim(), 10)
                            const conc = isNaN(parsedConc) ? 1 : Math.max(1, Math.min(16, parsedConc))
                            npuConcField.text = String(conc)
                            stressStore.startStress("stress-npu", JSON.stringify({
                                subsystems: ["npu"],
                                npu: { concurrency: conc }
                            }))
                        }
                    }
                }
            }
        }
    }
}
