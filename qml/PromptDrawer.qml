import QtQuick

// The global prompt drawer (全局弹窗), ported from edge-front2's
// NotificationDrawer + GlobalPromptDrawer: a full-width panel sliding down
// from the top edge over a dimmed page, with one of two chrome gradients
// (teal 首页弹窗, amber 需要审批的弹窗), the hero art, the headline, a
// content slot (attachments / body / summary pill), and up to two footer
// actions floating near the bottom.
//
// One instance per slot (ambient / keygen / authorization) is hosted by
// PromptLayer.qml; the data is a map from src/PromptStore.h.
//
// The drawer chrome lives inside AppShell's rotatedRoot like the display test
// overlay: anything above the window's own Overlay would render sideways on
// the panel.
Item {
    id: root

    anchors.fill: parent

    // A map from PromptStore ({} when the slot is empty).
    property var prompt: ({})

    readonly property var p: prompt && prompt.id !== undefined ? prompt : ({})
    readonly property bool active: prompt !== undefined && prompt !== null
                                   && prompt.id !== undefined && prompt.id !== ""
    visible: active

    readonly property bool alert: p.tone === "alert"
    readonly property bool hasActions: p.actions !== undefined && p.actions.length > 0
    readonly property bool hasAttachments: p.attachments !== undefined
                                           && p.attachments.length > 0
    readonly property bool hasBody: p.body !== undefined && p.body.length > 0
    readonly property bool hasSummary: p.summary !== undefined && p.summary.length > 0
    readonly property bool hasContent: hasAttachments || hasBody || hasSummary
    readonly property bool hasCountdown: p.countdownTo !== undefined && p.countdownTo > 0
    // A result prompt with nothing below the headline sits taller and tighter.
    readonly property bool bare: !alert && !hasActions
    readonly property bool showMascot: p.mascot === true && !attachmentsExpanded

    property bool attachmentsExpanded: false
    property double nowMs: 0
    // Identity of the prompt currently shown: a content update in place (the
    // keygen prompt flipping to its resolved wording) must not replay the
    // entrance; a new prompt (new id) must.
    property string shownId: ""

    // The 首页弹窗 chrome: a dark-teal core lifting to a medium teal at the
    // top and a paler teal along the bottom (from the Figma artwork, the same
    // stops as edge-front2's _infoTokens).
    readonly property Gradient infoGradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: "#FF0C6566" }
        GradientStop { position: 0.18; color: "#FF075052" }
        GradientStop { position: 0.48; color: "#FF0B4A4C" }
        GradientStop { position: 0.78; color: "#FF154E4E" }
        GradientStop { position: 1.0; color: "#FF2C5E5E" }
    }

    // The 需要审批的弹窗 chrome: near-black at the top deepening into a bright
    // amber at the bottom edge.
    readonly property Gradient alertGradient: Gradient {
        orientation: Gradient.Vertical
        GradientStop { position: 0.0; color: "#FF150803" }
        GradientStop { position: 0.30; color: "#FF4A1803" }
        GradientStop { position: 0.58; color: "#FF7A2702" }
        GradientStop { position: 0.84; color: "#FFA83602" }
        GradientStop { position: 1.0; color: "#FFC65E2C" }
    }

    readonly property color accentColor: alert ? theme.colors.promptApprove : theme.colors.accent

    onPromptChanged: {
        // Dev previews can ask for the expanded list (`infoManyExpanded`);
        // otherwise a new prompt always starts collapsed. Read `prompt`, not
        // `p`: inside this handler the derived binding may still hold the
        // previous map.
        attachmentsExpanded = prompt !== undefined && prompt !== null
                              && prompt.expanded === true
        nowMs = Date.now()
        const newId = (prompt && prompt.id !== undefined) ? prompt.id : ""
        if (newId !== shownId) {
            shownId = newId
            if (active) {
                chrome.y = -root.height
                enter.restart()
            }
        }
    }

    function countdownText() {
        const remain = Math.ceil((p.countdownTo - nowMs) / 1000)
        if (!(remain > 0))
            return "00:00"
        const minutes = Math.floor(remain / 60)
        const seconds = remain % 60
        return (minutes < 10 ? "0" : "") + minutes + ":"
               + (seconds < 10 ? "0" : "") + seconds
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.active && root.hasCountdown
        onTriggered: root.nowMs = Date.now()
    }

    ParallelAnimation {
        id: enter
        NumberAnimation {
            target: chrome
            property: "y"
            from: -root.height
            to: 0
            duration: 340
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: actionRow
            property: "opacity"
            from: 0
            to: 1
            duration: 340
            easing.type: Easing.OutCubic
        }
    }

    // The mascot peeks up from the bottom edge under a bare result prompt.
    Image {
        visible: root.showMascot
        source: promptMascotUrl
        width: 360
        fillMode: Image.PreserveAspectFit
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -130
        opacity: root.showMascot ? 1 : 0
        z: 0
    }

    Item {
        id: chrome
        width: parent.width
        // childrenRect, not implicitHeight: on the device (qmlcachegen build)
        // the positioner's implicitHeight lagged a child that settled after the
        // first layout, so the chrome stopped above the summary pill / body and
        // let the page show through behind it. childrenRect follows the
        // children's actual geometry.
        height: contentColumn.childrenRect.height + 110 + (root.bare ? 40 : 96)
        y: 0
        z: 1

        Behavior on height {
            NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
        }

        Rectangle {
            anchors.fill: parent
            bottomLeftRadius: 64
            bottomRightRadius: 64
            gradient: root.infoGradient
        }

        Rectangle {
            anchors.fill: parent
            visible: root.alert
            bottomLeftRadius: 64
            bottomRightRadius: 64
            gradient: root.alertGradient
        }

        // A soft wash lifting the rounded bottom edge.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 220
            bottomLeftRadius: 64
            bottomRightRadius: 64
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop {
                    position: 1.0
                    color: root.alert ? "#66E08A3C" : "#73B2C4C4"
                }
            }
        }

        Column {
            id: contentColumn
            x: 56
            y: 110
            width: parent.width - 112
            spacing: 0

            Image {
                width: parent.width
                height: root.bare ? 218 : 200
                source: root.alert ? promptAlertHeroUrl : promptInfoHeroUrl
                fillMode: Image.PreserveAspectFit
                sourceSize.height: root.bare ? 218 : 200
            }

            Item { width: 1; height: 52 }

            Item {
                id: titleWrap
                width: parent.width
                height: titleText.height

                // Paint solid white rather than the Figma edge fade: masking
                // the headline (MultiEffect + a gradient mask, the way the
                // carousel rounds its cards) renders it blank on this Qt
                // build, seen in the offscreen run. Front2 drops the fade the
                // same way for titles carrying an emoji.
                Text {
                    id: titleText
                    width: parent.width
                    text: root.p.title !== undefined ? root.p.title : ""
                    color: theme.colors.text
                    font.pixelSize: 62
                    font.weight: Font.Bold
                    font.letterSpacing: -1
                    lineHeight: 65
                    lineHeightMode: Text.FixedHeight
                    // Qt pads the implicit height beyond the fixed line box,
                    // which pushed everything below it down ~25 px; front2's
                    // 1.04 line height is exactly the box.
                    height: 65 * Math.max(1, lineCount)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }
            }

            Item { width: 1; height: 36; visible: root.hasContent }

            PromptAttachments {
                width: parent.width
                visible: root.hasAttachments
                attachments: root.hasAttachments ? root.p.attachments : []
                expanded: root.attachmentsExpanded
                onToggleRequested: root.attachmentsExpanded = !root.attachmentsExpanded
            }

            Text {
                width: parent.width
                visible: !root.hasAttachments && root.hasBody
                text: root.p.body !== undefined ? root.p.body : ""
                color: theme.colors.text
                font.pixelSize: 28
                lineHeightMode: Text.ProportionalHeight
                lineHeight: 1.4
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                maximumLineCount: root.p.bodyMaxLines !== undefined ? root.p.bodyMaxLines : 2
                elide: Text.ElideRight
            }

            PromptSummaryPill {
                width: parent.width
                visible: !root.hasAttachments && !root.hasBody && root.hasSummary
                text: root.hasSummary ? root.p.summary : ""
                leading: root.p.summaryIcon !== undefined ? root.p.summaryIcon : ""
                trailing: root.alert ? "eye" : ""
            }

            Item { width: 1; height: 28; visible: root.hasCountdown }

            Text {
                visible: root.hasCountdown
                width: parent.width
                text: root.countdownText()
                color: theme.colors.text
                font.pixelSize: 44
                font.weight: Font.DemiBold
                font.letterSpacing: 2
                horizontalAlignment: Text.AlignHCenter
            }
        }

        // The drawer consumes taps, so a tap on its surface never reaches the
        // scrim behind it.
        MouseArea {
            anchors.fill: parent
        }
    }

    Row {
        id: actionRow
        z: 2
        visible: root.hasActions
        spacing: 24
        anchors.horizontalCenter: parent.horizontalCenter
        y: (root.height - height) / 2 + 0.74 * (root.height - height) / 2

        Repeater {
            model: root.hasActions ? root.p.actions : []
            delegate: PromptActionButton {
                required property var modelData
                width: root.p.actions.length === 1 ? 574 : (574 - 24) / 2
                label: modelData.label !== undefined ? modelData.label : ""
                primary: modelData.primary === true
                accent: root.accentColor
                onClicked: promptStore.activate(modelData.id)
            }
        }
    }
}
