import QtQuick
import QtQuick.Effects
import EdgeFrontQt.Core

// The home page, laid out like edge-front2's `lib/pages/home/home_page.dart`:
// a large 13:40 clock, the artwork carousel, and the suggestion / scheduled
// task cards underneath, over a scrollable feed. The 3D mascot takes the
// place of front2's 220 x 220 robot picture in the top-right corner; tapping
// it expands smoothly into full-screen mode with the seven touch zones and
// wall-phone call interaction, while the five-taps-within-1.5s hidden entry
// into the developer menu lives on AppHeader's DevicePill.
//
// Not here yet, deliberately (their destination pages do not exist in this
// app): the horizontal swipe into plan/calendar, the vertical swipes into
// commitment/away, and the "start a new conversation" voice CTA. The carousel
// and the cards are real; the feeds are `/agenda/list` and `/suggestion/list`
// through src/HomeStore.h, which also carries the 12h/24h clock preference
// from `/settings/display`.
//
// The model, its lights and its camera are MascotScene.qml; which clip plays
// is decided by `mascot` (src/MascotDirector.h). AppShell.qml keeps this page
// alive for the life of the app and only hides it under other pages, so
// coming back does not load the model again.
Item {
    id: root

    // Reserved top band for AppShell's shared AppHeader while in normal home
    // mode. When `mascotFullscreen` is true, the mascot smoothly expands
    // across the entire 1240 x 1080 root (including this band) without
    // reloading the 3D model or interrupting the active animation clip.
    property real topInset: 0
    property bool mascotFullscreen: initialMascotFullscreen
    // Unattended screenshot preview flag (EDGE_KIOSK_WALL_CALL=1); cleared on
    // user tap so interactive clicks always drive real VoiceCallStore calls.
    property bool wallCallPreview: initialMascotFullscreen && initialWallCallActive
    // Brief notice flag shown under the wall phone when the user hangs up
    // while an Agent task is still running in the background (text is resolved
    // reactively via i18n.homeHangupNotice so live locale switches update it).
    property bool hangupNoticeActive: false
    // Continuous 0 (home slot) -> 1 (full-screen) transition driver.
    property real fullscreenProgress: initialMascotFullscreen ? 1.0 : 0.0
    // True throughout the opening/closing flight so the View3D keeps a fixed
    // 1240 x 1080 backing FBO and animates via a pure GPU 2D transform
    // instead of reallocating the MSAA render target every frame.
    readonly property bool fullscreenLayerActive: root.mascotFullscreen || root.fullscreenProgress > 0.001
    // Coordinated opacity & reveal ramps:
    //  - Home feed & AppHeader recede swiftly during the first 55% of travel.
    //  - Back arrow fades in during the last 55%.
    //  - Wall phone (2D dock + GPU cord + 3D handset) slides in as one opaque
    //    unit from off-screen right during the last 45% (0.55 -> 1.0) so the
    //    3D glTF Opaque material never pops/flashes between alpha passes.
    //  - 3D floor glow blooms softly after the mascot clears the top-right corner.
    readonly property real homeUiOpacity: Math.max(0.0, Math.min(1.0, 1.0 - root.fullscreenProgress / 0.55))
    readonly property real fullscreenBackdropOpacity: Math.max(0.0, Math.min(1.0, root.fullscreenProgress / 0.65))
    readonly property real fullscreenControlsOpacity: Math.max(0.0, Math.min(1.0, (root.fullscreenProgress - 0.45) / 0.55))
    readonly property real wallPhoneSlideProgress: Math.max(0.0, Math.min(1.0, (root.fullscreenProgress - 0.55) / 0.45))
    readonly property real wallPhoneSlideX: 460.0 * (1.0 - root.wallPhoneSlideProgress)
    readonly property bool wallPhoneVisible: root.fullscreenLayerActive && root.wallPhoneSlideProgress > 0.001
    readonly property real fullscreenFloorOpacity: Math.max(0.0, Math.min(1.0, (root.fullscreenProgress - 0.35) / 0.65))

    readonly property int mascotSlotSize: 220
    readonly property int mascotSlotTopMargin: 12
    readonly property int mascotSlotRightMargin: 24

    // Hero transform anchors matching Vio's exact visual size & body centre
    // in the 220 x 220 home slot (camera 4.00 / 0.92 / -3 deg) to its render
    // inside the 1240 x 1080 full-screen View3D (camera 5.10 / 1.10 / -5.7 deg)
    // so frame 0 of the zoom has zero size or position jump.
    readonly property real heroStartScale: root.height > 0
                                           ? (root.mascotSlotSize / root.height) * (5.10 / 4.00)
                                           : 0.26
    readonly property real heroSlotCenterX: root.width - root.mascotSlotRightMargin - root.mascotSlotSize * 0.5
    readonly property real heroSlotCenterY: root.topInset + root.mascotSlotTopMargin + root.mascotSlotSize * 0.5 - 7.8
    readonly property real heroFsCenterX: root.width * 0.5
    readonly property real heroFsCenterY: root.height * 0.5 - root.height * (69.8 / 1080.0)
    readonly property real heroStartTx: root.heroSlotCenterX - root.heroFsCenterX * root.heroStartScale
    readonly property real heroStartTy: root.heroSlotCenterY - root.heroFsCenterY * root.heroStartScale
    readonly property real heroScale: root.heroStartScale + (1.0 - root.heroStartScale) * root.fullscreenProgress
    readonly property real heroTx: root.heroStartTx * (1.0 - root.fullscreenProgress)
    readonly property real heroTy: root.heroStartTy * (1.0 - root.fullscreenProgress)

    NumberAnimation {
        id: fullscreenTransition
        target: root
        property: "fullscreenProgress"
        duration: root.mascotFullscreen ? 480 : 380
        easing.type: root.mascotFullscreen ? Easing.OutQuart : Easing.InOutCubic
    }

    onMascotFullscreenChanged: {
        fullscreenTransition.stop()
        if (!root.visible) {
            root.fullscreenProgress = root.mascotFullscreen ? 1.0 : 0.0
            return
        }
        fullscreenTransition.to = root.mascotFullscreen ? 1.0 : 0.0
        fullscreenTransition.start()
    }

    // Clock --------------------------------------------------------------
    // Ticked once a second rather than bound to a Qt time source: the
    // display is a wall clock, and this is the same 1 s timer front2 uses.
    property var now: new Date()
    readonly property bool twelveHour: homeStore.timeFormat === "12h"
    readonly property string clockText: {
        const h = root.twelveHour ? (root.now.getHours() % 12 || 12) : root.now.getHours()
        return (root.twelveHour ? h : root.pad2(h)) + ":" + root.pad2(root.now.getMinutes())
    }
    readonly property string secondsText: root.pad2(root.now.getSeconds())
    readonly property string periodText: root.now.getHours() < 12 ? "AM" : "PM"

    function pad2(value) {
        return value < 10 ? "0" + value : "" + value
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    // Card feeds ---------------------------------------------------------
    // Same projection as front2's HomeStore: an executed one-shot is done
    // and drops off the home; upcoming enabled tasks sort soonest-first;
    // when nothing is upcoming the full list stands in so the home is not
    // blank. The suggestion list is newest-first, so the first row is the
    // one card.
    readonly property var latestSuggestion: homeStore.suggestions.length > 0
                                            ? homeStore.suggestions[0] : null

    readonly property var nextTasks: {
        const all = homeStore.tasks || []
        const visible = []
        for (let i = 0; i < all.length; ++i) {
            const task = all[i]
            if (task.scheduleType === "once" && task.lastRunMs > 0)
                continue
            visible.push(task)
        }
        const upcoming = []
        for (let i = 0; i < visible.length; ++i) {
            const task = visible[i]
            if (task.enabled && task.fireTimeMs > 0)
                upcoming.push(task)
        }
        upcoming.sort(function (a, b) { return a.fireTimeMs - b.fireTimeMs })
        return upcoming.length > 0 ? upcoming : visible
    }

    // front2's `_fireText`: Today/Tomorrow + HH:MM, else "Mon D HH:MM" / "M月D日 HH:MM".
    function fireText(ms, isZh) {
        if (!ms)
            return i18n.homeNoUpcomingRun
        const when = new Date(ms)
        const nowDate = new Date()
        const today = new Date(nowDate.getFullYear(), nowDate.getMonth(), nowDate.getDate())
        const day = new Date(when.getFullYear(), when.getMonth(), when.getDate())
        const clock = root.pad2(when.getHours()) + ":" + root.pad2(when.getMinutes())
        const days = Math.round((day - today) / 86400000)
        if (days === 0)
            return i18n.homeToday + " " + clock
        if (days === 1)
            return i18n.homeTomorrow + " " + clock
        if (isZh)
            return (when.getMonth() + 1) + "月" + when.getDate() + "日 " + clock
        const months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return months[when.getMonth()] + " " + when.getDate() + " " + clock
    }

    // Mascot director ----------------------------------------------------
    // The director times the clips itself, so it has to know when there is
    // something on screen to time: the model is loaded and this page is the
    // one showing.
    readonly property bool onStage: visible && scene.loadState === "ready"
    property bool welcomed: false

    onOnStageChanged: {
        if (onStage) {
            mascot.stageAttached(scene.clips.clipNames, scene.clips.clipDurations)
            if (!welcomed) {
                welcomed = true
                mascot.cue(Mascot.Welcome)
            }
        } else {
            mascot.stageDetached()
            if (scene.loadState !== "ready")
                welcomed = false
        }
    }
    onVisibleChanged: {
        if (!visible) {
            if (root.mascotFullscreen)
                root.exitMascotFullscreen()
            fullscreenTransition.stop()
            scene.clips.stop()
            wallMotion.resetVisuals()
            root.mascotFullscreen = false
            root.fullscreenProgress = 0.0
        }
    }

    Connections {
        target: mascot
        function onDirective(clip, loop, fadeMs) { scene.playClip(clip, loop, fadeMs) }
    }
    Connections {
        target: scene.clips
        // A model that finishes loading while this page is hidden starts
        // its first clip all the same (ClipPlayer::attach).
        function onClipNamesChanged() {
            if (!root.visible)
                scene.clips.stop()
        }
    }

    // Wall-phone call choreography bound to the real full-duplex realtime
    // voice session (`voiceCall`):
    //  - Picking up the handset starts `/audio/realtime/start` and lifts the
    //    3D receiver; live `realtime:state` events then drive Vio's real
    //    conversation clips via MascotInputs (`Mascot.Conversation` outranks
    //    `Mascot.LocalCall`, which remains as fallback for preview/offline).
    //  - Hanging up — or exiting fullscreen — stops `/audio/realtime/stop` and
    //    docks the 3D receiver.
    WallPhoneMotion {
        id: wallMotion
        // Stay active until the wall phone has slid completely off-screen right
        // on exit so the handset & cord glide smoothly out instead of snapping
        // back to the dock while still visible.
        active: root.visible && (root.mascotFullscreen || root.wallPhoneVisible)
        callActive: voiceCall.active || root.wallCallPreview
        voicePhase: voiceCall.phase
        voiceStalled: voiceCall.stalled
        voiceInputLevel: voiceCall.inputLevel
        voicePlaybackLevel: voiceCall.playbackLevel
        scene: scene
        stageWidth: root.width
        stageHeight: root.height
        slideOffsetX: root.wallPhoneSlideX
        onSeatedChangedByUser: function (nowSeated) {
            if (nowSeated && root.mascotFullscreen)
                mascot.set(Mascot.LocalCall)
            else
                mascot.clear(Mascot.LocalCall)
        }
    }

    // In-place ListModel synchronized by sessionId so AgentTaskCard delegates
    // survive step/progress updates without restarting pulse or bar animations.
    ListModel {
        id: agentTaskModel
    }

    function syncAgentTaskModel() {
        const list = taskSessionStore.sessions || []
        const wantedIds = {}
        for (let i = 0; i < list.length; ++i)
            wantedIds[list[i].sessionId] = true
        for (let i = agentTaskModel.count - 1; i >= 0; --i) {
            if (!wantedIds[agentTaskModel.get(i).sessionId])
                agentTaskModel.remove(i)
        }
        for (let i = 0; i < list.length; ++i) {
            const item = list[i]
            const row = {
                sessionId: item.sessionId || "",
                title: item.title || "",
                totalSteps: item.totalSteps || 0,
                completedSteps: item.completedSteps || 0,
                progress: item.progress || 0.0,
                currentStepNumber: item.currentStepNumber || 0,
                currentStepTitle: item.currentStepTitle || "",
                currentStepDetail: item.currentStepDetail || "",
                isBusy: item.isBusy !== false
            }
            let existing = -1
            for (let j = 0; j < agentTaskModel.count; ++j) {
                if (agentTaskModel.get(j).sessionId === row.sessionId) {
                    existing = j
                    break
                }
            }
            if (existing >= 0) {
                if (existing !== i)
                    agentTaskModel.move(existing, i, 1)
                agentTaskModel.set(i, row)
            } else {
                agentTaskModel.insert(i, row)
            }
        }
    }

    Connections {
        target: taskSessionStore
        function onSessionsChanged() { root.syncAgentTaskModel() }
    }

    Component.onCompleted: {
        root.syncAgentTaskModel()
        if (root.mascotFullscreen && (voiceCall.active || root.wallCallPreview))
            wallMotion.snapToConnected()
    }

    function enterMascotFullscreen() {
        root.mascotFullscreen = true
    }

    Timer {
        id: hangupNoticeTimer
        interval: 2800
        repeat: false
        onTriggered: root.hangupNoticeActive = false
    }

    function openTaskStage(sessionId) {
        taskSessionStore.selectedSessionId = sessionId || ""
        nav.push("TaskStagePage.qml")
    }

    function openCommitmentLedger() {
        nav.push("CommitmentPage.qml")
    }

    function exitMascotFullscreen() {
        root.wallCallPreview = false
        root.hangupNoticeActive = false
        hangupNoticeTimer.stop()
        mascot.clear(Mascot.LocalCall)
        voiceCall.stopCall()
        if (agentTaskModel.count > 0)
            feed.contentY = 0
        root.mascotFullscreen = false
    }

    function toggleWallCall() {
        if (!root.mascotFullscreen || root.fullscreenProgress < 0.85)
            return
        const wasPreviewOnly = root.wallCallPreview && !voiceCall.active
        root.wallCallPreview = false
        if (wasPreviewOnly)
            return
        const hangingUpDuringWork = voiceCall.active
            && (voiceCall.phase === "working" || taskSessionStore.busy)
        voiceCall.toggleCall()
        if (hangingUpDuringWork) {
            root.hangupNoticeActive = true
            hangupNoticeTimer.restart()
        } else {
            root.hangupNoticeActive = false
            hangupNoticeTimer.stop()
        }
    }

    function pointInsideItem(position, item) {
        if (!item.visible || !item.enabled)
            return false
        const local = item.mapFromItem(mascotSlot, position.x, position.y)
        return local.x >= 0 && local.x <= item.width
               && local.y >= 0 && local.y <= item.height
    }

    function handleMascotTap(position) {
        if (!root.mascotFullscreen) {
            if (!root.fullscreenLayerActive)
                root.enterMascotFullscreen()
            return
        }
        if (root.fullscreenProgress < 0.85)
            return

        // Belt-and-suspenders guard in case a stray tap lands inside the
        // back button or wall-phone hit area (whose MouseAreas sit above
        // mascotSlot).
        if (root.pointInsideItem(position, fullscreenBackButton)
                || root.pointInsideItem(position, wallDockHitArea)) {
            return
        }

        if (mascotSlot.width <= 0 || mascotSlot.height <= 0)
            return

        const x = position.x / mascotSlot.width
        const y = position.y / mascotSlot.height
        if (x < 0.34)
            mascot.cue(y < 0.38 ? Mascot.TouchUpperLeft : Mascot.TouchLeft)
        else if (x >= 0.66)
            mascot.cue(y < 0.38 ? Mascot.TouchUpperRight : Mascot.TouchRight)
        else
            mascot.cue(y < 0.34 ? Mascot.TouchUpperMiddle
                       : y >= 0.68 ? Mascot.TouchLowerMiddle : Mascot.TouchMiddle)
    }

    // Feed ---------------------------------------------------------------
    Flickable {
        id: feed
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.topInset
        anchors.bottom: parent.bottom
        opacity: root.homeUiOpacity
        visible: root.homeUiOpacity > 0.001
        enabled: !root.mascotFullscreen && root.fullscreenProgress < 0.05
        clip: true
        contentWidth: width
        contentHeight: content.implicitHeight + theme.spacing.xxl
        boundsBehavior: Flickable.StopAtBounds
        // Scale first around (0.5w, 0.35h), then translate downward in parent
        // coordinates (Qt Quick applies `transform` entries in list order).
        transform: [
            Scale {
                origin.x: feed.width * 0.5
                origin.y: feed.height * 0.35
                xScale: 0.96 + 0.04 * root.homeUiOpacity
                yScale: 0.96 + 0.04 * root.homeUiOpacity
            },
            Translate {
                y: 18.0 * (1.0 - root.homeUiOpacity)
            }
        ]

        Column {
            id: content
            x: theme.spacing.screenHorizontal
            y: theme.spacing.screenTop
            width: feed.width - theme.spacing.screenHorizontal * 2
            spacing: 0

            // Clock: the 160 px digits, the 80 px seconds sitting on their
            // baseline, and - in 12h mode - the AM/PM marker floating above
            // the seconds (front2's `_Clock`).
            Item {
                width: parent.width
                // The design's clock row is exactly the displayLarge font
                // size high (front2's TextStyle height: 1). Text's own
                // implicitHeight keeps Noto's ~1.46 em line box, which
                // would push the carousel ~70 px down; the text block is
                // anchored to the bottom of this fixed row instead.
                height: theme.type.displayLarge.pixelSize

                Text {
                    id: clock
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    text: root.clockText
                    color: theme.colors.text
                    font: theme.type.displayLarge
                    // front2's displayLarge has height: 1, i.e. a line box
                    // the size of the font. Qt's proportional lineHeight
                    // multiplies the font's natural line height instead, so
                    // pin it to the pixel size explicitly - otherwise the
                    // feed sits ~74 px lower than the design.
                    lineHeightMode: Text.FixedHeight
                    lineHeight: font.pixelSize
                }
                Text {
                    id: seconds
                    anchors.left: clock.right
                    anchors.leftMargin: 12
                    anchors.baseline: clock.baseline
                    text: root.secondsText
                    color: theme.colors.text
                    font: theme.type.clockSeconds
                    lineHeightMode: Text.FixedHeight
                    lineHeight: font.pixelSize
                }
                Text {
                    visible: root.twelveHour
                    x: seconds.x
                    y: seconds.y - theme.type.clockPeriod.pixelSize * 0.55
                    text: root.periodText
                    color: theme.colors.text
                    font: theme.type.clockPeriod
                }
            }

            Item { width: 1; height: 22 }

            // Quick navigation pills styled after VioLoop-Box-UI: Task Stage
            // (always reachable) and Proactive Ledger (gated by /todo/status).
            Row {
                id: quickNavRow
                spacing: 16

                Rectangle {
                    height: 48
                    width: tasksEntryRow.implicitWidth + 32
                    radius: 24
                    color: theme.colors.stagePanel
                    border.width: 1
                    border.color: taskSessionStore.busy ? theme.colors.stageWorking : theme.colors.stageRule

                    Row {
                        id: tasksEntryRow
                        anchors.centerIn: parent
                        spacing: 10

                        Rectangle {
                            visible: taskSessionStore.busy
                            width: 10
                            height: 10
                            radius: 5
                            color: theme.colors.stageWorking
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: agentTaskModel.count > 0
                                ? (i18n.homeTasksEntry + " · " + agentTaskModel.count)
                                : i18n.homeTasksEntry
                            color: theme.colors.stagePaper
                            font: theme.type.labelLarge
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "›"
                            color: theme.colors.stageMuted
                            font: theme.type.titleLarge
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.openTaskStage("")
                    }
                }

                Rectangle {
                    visible: commitmentStore.enabled
                    height: 48
                    width: ledgerEntryRow.implicitWidth + 32
                    radius: 24
                    color: theme.colors.stagePanel
                    border.width: 1
                    border.color: theme.colors.stageRule

                    Row {
                        id: ledgerEntryRow
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            text: i18n.homeLedgerEntry
                            color: theme.colors.stagePaper
                            font: theme.type.labelLarge
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "›"
                            color: theme.colors.stageMuted
                            font: theme.type.titleLarge
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.openCommitmentLedger()
                    }
                }
            }

            Item { width: 1; height: 24 }

            // Active / recently completed Agent task cards appear prominently
            // above the static artwork carousel so users returning to HomePage
            // immediately see live execution status without scrolling.
            Column {
                id: agentTasksSection
                width: parent.width
                spacing: 24
                visible: agentTaskModel.count > 0

                Repeater {
                    model: agentTaskModel
                    delegate: AgentTaskCard {
                        width: agentTasksSection.width
                        title: model.title
                        totalSteps: model.totalSteps
                        completedSteps: model.completedSteps
                        progress: model.progress
                        currentStepNumber: model.currentStepNumber
                        currentStepTitle: model.currentStepTitle
                        currentStepDetail: model.currentStepDetail
                        isBusy: model.isBusy
                        animateActive: root.visible && !root.mascotFullscreen
                        onClicked: root.openTaskStage(model.sessionId)
                    }
                }
            }

            Item {
                width: 1
                height: 28
                visible: agentTaskModel.count > 0
            }

            // Carousel: six pages cycling the two artworks, each a
            // 1100 x 446 card clipped to a 42 px rounded rect with a
            // borderSubtle hairline. The rounding is done with a mask
            // (QtQuick.Effects), not Rectangle.clip, which only clips to
            // the bounding rectangle.
            Item {
                id: carousel
                width: parent.width
                height: width * 446 / 1100

                ListView {
                    id: carouselList
                    anchors.fill: parent
                    orientation: ListView.Horizontal
                    snapMode: ListView.SnapOneItem
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    model: 6

                    delegate: Item {
                        width: ListView.view.width
                        height: ListView.view.height

                        Rectangle {
                            id: cardMask
                            anchors.fill: parent
                            radius: theme.radii.carousel
                            visible: false
                            layer.enabled: true
                        }

                        Image {
                            anchors.fill: parent
                            source: index % 2 === 0 ? homeCardTaskUrl : homeCardCaseUrl
                            fillMode: Image.PreserveAspectCrop
                            verticalAlignment: Image.Top
                            layer.enabled: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: cardMask
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: theme.radii.carousel
                            color: "transparent"
                            border.width: 1
                            border.color: theme.colors.borderSubtle
                        }
                    }
                }
            }

            Item { width: 1; height: 28 }

            // Cards. Suggestion and scheduled tasks sit below the carousel.
            Column {
                id: cards
                width: parent.width
                spacing: 28

                TaskCard {
                    visible: root.latestSuggestion !== null
                    width: cards.width
                    title: root.latestSuggestion ? root.latestSuggestion.name : ""
                    dateText: root.latestSuggestion ? root.fireText(root.latestSuggestion.fireTimeMs, i18n.zh) : ""
                    actionLabel: i18n.homeSuggestionAction
                    tagLabel: i18n.homeSuggestionTag
                    actionColor: theme.colors.accent
                    datePillColor: theme.colors.pillNeutral
                }

                Repeater {
                    model: root.nextTasks
                    delegate: TaskCard {
                        width: cards.width
                        title: modelData.name
                        dateText: root.fireText(modelData.fireTimeMs, i18n.zh)
                        actionLabel: i18n.homeScheduledAction
                        tagLabel: i18n.homeScheduledTag
                        actionColor: theme.colors.accentDim
                        datePillColor: theme.colors.pillScrim
                        large: true
                    }
                }
            }
        }
    }

    // Pure-black backdrop behind the expanded mascot so the full 1240 x 1080
    // surface smoothly fades into away mode and blocks stray touches from
    // reaching the receding feed underneath.
    Rectangle {
        id: fullscreenBackdrop
        anchors.fill: parent
        z: 0
        color: theme.colors.awayBackground
        opacity: root.fullscreenBackdropOpacity
        visible: root.fullscreenLayerActive

        MouseArea {
            anchors.fill: parent
        }
    }

    // Back layer of the wall phone: fixed wall plate, glowing call lamp, and
    // helical coiled cord + cyan soundwaves. Stacked BEHIND the transparent 3D
    // MascotScene (which holds both Vio and the real 3D handset) and shares
    // mascotSlot's exact hero zoom transform + wallMotion.slideOffsetX so the
    // 2D base plate, GPU cord, and 3D handset slide in/out as one solid unit
    // with 0 px drift and zero 3D alpha pop.
    Item {
        id: wallPhoneBackLayer
        x: root.heroTx
        y: root.heroTy
        width: root.width
        height: root.height
        transformOrigin: Item.TopLeft
        scale: root.heroScale
        z: 1
        visible: root.wallPhoneVisible

        Item {
            id: wallBaseContainer
            x: wallMotion.visualDockX
            y: wallMotion.dockY
            width: wallMotion.dockWidth
            height: wallMotion.dockHeight

            Image {
                anchors.fill: parent
                source: callWallBaseUrl
                smooth: true
                mipmap: true
            }

            // Soft coral-peach halo + indicator pill from wall.css (.vio-wall-lamp),
            // lit once Vio reaches the handset and throughout the call.
            Rectangle {
                x: parent.width * 0.5993 - 3
                y: parent.height * 0.7629 - 3
                width: parent.width * 0.0648 + 6
                height: Math.max(3, parent.height * 0.0123) + 6
                radius: height / 2
                color: "#55d68575"
                opacity: wallMotion.lampLit ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }

            Rectangle {
                x: parent.width * 0.5993
                y: parent.height * 0.7629
                width: parent.width * 0.0648
                height: Math.max(3, parent.height * 0.0123)
                radius: height / 2
                color: "#eea491"
                opacity: wallMotion.lampLit ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 180 } }
            }
        }

        WallPhoneCordItem {
            id: wallCord
            anchors.fill: parent
            visible: wallPhoneBackLayer.visible
            startX: wallMotion.cordStartX
            startY: wallMotion.cordStartY
            endX: wallMotion.cordEndX
            endY: wallMotion.cordEndY
            startAngleRad: wallMotion.cordAngleRad
            dockWidth: wallMotion.dockWidth
            waveAlpha: wallMotion.waveAlpha
            waveOriginX: wallMotion.waveOriginX
            waveOriginY: wallMotion.waveOriginY
            wavePhase: wallMotion.wavePhase
        }
    }

    // Dual cyan optical ribbon waves emerging behind both sides of Vio's
    // helmet while listening (VioLoop-UI .vio-back-wave), rendered on GPU
    // behind the transparent 3D mascot View3D.
    ListeningWaveItem {
        id: listeningBackWave
        x: root.heroTx
        y: root.heroTy
        width: root.width
        height: root.height
        transformOrigin: Item.TopLeft
        scale: root.heroScale
        z: 0.5
        visible: root.fullscreenLayerActive && wallMotion.listeningPresence > 0.001
        waveOpacity: wallMotion.listeningPresence * root.fullscreenControlsOpacity
        level: wallMotion.smoothedVoiceLevel
        timeSec: wallMotion.hoverClockSec
    }

    // The mascot: in home steady state it sits in front2's 220 x 220 robot
    // slot (low GPU load). When tapped, it switches once to the 1240 x 1080
    // full-screen backing View3D and glides smoothly from the top-right slot
    // to full screen via native `x`/`y` + TopLeft `scale` (p' = scale*p + (x,y)),
    // zero FBO reallocation during the flight and uninterrupted 3D animation.
    Item {
        id: mascotSlot
        z: 2
        x: root.fullscreenLayerActive ? root.heroTx : root.width - root.mascotSlotSize - root.mascotSlotRightMargin
        y: root.fullscreenLayerActive ? root.heroTy : root.topInset + root.mascotSlotTopMargin
        width: root.fullscreenLayerActive ? root.width : root.mascotSlotSize
        height: root.fullscreenLayerActive ? root.height : root.mascotSlotSize
        transformOrigin: Item.TopLeft
        scale: root.fullscreenLayerActive ? root.heroScale : 1.0

        MascotScene {
            id: scene
            anchors.fill: parent
            steadyLamp: mascot.steadyLamp
            // Designer's full-screen framing + floor glow when expanded
            // (matching MascotScene.qml's defaults); closer framing without
            // the floor in the 220 x 220 home slot so the model fills the
            // corner cleanly with margin for moving clips. Transparent in
            // both modes so the wall-phone base and coiled cord composite
            // behind Vio's 3D silhouette in full-screen mode.
            cameraDistance: root.fullscreenLayerActive ? 5.10 : 4.00
            cameraHeight: root.fullscreenLayerActive ? 1.10 : 0.92
            cameraPitch: root.fullscreenLayerActive ? -5.7 : -3
            transparentBackground: true
            showFloor: root.fullscreenLayerActive && root.fullscreenFloorOpacity > 0.001
            floorOpacity: root.fullscreenFloorOpacity
            voicePresence: root.fullscreenLayerActive
                           ? wallMotion.speakingFloorPresence * root.fullscreenControlsOpacity
                           : 0.0
            voiceLevel: wallMotion.smoothedPlaybackLevel
            voicePulse: wallMotion.floorRipplePhase
            rigOffset: root.fullscreenLayerActive
                       ? Qt.vector3d(wallMotion.rigOffset.x * root.fullscreenControlsOpacity,
                                     wallMotion.rigOffset.y * root.fullscreenControlsOpacity,
                                     wallMotion.rigOffset.z * root.fullscreenControlsOpacity)
                       : Qt.vector3d(0, 0, 0)
            rigTiltDeg: root.fullscreenLayerActive
                        ? wallMotion.rigTiltDeg * root.fullscreenControlsOpacity
                        : 0.0
            floorScale: root.fullscreenLayerActive
                        ? 1.0 + (wallMotion.floorScale - 1.0) * root.fullscreenControlsOpacity
                        : 1.0
            showWallHandset: root.wallPhoneVisible
            wallHandsetPosition: wallMotion.handsetPosition
            wallHandsetScale: wallMotion.handsetScale
            wallHandsetYaw: wallMotion.handsetYawDeg
            wallHandsetTilt: wallMotion.handsetTiltDeg
        }

        TapHandler {
            onTapped: function (point) { root.handleMascotTap(point.position) }
        }

        // Text only: the GUI thread is stuck inside the load for most of
        // the wait, so anything animated would sit frozen and look hung.
        Text {
            visible: scene.loadState !== "ready"
            anchors.centerIn: parent
            color: theme.colors.textMuted
            font.pixelSize: root.fullscreenLayerActive ? 32 : 16
            text: scene.loadState === "error" ? i18n.modelLoadFailed : i18n.loadingModel
        }
    }

    // Touch hit target covering both the wall phone base and the in-place
    // hovering 3D handset beside it (kept above mascotSlot at z: 4 and locked
    // to the same hero/slide transform as wallPhoneBackLayer).
    Item {
        id: wallPhoneHitLayer
        x: root.heroTx
        y: root.heroTy
        width: root.width
        height: root.height
        transformOrigin: Item.TopLeft
        scale: root.heroScale
        z: 4
        visible: root.wallPhoneVisible
        enabled: root.mascotFullscreen && root.fullscreenProgress > 0.85

        MouseArea {
            id: wallDockHitArea
            enabled: wallPhoneHitLayer.enabled
            x: wallMotion.visualDockX - 96
            y: wallMotion.dockY - 40
            width: wallMotion.dockWidth + 116
            height: wallMotion.dockHeight + 60
            onClicked: root.toggleWallCall()
        }

        // Subtle status/error hint below the wall phone when starting a
        // realtime voice call fails, the upstream link stalls, or the user
        // hangs up while a background Agent task continues running.
        Rectangle {
            readonly property string noticeText: voiceCall.errorText.length > 0
                                                 ? voiceCall.errorText
                                                 : (voiceCall.stalled
                                                    ? i18n.homeReconnectNotice
                                                    : (root.hangupNoticeActive ? i18n.homeHangupNotice : ""))
            visible: noticeText.length > 0 && root.wallPhoneVisible
            x: Math.min(root.width - width - 32,
                        Math.max(32, wallMotion.visualDockX + wallMotion.dockWidth * 0.5 - width * 0.5))
            y: wallMotion.dockY + wallMotion.dockHeight + 18
            width: Math.min(460, noticeLabel.implicitWidth + 32)
            height: noticeLabel.implicitHeight + 16
            radius: height * 0.5
            color: voiceCall.errorText.length > 0 ? "#cc3a1e1a" : "#cc14282e"
            border.width: 1
            border.color: voiceCall.errorText.length > 0 ? "#99f28b75" : "#8062e0ee"

            Text {
                id: noticeLabel
                anchors.centerIn: parent
                width: Math.min(implicitWidth, 428)
                text: parent.noticeText
                color: theme.colors.text
                font.pixelSize: 22
                elide: Text.ElideRight
            }
        }
    }

    // Top-left back button in full-screen mascot mode. Placed above mascotSlot
    // and the phone hit layer so its MouseArea intercepts touches cleanly;
    // transition fade lives on the wrapper so BackArrowButton keeps its own
    // pressed-state opacity feedback.
    Item {
        id: fullscreenBackWrapper
        z: 5
        anchors.left: parent.left
        anchors.leftMargin: 48
        anchors.top: parent.top
        anchors.topMargin: 48
        width: fullscreenBackButton.width
        height: fullscreenBackButton.height
        opacity: root.fullscreenControlsOpacity
        visible: root.fullscreenControlsOpacity > 0.001
        transform: Translate {
            x: -16.0 * (1.0 - root.fullscreenControlsOpacity)
        }

        BackArrowButton {
            id: fullscreenBackButton
            enabled: root.mascotFullscreen
            onClicked: root.exitMascotFullscreen()
        }
    }

    // Edge-swipe shortcuts matching the retained product pages (right edge
    // swipe-left -> TaskStagePage; bottom edge swipe-up -> CommitmentPage when
    // enabled). DragHandler grabs only after an intentional drag past threshold
    // so ordinary taps and feed scrolls in the edge bands are never swallowed.
    Item {
        id: rightEdgeSwipe
        z: 2
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.topInset + root.mascotSlotSize + 24
        anchors.bottom: parent.bottom
        width: 56

        DragHandler {
            target: null
            enabled: !root.mascotFullscreen && root.fullscreenProgress < 0.05
            yAxis.enabled: false
            dragThreshold: 24
            onActiveChanged: {
                if (!active) {
                    const dx = centroid.position.x - centroid.pressPosition.x
                    const dy = centroid.position.y - centroid.pressPosition.y
                    if (dx < -48 && Math.abs(dx) > Math.abs(dy) * 1.4)
                        root.openTaskStage("")
                }
            }
        }
    }

    Item {
        id: bottomEdgeSwipe
        z: 2
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 56

        DragHandler {
            target: null
            enabled: commitmentStore.enabled && !root.mascotFullscreen && root.fullscreenProgress < 0.05
            xAxis.enabled: false
            dragThreshold: 24
            onActiveChanged: {
                if (!active) {
                    const dx = centroid.position.x - centroid.pressPosition.x
                    const dy = centroid.position.y - centroid.pressPosition.y
                    if (dy < -48 && Math.abs(dy) > Math.abs(dx) * 1.4)
                        root.openCommitmentLedger()
                }
            }
        }
    }

    // The performance readout only appears while a recording is running.
    // Its one-second timer is what feeds perfRecorder, so this doubles as
    // the recorder's heartbeat; with no recording there is nothing to show
    // and nothing to measure.
    PerfOverlay {
        z: 6
        visible: perfRecorder.file.length > 0
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        clipName: scene.clips.currentClip
        paused: scene.clips.paused
    }
}
