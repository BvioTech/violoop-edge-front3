import QtQuick

// Agent Execution Workbench (`TaskStagePage.qml`), combining edge-front2's
// signature vertical segmented energy meter & luminous operation rows with
// edge-front3's unified AMOLED dark-glass aesthetic, shared 76 px ambient
// AppHeader, and (56, 80) touch-friendly back button.
Rectangle {
    id: root
    color: theme.colors.stageSurface

    property int topInset: 0
    property string selectedFilter: "all"
    property string expandedSessionId: ""
    property string pendingScrollSessionId: ""

    readonly property var allTasks: taskSessionStore.sessions || []

    // Smooth upward glow wave (0..1) driving indeterminate running meters
    property real meterWave: 0.0
    NumberAnimation on meterWave {
        from: 0.0
        to: 1.0
        duration: 1800
        loops: Animation.Infinite
        running: root.visible && root.hasLiveAnimation
    }

    // Subtle breathing opacity for active / waiting indicators
    property real pulseLevel: 0.65
    SequentialAnimation on pulseLevel {
        loops: Animation.Infinite
        running: root.visible && root.hasLiveAnimation
        NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine }
    }

    readonly property bool hasLiveAnimation: {
        for (let i = 0; i < allTasks.length; ++i) {
            const st = allTasks[i].status || ""
            if (st === "running" || st === "waiting_reply" || st === "approval" || allTasks[i].isBusy || allTasks[i].isWaiting)
                return true
        }
        return false
    }

    function categoryOf(task) {
        const st = task.status || (task.isBusy ? "running" : "done")
        if (st === "done")
            return "finished"
        if (st === "error" || st === "approval" || st === "waiting_reply")
            return "attention"
        return "active"
    }

    function countFor(filterId) {
        if (filterId === "all")
            return allTasks.length
        let n = 0
        for (let i = 0; i < allTasks.length; ++i) {
            if (categoryOf(allTasks[i]) === filterId)
                ++n
        }
        return n
    }

    // Filtered list with selected or first unfinished task promoted to featured index 0.
    readonly property var visibleTasks: {
        const list = []
        for (let i = 0; i < allTasks.length; ++i) {
            const t = allTasks[i]
            if (selectedFilter === "all" || categoryOf(t) === selectedFilter)
                list.push(t)
        }
        let promoteIdx = -1
        if (root.expandedSessionId.length > 0) {
            for (let i = 0; i < list.length; ++i) {
                if (list[i].sessionId === root.expandedSessionId) {
                    promoteIdx = i
                    break
                }
            }
        }
        if (promoteIdx < 0) {
            for (let i = 0; i < list.length; ++i) {
                if (categoryOf(list[i]) !== "finished") {
                    promoteIdx = i
                    break
                }
            }
        }
        if (promoteIdx > 0) {
            const promoted = list.splice(promoteIdx, 1)[0]
            list.unshift(promoted)
        }
        return list
    }

    function statusColor(status) {
        if (status === "running")
            return "#5DE2EC"
        if (status === "done")
            return theme.colors.stageReady
        if (status === "waiting_reply" || status === "approval")
            return theme.colors.stageAttention
        if (status === "error")
            return theme.colors.stageError
        return theme.colors.stageMuted
    }

    function statusChipBg(status) {
        if (status === "running")
            return "#102B31"
        if (status === "done")
            return "#112921"
        if (status === "waiting_reply" || status === "approval")
            return "#2D2213"
        if (status === "error")
            return "#2F1B17"
        return "#1A2022"
    }

    function statusLabel(status) {
        if (status === "running")
            return i18n.stageStatusRunning
        if (status === "waiting_reply")
            return i18n.stageStatusWaitingReply
        if (status === "done")
            return i18n.stageStatusDone
        if (status === "approval")
            return i18n.stageStatusApproval
        if (status === "error")
            return i18n.stageStatusError
        return status || ""
    }

    function calloutEyebrow(status) {
        if (status === "waiting_reply")
            return i18n.stageActivePromptLabel
        if (status === "approval")
            return i18n.stageApprovalPromptLabel
        if (status === "error")
            return i18n.stageFailedActivity
        if (status === "done")
            return i18n.stageResultsHeading
        return i18n.stageCurrentActivity
    }

    function stepStatusLabel(step) {
        if (step.isFailed)
            return i18n.stageStepFailed
        if (step.isSkipped)
            return i18n.stageStepSkipped
        if (step.isDone)
            return i18n.stageStepDone
        if (step.isCurrent)
            return i18n.stageStepRunning
        return i18n.stageStepQueued
    }

    function taskSummary(task) {
        const st = task.status || ""
        if (st === "waiting_reply" || st === "approval") {
            if (task.pendingPrompt && task.pendingPrompt.length > 0)
                return task.pendingPrompt
            return st === "waiting_reply"
                ? i18n.agentTaskWaitingReplyFallback
                : i18n.agentTaskWaitingApprovalFallback
        }
        if (task.currentStepTitle && task.currentStepTitle.length > 0) {
            if (task.totalSteps > 0) {
                const idx = task.currentStepNumber > 0
                    ? task.currentStepNumber
                    : Math.min(task.totalSteps, (task.completedSteps || 0) + 1)
                return i18n.agentTaskStepLine(idx, task.totalSteps, task.currentStepTitle)
            }
            return task.currentStepTitle
        }
        if (task.currentStepDetail && task.currentStepDetail.length > 0)
            return task.currentStepDetail
        return task.isBusy ? i18n.stageWorkingDetail : i18n.agentTaskDoneSummary
    }

    function meterReadout(task) {
        const st = task.status || ""
        if (st === "waiting_reply" || st === "approval")
            return i18n.zh ? "等待" : "WAIT"
        if (st === "error")
            return i18n.zh ? "异常" : "ERR"
        if (task.totalSteps > 0) {
            const pct = Math.round(Math.max(0, Math.min(1, task.progress || 0)) * 100)
            return pct + "%"
        }
        if (st === "done")
            return "100%"
        return "LIVE"
    }

    function segmentOpacity(segIndex, totalSegs, task) {
        const st = task.status || ""
        const fromBottom = (totalSegs - 1) - segIndex // 0 = bottom bar, totalSegs-1 = top bar
        if (st === "done")
            return 1.0
        if (task.totalSteps > 0) {
            const filled = Math.round(Math.max(0, Math.min(1, task.progress || 0)) * totalSegs)
            if (fromBottom < filled)
                return 1.0
            if (st === "running" && fromBottom === filled)
                return 0.35 + 0.55 * root.pulseLevel
            return 0.20
        }
        if (st === "waiting_reply" || st === "approval") {
            return fromBottom < 4 ? (0.45 + 0.55 * root.pulseLevel) : 0.20
        }
        if (st === "running") {
            // Upward-sweeping luminous energy pulse matching front2's indeterminate meter
            const pos = root.meterWave * (totalSegs + 2) - 1
            const dist = Math.abs(fromBottom - pos)
            if (dist < 1.8)
                return Math.max(0.24, 1.0 - dist * 0.42)
            return 0.20
        }
        if (st === "error")
            return fromBottom < 3 ? 0.92 : 0.20
        return 0.22
    }

    Component.onCompleted: {
        const sel = taskSessionStore.selectedSessionId || ""
        if (sel.length > 0)
            root.expandedSessionId = sel
        taskSessionStore.requestSnapshot()
    }

    Connections {
        target: taskSessionStore
        function onSelectedSessionIdChanged() {
            const sel = taskSessionStore.selectedSessionId || ""
            if (sel.length > 0) {
                root.selectedFilter = "all"
                root.expandedSessionId = sel
                taskFlick.contentY = 0
            }
        }
        function onSessionsChanged() {
            if (root.allTasks.length <= 1 && root.selectedFilter !== "all")
                root.selectedFilter = "all"
            if (root.expandedSessionId.length === 0)
                return
            for (let i = 0; i < root.allTasks.length; ++i) {
                if (root.allTasks[i].sessionId === root.expandedSessionId)
                    return
            }
            root.expandedSessionId = ""
        }
    }

    // Subtle top-left cyan ambient wash identical to HomePage & CommitmentPage
    Rectangle {
        x: -120
        y: -140
        width: 760
        height: 580
        radius: 380
        opacity: 0.9
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1B81D8D7" }
            GradientStop { position: 0.65; color: "#0681D8D7" }
            GradientStop { position: 1.0; color: "#00000000" }
        }
    }

    Item {
        anchors.fill: parent
        anchors.topMargin: root.topInset
        anchors.leftMargin: 56
        anchors.rightMargin: 56

        // ── Top Header Row: exact (56, 80) back pill + Title ─────────────────
        Item {
            id: headerBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 92

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 24

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    height: 84
                    width: taskBackRow.implicitWidth + 68
                    radius: 42
                    color: taskBackArea.pressed ? "#1E2B27" : "#151D1B"
                    border.width: 1.5
                    border.color: "#324640"

                    Row {
                        id: taskBackRow
                        anchors.centerIn: parent
                        spacing: 12

                        Text {
                            text: "‹"
                            color: "#E4EFEA"
                            font.pixelSize: 48
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -2
                        }

                        Text {
                            text: nav.depth > 2 ? i18n.ledgerBack : i18n.scheduleBackHome
                            color: "#E4EFEA"
                            font.family: theme.fontFamily
                            font.pixelSize: 36
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: taskBackArea
                        anchors.fill: parent
                        anchors.margins: -14
                        onClicked: nav.pop()
                    }
                }

                Text {
                    text: i18n.stageTitle
                    color: "#F5F7F5"
                    font.family: theme.fontFamily
                    font.pixelSize: 42
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: root.allTasks.length > 0
                    text: i18n.ledgerCountLabel(root.visibleTasks.length)
                    color: "#7E938C"
                    font.family: theme.fontFamily
                    font.pixelSize: 26
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 2
                }
            }
        }

        // ── Spacious Filter Pills (shown when multiple tasks exist or a filter is active) ──
        Row {
            id: filterBar
            visible: root.allTasks.length > 1 || root.selectedFilter !== "all"
            anchors.left: parent.left
            anchors.top: headerBar.bottom
            anchors.topMargin: 16
            height: visible ? 72 : 0
            spacing: 16

            Repeater {
                model: [
                    { id: "all",       label: i18n.stageFilterAll },
                    { id: "active",    label: i18n.stageFilterActive },
                    { id: "attention", label: i18n.stageFilterAttention },
                    { id: "finished",  label: i18n.stageFilterFinished }
                ]
                delegate: Rectangle {
                    readonly property bool active: root.selectedFilter === modelData.id
                    readonly property int count: root.countFor(modelData.id)
                    height: 70
                    width: Math.max(176, tabRow.implicitWidth + 62)
                    radius: 35
                    color: active
                           ? "#1E352F"
                           : (filterTabArea.pressed ? "#192421" : "#131B19")
                    border.width: active ? 1.5 : 1
                    border.color: active ? "#4A8778" : "#283833"

                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            text: modelData.label
                            color: active ? "#E8F7F2" : "#9BB0A9"
                            font.family: theme.fontFamily
                            font.pixelSize: 30
                            font.weight: active ? Font.DemiBold : Font.Medium
                        }

                        Text {
                            visible: count > 0
                            text: "" + count
                            color: active ? "#9AE4D4" : "#6E827C"
                            font.family: theme.fontFamily
                            font.pixelSize: 25
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: filterTabArea
                        anchors.fill: parent
                        anchors.margins: -6
                        onClicked: {
                            if (root.selectedFilter !== modelData.id) {
                                root.selectedFilter = modelData.id
                                root.expandedSessionId = ""
                                taskFlick.contentY = 0
                            }
                        }
                    }
                }
            }
        }

        // ── Scrollable Workbench Viewport ────────────────────────────────────
        Item {
            id: stageViewport
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: filterBar.visible ? filterBar.bottom : headerBar.bottom
            anchors.topMargin: 20
            anchors.bottom: parent.bottom

            readonly property bool stageOverflows: listColumn.implicitHeight + 56 > taskFlick.height + 4

            Flickable {
                id: taskFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: Math.max(height, listColumn.implicitHeight + 60)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                // Clean empty state
                Column {
                    visible: root.visibleTasks.length === 0
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -36
                    spacing: 16

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: i18n.stageEmpty
                        color: "#98ABA4"
                        font.family: theme.fontFamily
                        font.pixelSize: 32
                        font.weight: Font.Medium
                    }
                }

                Column {
                    id: listColumn
                    y: 4
                    width: parent.width
                    spacing: 22
                    visible: root.visibleTasks.length > 0

                    Repeater {
                        id: taskRepeater
                        model: root.visibleTasks
                        delegate: Item {
                            id: taskEntry
                            width: listColumn.width
                            implicitHeight: featured ? heroCard.implicitHeight : secondaryCard.implicitHeight
                            height: implicitHeight

                            readonly property var task: modelData
                            readonly property bool featured: index === 0
                            readonly property string st: task.status || (task.isBusy ? "running" : "done")
                            readonly property bool isWaiting: st === "waiting_reply" || st === "approval"
                            readonly property bool isRunning: st === "running"
                            readonly property bool isError: st === "error"
                            readonly property bool isDone: st === "done"
                            readonly property color accent: root.statusColor(st)
                            readonly property color chipBg: root.statusChipBg(st)
                            readonly property var stepsList: task.steps || []

                            // ── Hero Execution Card (index 0, front2 workbench inspired) ──
                            Rectangle {
                                id: heroCard
                                visible: taskEntry.featured
                                width: parent.width
                                implicitHeight: Math.max(360, heroBodyRow.implicitHeight + 72)
                                height: implicitHeight
                                radius: 32
                                clip: true
                                border.width: 1.5
                                border.color: taskEntry.isError
                                              ? "#8C4E41"
                                              : (taskEntry.isWaiting
                                                 ? "#9E763E"
                                                 : (taskEntry.isDone ? "#3E826A" : "#3A7D82"))

                                gradient: Gradient {
                                    GradientStop {
                                        position: 0.0
                                        color: taskEntry.isError
                                               ? "#2A1916"
                                               : (taskEntry.isWaiting
                                                  ? "#2B2115"
                                                  : (taskEntry.isDone ? "#142921" : "#182D2E"))
                                    }
                                    GradientStop {
                                        position: 1.0
                                        color: taskEntry.isError
                                               ? "#130C0B"
                                               : (taskEntry.isWaiting
                                                  ? "#14100B"
                                                  : (taskEntry.isDone ? "#0B1511" : "#0C1517"))
                                    }
                                }

                                // Soft ambient glow halo behind the vertical energy meter
                                Rectangle {
                                    x: -60
                                    y: -40
                                    width: 340
                                    height: 360
                                    radius: 170
                                    opacity: taskEntry.isRunning || taskEntry.isWaiting
                                             ? (0.14 + 0.08 * root.pulseLevel)
                                             : 0.12
                                    color: taskEntry.accent
                                }

                                // Top specular glass rim highlight
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 32
                                    anchors.rightMargin: 32
                                    anchors.top: parent.top
                                    anchors.topMargin: 1.5
                                    height: 1.5
                                    color: taskEntry.accent
                                    opacity: 0.36
                                }

                                Row {
                                    id: heroBodyRow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 42
                                    anchors.rightMargin: 42
                                    anchors.topMargin: 36
                                    spacing: 42

                                    // Left: Signature front2-style vertical segmented energy meter
                                    Column {
                                        id: energyMeterCol
                                        width: 102
                                        spacing: 18
                                        anchors.top: parent.top
                                        anchors.topMargin: 8

                                        Text {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            text: root.meterReadout(taskEntry.task)
                                            textFormat: Text.PlainText
                                            color: taskEntry.accent
                                            font.family: theme.fontFamily
                                            font.pixelSize: 28
                                            font.weight: Font.Bold
                                            font.letterSpacing: 0.6
                                        }

                                        Column {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            spacing: 12

                                            Repeater {
                                                model: 8
                                                delegate: Rectangle {
                                                    width: 86
                                                    height: 16
                                                    radius: 8
                                                    color: taskEntry.accent
                                                    opacity: root.segmentOpacity(index, 8, taskEntry.task)
                                                }
                                            }
                                        }
                                    }

                                    // Right: Status pill, bold title, live callout, and step timeline
                                    Column {
                                        id: heroRightCol
                                        width: heroBodyRow.width - energyMeterCol.width - heroBodyRow.spacing
                                        spacing: 20

                                        // Status eyebrow pill + step counter / hint
                                        Item {
                                            width: parent.width
                                            height: 48

                                            Rectangle {
                                                id: heroStatusPill
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                height: 46
                                                width: heroStatusRow.implicitWidth + 34
                                                radius: 23
                                                color: taskEntry.chipBg
                                                border.width: 1.5
                                                border.color: taskEntry.accent

                                                Row {
                                                    id: heroStatusRow
                                                    anchors.centerIn: parent
                                                    spacing: 10

                                                    Rectangle {
                                                        width: 11
                                                        height: 11
                                                        radius: 5.5
                                                        color: taskEntry.accent
                                                        opacity: (taskEntry.isRunning || taskEntry.isWaiting)
                                                                 ? root.pulseLevel : 1.0
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }

                                                    Text {
                                                        text: root.statusLabel(taskEntry.st)
                                                        color: taskEntry.accent
                                                        font.family: theme.fontFamily
                                                        font.pixelSize: 25
                                                        font.weight: Font.DemiBold
                                                        anchors.verticalCenter: parent.verticalCenter
                                                    }
                                                }
                                            }

                                            Text {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: {
                                                    if (taskEntry.st === "waiting_reply")
                                                        return i18n.agentTaskReplyHint
                                                    if (taskEntry.st === "approval")
                                                        return i18n.agentTaskConfirmHint
                                                    if (taskEntry.task.totalSteps > 0)
                                                        return i18n.agentTaskStepsCount(taskEntry.task.completedSteps || 0, taskEntry.task.totalSteps)
                                                    return ""
                                                }
                                                textFormat: Text.PlainText
                                                color: taskEntry.isWaiting ? "#E8C78E" : "#90A8A2"
                                                font.family: theme.fontFamily
                                                font.pixelSize: 24
                                                font.weight: Font.Medium
                                            }
                                        }

                                        // Hero Task Title
                                        Text {
                                            width: parent.width
                                            text: (taskEntry.task.title && taskEntry.task.title.length > 0)
                                                ? taskEntry.task.title
                                                : i18n.agentTaskDefaultTitle
                                            textFormat: Text.PlainText
                                            color: "#F5F7F5"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 42
                                            font.weight: Font.DemiBold
                                            lineHeight: 1.24
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                        }

                                        // Luminous Live Activity / Waiting Prompt Callout
                                        Rectangle {
                                            width: parent.width
                                            implicitHeight: calloutCol.implicitHeight + 40
                                            height: implicitHeight
                                            radius: 22
                                            color: taskEntry.isError
                                                   ? "#221412"
                                                   : (taskEntry.isWaiting
                                                      ? "#261D11"
                                                      : (taskEntry.isDone ? "#11221B" : "#112427"))
                                            border.width: 1
                                            border.color: taskEntry.isError
                                                          ? "#6E3E34"
                                                          : (taskEntry.isWaiting
                                                             ? "#7D5E32"
                                                             : (taskEntry.isDone ? "#2E604E" : "#2D6469"))

                                            // Left glowing accent bar
                                            Rectangle {
                                                anchors.left: parent.left
                                                anchors.leftMargin: 16
                                                anchors.top: parent.top
                                                anchors.topMargin: 18
                                                anchors.bottom: parent.bottom
                                                anchors.bottomMargin: 18
                                                width: 5
                                                radius: 2.5
                                                color: taskEntry.accent
                                                opacity: (taskEntry.isRunning || taskEntry.isWaiting)
                                                         ? (0.65 + 0.35 * root.pulseLevel) : 0.9
                                            }

                                            Column {
                                                id: calloutCol
                                                anchors.left: parent.left
                                                anchors.right: parent.right
                                                anchors.top: parent.top
                                                anchors.leftMargin: 36
                                                anchors.rightMargin: 26
                                                anchors.topMargin: 20
                                                spacing: 10

                                                Text {
                                                    text: root.calloutEyebrow(taskEntry.st)
                                                    color: taskEntry.accent
                                                    font.family: theme.fontFamily
                                                    font.pixelSize: 22
                                                    font.weight: Font.DemiBold
                                                }

                                                Text {
                                                    width: parent.width
                                                    text: root.taskSummary(taskEntry.task)
                                                    textFormat: Text.PlainText
                                                    color: "#EEF4F2"
                                                    font.family: theme.fontFamily
                                                    font.pixelSize: 29
                                                    lineHeight: 1.46
                                                    wrapMode: Text.Wrap
                                                }
                                            }
                                        }

                                        // Auto-expanded Visual Step Timeline (when plan steps exist)
                                        Column {
                                            visible: taskEntry.stepsList.length > 0
                                            width: parent.width
                                            spacing: 12

                                            Text {
                                                text: i18n.stageStepProgressLabel
                                                color: "#899E98"
                                                font.family: theme.fontFamily
                                                font.pixelSize: 22
                                                font.weight: Font.Medium
                                            }

                                            Repeater {
                                                model: taskEntry.stepsList
                                                delegate: Rectangle {
                                                    readonly property var step: modelData
                                                    readonly property color stepAccent: step.isFailed
                                                        ? theme.colors.stageError
                                                        : (step.isDone
                                                           ? theme.colors.stageReady
                                                           : (step.isCurrent ? "#5DE2EC" : "#6F827D"))

                                                    width: heroRightCol.width
                                                    implicitHeight: stepRow.implicitHeight + 28
                                                    height: implicitHeight
                                                    radius: 18
                                                    color: step.isCurrent
                                                           ? "#13292D"
                                                           : (step.isFailed ? "#241614" : "#0F1718")
                                                    border.width: step.isCurrent || step.isFailed ? 1.5 : 1
                                                    border.color: step.isCurrent
                                                                  ? "#3D8087"
                                                                  : (step.isFailed ? "#7A4237" : "#1F2B2C")

                                                    Row {
                                                        id: stepRow
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        anchors.top: parent.top
                                                        anchors.leftMargin: 20
                                                        anchors.rightMargin: 20
                                                        anchors.topMargin: 14
                                                        spacing: 16

                                                        Rectangle {
                                                            width: 34
                                                            height: 34
                                                            radius: 17
                                                            color: step.isDone
                                                                   ? "#133025"
                                                                   : (step.isCurrent ? "#13353B" : "#161F20")
                                                            border.width: 1.5
                                                            border.color: stepAccent
                                                            anchors.top: parent.top
                                                            anchors.topMargin: 2

                                                            Text {
                                                                anchors.centerIn: parent
                                                                text: step.isDone
                                                                      ? "✓"
                                                                      : (step.isFailed
                                                                         ? "!"
                                                                         : ("" + (step.number || (index + 1))))
                                                                color: stepAccent
                                                                font.family: theme.fontFamily
                                                                font.pixelSize: 18
                                                                font.weight: Font.Bold
                                                            }
                                                        }

                                                        Column {
                                                            width: stepRow.width - 50
                                                            spacing: 6

                                                            Item {
                                                                width: parent.width
                                                                height: Math.max(stepTitleText.implicitHeight, stepBadge.implicitHeight)

                                                                Text {
                                                                    id: stepTitleText
                                                                    anchors.left: parent.left
                                                                    anchors.right: stepBadge.left
                                                                    anchors.rightMargin: 14
                                                                    text: step.title || ""
                                                                    textFormat: Text.PlainText
                                                                    color: step.isCurrent
                                                                           ? "#F5F7F5"
                                                                           : (step.isDone ? "#CBD8D3" : "#8FA19C")
                                                                    font.family: theme.fontFamily
                                                                    font.pixelSize: 26
                                                                    font.weight: step.isCurrent ? Font.DemiBold : Font.Medium
                                                                    wrapMode: Text.WordWrap
                                                                }

                                                                Text {
                                                                    id: stepBadge
                                                                    anchors.right: parent.right
                                                                    anchors.top: parent.top
                                                                    anchors.topMargin: 3
                                                                    text: root.stepStatusLabel(step)
                                                                    color: stepAccent
                                                                    font.family: theme.fontFamily
                                                                    font.pixelSize: 21
                                                                    font.weight: Font.Medium
                                                                }
                                                            }

                                                            Text {
                                                                visible: Boolean(step.detail && step.detail.length > 0 && (step.isCurrent || step.isFailed || step.isDone))
                                                                width: parent.width
                                                                text: step.detail || ""
                                                                textFormat: Text.PlainText
                                                                color: step.isFailed
                                                                       ? "#EBB0A0"
                                                                       : (step.isCurrent ? "#A4BCB6" : "#80948E")
                                                                font.family: theme.fontFamily
                                                                font.pixelSize: 23
                                                                lineHeight: 1.4
                                                                wrapMode: Text.Wrap
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // ── Secondary Task Card (index >= 1, tap to promote to Hero) ──
                            Rectangle {
                                id: secondaryCard
                                visible: !taskEntry.featured
                                width: parent.width
                                implicitHeight: secRow.implicitHeight + 52
                                height: implicitHeight
                                radius: 28
                                border.width: 1
                                border.color: taskEntry.isWaiting
                                              ? "#7A5B32"
                                              : (taskEntry.isError ? "#6E4339" : "#24332E")
                                scale: secArea.pressed ? 0.992 : 1.0
                                opacity: secArea.pressed ? 0.86 : 1.0
                                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                                Behavior on opacity { NumberAnimation { duration: 100 } }

                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "#131B19" }
                                    GradientStop { position: 1.0; color: "#0D1211" }
                                }

                                MouseArea {
                                    id: secArea
                                    anchors.fill: parent
                                    onClicked: {
                                        root.expandedSessionId = taskEntry.task.sessionId || ""
                                        taskFlick.contentY = 0
                                    }
                                }

                                Row {
                                    id: secRow
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 34
                                    anchors.rightMargin: 34
                                    anchors.topMargin: 26
                                    spacing: 28

                                    // Mini 5-bar vertical energy meter
                                    Column {
                                        width: 58
                                        spacing: 8
                                        anchors.verticalCenter: parent.verticalCenter

                                        Repeater {
                                            model: 5
                                            delegate: Rectangle {
                                                width: 54
                                                height: 10
                                                radius: 5
                                                color: taskEntry.accent
                                                opacity: root.segmentOpacity(index, 5, taskEntry.task)
                                            }
                                        }
                                    }

                                    Column {
                                        width: secRow.width - 86
                                        spacing: 10

                                        Item {
                                            width: parent.width
                                            height: 32

                                            Row {
                                                anchors.left: parent.left
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 10

                                                Rectangle {
                                                    width: 10
                                                    height: 10
                                                    radius: 5
                                                    color: taskEntry.accent
                                                    anchors.verticalCenter: parent.verticalCenter
                                                }

                                                Text {
                                                    text: root.statusLabel(taskEntry.st)
                                                    color: taskEntry.accent
                                                    font.family: theme.fontFamily
                                                    font.pixelSize: 24
                                                    font.weight: Font.DemiBold
                                                }
                                            }

                                            Text {
                                                anchors.right: parent.right
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: root.meterReadout(taskEntry.task)
                                                color: taskEntry.accent
                                                font.family: theme.fontFamily
                                                font.pixelSize: 23
                                                font.weight: Font.DemiBold
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            text: (taskEntry.task.title && taskEntry.task.title.length > 0)
                                                ? taskEntry.task.title
                                                : i18n.agentTaskDefaultTitle
                                            textFormat: Text.PlainText
                                            color: "#F3F6F4"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 31
                                            font.weight: Font.DemiBold
                                            maximumLineCount: 1
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            width: parent.width
                                            text: root.taskSummary(taskEntry.task)
                                            textFormat: Text.PlainText
                                            color: "#98AAA4"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 24
                                            maximumLineCount: 2
                                            wrapMode: Text.WordWrap
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Soft bottom fade when tasks overflow the viewport
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 52
                visible: stageViewport.stageOverflows
                         && (taskFlick.contentY + taskFlick.height < taskFlick.contentHeight - 8)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#00090D0E" }
                    GradientStop { position: 1.0; color: "#FF090D0E" }
                }
            }
        }
    }

    // Left-edge swipe-right shortcut back to HomePage
    Item {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 48

        DragHandler {
            target: null
            yAxis.enabled: false
            dragThreshold: 24
            onActiveChanged: {
                if (!active) {
                    const dx = centroid.position.x - centroid.pressPosition.x
                    const dy = centroid.position.y - centroid.pressPosition.y
                    if (dx > 48 && Math.abs(dx) > Math.abs(dy) * 1.4)
                        nav.pop()
                }
            }
        }
    }
}
