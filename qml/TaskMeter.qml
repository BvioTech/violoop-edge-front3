import QtQuick

// Precision tick-mark progress meter ported from VioLoop-Box-UI
// (ui/helpers/task-meter.css + task-stage.css). Supports three modes:
//   - "steps"         quantified multi-step plan (e.g. "2/5 步")
//   - "percent"       percentage readout (e.g. "68%")
//   - "indeterminate" smooth scanning bar when running without known total
// and two layouts: `featured` (wide rail + right readout) and compact `row`.
Item {
    id: root

    property string mode: "steps"
    property bool featured: true
    property real ratio: 0.0
    property int completedSteps: 0
    property int totalSteps: 0
    property color accentColor: theme.colors.stageWorking
    property bool animateActive: true

    readonly property real clampedRatio: Math.max(0.0, Math.min(1.0, ratio))
    readonly property bool isIndeterminate: mode === "indeterminate"
    readonly property string readingNumber: {
        if (mode === "steps" && totalSteps > 0)
            return completedSteps + "/" + totalSteps
        if (mode === "percent")
            return Math.round(clampedRatio * 100) + "%"
        return i18n.stageInProgressMeter
    }
    readonly property string readingUnit: (mode === "steps" && totalSteps > 0) ? i18n.stageStepsUnit : ""

    implicitHeight: featured ? 42 : 44
    implicitWidth: featured ? 600 : 156

    // Featured layout: rail on left, right-aligned tabular readout beside it.
    Row {
        visible: root.featured
        anchors.fill: parent
        spacing: 20

        Item {
            id: featuredRailBox
            width: Math.max(80, parent.width - featuredReadout.implicitWidth - parent.spacing)
            height: 18
            anchors.verticalCenter: parent.verticalCenter

            // Base rail track
            Rectangle {
                id: featuredTrack
                anchors.left: parent.left
                anchors.right: parent.right
                y: 4
                height: root.isIndeterminate ? 3 : 4
                radius: 2
                color: "#353836"
                clip: root.isIndeterminate

                // Determinate fill
                Rectangle {
                    visible: !root.isIndeterminate
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: 2
                    width: parent.width * root.clampedRatio
                    color: root.accentColor
                    Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                }

                // Indeterminate scanning bar
                Rectangle {
                    id: featuredScanBar
                    visible: root.isIndeterminate
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * 0.24
                    radius: 2
                    color: root.accentColor

                    SequentialAnimation on x {
                        running: featuredScanBar.visible && root.visible && root.animateActive
                        loops: Animation.Infinite
                        NumberAnimation {
                            from: 0
                            to: Math.max(0, featuredTrack.width - featuredScanBar.width)
                            duration: 1650
                            easing.type: Easing.InOutSine
                        }
                        NumberAnimation {
                            from: Math.max(0, featuredTrack.width - featuredScanBar.width)
                            to: 0
                            duration: 1650
                            easing.type: Easing.InOutSine
                        }
                    }
                }
            }

            // Progress marker needle
            Rectangle {
                visible: !root.isIndeterminate
                width: 2
                height: 10
                radius: 1
                y: 1
                x: Math.max(0, Math.min(featuredTrack.width - width, featuredTrack.width * root.clampedRatio - width * 0.5))
                color: root.accentColor
                Behavior on x { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            }

            // Major tick marks (0%, 25%, 50%, 75%, 100%)
            Item {
                visible: !root.isIndeterminate
                anchors.left: parent.left
                anchors.right: parent.right
                y: 11
                height: 4

                Repeater {
                    model: 5
                    delegate: Rectangle {
                        width: 1
                        height: 4
                        color: "#6A6C68"
                        x: Math.round((parent.width - 1) * (index / 4.0))
                    }
                }
            }
        }

        Row {
            id: featuredReadout
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Text {
                text: root.readingNumber
                color: root.accentColor
                font.family: theme.fontFamily
                font.pixelSize: root.isIndeterminate ? 22 : 30
                font.weight: Font.Medium
                anchors.baseline: unitText.visible ? unitText.baseline : undefined
                anchors.verticalCenter: unitText.visible ? undefined : parent.verticalCenter
            }

            Text {
                id: unitText
                visible: root.readingUnit.length > 0
                text: root.readingUnit
                color: theme.colors.stageMuted
                font.family: theme.fontFamily
                font.pixelSize: 18
                font.weight: Font.Normal
            }
        }
    }

    // Compact row layout: right-aligned readout above a thin rail.
    Column {
        visible: !root.featured
        anchors.fill: parent
        spacing: 8

        Text {
            anchors.right: parent.right
            text: root.readingUnit.length > 0 ? (root.readingNumber + " " + root.readingUnit) : root.readingNumber
            color: theme.colors.stagePaper
            font.family: theme.fontFamily
            font.pixelSize: root.isIndeterminate ? 18 : 22
            font.weight: Font.Medium
        }

        Rectangle {
            id: rowTrack
            width: parent.width
            height: 2
            radius: 1
            color: "#4B504D"
            clip: root.isIndeterminate

            Rectangle {
                visible: !root.isIndeterminate
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * root.clampedRatio
                color: root.accentColor
                Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                id: rowScanBar
                visible: root.isIndeterminate
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * 0.28
                color: root.accentColor

                SequentialAnimation on x {
                    running: rowScanBar.visible && root.visible && root.animateActive
                    loops: Animation.Infinite
                    NumberAnimation {
                        from: 0
                        to: Math.max(0, rowTrack.width - rowScanBar.width)
                        duration: 1500
                        easing.type: Easing.InOutSine
                    }
                    NumberAnimation {
                        from: Math.max(0, rowTrack.width - rowScanBar.width)
                        to: 0
                        duration: 1500
                        easing.type: Easing.InOutSine
                    }
                }
            }
        }
    }
}
