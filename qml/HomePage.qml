import QtQuick
import EdgeFrontQt.Core

// Redesigned HomePage combining Plan 2 (Editorial Date Above + 148px Big Clock)
// with a strictly non-scrollable single-screen 1080x1080 layout (Plan 1):
//  - Ultra-slim status bar in AppHeader (`topInset`);
//  - Upper Hero Stage (`304px`): editorial date row (`12月9日 | 周三`) above a
//    crisp 148px clock on the left, live 3D MascotScene + wall-phone shortcut
//    on the right;
//  - Middle Recessed Glass Proactive Action Card (`52px` headline, `30px` body,
//    `78px` mint pill CTA + `台账 ›`);
//  - Bottom Schedule Messages Strip (`30px` label, `44px` headline, 1-line
//    preview + `›` to open fullscreen `ScheduleNoticeOverlay`, OR unconfigured
//    setup prompt). Zero vertical scrolling on HomePage.
Item {
    id: root

    property real topInset: 76
    property bool mascotFullscreen: initialMascotFullscreen
    property bool wallCallPreview: initialMascotFullscreen && initialWallCallActive
    property bool hangupNoticeActive: false
    property bool helperSetupModalOpen: false
    property bool scheduleReaderOpen: false
    property bool scheduleReaderReviewMode: false
    property var scheduleReviewNoticeSnapshot: null
    property string scheduleReviewAccountId: ""
    property bool homeStartedCall: false
    property bool callExistedBeforeFullscreen: false
    property string scheduleReaderNoticeId: ""
    property string activeChatTitle: ""

    // Live wall clock for the Hero Clock (respects 12h / 24h setting).
    property var now: new Date()
    readonly property bool twelveHour: homeStore.timeFormat === "12h"
    readonly property string clockHoursText: {
        const h = root.twelveHour ? (root.now.getHours() % 12 || 12) : root.now.getHours()
        return root.twelveHour ? ("" + h) : (h < 10 ? ("0" + h) : ("" + h))
    }
    readonly property string clockMinutesText: {
        const m = root.now.getMinutes()
        return m < 10 ? ("0" + m) : ("" + m)
    }
    readonly property string periodText: root.now.getHours() < 12 ? "AM" : "PM"
    readonly property string clockDateOnlyText: i18n.formatClockDateOnly(root.now)
    readonly property string clockWeekdayText: i18n.formatClockWeekday(root.now)

    Timer {
        interval: 1000
        repeat: true
        running: root.visible
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    property real fullscreenProgress: initialMascotFullscreen ? 1.0 : 0.0
    readonly property bool fullscreenLayerActive: root.mascotFullscreen || root.fullscreenProgress > 0.001

    readonly property real homeUiOpacity: Math.max(0.0, Math.min(1.0, 1.0 - root.fullscreenProgress / 0.55))
    readonly property real fullscreenBackdropOpacity: Math.max(0.0, Math.min(1.0, root.fullscreenProgress / 0.65))
    readonly property real fullscreenControlsOpacity: Math.max(0.0, Math.min(1.0, (root.fullscreenProgress - 0.45) / 0.55))
    readonly property real wallPhoneSlideProgress: Math.max(0.0, Math.min(1.0, (root.fullscreenProgress - 0.55) / 0.45))
    readonly property real wallPhoneSlideX: 460.0 * (1.0 - root.wallPhoneSlideProgress)
    readonly property bool wallPhoneVisible: root.fullscreenLayerActive && root.wallPhoneSlideProgress > 0.001
    readonly property real fullscreenFloorOpacity: Math.max(0.0, Math.min(1.0, (root.fullscreenProgress - 0.35) / 0.65))

    // Upper Hero Stage geometry: Plan 2 date-above-clock on the left, 3D Vio +
    // wall-phone shortcut on the right, visually centered on the same axis
    // above the UX-proportioned proactive card.
    readonly property int homeGutter: 56
    readonly property int heroStageHeight: 316
    readonly property int mascotSlotSize: 324
    readonly property real mascotSlotRestX: root.width - root.homeGutter - root.mascotSlotSize - 134
    readonly property real mascotSlotRestY: root.topInset - 2

    // Smooth GPU 2D hero transform from the resting home slot to full screen.
    readonly property real heroStartScale: root.height > 0
                                           ? (root.mascotSlotSize / root.height) * (5.10 / 4.00)
                                           : 0.45
    readonly property real heroSlotCenterX: root.mascotSlotRestX + root.mascotSlotSize * 0.5
    readonly property real heroSlotCenterY: root.mascotSlotRestY + root.mascotSlotSize * 0.5 - 12.0
    readonly property real heroFsCenterX: root.width * 0.5
    readonly property real heroFsCenterY: root.height * 0.5 - root.height * (69.8 / 1080.0)
    readonly property real heroStartTx: root.heroSlotCenterX - root.heroFsCenterX * root.heroStartScale
    readonly property real heroStartTy: root.heroSlotCenterY - root.heroFsCenterY * root.heroStartScale
    readonly property real heroScale: root.heroStartScale + (1.0 - root.heroStartScale) * root.fullscreenProgress
    readonly property real heroTx: root.heroStartTx * (1.0 - root.fullscreenProgress)
    readonly property real heroTy: root.heroStartTy * (1.0 - root.fullscreenProgress)

    // Hero priority model (aligned with VioLoop-Box-UI proactive-home.js):
    //   1. Active PC workflow/activity offer (`offer`, live desktop source)
    //   2. Freshest ready TabTab reply/file draft (`reply`)
    //   3. Live running Agent task (`task`, busy)
    //   4. Recent device-side proactive result (`offer`, `source === "device_proactive"`)
    //   5. Recently completed/retained Agent task card (`task`, idle)
    //   6. Standing invitation (`invitation`) — always available to start voice call
    readonly property var liveOffer: homeFeedStore.hasOffer ? homeFeedStore.offer : null
    readonly property bool offerIsDeviceProactive: root.liveOffer !== null && root.liveOffer.source === "device_proactive"
    readonly property var liveReply: homeFeedStore.hasReadyDraft ? homeFeedStore.topReadyDraft : null
    readonly property var primaryTask: (taskSessionStore.sessions && taskSessionStore.sessions.length > 0)
                                       ? taskSessionStore.sessions[0] : null
    readonly property bool hasRunningPrimaryTask: root.primaryTask !== null
        && (root.primaryTask.isBusy !== false || root.primaryTask.isWaiting === true)
    readonly property bool isWaitingPrimaryTask: root.heroMode === "task"
        && root.primaryTask !== null && root.primaryTask.isWaiting === true

    readonly property string heroMode: {
        if (root.liveOffer !== null && !root.offerIsDeviceProactive)
            return "offer"
        if (root.liveReply !== null)
            return "reply"
        if (root.hasRunningPrimaryTask)
            return "task"
        if (root.liveOffer !== null)
            return "offer"
        if (root.primaryTask !== null)
            return "task"
        return "invitation"
    }

    readonly property bool chatReaderOpen: homeFeedStore.activeChatId.length > 0
    readonly property bool modalOverlayOpen: root.chatReaderOpen || root.helperSetupModalOpen || root.scheduleReaderOpen
    // Full-bleed detail readers (ScheduleNoticeOverlay, chatReaderOverlay) keep
    // AppHeader visible just like HomePage and CommitmentPage; only the dimmed
    // scrim modal hides the header bar.
    readonly property bool hideHeaderChrome: root.helperSetupModalOpen
    readonly property string offerStatus: root.liveOffer ? (root.liveOffer.status || "offer") : ""
    readonly property bool offerAcceptPending: root.heroMode === "offer"
        && ((homeFeedStore.offerActionPending && homeFeedStore.offerActionName === "accept")
            || root.offerStatus === "pending")
    readonly property bool offerDismissPending: root.heroMode === "offer"
        && homeFeedStore.offerActionPending && homeFeedStore.offerActionName === "dismiss"
    readonly property bool offerAcceptBlocked: root.heroMode === "offer"
        && (homeFeedStore.offerActionPending || root.offerStatus === "pending")
    readonly property bool offerAcceptFailed: root.heroMode === "offer"
        && (root.offerStatus === "error"
            || (homeFeedStore.offerActionError.length > 0
                && homeFeedStore.offerActionErrorAction !== "dismiss"))
    readonly property bool offerAwaitingChoice: root.heroMode === "offer"
        && !root.offerIsDeviceProactive
        && !root.offerAcceptPending
        && (root.offerStatus === "offer" || root.offerStatus === "error")

    readonly property bool offerCanDismiss: root.offerAwaitingChoice
        || (root.heroMode === "offer"
            && root.offerStatus === "submitted"
            && !root.offerIsDeviceProactive
            && !root.offerAcceptPending
            && root.liveOffer !== null
            && root.liveOffer.source === "activity"
            && root.liveOffer.dismissLabel
            && root.liveOffer.dismissLabel.length > 0)

    readonly property color heroAccent: {
        if (root.heroMode === "offer") {
            if (homeFeedStore.offerActionPending || root.offerStatus === "pending")
                return theme.colors.stageWorking
            if (root.offerStatus === "error" || homeFeedStore.offerActionError.length > 0)
                return theme.colors.stageError
            if (root.offerStatus === "submitted")
                return theme.colors.stageReady
            return "#81D8D7"
        }
        if (root.heroMode === "task") {
            const st = root.primaryTask ? (root.primaryTask.status || "running") : "running"
            if (st === "done")
                return theme.colors.stageReady
            if (st === "error")
                return theme.colors.stageError
            if (st === "waiting_reply" || st === "approval")
                return theme.colors.stageAttention
            return theme.colors.stageWorking
        }
        if (root.heroMode === "invitation")
            return "#6B8C82"
        return "#9AE2C4"
    }

    readonly property string heroHeaderLabel: {
        if (root.heroMode === "offer") {
            if (root.offerAcceptPending)
                return i18n.proactiveStarting
            if (root.offerStatus === "submitted")
                return root.offerIsDeviceProactive ? i18n.proactiveLabel : i18n.stageStatusRunning
            if (root.offerStatus === "error")
                return i18n.stageStatusError
            return i18n.proactiveLabel
        }
        if (root.heroMode === "reply") {
            const label = root.liveReply.label || ""
            if (label.length > 0)
                return i18n.proactiveSendTo(label)
            return root.sourceName(root.liveReply.app)
        }
        if (root.heroMode === "task") {
            const st = root.primaryTask.status || (root.primaryTask.isBusy ? "running" : "done")
            if (st === "waiting_reply")
                return i18n.stageStatusWaitingReply
            if (st === "approval")
                return i18n.stageStatusApproval
            if (st === "done")
                return i18n.stageStatusDone
            if (st === "error")
                return i18n.stageStatusError
            return i18n.stageStatusRunning
        }
        return i18n.proactiveLabel
    }

    readonly property string heroHeaderChannel: {
        if (root.heroMode === "reply") {
            const src = root.sourceName(root.liveReply.app)
            return src.length > 0 ? ("· " + src + " · " + i18n.proactiveDraftReady) : ("· " + i18n.proactiveDraftReady)
        }
        if (root.heroMode === "offer" && root.liveOffer.recipient && root.liveOffer.recipient.length > 0)
            return "· " + i18n.proactiveSendTo(root.liveOffer.recipient)
        if (root.heroMode === "task" && root.primaryTask) {
            const st = root.primaryTask.status || ""
            if (st === "waiting_reply")
                return "· " + i18n.agentTaskReplyHint
            if (st === "approval")
                return "· " + i18n.agentTaskConfirmHint
        }
        if (root.heroMode === "invitation") {
            if (!homeFeedStore.desktopConnectionKnown)
                return "· " + i18n.proactiveStandbyChannelConnected
            return "· " + (homeFeedStore.desktopConnected
                           ? i18n.proactiveStandbyChannelConnected
                           : i18n.proactiveStandbyChannelOffline)
        }
        return ""
    }

    readonly property string heroTitle: {
        if (root.heroMode === "offer")
            return root.liveOffer.title || ""
        if (root.heroMode === "reply")
            return root.liveReply.taskTitle || root.liveReply.message || root.liveReply.fileName || i18n.proactiveDraftReady
        if (root.heroMode === "task")
            return (root.primaryTask.title && root.primaryTask.title.length > 0)
                ? root.primaryTask.title : i18n.agentTaskDefaultTitle
        return i18n.proactiveInviteTitle
    }

    readonly property string heroBody: {
        if (root.heroMode === "offer") {
            if (homeFeedStore.offerActionError.length > 0)
                return homeFeedStore.offerActionError
            if (root.offerStatus === "error")
                return root.liveOffer.statusDetail || i18n.proactiveStartFailed
            return root.liveOffer.body || root.liveOffer.rationale || ""
        }
        if (root.heroMode === "task") {
            const t = root.primaryTask
            const st = t.status || ""
            if (st === "waiting_reply" || st === "approval") {
                if (t.pendingPrompt && t.pendingPrompt.length > 0)
                    return t.pendingPrompt
                return st === "waiting_reply"
                    ? i18n.agentTaskWaitingReplyFallback
                    : i18n.agentTaskWaitingApprovalFallback
            }
            if (t.currentStepTitle && t.currentStepTitle.length > 0) {
                if (t.totalSteps > 0) {
                    const idx = t.currentStepNumber > 0
                        ? t.currentStepNumber
                        : Math.min(t.totalSteps, (t.completedSteps || 0) + 1)
                    return i18n.agentTaskStepLine(idx, t.totalSteps, t.currentStepTitle)
                }
                return t.currentStepTitle
            }
            if (t.currentStepDetail && t.currentStepDetail.length > 0)
                return t.currentStepDetail
            return t.isBusy ? i18n.agentTaskRunningFallback : i18n.agentTaskDoneSummary
        }
        if (root.heroMode === "task" && root.primaryTask) {
            const st = root.primaryTask.status || ""
            if (st === "waiting_reply")
                return "· " + i18n.agentTaskReplyHint
            if (st === "approval")
                return "· " + i18n.agentTaskConfirmHint
        }
        if (root.heroMode === "invitation") {
            if (!homeFeedStore.desktopConnectionKnown)
                return i18n.proactiveInviteBodyNeutral
            return homeFeedStore.desktopConnected
                ? i18n.proactiveInviteBodyConnected
                : i18n.proactiveInviteBodyOffline
        }
        return ""
    }

    readonly property string primaryButtonLabel: {
        if (root.heroMode === "offer") {
            if (root.offerAcceptPending) {
                const detail = (root.offerStatus === "pending" && root.liveOffer)
                    ? (root.liveOffer.statusDetail || "") : ""
                return (detail.length > 0 && detail.length <= 12) ? detail : i18n.proactiveStarting
            }
            if (root.offerAcceptFailed)
                return i18n.proactiveRetry
            const customPrimary = root.liveOffer ? (root.liveOffer.primaryLabel || "") : ""
            if (customPrimary.length > 0)
                return customPrimary
            if (root.offerStatus === "submitted")
                return root.offerIsDeviceProactive ? i18n.proactiveViewResult : i18n.proactiveViewTask
            return i18n.proactiveDoIt
        }
        if (root.heroMode === "reply")
            return i18n.homeViewLedger
        if (root.heroMode === "task")
            return (root.primaryTask.isBusy || root.primaryTask.isWaiting)
                ? i18n.proactiveViewTask
                : i18n.proactiveViewResult
        return i18n.proactiveInviteCta
    }

    readonly property string dismissButtonLabel: {
        const customDismiss = root.liveOffer ? (root.liveOffer.dismissLabel || "") : ""
        return customDismiss.length > 0 ? customDismiss : i18n.proactiveDismiss
    }

    readonly property bool ledgerAvailable: commitmentStore.enabled
        || (taskSessionStore.sessions && taskSessionStore.sessions.length > 0)
        || (homeFeedStore.drafts && homeFeedStore.drafts.length > 0)
        || homeFeedStore.desktopConnected

    // Top unread schedule/helper notice surfaced in the fixed bottom strip.
    readonly property var activeHelperNotice: {
        const list = homeFeedStore.helperNotices || []
        return list.length > 0 ? list[0] : null
    }
    readonly property int unreadNoticeCount: (homeFeedStore.helperNotices || []).length

    readonly property bool showHelperSetup: root.activeHelperNotice === null
        && homeFeedStore.helperPresenceKnown
        && !homeFeedStore.hasHelpers
    readonly property bool showScheduleStandby: root.activeHelperNotice === null
        && !root.showHelperSetup
        && homeFeedStore.helperPresenceKnown
        && homeFeedStore.hasHelpers
    readonly property var nextScheduleItem: (homeFeedStore.nextSchedule
        && homeFeedStore.nextSchedule.title
        && homeFeedStore.nextSchedule.nextRunAtMs >= root.now.getTime())
        ? homeFeedStore.nextSchedule : null
    readonly property var latestReadNoticeItem: (homeFeedStore.lastReadNotice && homeFeedStore.lastReadNotice.id)
        ? homeFeedStore.lastReadNotice : null
    readonly property bool cardHighlighted: root.heroMode !== "invitation"

    readonly property string homeVoicePhaseLabel: {
        if (!voiceCall.active)
            return ""
        const p = voiceCall.phase || ""
        if (p === "listening")
            return i18n.voicePhaseListening
        if (p === "thinking")
            return i18n.voicePhaseThinking
        if (p === "speaking")
            return i18n.voicePhaseSpeaking
        if (p === "working")
            return i18n.voicePhaseWorking
        return i18n.voicePhaseConnecting
    }

    readonly property string homeVoicePillText: {
        if (voiceCall.errorText.length > 0)
            return voiceCall.errorText
        if (voiceCall.stalled)
            return i18n.homeReconnectNotice
        if (voiceCall.active)
            return root.homeVoicePhaseLabel
        if (root.hangupNoticeActive)
            return i18n.homeHangupNotice
        return ""
    }

    function syncLocalCallMascot() {
        const wantLocalCall = root.visible && (voiceCall.active || (root.mascotFullscreen && wallMotion.seated))
        if (wantLocalCall)
            mascot.set(Mascot.LocalCall)
        else
            mascot.clear(Mascot.LocalCall)
    }

    function closeScheduleReader() {
        root.scheduleReaderOpen = false
        root.scheduleReaderReviewMode = false
        root.scheduleReaderNoticeId = ""
        root.scheduleReviewNoticeSnapshot = null
        root.scheduleReviewAccountId = ""
    }

    function startHomeVoiceCall() {
        root.helperSetupModalOpen = false
        root.closeScheduleReader()
        root.hangupNoticeActive = false
        hangupNoticeTimer.stop()
        if (!voiceCall.active) {
            voiceCall.startCall()
            root.homeStartedCall = voiceCall.active
        }
    }

    function toggleHomeWallCall() {
        root.helperSetupModalOpen = false
        root.closeScheduleReader()
        const wasActive = voiceCall.active
        const hangingUpDuringWork = wasActive
            && (voiceCall.phase === "working" || taskSessionStore.busy)
        voiceCall.toggleCall()
        root.homeStartedCall = !wasActive && voiceCall.active
        if (hangingUpDuringWork) {
            root.hangupNoticeActive = true
            hangupNoticeTimer.restart()
        } else {
            root.hangupNoticeActive = false
            hangupNoticeTimer.stop()
        }
    }

    function sourceName(app) {
        const lower = (app || "").toLowerCase()
        if (lower === "lark" || lower === "feishu")
            return i18n.ledgerSourceFeishu
        if (lower === "wechat")
            return i18n.ledgerSourceWeChat
        if (lower === "email" || lower === "mail")
            return i18n.ledgerSourceEmail
        return app || ""
    }

    function triggerPrimaryAction() {
        root.helperSetupModalOpen = false
        root.closeScheduleReader()
        if (root.heroMode === "offer") {
            if (root.offerAcceptBlocked)
                return
            if (root.offerStatus === "submitted") {
                const sid = root.liveOffer.sessionId || ""
                if (root.offerIsDeviceProactive && sid.length > 0) {
                    root.activeChatTitle = root.liveOffer.title || i18n.recentChatUntitled
                    homeFeedStore.loadChatHistory(sid)
                    return
                }
                const tasks = taskSessionStore.sessions || []
                let inStage = false
                for (let i = 0; i < tasks.length; ++i) {
                    if ((tasks[i].sessionId || "") === sid && sid.length > 0) {
                        inStage = true
                        break
                    }
                }
                if (inStage || sid.length === 0) {
                    root.openTaskStage(sid)
                } else {
                    root.activeChatTitle = root.liveOffer.title || i18n.recentChatUntitled
                    homeFeedStore.loadChatHistory(sid)
                }
                return
            }
            homeFeedStore.actOnOffer(root.liveOffer.id, "accept", root.liveOffer.instanceId || "")
            return
        }
        if (root.heroMode === "reply") {
            root.openCommitmentLedger()
            return
        }
        if (root.heroMode === "task") {
            root.openTaskStage(root.primaryTask.sessionId || "")
            return
        }
        // Standing invitation: start full-duplex voice call right on HomePage.
        root.startHomeVoiceCall()
    }

    NumberAnimation {
        id: fullscreenTransition
        target: root
        property: "fullscreenProgress"
        duration: root.mascotFullscreen ? 480 : 380
        easing.type: root.mascotFullscreen ? Easing.OutQuart : Easing.InOutCubic
    }

    onMascotFullscreenChanged: {
        root.helperSetupModalOpen = false
        root.closeScheduleReader()
        root.syncLocalCallMascot()
        fullscreenTransition.stop()
        if (!root.visible) {
            root.fullscreenProgress = root.mascotFullscreen ? 1.0 : 0.0
            return
        }
        fullscreenTransition.to = root.mascotFullscreen ? 1.0 : 0.0
        fullscreenTransition.start()
    }

    // Mascot director ---------------------------------------------------------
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
            root.helperSetupModalOpen = false
            root.closeScheduleReader()
            root.hangupNoticeActive = false
            hangupNoticeTimer.stop()
            homeFeedStore.clearActiveChat()
            if (root.mascotFullscreen)
                root.exitMascotFullscreen(true)
            if (root.homeStartedCall) {
                root.homeStartedCall = false
                voiceCall.stopCall()
            }
            root.callExistedBeforeFullscreen = false
            fullscreenTransition.stop()
            scene.clips.stop()
            wallMotion.resetVisuals()
            root.mascotFullscreen = false
            root.fullscreenProgress = 0.0
        }
        root.syncLocalCallMascot()
    }

    Connections {
        target: mascot
        function onDirective(clip, loop, fadeMs) { scene.playClip(clip, loop, fadeMs) }
    }
    Connections {
        target: scene.clips
        function onClipNamesChanged() {
            if (!root.visible)
                scene.clips.stop()
        }
    }
    Connections {
        target: homeFeedStore
        function onFeedChanged() {
            if (!root.showHelperSetup)
                root.helperSetupModalOpen = false
            if (!root.scheduleReaderReviewMode && root.unreadNoticeCount === 0) {
                root.closeScheduleReader()
            } else if (root.scheduleReaderReviewMode
                       && (homeFeedStore.accountId.length === 0
                           || homeFeedStore.accountId !== root.scheduleReviewAccountId)) {
                root.closeScheduleReader()
            }
        }
    }

    Connections {
        target: voiceCall
        function onStateChanged() {
            if (!voiceCall.active) {
                root.homeStartedCall = false
                root.callExistedBeforeFullscreen = false
            }
            root.syncLocalCallMascot()
        }
    }

    WallPhoneMotion {
        id: wallMotion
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
        onSeatedChangedByUser: function () { root.syncLocalCallMascot() }
    }

    Component.onCompleted: {
        if (root.mascotFullscreen && (voiceCall.active || root.wallCallPreview))
            wallMotion.snapToConnected()
        root.syncLocalCallMascot()
    }

    function enterMascotFullscreen() {
        root.callExistedBeforeFullscreen = voiceCall.active
        root.mascotFullscreen = true
    }

    Timer {
        id: hangupNoticeTimer
        interval: 2800
        repeat: false
        onTriggered: root.hangupNoticeActive = false
    }

    function openTaskStage(sessionId) {
        root.helperSetupModalOpen = false
        root.closeScheduleReader()
        taskSessionStore.selectedSessionId = sessionId || ""
        nav.push("TaskStagePage.qml")
    }

    function openCommitmentLedger() {
        root.helperSetupModalOpen = false
        root.closeScheduleReader()
        nav.push("CommitmentPage.qml")
    }

    function exitMascotFullscreen(leavingPage) {
        root.wallCallPreview = false
        root.hangupNoticeActive = false
        hangupNoticeTimer.stop()
        const shouldStop = !root.callExistedBeforeFullscreen
            || (leavingPage === true && root.homeStartedCall)
        root.callExistedBeforeFullscreen = false
        if (shouldStop) {
            root.homeStartedCall = false
            voiceCall.stopCall()
        }
        root.mascotFullscreen = false
        root.syncLocalCallMascot()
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
            if (homeVoicePillClip.visible && homeVoicePill.y + homeVoicePill.height > 0
                    && root.pointInsideItem(position, homeVoicePill)) {
                return
            }
            if (root.pointInsideItem(position, homeWallPhoneArea))
                return
            if (!root.fullscreenLayerActive)
                root.enterMascotFullscreen()
            return
        }
        if (root.fullscreenProgress < 0.85)
            return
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

    // Pure black AMOLED home canvas with subtle top-left cyan ambient wash
    Rectangle {
        anchors.fill: parent
        color: theme.colors.stageSurface
    }

    Rectangle {
        x: -120
        y: -140
        width: 760
        height: 580
        radius: 380
        opacity: root.homeUiOpacity * 0.9
        visible: opacity > 0.001
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1B81D8D7" }
            GradientStop { position: 0.65; color: "#0681D8D7" }
            GradientStop { position: 1.0; color: "#00000000" }
        }
    }

    // Fixed non-scrollable single-screen home container below AppHeader -------
    Item {
        id: feed
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.topInset
        anchors.bottom: parent.bottom
        opacity: root.homeUiOpacity
        visible: root.homeUiOpacity > 0.001
        enabled: !root.mascotFullscreen && root.fullscreenProgress < 0.05 && !root.modalOverlayOpen
        clip: true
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

        Item {
            id: feedColumn
            anchors.fill: parent
            anchors.leftMargin: root.homeGutter
            anchors.rightMargin: root.homeGutter
            anchors.bottomMargin: 28

            // ── Zone 1: Upper Hero Stage (Date + 148px Clock | 3D Vio + Wall Phone) ──
            Item {
                id: clockHeroStage
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: root.heroStageHeight

                // Left (Plan 2): subtle editorial date row above a crisp 148px clock
                // using natural Noto Sans CJK SC line metrics and an optically centered colon.
                Item {
                    id: clockHeroLockup
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 8
                    width: Math.max(clockDateRow.implicitWidth, clockDigitsRow.implicitWidth)
                    height: clockDateRow.implicitHeight + clockDigitsRow.implicitHeight - 16

                    Row {
                        id: clockDateRow
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.top: parent.top
                        spacing: 14

                        Text {
                            text: root.clockDateOnlyText
                            textFormat: Text.PlainText
                            color: "#9CCBC2"
                            font.family: theme.fontFamily
                            font.pixelSize: 36
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Rectangle {
                            width: 2
                            height: 26
                            radius: 1
                            color: "#3A524D"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: root.clockWeekdayText
                            textFormat: Text.PlainText
                            color: "#A4B1AC"
                            font.family: theme.fontFamily
                            font.pixelSize: 36
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        id: clockDigitsRow
                        anchors.left: parent.left
                        anchors.top: clockDateRow.bottom
                        anchors.topMargin: -16
                        spacing: 4

                        Text {
                            text: root.clockHoursText
                            textFormat: Text.PlainText
                            color: "#F5F7F5"
                            font.family: theme.fontFamily
                            font.pixelSize: 160
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.0
                        }

                        Text {
                            text: ":"
                            textFormat: Text.PlainText
                            color: "#9FE3DB"
                            font.family: theme.fontFamily
                            font.pixelSize: 152
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -10
                        }

                        Text {
                            text: root.clockMinutesText
                            textFormat: Text.PlainText
                            color: "#F5F7F5"
                            font.family: theme.fontFamily
                            font.pixelSize: 160
                            font.weight: Font.DemiBold
                            font.letterSpacing: 1.0
                        }

                        Text {
                            visible: root.twelveHour
                            text: root.periodText
                            textFormat: Text.PlainText
                            color: "#81D8D7"
                            font.family: theme.fontFamily
                            font.pixelSize: 34
                            font.weight: Font.DemiBold
                            leftPadding: 10
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: 34
                        }
                    }
                }

                // Right upper corner beside Vio: Wall-phone call toggle matching the
                // fullscreen wall phone (docked idle vs. off-hook lifted handset with
                // lit warm coral lamp & cyan soundwaves radiating toward Vio).
                // Tapping toggles a full-duplex voice conversation directly on HomePage.
                Item {
                    id: homeWallPhoneShortcut
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.topMargin: 36
                    width: 96
                    height: 191
                    opacity: homeWallPhoneArea.pressed ? 0.78 : 1.0
                    Behavior on opacity { NumberAnimation { duration: 100 } }

                    // Docked wall phone (idle): stays opaque underneath while the off-hook
                    // layer crossfades in/out so the shared wall plate never dims at midpoint.
                    Image {
                        id: homeWallPhoneIdleImg
                        anchors.fill: parent
                        source: callWallShortcutUrl
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        visible: homeWallPhoneActiveImg.opacity < 0.99
                        opacity: 0.98
                        scale: homeWallPhoneArea.pressed ? 0.96 : 1.0
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                    }

                    // Off-hook wall phone (active call): pixel-registered to the exact same
                    // base-plate right edge & baseline so the wall plate stays steady while
                    // the handset lifts off toward Vio with lit coral lamp & cyan soundwaves.
                    Image {
                        id: homeWallPhoneActiveImg
                        anchors.right: parent.right
                        y: -4
                        width: 189
                        height: 199
                        source: callWallShortcutActiveUrl
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                        transformOrigin: Item.Right
                        opacity: voiceCall.active ? 1.0 : 0.0
                        scale: homeWallPhoneArea.pressed ? 0.96 : 1.0
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                    }

                    MouseArea {
                        id: homeWallPhoneArea
                        anchors.fill: parent
                        anchors.leftMargin: voiceCall.active ? -93 : -14
                        anchors.topMargin: -14
                        anchors.bottomMargin: -14
                        anchors.rightMargin: -4
                        onClicked: root.toggleHomeWallCall()
                    }
                }
            }

            // ── Zone 2: Recessed Glass Proactive Action Card (anchored higher below Hero) ──
            Item {
                id: proactiveBand
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: clockHeroStage.bottom
                anchors.bottom: bottomFooterSlot.top
                z: 5

                Item {
                    id: proactiveHero
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: proactiveCard.height

                    Rectangle {
                        id: proactiveCard
                        width: parent.width
                        // Lock card height across standby, offer, reply, and task states
                        // so transitions never jump or flicker vertically, while leaving
                        // generous vertical space for the hero clock/mascot above and
                        // schedule messages below.
                        height: Math.max(0, Math.min(316, proactiveBand.height - 32))
                        radius: 32
                        border.width: 1
                        border.color: root.isWaitingPrimaryTask
                                      ? "#8C6B3D"
                                      : (root.cardHighlighted ? "#488274" : "#263530")
                        Behavior on border.color { ColorAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        gradient: Gradient {
                            GradientStop {
                                position: 0.0
                                color: root.isWaitingPrimaryTask
                                       ? "#2A2116"
                                       : (root.cardHighlighted ? "#1C2E29" : "#121917")
                                Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            }
                            GradientStop {
                                position: 1.0
                                color: root.isWaitingPrimaryTask
                                       ? "#16120D"
                                       : (root.cardHighlighted ? "#111B18" : "#0C110F")
                                Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.OutCubic } }
                            }
                        }

                        // Subtle top glass rim highlight for clear card elevation on pure black.
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 28
                            anchors.rightMargin: 28
                            anchors.top: parent.top
                            anchors.topMargin: 1
                            height: 1
                            color: root.isWaitingPrimaryTask
                                   ? "#44E7BD7D"
                                   : (root.cardHighlighted ? "#3381D8D7" : "#16FFFFFF")
                            Behavior on color { ColorAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        }

                        Item {
                            id: proactiveCardInner
                            anchors.fill: parent
                            anchors.leftMargin: 38
                            anchors.rightMargin: 38
                            anchors.topMargin: 24
                            anchors.bottomMargin: 24

                        // Top header strip inside card: [SignalGlyph + label] ...... [台账 ›]
                        Item {
                            id: heroTopBar
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: 40

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 14

                                SignalGlyph {
                                    id: heroSignalGlyph
                                    accentColor: root.heroAccent
                                    pulsing: homeFeedStore.offerActionPending
                                             || root.offerStatus === "pending"
                                             || (root.heroMode === "task" && root.primaryTask
                                                 && (root.primaryTask.isBusy || root.primaryTask.isWaiting))
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    id: heroHeaderLabelText
                                    width: Math.min(implicitWidth,
                                                    Math.max(0, heroTopBar.width
                                                             - (ledgerLinkBox.visible ? (ledgerLinkBox.width + 20) : 0)
                                                             - heroSignalGlyph.width - 14))
                                    text: root.heroHeaderLabel
                                    textFormat: Text.PlainText
                                    color: root.isWaitingPrimaryTask
                                           ? "#F2CF96"
                                           : (root.cardHighlighted ? "#BFE4DC" : "#8DA19A")
                                    font.family: theme.fontFamily
                                    font.pixelSize: 30
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    visible: root.heroHeaderChannel.length > 0
                                    width: Math.min(implicitWidth,
                                                    Math.max(0, heroTopBar.width
                                                             - (ledgerLinkBox.visible ? (ledgerLinkBox.width + 20) : 0)
                                                             - heroSignalGlyph.width
                                                             - heroHeaderLabelText.width - 28))
                                    text: root.heroHeaderChannel
                                    textFormat: Text.PlainText
                                    color: root.cardHighlighted ? "#98A9A3" : "#6F827B"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 26
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Item {
                                id: ledgerLinkBox
                                visible: root.ledgerAvailable && root.heroMode !== "reply"
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: ledgerLinkRow.implicitWidth
                                height: 40

                                Row {
                                    id: ledgerLinkRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Text {
                                        text: i18n.homeLedgerEntry
                                        color: "#A6B7B0"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 30
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: "›"
                                        color: "#A6B7B0"
                                        font.pixelSize: 34
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -12
                                    onClicked: root.openCommitmentLedger()
                                }
                            }
                        }

                        // Card main content: Left copy + Right CTA & feedback
                        Item {
                            id: heroContentArea
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: heroTopBar.bottom
                            anchors.topMargin: 14
                            anchors.bottom: parent.bottom

                            FontMetrics {
                                id: heroBodyMetrics
                                font.family: theme.fontFamily
                                font.pixelSize: 28
                            }

                            Column {
                                id: heroLeftCol
                                anchors.left: parent.left
                                anchors.right: heroRightActions.left
                                anchors.rightMargin: 32
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 12

                                // Headline (`确认下周排期` or quiet standby `暂无新的主动建议`)
                                Text {
                                    id: heroTitleText
                                    width: parent.width
                                    text: root.heroTitle
                                    textFormat: Text.PlainText
                                    color: root.cardHighlighted ? "#F4F5F2" : "#D4DDD9"
                                    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    font.family: theme.fontFamily
                                    font.pixelSize: 44
                                    font.weight: Font.DemiBold
                                    lineHeight: 1.2
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                // Body copy (`讨论里提了三个时间。要我起草一条消息确认吗？`)
                                // Dynamically cap offer lines to the exact remaining height inside
                                // `heroContentArea` so long 2-line titles + offers never clip.
                                Text {
                                    visible: root.heroBody.length > 0
                                    width: parent.width
                                    text: root.heroBody
                                    textFormat: Text.PlainText
                                    color: (root.offerStatus === "error" || homeFeedStore.offerActionError.length > 0)
                                           ? theme.colors.stageError
                                           : (root.cardHighlighted ? "#C2CCC9" : "#8FA09A")
                                    font.family: theme.fontFamily
                                    font.pixelSize: 28
                                    lineHeight: 1.38
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: {
                                        const avail = heroContentArea.height - heroTitleText.implicitHeight - 12
                                        const step = Math.max(44, Math.ceil(heroBodyMetrics.height * 1.38))
                                        const cap = root.heroMode === "offer" ? 3 : 2
                                        return Math.max(1, Math.min(cap, Math.floor(avail / step)))
                                    }
                                    elide: Text.ElideRight
                                }

                                // Reply draft / attachment preview (when heroMode === "reply")
                                Column {
                                    visible: root.heroMode === "reply"
                                             && root.liveReply !== null
                                             && ((root.liveReply.draft && root.liveReply.draft.length > 0)
                                                 || (root.liveReply.fileName && root.liveReply.fileName.length > 0))
                                    width: parent.width
                                    spacing: 8

                                    Row {
                                        visible: root.liveReply && root.liveReply.draft && root.liveReply.draft.length > 0
                                        width: parent.width
                                        spacing: 12

                                        Text {
                                            id: draftTag
                                            text: i18n.proactiveDraftLabel
                                            color: "#96BCB1"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 26
                                            font.weight: Font.Medium
                                        }

                                        Text {
                                            width: parent.width - draftTag.implicitWidth - 12
                                            text: root.liveReply ? (root.liveReply.draft || "") : ""
                                            textFormat: Text.PlainText
                                            color: "#C2CCC9"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 28
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: {
                                                const lineH = Math.max(36, Math.ceil(heroBodyMetrics.height))
                                                const extraFile = (root.liveReply && root.liveReply.fileName && root.liveReply.fileName.length > 0) ? (lineH + 8) : 0
                                                const avail = heroContentArea.height - heroTitleText.implicitHeight - 12 - extraFile
                                                return avail >= (lineH * 2) ? 2 : 1
                                            }
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Row {
                                        visible: root.liveReply && root.liveReply.fileName && root.liveReply.fileName.length > 0
                                        width: parent.width
                                        spacing: 12

                                        Text {
                                            id: fileTag
                                            text: i18n.proactiveFileLabel
                                            color: "#96BCB1"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 26
                                            font.weight: Font.Medium
                                        }

                                        Text {
                                            width: parent.width - fileTag.implicitWidth - 12
                                            text: root.liveReply ? (root.liveReply.fileName || "") : ""
                                            textFormat: Text.PlainText
                                            color: "#C2CCC9"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 28
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                        }
                                    }
                                }
                            }

                            // Right column: Primary mint pill CTA + direct dismiss pill (matching PC)
                            Column {
                                id: heroRightActions
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property real sharedActionWidth: Math.min(340, Math.max(
                                    primaryBtn.visible ? Math.max(204, primaryBtnText.implicitWidth + (root.offerAcceptBlocked ? 56 : 86)) : 0,
                                    dismissBtn.visible ? Math.max(204, dismissBtnText.implicitWidth + 56) : 0))
                                width: sharedActionWidth
                                spacing: 14

                                Rectangle {
                                    id: primaryBtn
                                    visible: root.heroMode !== "offer"
                                             || root.offerStatus === "submitted"
                                             || root.offerAcceptPending
                                             || (root.liveOffer && root.liveOffer.localExecution === true)
                                    anchors.right: parent.right
                                    height: 76
                                    width: heroRightActions.sharedActionWidth
                                    radius: 38
                                    border.width: root.cardHighlighted ? 0 : 1
                                    border.color: "#364B44"
                                    color: root.cardHighlighted
                                           ? (primaryBtnArea.pressed ? "#A6DBC9" : "#BDE9DC")
                                           : (primaryBtnArea.pressed ? "#1E2E29" : "#15211D")
                                    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    opacity: root.offerAcceptBlocked ? 0.65 : 1.0
                                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                    Row {
                                        id: primaryBtnRow
                                        anchors.centerIn: parent
                                        spacing: 10

                                        Text {
                                            id: primaryBtnText
                                            text: root.primaryButtonLabel
                                            textFormat: Text.PlainText
                                            width: Math.min(implicitWidth, Math.max(0, primaryBtn.width - (root.offerAcceptBlocked ? 44 : 68)))
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                            color: root.cardHighlighted ? "#122621" : "#C9DDD6"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 30
                                            font.weight: Font.DemiBold
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            visible: !root.offerAcceptBlocked
                                            text: "›"
                                            color: root.cardHighlighted ? "#122621" : "#C9DDD6"
                                            font.pixelSize: 34
                                            font.weight: Font.DemiBold
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    MouseArea {
                                        id: primaryBtnArea
                                        anchors.fill: parent
                                        enabled: !root.offerAcceptBlocked
                                        onClicked: root.triggerPrimaryAction()
                                    }
                                }

                                Rectangle {
                                    id: dismissBtn
                                    visible: root.offerCanDismiss
                                    anchors.right: parent.right
                                    height: 58
                                    width: heroRightActions.sharedActionWidth
                                    radius: 29
                                    color: dismissBtnArea.pressed ? "#233630" : "#14211D"
                                    border.width: 1
                                    border.color: dismissBtnArea.pressed ? "#476A60" : "#2D423B"
                                    opacity: root.offerDismissPending ? 0.55 : 1.0
                                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                                    Text {
                                        id: dismissBtnText
                                        anchors.centerIn: parent
                                        width: Math.min(implicitWidth, Math.max(0, dismissBtn.width - 36))
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        text: root.dismissButtonLabel
                                        textFormat: Text.PlainText
                                        color: dismissBtnArea.pressed ? "#DCEAE4" : "#B8CAC3"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 28
                                        font.weight: Font.Medium
                                    }

                                    MouseArea {
                                        id: dismissBtnArea
                                        anchors.fill: parent
                                        enabled: !root.offerAcceptBlocked
                                        onClicked: {
                                            if (root.liveOffer)
                                                homeFeedStore.actOnOffer(root.liveOffer.id, "dismiss", root.liveOffer.instanceId || "")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            }

            // ── Zone 3: Fixed Bottom Footer Slot (Unread | Standby | Setup Prompt) ──
            Item {
                id: bottomFooterSlot
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: helperSetupSection.visible
                        ? helperSetupSection.implicitHeight
                        : (helperSection.visible
                           ? helperSection.implicitHeight
                           : (scheduleStandbySection.visible ? scheduleStandbySection.implicitHeight : 0))

                // Unconfigured setup prompt when no helpers/schedules exist yet.
                Column {
                    id: helperSetupSection
                    visible: root.showHelperSetup
                    width: parent.width
                    spacing: 0

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#2E3432"
                    }

                    Item {
                        width: parent.width
                        implicitHeight: Math.max(280, helperSetupInner.implicitHeight + 76)
                        height: implicitHeight

                        Column {
                            id: helperSetupInner
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 20

                            Row {
                                spacing: 14

                                Rectangle {
                                    width: 12
                                    height: 12
                                    radius: 6
                                    color: "#A2D9CD"
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: i18n.helperMessageLabel
                                    color: "#A2D9CD"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 30
                                    font.weight: Font.Medium
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            Item {
                                width: parent.width
                                height: Math.max(82, helperSetupText.implicitHeight)

                                Text {
                                    id: helperSetupText
                                    anchors.left: parent.left
                                    anchors.right: helperSetupBtn.left
                                    anchors.rightMargin: 28
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: i18n.helperSetupCopy
                                    textFormat: Text.PlainText
                                    color: "#F0F2EF"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 44
                                    font.weight: Font.DemiBold
                                    lineHeight: 1.25
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    id: helperSetupBtn
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: helperSetupBtnRow.implicitWidth + 68
                                    height: 82
                                    radius: 18
                                    color: helperSetupArea.pressed ? "#182924" : "transparent"
                                    border.width: 1.5
                                    border.color: "#445E57"

                                    Row {
                                        id: helperSetupBtnRow
                                        anchors.centerIn: parent
                                        spacing: 14

                                        Text {
                                            text: i18n.helperSetupCta
                                            color: "#D0EBE2"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 30
                                            font.weight: Font.Medium
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            text: "›"
                                            color: "#D0EBE2"
                                            font.pixelSize: 34
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    MouseArea {
                                        id: helperSetupArea
                                        anchors.fill: parent
                                        anchors.margins: -8
                                        onClicked: root.helperSetupModalOpen = true
                                    }
                                }
                            }
                        }
                    }
                }

                // Compact single-screen Schedule Messages summary strip.
                // Tapping opens fullscreen `ScheduleNoticeOverlay` (no inline scroll).
                Column {
                    id: helperSection
                    visible: root.activeHelperNotice !== null
                    width: parent.width
                    spacing: 0

                    readonly property var notice: root.activeHelperNotice
                    readonly property string bodyPreviewText: {
                        if (!notice || !notice.body)
                            return ""
                        return String(notice.body).replace(/\s+/g, " ").trim()
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#2E3432"
                    }

                    Item {
                        width: parent.width
                        implicitHeight: Math.max(280, helperSummaryCol.implicitHeight + 76)
                        height: implicitHeight
                        opacity: helperStripArea.pressed ? 0.72 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 100 } }

                        Column {
                            id: helperSummaryCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 20

                            // Meta row: [• 日程消息] [source] [N 条未读] ...... [今天 16:00]
                            Item {
                                id: helperMetaRow
                                width: parent.width
                                height: 38

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 14

                                    Rectangle {
                                        id: helperMetaDot
                                        width: 12
                                        height: 12
                                        radius: 6
                                        color: "#A2D9CD"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        id: helperMetaLabel
                                        text: i18n.helperMessageLabel
                                        color: "#A2D9CD"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 30
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Rectangle {
                                        id: unreadCountPill
                                        visible: root.unreadNoticeCount > 1
                                        height: 36
                                        width: unreadCountText.implicitWidth + 26
                                        radius: 18
                                        color: "#24A2D9CD"
                                        border.width: 1
                                        border.color: "#4DA2D9CD"
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            id: unreadCountText
                                            anchors.centerIn: parent
                                            text: i18n.scheduleUnreadCount(root.unreadNoticeCount)
                                            color: "#BEECE0"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 22
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    Text {
                                        visible: helperSection.notice && (helperSection.notice.source || "").length > 0
                                        width: Math.min(implicitWidth,
                                                        Math.max(0, helperMetaRow.width
                                                                 - helperMetaTime.implicitWidth
                                                                 - helperMetaDot.width
                                                                 - helperMetaLabel.implicitWidth
                                                                 - (unreadCountPill.visible ? (unreadCountPill.width + 14) : 0)
                                                                 - 56))
                                        text: helperSection.notice ? helperSection.notice.source : ""
                                        textFormat: Text.PlainText
                                        color: "#B5C1BB"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 28
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                Text {
                                    id: helperMetaTime
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: helperSection.notice ? i18n.formatHomeTime(helperSection.notice.createdAtMs) : ""
                                    color: "#9EA7A2"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 28
                                }
                            }

                            // Headline + 1-line teaser + right chevron `›` (fullscreen affordance)
                            Item {
                                width: parent.width
                                height: helperTextStack.implicitHeight

                                Column {
                                    id: helperTextStack
                                    anchors.left: parent.left
                                    anchors.right: helperChevron.left
                                    anchors.rightMargin: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12

                                    Text {
                                        width: parent.width
                                        text: helperSection.notice ? helperSection.notice.title : ""
                                        textFormat: Text.PlainText
                                        color: "#F0F2EF"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 44
                                        font.weight: Font.DemiBold
                                        lineHeight: 1.2
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Text {
                                        visible: helperSection.bodyPreviewText.length > 0
                                        width: parent.width
                                        text: helperSection.bodyPreviewText
                                        textFormat: Text.PlainText
                                        color: "#8E9C96"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 28
                                        lineHeight: 1.38
                                        wrapMode: Text.WordWrap
                                        elide: Text.ElideRight
                                        maximumLineCount: 2
                                    }
                                }

                                Text {
                                    id: helperChevron
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "›"
                                    color: "#A4B7B0"
                                    font.pixelSize: 44
                                }
                            }
                        }

                        MouseArea {
                            id: helperStripArea
                            anchors.fill: parent
                            onClicked: {
                                if (!helperSection.notice)
                                    return
                                root.helperSetupModalOpen = false
                                root.scheduleReaderReviewMode = false
                                root.scheduleReviewNoticeSnapshot = null
                                root.scheduleReaderNoticeId = helperSection.notice.id
                                root.scheduleReaderOpen = true
                            }
                        }
                    }
                }

                // Plan A standby placeholder when all schedule messages are read:
                // shows next upcoming scheduled briefing + tap-to-review latest read notice,
                // keeping the exact same bottom footprint so HomePage never feels empty.
                Column {
                    id: scheduleStandbySection
                    visible: root.showScheduleStandby
                    width: parent.width
                    spacing: 0

                    readonly property bool canReview: root.latestReadNoticeItem !== null
                    readonly property string upcomingTimeText: root.nextScheduleItem
                        ? i18n.formatUpcomingTime(root.nextScheduleItem.nextRunAtMs, root.now) : ""
                    readonly property string headlineText: root.nextScheduleItem
                        ? i18n.scheduleNextPrefix(root.nextScheduleItem.title)
                        : i18n.scheduleStandbyTitle
                    readonly property string sublineText: {
                        if (!canReview)
                            return i18n.scheduleStandbyHint
                        const readTitle = root.latestReadNoticeItem.title || ""
                        if (root.nextScheduleItem && readTitle === root.nextScheduleItem.title)
                            return i18n.scheduleReviewHint
                        return readTitle.length > 0 ? i18n.scheduleReviewNamed(readTitle) : i18n.scheduleReviewHint
                    }

                    Rectangle {
                        width: parent.width
                        height: 1
                        color: "#2E3432"
                    }

                    Item {
                        width: parent.width
                        implicitHeight: Math.max(280, standbySummaryCol.implicitHeight + 76)
                        height: implicitHeight
                        opacity: (standbyStripArea.pressed && scheduleStandbySection.canReview) ? 0.72 : 1.0
                        Behavior on opacity { NumberAnimation { duration: 100 } }

                        Column {
                            id: standbySummaryCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 20

                            // Meta row: [• 日程消息] [已全部查看] ........ [明天 08:00]
                            Item {
                                width: parent.width
                                height: 38

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 14

                                    Rectangle {
                                        width: 12
                                        height: 12
                                        radius: 6
                                        color: "#5E8077"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: i18n.helperMessageLabel
                                        color: "#7EA89D"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 30
                                        font.weight: Font.Medium
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Rectangle {
                                        height: 36
                                        width: caughtUpText.implicitWidth + 26
                                        radius: 18
                                        color: "#17211E"
                                        border.width: 1
                                        border.color: "#2B3B36"
                                        anchors.verticalCenter: parent.verticalCenter

                                        Text {
                                            id: caughtUpText
                                            anchors.centerIn: parent
                                            text: i18n.scheduleAllCaughtUp
                                            color: "#8DA39C"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 22
                                            font.weight: Font.Medium
                                        }
                                    }
                                }

                                Text {
                                    visible: scheduleStandbySection.upcomingTimeText.length > 0
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: scheduleStandbySection.upcomingTimeText
                                    textFormat: Text.PlainText
                                    color: "#8F9C97"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 28
                                }
                            }

                            // Upcoming title + review hint + subtle chevron when reviewable
                            Item {
                                width: parent.width
                                height: standbyTextStack.implicitHeight

                                Column {
                                    id: standbyTextStack
                                    anchors.left: parent.left
                                    anchors.right: standbyChevron.visible ? standbyChevron.left : parent.right
                                    anchors.rightMargin: standbyChevron.visible ? 24 : 0
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 12

                                    Text {
                                        width: parent.width
                                        text: scheduleStandbySection.headlineText
                                        textFormat: Text.PlainText
                                        color: "#C6D0CC"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 44
                                        font.weight: Font.Medium
                                        lineHeight: 1.2
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }

                                    Text {
                                        width: parent.width
                                        text: scheduleStandbySection.sublineText
                                        textFormat: Text.PlainText
                                        color: "#788782"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 30
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                    }
                                }

                                Text {
                                    id: standbyChevron
                                    visible: scheduleStandbySection.canReview
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "›"
                                    color: "#6D827C"
                                    font.pixelSize: 44
                                }
                            }
                        }

                        MouseArea {
                            id: standbyStripArea
                            anchors.fill: parent
                            enabled: scheduleStandbySection.canReview
                            onClicked: {
                                if (!root.latestReadNoticeItem)
                                    return
                                root.helperSetupModalOpen = false
                                root.scheduleReviewNoticeSnapshot = root.latestReadNoticeItem
                                root.scheduleReviewAccountId = homeFeedStore.accountId
                                root.scheduleReaderNoticeId = root.latestReadNoticeItem.id
                                root.scheduleReaderReviewMode = true
                                root.scheduleReaderOpen = true
                            }
                        }
                    }
                }
            }
        }
    }

    // Full-screen backdrop for expanded 3D mascot mode ------------------------
    Rectangle {
        id: fullscreenBackdrop
        anchors.fill: parent
        z: 1
        color: theme.colors.awayBackground
        opacity: root.fullscreenBackdropOpacity
        visible: root.fullscreenLayerActive

        MouseArea {
            anchors.fill: parent
        }
    }

    // Back layer of the 3D wall phone (base plate + coiled cord) --------------
    Item {
        id: wallPhoneBackLayer
        x: root.heroTx
        y: root.heroTy
        width: root.width
        height: root.height
        transformOrigin: Item.TopLeft
        scale: root.heroScale
        z: 2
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

    ListeningWaveItem {
        id: listeningBackWave
        x: root.heroTx
        y: root.heroTy
        width: root.width
        height: root.height
        transformOrigin: Item.TopLeft
        scale: root.heroScale
        z: 1.5
        visible: root.fullscreenLayerActive && wallMotion.listeningPresence > 0.001
        waveOpacity: wallMotion.listeningPresence * root.fullscreenControlsOpacity
        level: wallMotion.smoothedVoiceLevel
        timeSec: wallMotion.hoverClockSec
    }

    // Live 3D Mascot Stage: rests in the right half of the upper Hero stage
    // and glides smoothly into full-screen mode with zero FBO reallocation.
    Item {
        id: mascotClipMask
        anchors.fill: parent
        anchors.topMargin: root.fullscreenLayerActive ? 0 : root.topInset
        clip: !root.fullscreenLayerActive
        z: 3
        visible: !root.chatReaderOpen && !root.scheduleReaderOpen

        Item {
            id: mascotSlot
            x: root.fullscreenLayerActive ? root.heroTx : root.mascotSlotRestX
            y: root.fullscreenLayerActive
               ? root.heroTy
               : (root.mascotSlotRestY - root.topInset)
            width: root.fullscreenLayerActive ? root.width : root.mascotSlotSize
            height: root.fullscreenLayerActive ? root.height : root.mascotSlotSize
            transformOrigin: Item.TopLeft
            scale: root.fullscreenLayerActive ? root.heroScale : 1.0

            MascotScene {
                id: scene
                anchors.fill: parent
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
                enabled: !root.modalOverlayOpen
                onTapped: function (point) { root.handleMascotTap(point.position) }
            }

            Text {
                visible: scene.loadState !== "ready"
                anchors.centerIn: parent
                color: theme.colors.textMuted
                font.pixelSize: root.fullscreenLayerActive ? 32 : 18
                text: scene.loadState === "error" ? i18n.modelLoadFailed : i18n.loadingModel
            }
        }
    }

    // Compact live full-duplex call status / hang-up pill beneath the home phone
    // (kept at z: 4 above mascotClipMask so taps never bleed into mascotSlot,
    // and clipped below topInset so scrolling never overlaps AppHeader).
    Item {
        id: homeVoicePillClip
        z: 4
        anchors.fill: parent
        anchors.topMargin: root.topInset
        clip: true
        opacity: root.homeUiOpacity
        visible: root.homeUiOpacity > 0.01
                 && root.homeVoicePillText.length > 0
                 && !root.modalOverlayOpen

        Rectangle {
            id: homeVoicePill
            anchors.right: parent.right
            anchors.rightMargin: root.homeGutter
            y: Math.max(12, homeWallPhoneShortcut.y + homeWallPhoneShortcut.height + 12)
            width: Math.min(520, homeVoicePillRow.implicitWidth + 32)
            height: 40
            radius: 20
            color: voiceCall.errorText.length > 0 ? "#CC3A1E1A" : "#D613262B"
            border.width: 1
            border.color: voiceCall.errorText.length > 0 ? "#99F28B75" : "#8062E0EE"

            Row {
                id: homeVoicePillRow
                anchors.centerIn: parent
                spacing: 8

                Rectangle {
                    visible: voiceCall.active && voiceCall.errorText.length === 0
                    width: 9
                    height: 9
                    radius: 4.5
                    color: voiceCall.stalled ? "#E7BD7D" : "#62E0EE"
                    anchors.verticalCenter: parent.verticalCenter

                    SequentialAnimation on opacity {
                        running: homeVoicePillClip.visible && voiceCall.active && voiceCall.errorText.length === 0
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.32; duration: 650; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                    }
                }

                Text {
                    width: Math.min(implicitWidth, 444)
                    text: root.homeVoicePillText
                    textFormat: Text.PlainText
                    color: "#F0F5F4"
                    font.family: theme.fontFamily
                    font.pixelSize: 20
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: voiceCall.active && voiceCall.errorText.length === 0
                    text: "×"
                    color: "#9FC9CE"
                    font.pixelSize: 22
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            TapHandler {
                enabled: voiceCall.active
                         && !root.mascotFullscreen
                         && root.fullscreenProgress < 0.05
                         && (homeVoicePill.y + homeVoicePill.height > 0)
                gesturePolicy: TapHandler.ReleaseWithinBounds
                onTapped: root.toggleHomeWallCall()
            }
        }
    }

    // Wall-phone hit target + voice notice pill (fullscreen mode) -------------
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
                textFormat: Text.PlainText
                color: theme.colors.text
                font.pixelSize: 22
                elide: Text.ElideRight
            }
        }
    }

    // Top-left back button in full-screen mascot mode -------------------------
    Item {
        id: fullscreenBackWrapper
        z: 5
        anchors.left: parent.left
        anchors.leftMargin: 56
        anchors.top: parent.top
        anchors.topMargin: root.topInset + 4
        width: fullscreenBackButton.width
        height: fullscreenBackButton.height
        opacity: root.fullscreenControlsOpacity
        visible: root.fullscreenControlsOpacity > 0.001
        transform: Translate {
            x: -16.0 * (1.0 - root.fullscreenControlsOpacity)
        }

        Rectangle {
            id: fullscreenBackButton
            enabled: root.mascotFullscreen
            height: 84
            width: fullscreenBackRow.implicitWidth + 68
            radius: 42
            color: fullscreenBackArea.pressed ? "#CC1E2B27" : "#B8151D1B"
            border.width: 1.5
            border.color: "#445E57"

            Row {
                id: fullscreenBackRow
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
                id: fullscreenBackArea
                anchors.fill: parent
                anchors.margins: -14
                enabled: root.mascotFullscreen
                onClicked: root.exitMascotFullscreen()
            }
        }
    }

    // Invisible right-edge swipe-left gesture to reach Task Stage when a
    // higher-priority offer or reply card is occupying the hero slot.
    Item {
        id: rightEdgeSwipeZone
        z: 4
        visible: root.homeUiOpacity > 0.001 && !root.modalOverlayOpen
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.topInset + 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: 48

        DragHandler {
            target: null
            enabled: !root.mascotFullscreen && root.fullscreenProgress < 0.05 && !root.modalOverlayOpen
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

    // Full-screen Recent Chat transcript reader overlay (`.feed-reader`) ------
    Rectangle {
        id: chatReaderOverlay
        z: 6
        anchors.fill: parent
        color: theme.colors.stageSurface
        visible: homeFeedStore.activeChatId.length > 0

        // Absorb pointer events so taps cannot pass through to HomePage.
        MouseArea {
            anchors.fill: parent
        }

        // Exact same top-left cyan ambient wash as HomePage and CommitmentPage.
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

        Column {
            id: chatReaderCol
            anchors.fill: parent
            anchors.leftMargin: 56
            anchors.rightMargin: 56
            anchors.topMargin: root.topInset
            anchors.bottomMargin: 36
            spacing: 16

            Item {
                id: chatReaderBackRow
                width: parent.width
                height: 92

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: 84
                    width: chatBackInnerRow.implicitWidth + 68
                    radius: 42
                    color: chatBackArea.pressed ? "#1E2B27" : "#151D1B"
                    border.width: 1.5
                    border.color: "#324640"

                    Row {
                        id: chatBackInnerRow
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
                        id: chatBackArea
                        anchors.fill: parent
                        anchors.margins: -14
                        onClicked: homeFeedStore.clearActiveChat()
                    }
                }
            }

            Text {
                id: chatReaderTitle
                width: parent.width
                text: root.activeChatTitle
                textFormat: Text.PlainText
                color: "#F0F2EE"
                font.family: theme.fontFamily
                font.pixelSize: 38
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Flickable {
                width: parent.width
                height: Math.max(0, chatReaderCol.height - chatReaderBackRow.height - chatReaderTitle.height - 32)
                contentWidth: width
                contentHeight: Math.max(height, chatTurnsCol.implicitHeight + 36)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    visible: homeFeedStore.activeChatLoading
                             || homeFeedStore.activeChatError.length > 0
                             || (homeFeedStore.activeChatMessages || []).length === 0
                    anchors.centerIn: parent
                    text: homeFeedStore.activeChatLoading
                          ? i18n.chatLoading
                          : (homeFeedStore.activeChatError.length > 0
                             ? i18n.chatLoadFailed
                             : i18n.chatEmpty)
                    color: "#B6BFBB"
                    font.family: theme.fontFamily
                    font.pixelSize: 26
                }

                Column {
                    id: chatTurnsCol
                    width: parent.width
                    visible: !homeFeedStore.activeChatLoading
                             && homeFeedStore.activeChatError.length === 0
                             && (homeFeedStore.activeChatMessages || []).length > 0
                    spacing: 0

                    Repeater {
                        model: homeFeedStore.activeChatMessages || []
                        delegate: Column {
                            width: chatTurnsCol.width
                            spacing: 8
                            topPadding: 18
                            bottomPadding: 18

                            Rectangle {
                                width: parent.width
                                height: 1
                                color: "#29302C"
                            }

                            Text {
                                visible: modelData.role !== "system"
                                text: modelData.role === "user" ? i18n.chatRoleUser : "Vio"
                                color: "#9EB5A9"
                                font.family: theme.fontFamily
                                font.pixelSize: 21
                                font.weight: Font.Medium
                            }

                            Text {
                                width: parent.width
                                text: modelData.content || ""
                                textFormat: Text.PlainText
                                color: "#F0F2EE"
                                font.family: theme.fontFamily
                                font.pixelSize: 25
                                lineHeight: 1.5
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }
    }

    // Helper setup confirmation modal (triggered by `去设置 ›`) ---------------
    Rectangle {
        id: helperSetupModalOverlay
        z: 6
        anchors.fill: parent
        color: "#D4000000"
        visible: root.helperSetupModalOpen

        MouseArea {
            anchors.fill: parent
            onClicked: root.helperSetupModalOpen = false
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(root.width - 112, 980)
            implicitHeight: helperModalCol.implicitHeight + 96
            height: implicitHeight
            radius: 36
            border.width: 2
            border.color: "#529686"
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#1F322D" }
                GradientStop { position: 1.0; color: "#131E1B" }
            }

            // Crisp top specular highlight so the modal stands out clearly against the scrim.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 36
                anchors.rightMargin: 36
                anchors.top: parent.top
                anchors.topMargin: 2
                height: 1.5
                color: "#559FE3DB"
            }

            MouseArea {
                anchors.fill: parent
            }

            Column {
                id: helperModalCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 52
                anchors.rightMargin: 52
                anchors.topMargin: 48
                spacing: 26

                Row {
                    spacing: 14

                    Rectangle {
                        width: 14
                        height: 14
                        radius: 7
                        color: "#A2D9CD"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: i18n.helperMessageLabel
                        color: "#A2D9CD"
                        font.family: theme.fontFamily
                        font.pixelSize: 32
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    width: parent.width
                    text: i18n.helperSetupModalTitle
                    textFormat: Text.PlainText
                    color: "#F7F9F7"
                    font.family: theme.fontFamily
                    font.pixelSize: 56
                    font.weight: Font.DemiBold
                }

                Text {
                    width: parent.width
                    text: i18n.helperSetupModalBody
                    textFormat: Text.PlainText
                    color: "#D2DDD9"
                    font.family: theme.fontFamily
                    font.pixelSize: 34
                    lineHeight: 1.5
                    wrapMode: Text.WordWrap
                }

                Item {
                    width: parent.width
                    height: 98

                    Row {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        spacing: 22

                        Rectangle {
                            height: 84
                            width: Math.max(176, helperModalCloseLabel.implicitWidth + 68)
                            radius: 42
                            color: helperModalCloseArea.pressed ? "#263632" : "#1B2724"
                            border.width: 1.5
                            border.color: "#4B635C"

                            Text {
                                id: helperModalCloseLabel
                                anchors.centerIn: parent
                                text: i18n.helperSetupModalClose
                                color: "#DCE7E3"
                                font.family: theme.fontFamily
                                font.pixelSize: 32
                                font.weight: Font.Medium
                            }

                            MouseArea {
                                id: helperModalCloseArea
                                anchors.fill: parent
                                onClicked: root.helperSetupModalOpen = false
                            }
                        }

                        Rectangle {
                            height: 84
                            width: Math.max(300, helperModalVoiceRow.implicitWidth + 80)
                            radius: 42
                            color: helperModalVoiceArea.pressed ? "#A6DBC9" : "#BDE9DC"

                            Row {
                                id: helperModalVoiceRow
                                anchors.centerIn: parent
                                spacing: 12

                                Text {
                                    text: i18n.helperSetupModalVoiceCta
                                    color: "#122621"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 32
                                    font.weight: Font.DemiBold
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    text: "›"
                                    color: "#122621"
                                    font.pixelSize: 38
                                    font.weight: Font.DemiBold
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: helperModalVoiceArea
                                anchors.fill: parent
                                onClicked: root.startHomeVoiceCall()
                            }
                        }
                    }
                }
            }
        }
    }

    ScheduleNoticeOverlay {
        id: scheduleNoticeOverlay
        z: 6
        anchors.fill: parent
        topInset: root.topInset
        open: root.scheduleReaderOpen
        reviewMode: root.scheduleReaderReviewMode
        notices: root.scheduleReaderReviewMode
                 ? (root.scheduleReviewNoticeSnapshot ? [root.scheduleReviewNoticeSnapshot] : [])
                 : (homeFeedStore.helperNotices || [])
        selectedNoticeId: root.scheduleReaderNoticeId
        busyNoticeId: homeFeedStore.noticeBusyId
        errorNoticeId: homeFeedStore.noticeErrorId
        onClosed: root.closeScheduleReader()
        onNoticeSelected: function (noticeId) {
            root.scheduleReaderNoticeId = noticeId
        }
        onMarkReadRequested: function (noticeId) {
            homeFeedStore.markHelperNoticeRead(noticeId)
        }
    }

    PerfOverlay {
        z: 7
        visible: perfRecorder.file.length > 0
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        clipName: scene.clips.currentClip
        paused: scene.clips.paused
    }
}
