import QtQuick

// Task Stage page ported from VioLoop-Box-UI (`ui/helpers/task-stage-view.js`,
// `task-stage.css`, `task-stage-detail.css`), backed by `taskSessionStore`.
// Features status filter tabs, a featured top task with precision tick-mark
// meter, compact secondary rows, and inline expandable step timelines.
Rectangle {
    id: root
    color: theme.colors.stageSurface

    property int topInset: 0
    readonly property bool modalOverlayOpen: false
    property string selectedFilter: "all"
    property string expandedSessionId: ""
    property string pendingScrollSessionId: ""

    readonly property var allTasks: taskSessionStore.sessions || []

    function categoryOf(task) {
        const st = task.status || (task.isBusy ? "running" : "done")
        if (st === "done")
            return "finished"
        if (st === "error" || st === "approval")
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

    // Filtered list with the first unfinished task promoted to featured index 0
    // (matches VioLoop-Box-UI task-stage-view.js:121-123).
    readonly property var visibleTasks: {
        const list = []
        for (let i = 0; i < allTasks.length; ++i) {
            const t = allTasks[i]
            if (selectedFilter === "all" || categoryOf(t) === selectedFilter)
                list.push(t)
        }
        let firstOpen = -1
        for (let i = 0; i < list.length; ++i) {
            if (categoryOf(list[i]) !== "finished") {
                firstOpen = i
                break
            }
        }
        if (firstOpen > 0) {
            const promoted = list.splice(firstOpen, 1)[0]
            list.unshift(promoted)
        }
        return list
    }

    function statusColor(status) {
        if (status === "running")
            return theme.colors.stageWorking
        if (status === "done")
            return theme.colors.stageReady
        if (status === "approval")
            return theme.colors.stageAttention
        if (status === "error")
            return theme.colors.stageError
        return theme.colors.stageMuted
    }

    function statusLabel(status) {
        if (status === "running")
            return i18n.stageStatusRunning
        if (status === "done")
            return i18n.stageStatusDone
        if (status === "approval")
            return i18n.stageStatusApproval
        if (status === "error")
            return i18n.stageStatusError
        return status || ""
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
        return task.isBusy ? i18n.agentTaskRunningFallback : i18n.agentTaskDoneSummary
    }

    function meterMode(task) {
        if (task.totalSteps > 0)
            return "steps"
        if (!task.isBusy)
            return "percent"
        return "indeterminate"
    }

    function flushPendingScroll() {
        if (pendingScrollSessionId.length === 0 || taskFlick.height <= 0)
            return
        for (let i = 0; i < taskRepeater.count; ++i) {
            const item = taskRepeater.itemAt(i)
            if (!item || !item.task)
                continue
            if ((item.task.sessionId || "") === pendingScrollSessionId) {
                // Wait for Column polish if a non-first row has not been positioned yet.
                if (i > 0 && item.y === 0)
                    return
                const maxY = Math.max(0, taskFlick.contentHeight - taskFlick.height)
                taskFlick.contentY = Math.max(0, Math.min(item.y, maxY))
                pendingScrollSessionId = ""
                return
            }
        }
        pendingScrollSessionId = ""
    }

    Component.onCompleted: {
        const preselected = taskSessionStore.selectedSessionId || ""
        if (preselected.length > 0) {
            expandedSessionId = preselected
            pendingScrollSessionId = preselected
            taskSessionStore.selectedSessionId = ""
            Qt.callLater(flushPendingScroll)
        } else if (visibleTasks.length === 1) {
            expandedSessionId = visibleTasks[0].sessionId || ""
        }
    }

    Connections {
        target: taskSessionStore
        function onSessionsChanged() {
            if (root.expandedSessionId.length === 0)
                return
            for (let i = 0; i < root.visibleTasks.length; ++i) {
                if (root.visibleTasks[i].sessionId === root.expandedSessionId)
                    return
            }
            root.expandedSessionId = ""
        }
    }

    // Subtle top-left cyan ambient wash matching HomePage's AMOLED surface
    Rectangle {
        x: -120
        y: -140
        width: 760
        height: 580
        radius: 380
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1B81D8D7" }
            GradientStop { position: 0.65; color: "#0681D8D7" }
            GradientStop { position: 1.0; color: "#00000000" }
        }
    }

    Column {
        anchors.fill: parent
        anchors.topMargin: root.topInset
        anchors.leftMargin: 56
        anchors.rightMargin: 56

        // Top header bar (large unified pill back button + title + hairline)
        Item {
            id: headerBar
            width: parent.width
            height: 98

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
                            text: i18n.scheduleBackHome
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
                    color: theme.colors.stagePaper
                    font.family: theme.fontFamily
                    font.pixelSize: 42
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: theme.colors.stageRule
            }
        }

        // Status filter strip (All / Active / To review / Done)
        Row {
            id: filterBar
            visible: root.allTasks.length > 0
            width: parent.width
            height: visible ? 64 : 0
            spacing: 36

            Repeater {
                model: [
                    { id: "all",       label: i18n.stageFilterAll },
                    { id: "active",    label: i18n.stageFilterActive },
                    { id: "attention", label: i18n.stageFilterAttention },
                    { id: "finished",  label: i18n.stageFilterFinished }
                ]
                delegate: Item {
                    readonly property bool active: root.selectedFilter === modelData.id
                    readonly property int count: root.countFor(modelData.id)
                    width: tabRow.implicitWidth + 8
                    height: filterBar.height

                    Row {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            text: modelData.label
                            color: active ? theme.colors.stagePaper : theme.colors.stageMuted
                            font.family: theme.fontFamily
                            font.pixelSize: 24
                            font.weight: active ? Font.DemiBold : Font.Normal
                        }

                        Text {
                            text: "" + count
                            color: active ? theme.colors.stagePaper : "#78858A"
                            font.family: theme.fontFamily
                            font.pixelSize: 20
                            font.weight: Font.Normal
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Rectangle {
                        visible: active
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 6
                        height: 2
                        color: theme.colors.stagePaper
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (root.selectedFilter !== modelData.id) {
                                root.selectedFilter = modelData.id
                                root.expandedSessionId = ""
                                root.pendingScrollSessionId = ""
                                taskFlick.contentY = 0
                            }
                        }
                    }
                }
            }
        }

        // Scrollable task list
        Flickable {
            id: taskFlick
            width: parent.width
            height: parent.height - headerBar.height - filterBar.height
            contentWidth: width
            contentHeight: Math.max(height, listColumn.implicitHeight + 36)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            onHeightChanged: {
                if (root.pendingScrollSessionId.length > 0)
                    Qt.callLater(root.flushPendingScroll)
            }

            // Empty state
            Text {
                visible: root.visibleTasks.length === 0
                anchors.centerIn: parent
                text: i18n.stageEmpty
                color: theme.colors.stageMuted
                font.family: theme.fontFamily
                font.pixelSize: 28
            }

            Column {
                id: listColumn
                width: parent.width
                visible: root.visibleTasks.length > 0
                onImplicitHeightChanged: {
                    if (root.pendingScrollSessionId.length > 0)
                        Qt.callLater(root.flushPendingScroll)
                }

                Repeater {
                    id: taskRepeater
                    model: root.visibleTasks
                    delegate: Column {
                        id: taskRow
                        width: listColumn.width

                        readonly property var task: modelData
                        readonly property bool featured: index === 0
                        readonly property bool expanded: root.expandedSessionId === (task.sessionId || "")
                        readonly property string st: task.status || (task.isBusy ? "running" : "done")
                        readonly property color accent: root.statusColor(st)
                        readonly property var stepsList: task.steps || []

                        // Divider between items
                        Rectangle {
                            visible: index > 0
                            width: parent.width
                            height: 1
                            color: theme.colors.stageRule
                        }

                        // Clickable task summary header (featured vs compact row)
                        Item {
                            width: parent.width
                            implicitHeight: featured ? featuredCol.implicitHeight + 44 : compactRow.implicitHeight + 34
                            height: implicitHeight

                            // Featured layout (index 0)
                            Column {
                                id: featuredCol
                                visible: taskRow.featured
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.topMargin: 22
                                spacing: 14

                                // Top status + expand/collapse control
                                Item {
                                    width: parent.width
                                    height: 28

                                    Row {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 10

                                        Rectangle {
                                            width: 12
                                            height: 12
                                            radius: 6
                                            color: taskRow.accent
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            text: root.statusLabel(taskRow.st)
                                            color: taskRow.accent
                                            font.family: theme.fontFamily
                                            font.pixelSize: 21
                                            font.weight: Font.Medium
                                        }
                                    }

                                    Row {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 8

                                        Text {
                                            text: taskRow.expanded ? i18n.stageCollapse : i18n.stageExpand
                                            color: theme.colors.stageMuted
                                            font.family: theme.fontFamily
                                            font.pixelSize: 20
                                        }

                                        Text {
                                            text: taskRow.expanded ? "⌃" : "⌄"
                                            color: theme.colors.stageMuted
                                            font.pixelSize: 22
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }

                                // Headline
                                Text {
                                    width: parent.width
                                    text: (task.title && task.title.length > 0) ? task.title : i18n.agentTaskDefaultTitle
                                    textFormat: Text.PlainText
                                    color: theme.colors.stagePaper
                                    font.family: theme.fontFamily
                                    font.pixelSize: 40
                                    font.weight: Font.DemiBold
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                // 1-line summary excerpt
                                Text {
                                    visible: !taskRow.expanded
                                    width: parent.width
                                    text: root.taskSummary(task)
                                    textFormat: Text.PlainText
                                    color: theme.colors.stageMuted
                                    font.family: theme.fontFamily
                                    font.pixelSize: 23
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }

                                // Wide precision meter
                                TaskMeter {
                                    width: parent.width
                                    featured: true
                                    mode: root.meterMode(task)
                                    ratio: task.progress || 0.0
                                    completedSteps: task.completedSteps || 0
                                    totalSteps: task.totalSteps || 0
                                    accentColor: taskRow.accent
                                    animateActive: root.visible
                                }
                            }

                            // Compact secondary row layout (index > 0)
                            Row {
                                id: compactRow
                                visible: !taskRow.featured
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 24

                                Column {
                                    width: Math.max(200, parent.width - compactMeter.width - compactChevron.width - 48)
                                    spacing: 8

                                    Text {
                                        width: parent.width
                                        text: (task.title && task.title.length > 0) ? task.title : i18n.agentTaskDefaultTitle
                                        textFormat: Text.PlainText
                                        color: theme.colors.stagePaper
                                        font.family: theme.fontFamily
                                        font.pixelSize: 28
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Row {
                                        spacing: 8
                                        Rectangle {
                                            width: 10
                                            height: 10
                                            radius: 5
                                            color: taskRow.accent
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: root.statusLabel(taskRow.st)
                                            color: theme.colors.stageMuted
                                            font.family: theme.fontFamily
                                            font.pixelSize: 20
                                        }
                                    }
                                }

                                TaskMeter {
                                    id: compactMeter
                                    width: 164
                                    featured: false
                                    mode: root.meterMode(task)
                                    ratio: task.progress || 0.0
                                    completedSteps: task.completedSteps || 0
                                    totalSteps: task.totalSteps || 0
                                    accentColor: taskRow.accent
                                    animateActive: root.visible
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    id: compactChevron
                                    width: 28
                                    horizontalAlignment: Text.AlignRight
                                    text: taskRow.expanded ? "⌃" : "⌄"
                                    color: theme.colors.stageMuted
                                    font.pixelSize: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    const sid = task.sessionId || ""
                                    root.pendingScrollSessionId = ""
                                    root.expandedSessionId = (root.expandedSessionId === sid) ? "" : sid
                                }
                            }
                        }

                        // Inline expandable detail panel (`monitor-inline-detail`)
                        Rectangle {
                            visible: taskRow.expanded
                            width: parent.width
                            implicitHeight: detailCol.implicitHeight + 48
                            height: visible ? implicitHeight : 0
                            radius: 12
                            color: theme.colors.stagePanel

                            Column {
                                id: detailCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 24
                                spacing: 16

                                // Current or failed step highlight
                                Column {
                                    visible: (task.currentStepTitle && task.currentStepTitle.length > 0)
                                             || (task.currentStepDetail && task.currentStepDetail.length > 0)
                                    width: parent.width
                                    spacing: 6

                                    Text {
                                        text: taskRow.st === "error"
                                            ? i18n.stageFailedActivity
                                            : (taskRow.st === "done" ? i18n.stageResultsHeading : i18n.stageCurrentActivity)
                                        color: theme.colors.stageMuted
                                        font.family: theme.fontFamily
                                        font.pixelSize: 20
                                        font.weight: Font.Medium
                                    }

                                    Text {
                                        visible: task.currentStepTitle && task.currentStepTitle.length > 0
                                        width: parent.width
                                        text: task.currentStepTitle || ""
                                        textFormat: Text.PlainText
                                        color: theme.colors.stagePaper
                                        font.family: theme.fontFamily
                                        font.pixelSize: 28
                                        font.weight: Font.DemiBold
                                        wrapMode: Text.WordWrap
                                    }

                                    Text {
                                        visible: task.currentStepDetail && task.currentStepDetail.length > 0
                                        width: parent.width
                                        text: task.currentStepDetail || ""
                                        textFormat: Text.PlainText
                                        color: "#BCBCBC"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 22
                                        wrapMode: Text.WordWrap
                                    }
                                }

                                // Step timeline list
                                Column {
                                    visible: taskRow.stepsList.length > 0
                                    width: parent.width
                                    spacing: 0

                                    Rectangle {
                                        visible: (task.currentStepTitle && task.currentStepTitle.length > 0)
                                                 || (task.currentStepDetail && task.currentStepDetail.length > 0)
                                        width: parent.width
                                        height: 1
                                        color: "#28FFFFFF"
                                    }

                                    Item {
                                        width: parent.width
                                        height: 44

                                        Text {
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: i18n.stageStepsHeading
                                            color: "#BCBCBC"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 20
                                            font.weight: Font.Medium
                                        }

                                        Text {
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (task.completedSteps || 0) + "/" + (task.totalSteps || taskRow.stepsList.length)
                                            color: theme.colors.stageMuted
                                            font.family: theme.fontFamily
                                            font.pixelSize: 20
                                        }
                                    }

                                    Repeater {
                                        model: taskRow.stepsList
                                        delegate: Item {
                                            id: stepItem
                                            width: detailCol.width
                                            implicitHeight: Math.max(46, stepTextCol.implicitHeight + 18)
                                            height: implicitHeight

                                            readonly property var stObj: modelData
                                            readonly property bool isLast: index === taskRow.stepsList.length - 1

                                            // Vertical timeline rail connecting steps
                                            Rectangle {
                                                visible: !stepItem.isLast
                                                x: 11
                                                y: 26
                                                width: 1
                                                height: parent.height - 16
                                                color: "#28FFFFFF"
                                            }

                                            // Circular step status marker
                                            Rectangle {
                                                x: 2
                                                y: 12
                                                width: 18
                                                height: 18
                                                radius: 9
                                                color: stObj.isCurrent ? theme.colors.stageWorking
                                                     : stObj.isFailed ? theme.colors.stageError
                                                     : stObj.isDone ? theme.colors.stageReady
                                                     : "transparent"
                                                border.width: stObj.isDone || stObj.isCurrent || stObj.isFailed ? 0 : 1.5
                                                border.color: "#636363"

                                                Text {
                                                    visible: stObj.isDone || stObj.isFailed
                                                    anchors.centerIn: parent
                                                    text: stObj.isFailed ? "×" : "✓"
                                                    color: theme.colors.stageSurface
                                                    font.pixelSize: 13
                                                    font.weight: Font.Bold
                                                }
                                            }

                                            Column {
                                                id: stepTextCol
                                                x: 34
                                                y: 6
                                                width: parent.width - 34 - stepStateLabel.implicitWidth - 16
                                                spacing: 4

                                                Text {
                                                    width: parent.width
                                                    text: (stObj.number ? (stObj.number + ". ") : "") + (stObj.title || "")
                                                    textFormat: Text.PlainText
                                                    color: stObj.isCurrent ? theme.colors.stagePaper : "#BCBCBC"
                                                    font.family: theme.fontFamily
                                                    font.pixelSize: 22
                                                    font.weight: stObj.isCurrent ? Font.DemiBold : Font.Normal
                                                    wrapMode: Text.WordWrap
                                                }

                                                Text {
                                                    visible: stObj.detail && stObj.detail.length > 0
                                                    width: parent.width
                                                    text: stObj.detail || ""
                                                    textFormat: Text.PlainText
                                                    color: theme.colors.stageMuted
                                                    font.family: theme.fontFamily
                                                    font.pixelSize: 19
                                                    wrapMode: Text.WordWrap
                                                }
                                            }

                                            Text {
                                                id: stepStateLabel
                                                anchors.right: parent.right
                                                y: 9
                                                text: root.stepStatusLabel(stObj)
                                                color: stObj.isFailed ? theme.colors.stageError
                                                     : stObj.isCurrent ? theme.colors.stageWorking
                                                     : stObj.isDone ? theme.colors.stageReady
                                                     : theme.colors.stageMuted
                                                font.family: theme.fontFamily
                                                font.pixelSize: 19
                                            }
                                        }
                                    }
                                }

                                // Fallback when no steps and no currentStepDetail
                                Text {
                                    visible: taskRow.stepsList.length === 0
                                             && !(task.currentStepTitle && task.currentStepTitle.length > 0)
                                             && !(task.currentStepDetail && task.currentStepDetail.length > 0)
                                    width: parent.width
                                    text: i18n.stageNoDetail
                                    color: theme.colors.stageMuted
                                    font.family: theme.fontFamily
                                    font.pixelSize: 22
                                }
                            }
                        }

                        // Bottom breathing gap when detail panel is open
                        Item {
                            visible: taskRow.expanded
                            width: 1
                            height: 18
                        }
                    }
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
