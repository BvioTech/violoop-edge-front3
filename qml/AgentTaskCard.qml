import QtQuick

// Live Agent execution status card displayed at the top of HomePage's feed
// whenever TaskSessionStore reports an active session (e.g. after dispatching
// a task by voice or from a paired client). Matches TaskCard's 1132 px card
// grid and typography while highlighting live progress with a cyan hairline,
// breathing activity dot, current step caption, and progress bar.
Rectangle {
    id: root

    property string title: ""
    property int totalSteps: 0
    property int completedSteps: 0
    property real progress: 0.0
    property int currentStepNumber: 0
    property string currentStepTitle: ""
    property string currentStepDetail: ""
    property bool isBusy: true
    // Pass false when the home feed is hidden behind fullscreen mascot mode so
    // the card's pulse/shimmer animations consume zero CPU/GPU while occluded.
    property bool animateActive: true

    signal clicked()

    readonly property bool hasSteps: totalSteps > 0
    readonly property color stateAccent: isBusy ? theme.colors.accent : theme.colors.ok
    readonly property string tagText: !isBusy
        ? i18n.agentTaskCompleted
        : (hasSteps ? (i18n.agentTaskRunningShort + " · " + completedSteps + "/" + totalSteps) : i18n.agentTaskRunning)
    readonly property string stepSummary: {
        if (!isBusy) {
            if (currentStepDetail.length > 0)
                return currentStepDetail
            return hasSteps ? i18n.agentTaskAllStepsDone(totalSteps) : i18n.agentTaskDoneSummary
        }
        if (hasSteps && currentStepTitle.length > 0) {
            const idx = currentStepNumber > 0 ? currentStepNumber : Math.min(totalSteps, completedSteps + 1)
            return i18n.agentTaskStepLine(idx, totalSteps, currentStepTitle)
        }
        if (currentStepDetail.length > 0)
            return currentStepDetail
        return i18n.agentTaskRunningFallback
    }

    implicitWidth: 1132
    implicitHeight: Math.max(256, width * 256 / 1132)
    radius: theme.radii.taskCard
    color: theme.colors.card
    border.width: 1.5
    border.color: isBusy ? theme.colors.accentHairline : theme.colors.ok
    clip: true

    // Subtle top accent line.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 3
        color: root.stateAccent
        opacity: 0.78
    }

    CornerTag {
        id: tag
        anchors.top: parent.top
        anchors.right: parent.right
        label: root.tagText
    }

    // Header row: pulsing cyan dot (or steady green dot when completed) + title.
    Row {
        id: titleRow
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: 56
        anchors.topMargin: 40
        spacing: 18
        width: parent.width - 112 - Math.max(320, tag.width + 24)

        Rectangle {
            id: pulseDot
            width: 18
            height: 18
            radius: 9
            anchors.verticalCenter: parent.verticalCenter
            color: root.stateAccent
            opacity: 1.0

            SequentialAnimation on opacity {
                running: root.visible && root.isBusy && root.animateActive
                loops: Animation.Infinite
                NumberAnimation { to: 0.35; duration: 750; easing.type: Easing.InOutSine }
                NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutSine }
            }
        }

        Text {
            width: parent.width - pulseDot.width - titleRow.spacing
            text: root.title.length > 0 ? root.title : i18n.agentTaskDefaultTitle
            textFormat: Text.PlainText
            color: theme.colors.text
            font: theme.type.headlineMedium
            elide: Text.ElideRight
            maximumLineCount: 1
        }
    }

    // Step caption + status action label.
    Row {
        id: statusRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: progressTrack.top
        anchors.leftMargin: 56
        anchors.rightMargin: 56
        anchors.bottomMargin: 22
        spacing: 24

        Text {
            width: parent.width - rightStatus.implicitWidth - statusRow.spacing
            text: root.stepSummary
            textFormat: Text.PlainText
            color: theme.colors.textMuted
            font: theme.type.bodyLarge
            elide: Text.ElideRight
            maximumLineCount: 1
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: rightStatus
            text: !root.isBusy
                ? i18n.agentTaskDoneBadge
                : (root.hasSteps ? (Math.round(Math.max(0, Math.min(1, root.progress)) * 100) + "%") : i18n.agentTaskWorkingBadge)
            color: root.stateAccent
            font: theme.type.labelLarge
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // Progress bar (determinate for multi-step plans or completed tasks,
    // smooth sliding pulse for single-turn / unplanned active sessions).
    Rectangle {
        id: progressTrack
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 56
        anchors.rightMargin: 56
        anchors.bottomMargin: 36
        height: 10
        radius: 5
        color: theme.colors.borderFaint
        clip: true

        Rectangle {
            visible: root.hasSteps || !root.isBusy
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: 5
            color: root.stateAccent
            width: !root.isBusy
                ? parent.width
                : Math.max(parent.width * 0.08, parent.width * Math.max(0.0, Math.min(1.0, root.progress)))
            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            id: indeterminateBar
            visible: !root.hasSteps && root.isBusy
            y: 0
            height: parent.height
            width: parent.width * 0.34
            radius: 5
            color: theme.colors.accent
            opacity: 0.85

            SequentialAnimation on x {
                running: indeterminateBar.visible && root.visible && root.animateActive
                loops: Animation.Infinite
                NumberAnimation { from: -progressTrack.width * 0.34; to: progressTrack.width; duration: 1550; easing.type: Easing.InOutSine }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
