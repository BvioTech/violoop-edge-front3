import QtQuick

// Proactive Ledger page redesigned to match HomePage's AMOLED dark-glass
// design system and ScheduleNoticeOverlay's fullscreen reader aesthetic.
// Backed by `commitmentStore` (`GET /todo/list`) plus live `homeFeedStore`
// offers and TabTab drafts. Polls only while open.
Rectangle {
    id: root
    color: theme.colors.stageSurface

    // Passed from AppShell (`header.height`, 76 px) so this full-bleed canvas
    // paints seamlessly behind the shared ambient AppHeader with zero seam.
    property int topInset: 0

    property string selectedFilter: "all"
    property string detailItemId: ""
    property string detailSessionId: ""
    property bool detailSessionlessOpen: false
    property var detailSnapshot: null
    property string lastAccountId: ""

    // Smooth live animation signals for running/waiting cards inside the unified ledger
    property real liveWave: 0.0
    NumberAnimation on liveWave {
        from: 0.0
        to: 1.0
        duration: 1800
        loops: Animation.Infinite
        running: root.visible && !root.detailOpen && root.hasLiveRunningItem
    }

    property real pulseLevel: 0.65
    SequentialAnimation on pulseLevel {
        loops: Animation.Infinite
        running: root.visible && !root.detailOpen && root.hasLiveRunningItem
        NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0.45; duration: 900; easing.type: Easing.InOutSine }
    }

    readonly property bool hasLiveRunningItem: {
        const list = root.combinedItems || []
        for (let i = 0; i < list.length; ++i) {
            const st = list[i] ? (list[i].status || "") : ""
            if (st === "running" || st === "waiting_reply" || st === "approval" || st === "preparing")
                return true
        }
        return false
    }

    readonly property var activeDetailItem: {
        const list = root.combinedItems || []
        if (root.detailItemId.length > 0) {
            for (let i = 0; i < list.length; ++i) {
                if (list[i] && list[i].id === root.detailItemId)
                    return list[i]
            }
        }
        if (root.detailSessionId.length > 0) {
            for (let i = 0; i < list.length; ++i) {
                if (list[i] && list[i].sessionId === root.detailSessionId)
                    return list[i]
            }
        }
        return root.detailSnapshot
    }

    readonly property bool detailUsesSession: root.detailSessionId.length > 0
    readonly property bool detailOpen: root.detailUsesSession
        ? (homeFeedStore.activeChatId === root.detailSessionId)
        : (root.detailSessionlessOpen && root.activeDetailItem !== null)

    readonly property string detailTitle: {
        const it = root.activeDetailItem
        return (it && it.fromWho && it.fromWho.length > 0)
            ? it.fromWho
            : i18n.ledgerDefaultTitle
    }
    readonly property string detailStatus: root.activeDetailItem ? (root.activeDetailItem.status || "") : ""
    readonly property string detailSource: root.activeDetailItem
        ? root.sourceLabel(root.activeDetailItem.sourceApp, root.activeDetailItem.kind)
        : ""
    readonly property string detailTimeText: root.activeDetailItem
        ? i18n.formatLedgerTime(root.activeDetailItem.askedAtMs)
        : ""

    readonly property var detailStaticTurns: {
        const it = root.activeDetailItem
        if (!it)
            return []
        const out = []
        if (it.ask && it.ask.length > 0)
            out.push({ role: "system", content: it.ask })
        const body = (it.draftRef && it.draftRef.length > 0)
            ? ((it.kind === "file" ? "📄 " : "") + it.draftRef)
            : (it.keywords || "")
        if (body.length > 0 && body !== it.ask)
            out.push({ role: "assistant", content: body })
        return out
    }

    function normalizeForMatch(text) {
        return (text || "").replace(/[\s·|*_#>`\-—/]+/g, "")
    }

    function chatContainsText(chat, snippet) {
        const needle = root.normalizeForMatch(snippet).slice(0, 24)
        if (needle.length === 0)
            return true
        for (let i = 0; i < chat.length; ++i) {
            const c = root.normalizeForMatch(chat[i] ? chat[i].content : "")
            if (c.indexOf(needle) >= 0)
                return true
        }
        return false
    }

    readonly property var detailTurns: {
        if (root.detailUsesSession) {
            const chat = homeFeedStore.activeChatMessages || []
            if (chat.length > 0) {
                const it = root.activeDetailItem
                const extra = []
                if (it && it.ask && it.ask.length > 0 && !root.chatContainsText(chat, it.ask))
                    extra.push({ role: "system", content: it.ask })
                const storedBody = it
                    ? ((it.draftRef && it.draftRef.length > 0)
                       ? ((it.kind === "file" ? "📄 " : "") + it.draftRef)
                       : (it.keywords || ""))
                    : ""
                if (storedBody.length > 0 && storedBody !== (it ? it.ask : "") && !root.chatContainsText(chat, it.draftRef || it.keywords || ""))
                    extra.push({ role: "system", content: storedBody })
                return extra.length > 0 ? extra.concat(chat) : chat
            }
            if (!homeFeedStore.activeChatLoading && root.detailStaticTurns.length > 0)
                return root.detailStaticTurns
            return []
        }
        return root.detailStaticTurns
    }

    function canOpenItem(item) {
        if (!item)
            return false
        if (item.sessionId && item.sessionId.length > 0)
            return true
        return Boolean((item.draftRef && item.draftRef.length > 0)
                       || (item.ask && item.ask.length > 0)
                       || (item.keywords && item.keywords.length > 0))
    }

    function closeDetail() {
        const sid = root.detailSessionId
        root.detailItemId = ""
        root.detailSessionId = ""
        root.detailSessionlessOpen = false
        root.detailSnapshot = null
        if (sid.length > 0 && homeFeedStore.activeChatId === sid)
            homeFeedStore.clearActiveChat()
    }

    function openDetail(item) {
        if (!root.canOpenItem(item))
            return
        if (item.isLiveTask === true && item.sessionId && item.sessionId.length > 0) {
            taskSessionStore.selectedSessionId = item.sessionId
            nav.push("TaskStagePage.qml")
            return
        }
        const prevSid = root.detailSessionId
        const nextSid = item.sessionId || ""
        root.detailItemId = item.id || ""
        root.detailSessionId = nextSid
        root.detailSessionlessOpen = (nextSid.length === 0)
        root.detailSnapshot = item
        ledgerDetailFlick.contentY = 0
        if (nextSid.length > 0) {
            homeFeedStore.loadChatHistory(nextSid)
        } else if (prevSid.length > 0 && homeFeedStore.activeChatId === prevSid) {
            homeFeedStore.clearActiveChat()
        }
    }

    Component.onCompleted: {
        root.lastAccountId = homeFeedStore.accountId
        commitmentStore.startList()
        taskSessionStore.requestSnapshot()
    }
    Component.onDestruction: {
        root.closeDetail()
        commitmentStore.stopList()
    }

    Connections {
        target: homeFeedStore
        function onFeedChanged() {
            if (homeFeedStore.accountId !== root.lastAccountId) {
                root.lastAccountId = homeFeedStore.accountId
                root.selectedFilter = "all"
                root.closeDetail()
            }
        }
    }

    onSelectedFilterChanged: ledgerFlick.contentY = 0

    // Unified Task Ledger merge with strict sessionId deduplication and clear
    // source priority:
    //   1. Live running / waiting tasks (`taskSessionStore.sessions`)
    //   2. Live active offer (`homeFeedStore.offer`)
    //   3. Persisted account-scoped proactive + task history (`/todo/list`)
    //   4. Live PC TabTab drafts (`homeFeedStore.drafts`)
    readonly property var combinedItems: {
        const out = []
        const seen = {}
        const seenSessions = {}
        const persisted = commitmentStore.items || []
        const persistedBySession = {}
        for (let i = 0; i < persisted.length; ++i) {
            const p = persisted[i]
            if (p && p.sessionId && p.sessionId.length > 0 && !persistedBySession[p.sessionId])
                persistedBySession[p.sessionId] = p
        }

        // Priority 1: Live running / waiting / recently-completed tasks
        const liveTasks = taskSessionStore.sessions || []
        for (let i = 0; i < liveTasks.length; ++i) {
            const t = liveTasks[i]
            if (!t || !t.sessionId || t.sessionId.length === 0)
                continue
            const sid = t.sessionId
            if (seenSessions[sid])
                continue
            seenSessions[sid] = true
            const key = "live:" + sid
            seen[key] = true
            const base = persistedBySession[sid] || null
            const st = t.status || (t.isBusy ? "running" : "done")
            const isLiveTask = t.isBusy === true || t.isWaiting === true
            let preview = ""
            if (!isLiveTask && base && base.draftRef && base.draftRef.length > 0) {
                // Keep stored persisted result intact for recently completed entries
                preview = base.draftRef
            } else if (st === "waiting_reply" || st === "approval") {
                preview = (t.pendingPrompt && t.pendingPrompt.length > 0)
                    ? t.pendingPrompt
                    : (st === "waiting_reply" ? i18n.agentTaskWaitingReplyFallback : i18n.agentTaskWaitingApprovalFallback)
            } else if (t.currentStepTitle && t.currentStepTitle.length > 0) {
                if (t.totalSteps > 0) {
                    const idx = t.currentStepNumber > 0
                        ? t.currentStepNumber
                        : Math.min(t.totalSteps, (t.completedSteps || 0) + 1)
                    preview = i18n.agentTaskStepLine(idx, t.totalSteps, t.currentStepTitle)
                } else {
                    preview = t.currentStepTitle
                }
            } else if (t.currentStepDetail && t.currentStepDetail.length > 0) {
                preview = t.currentStepDetail
            } else if (t.isBusy) {
                preview = i18n.stageWorkingDetail
            } else if (base && base.draftRef) {
                preview = base.draftRef
            }
            const inferredKind = base && base.kind
                ? base.kind
                : (sid.indexOf("voice_") === 0 ? "voice" : "task")
            const bestTs = (t.updatedAtMs && t.updatedAtMs > 0)
                ? t.updatedAtMs
                : (base && base.askedAtMs ? base.askedAtMs : 0)
            out.push({
                id: (!isLiveTask && base && base.id) ? base.id : key,
                sessionId: sid,
                fromWho: (t.title && t.title.length > 0)
                    ? t.title
                    : (base && base.fromWho ? base.fromWho : i18n.agentTaskDefaultTitle),
                ask: base ? (base.ask || "") : "",
                kind: inferredKind,
                status: st,
                sourceApp: base ? (base.sourceApp || "") : "",
                draftRef: preview,
                keywords: base ? (base.keywords || "") : "",
                askedAtMs: bestTs,
                isLiveTask: isLiveTask,
                hasPlan: t.hasPlan === true,
                totalSteps: t.totalSteps || 0,
                completedSteps: t.completedSteps || 0,
                progress: t.progress || 0
            })
        }

        // Priority 2: Live active PC offer (preserving persisted result fields if sharing a sessionId)
        if (homeFeedStore.hasOffer) {
            const o = homeFeedStore.offer
            const oSid = o.sessionId || ""
            const oInst = o.instanceId || ""
            const oKey = "offer:" + (o.id || "live") + (oInst.length > 0 ? (":" + oInst) : "")
            if (!seen[oKey] && (oSid.length === 0 || !seenSessions[oSid])) {
                const oBase = oSid.length > 0 ? (persistedBySession[oSid] || null) : null
                seen[oKey] = true
                if (oSid.length > 0)
                    seenSessions[oSid] = true
                const oStatus = o.status === "submitted"
                    ? (o.source === "device_proactive" ? "fulfilled" : "running")
                    : (o.status || "offer")
                const oDraft = (oBase && oBase.draftRef && oBase.draftRef.length > 0)
                    ? oBase.draftRef
                    : (o.statusDetail || "")
                out.push({
                    id: oKey,
                    sessionId: oSid,
                    fromWho: o.title || (oBase && oBase.fromWho ? oBase.fromWho : i18n.ledgerDefaultTitle),
                    ask: (o.body && o.body.length > 0) ? o.body : (o.rationale || (oBase ? (oBase.ask || "") : "")),
                    kind: (oBase && oBase.kind) ? oBase.kind : "proactive",
                    status: oStatus,
                    sourceApp: (o.recipient && o.recipient.length > 0) ? o.recipient : (oBase ? (oBase.sourceApp || "") : ""),
                    draftRef: oDraft,
                    keywords: oBase ? (oBase.keywords || "") : "",
                    askedAtMs: (o.updatedAtMs && o.updatedAtMs > 0) ? o.updatedAtMs : (oBase ? (oBase.askedAtMs || 0) : 0)
                })
            }
        }

        // Priority 3: Persisted proactive + actionable task history (`/todo/list`)
        for (let i = 0; i < persisted.length; ++i) {
            const item = persisted[i]
            if (!item)
                continue
            const key = item.id || ("row:" + i)
            const sid = item.sessionId || ""
            if (seen[key] || (sid.length > 0 && seenSessions[sid]))
                continue
            seen[key] = true
            if (sid.length > 0)
                seenSessions[sid] = true
            out.push(item)
        }

        // Priority 4: Live PC TabTab drafts
        const drafts = homeFeedStore.drafts || []
        for (let i = 0; i < drafts.length; ++i) {
            const d = drafts[i]
            const key = "draft:" + (d.id || i)
            if (seen[key])
                continue
            seen[key] = true
            out.push({
                id: key,
                sessionId: "",
                fromWho: d.label || d.app || "",
                ask: d.message || d.taskTitle || d.fileName || "",
                kind: d.fileName && d.fileName.length > 0 ? "file" : "reply",
                status: d.state || "ready",
                sourceApp: d.app || "",
                draftRef: d.fileName && d.fileName.length > 0 ? d.fileName : (d.draft || ""),
                keywords: "",
                askedAtMs: d.stampMs || 0
            })
        }

        // Pin active / waiting tasks at the top, then sort newest-first.
        out.sort(function (a, b) {
            const aPin = root.isPinnedActiveStatus(a.status) ? 1 : 0
            const bPin = root.isPinnedActiveStatus(b.status) ? 1 : 0
            if (aPin !== bPin)
                return bPin - aPin
            return (b.askedAtMs || 0) - (a.askedAtMs || 0)
        })
        return out
    }

    function isPinnedActiveStatus(status) {
        return status === "running"
            || status === "waiting_reply"
            || status === "approval"
            || status === "preparing"
            || status === "offer"
    }

    function isWaitingStatus(status) {
        return status === "waiting_reply" || status === "approval" || status === "offer"
    }

    function itemBucket(item) {
        const status = item ? (item.status || "") : ""
        switch (status) {
        case "fulfilled":
        case "done":
        case "confirmed":
        case "dropped":
        case "dismissed":
        case "stale":
            return "done"
        case "failed":
        case "error":
            return (item && item.isLiveTask === true) ? "active" : "done"
        default:
            return "active"
        }
    }

    readonly property var filteredItems: {
        const all = root.combinedItems || []
        if (root.selectedFilter === "all")
            return all
        const out = []
        for (let i = 0; i < all.length; ++i) {
            if (root.itemBucket(all[i]) === root.selectedFilter)
                out.push(all[i])
        }
        return out
    }

    function isHighlightedStatus(status) {
        switch (status) {
        case "open":
        case "preparing":
        case "pending":
        case "running":
        case "waiting_reply":
        case "offer":
        case "approval":
        case "drafted":
        case "ready":
            return true
        default:
            return false
        }
    }

    function isErrorStatus(status) {
        return status === "failed" || status === "error"
    }

    function statusAccent(status) {
        switch (status) {
        case "drafted":
        case "fulfilled":
        case "confirmed":
        case "ready":
        case "done":
            return theme.colors.stageReady
        case "open":
        case "preparing":
        case "pending":
        case "running":
            return "#5DE2EC"
        case "waiting_reply":
        case "approval":
        case "offer":
            return theme.colors.stageAttention
        case "failed":
        case "error":
            return theme.colors.stageError
        default:
            return theme.colors.stageMuted
        }
    }

    function statusChipBg(status) {
        switch (status) {
        case "drafted":
        case "fulfilled":
        case "confirmed":
        case "ready":
        case "done":
            return theme.colors.stageChipReady
        case "open":
        case "preparing":
        case "pending":
        case "running":
            return theme.colors.stageChipWorking
        case "waiting_reply":
        case "approval":
        case "offer":
            return theme.colors.stageChipAttention
        case "failed":
        case "error":
            return theme.colors.stageChipError
        default:
            return theme.colors.stageChipMuted
        }
    }

    function statusLabel(status) {
        switch (status) {
        case "open":
        case "preparing":
        case "pending":
            return i18n.ledgerStatePreparing
        case "running":
            return i18n.ledgerStateRunning
        case "waiting_reply":
            return i18n.ledgerStateWaitingReply
        case "offer":
        case "approval":
            return i18n.ledgerStateOffer
        case "drafted":
        case "ready":
            return i18n.ledgerStateReady
        case "fulfilled":
        case "done":
            return i18n.ledgerStateCompleted
        case "confirmed":
            return i18n.ledgerStateConfirmed
        case "failed":
        case "error":
            return i18n.ledgerStateFailed
        case "dropped":
        case "dismissed":
            return i18n.ledgerStateDismissed
        case "stale":
            return i18n.ledgerStateStale
        default:
            return status && status.length > 0 ? status : i18n.ledgerStateUnknown
        }
    }

    function sourceLabel(sourceApp, kind) {
        const src = (sourceApp || "").toLowerCase()
        if (src.indexOf("wechat") >= 0 || src.indexOf("weixin") >= 0)
            return i18n.ledgerSourceWeChat
        if (src.indexOf("feishu") >= 0 || src.indexOf("lark") >= 0)
            return i18n.ledgerSourceFeishu
        if (src.indexOf("mail") >= 0 || src.indexOf("outlook") >= 0)
            return i18n.ledgerSourceEmail
        if (sourceApp && sourceApp.length > 0)
            return sourceApp
        if (kind === "proactive")
            return i18n.ledgerSourceProactive
        if (kind === "voice")
            return i18n.ledgerSourceVoice
        if (kind === "task")
            return i18n.ledgerSourceTask
        if (kind && kind.length > 0)
            return kind.toUpperCase()
        return i18n.ledgerSourceAgent
    }

    function inlineBarOpacity(segIdx, totalSegs, item) {
        if (!item)
            return 0.22
        const st = item.status || ""
        if (item.totalSteps > 0) {
            const filled = Math.round(Math.max(0, Math.min(1, item.progress || 0)) * totalSegs)
            if (segIdx < filled)
                return 1.0
            if (st === "running" && segIdx === filled)
                return 0.35 + 0.55 * root.pulseLevel
            return 0.20
        }
        if (st === "waiting_reply" || st === "approval")
            return segIdx < 5 ? (0.45 + 0.55 * root.pulseLevel) : 0.20
        const pos = root.liveWave * (totalSegs + 2) - 1
        const dist = Math.abs(segIdx - pos)
        return dist < 2.0 ? Math.max(0.24, 1.0 - dist * 0.38) : 0.20
    }

    function previewTextFor(item) {
        if (!item)
            return ""
        if (item.draftRef && item.draftRef.length > 0)
            return (item.kind === "file" ? "📄 " : "") + item.draftRef
        if (item.ask && item.ask.length > 0)
            return item.ask
        if (item.keywords && item.keywords.length > 0)
            return item.keywords
        return ""
    }

    // Subtle top-left cyan ambient wash identical to HomePage's AMOLED surface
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

    // Main list shell positioned cleanly below the shared 76 px ambient AppHeader
    Item {
        id: listShell
        anchors.fill: parent
        anchors.topMargin: root.topInset
        anchors.leftMargin: 56
        anchors.rightMargin: 56
        enabled: !root.detailOpen

        // ── Top Navigation Row: [‹ 返回首页]  主动事项台账  N 项 ─────────────
        Item {
            id: ledgerHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 92

            Row {
                id: headerLeftRow
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 24

                // Generous touch-friendly pill back button unified across pages
                Rectangle {
                    id: homeBackBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: 84
                    width: homeBackRow.implicitWidth + 68
                    radius: 42
                    color: homeBackArea.pressed ? "#1E2B27" : "#151D1B"
                    border.width: 1.5
                    border.color: "#324640"

                    Row {
                        id: homeBackRow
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
                        id: homeBackArea
                        anchors.fill: parent
                        anchors.margins: -14
                        onClicked: nav.pop()
                    }
                }

                Text {
                    text: i18n.ledgerTitle
                    color: "#F5F7F5"
                    font.family: theme.fontFamily
                    font.pixelSize: 42
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: root.combinedItems.length > 0
                    text: i18n.ledgerCountLabel(root.filteredItems.length)
                    color: "#7E938C"
                    font.family: theme.fontFamily
                    font.pixelSize: 26
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 2
                }
            }
        }

        // ── Dedicated Spacious Filter Pill Bar (All / Active / Done) ─────────
        Row {
            id: filterBarRow
            visible: root.combinedItems.length > 0
            anchors.left: parent.left
            anchors.top: ledgerHeader.bottom
            anchors.topMargin: 16
            height: visible ? 74 : 0
            spacing: 18

            Repeater {
                model: [
                    { id: "all",    label: i18n.stageFilterAll },
                    { id: "active", label: i18n.stageFilterActive },
                    { id: "done",   label: i18n.stageFilterFinished }
                ]
                delegate: Rectangle {
                    readonly property bool active: root.selectedFilter === modelData.id
                    height: 74
                    width: Math.max(196, filterLabel.implicitWidth + 76)
                    radius: 37
                    color: active
                           ? "#1E352F"
                           : (filterArea.pressed ? "#192421" : "#131B19")
                    border.width: active ? 1.5 : 1
                    border.color: active ? "#4A8778" : "#283833"

                    Text {
                        id: filterLabel
                        anchors.centerIn: parent
                        text: modelData.label
                        color: active ? "#E8F7F2" : "#9BB0A9"
                        font.family: theme.fontFamily
                        font.pixelSize: 32
                        font.weight: active ? Font.DemiBold : Font.Medium
                    }

                    MouseArea {
                        id: filterArea
                        anchors.fill: parent
                        anchors.margins: -6
                        onClicked: root.selectedFilter = modelData.id
                    }
                }
            }
        }

        // Subtle inline refresh error banner (only when stale rows are shown)
        Rectangle {
            id: refreshErrorBar
            visible: commitmentStore.errorText.length > 0 && root.combinedItems.length > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: filterBarRow.visible ? filterBarRow.bottom : ledgerHeader.bottom
            anchors.topMargin: 12
            height: visible ? 46 : 0
            radius: 14
            color: "#261B18"
            border.width: 1
            border.color: "#5C3931"

            Text {
                anchors.centerIn: parent
                text: i18n.ledgerRefreshFailed
                color: theme.colors.stageError
                font.family: theme.fontFamily
                font.pixelSize: 22
            }
        }

        // ── Scrollable Card Viewport ─────────────────────────────────────────
        Item {
            id: ledgerViewport
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: refreshErrorBar.visible
                         ? refreshErrorBar.bottom
                         : (filterBarRow.visible ? filterBarRow.bottom : ledgerHeader.bottom)
            anchors.topMargin: 18
            anchors.bottom: parent.bottom

            readonly property bool listOverflows: ledgerList.implicitHeight + 56 > ledgerFlick.height + 4

            Flickable {
                id: ledgerFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: Math.max(height, ledgerList.implicitHeight + 60)
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                // Loading / Error / Empty states (never show "empty" on a failed initial load)
                Column {
                    visible: root.filteredItems.length === 0
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -24
                    spacing: 14

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: {
                            if (root.combinedItems.length > 0)
                                return i18n.ledgerFilterEmpty
                            if (!commitmentStore.loaded)
                                return i18n.ledgerLoading
                            return commitmentStore.errorText.length > 0
                                ? i18n.ledgerRefreshFailed
                                : i18n.ledgerEmpty
                        }
                        color: (root.combinedItems.length === 0
                                && commitmentStore.loaded
                                && commitmentStore.errorText.length > 0)
                            ? theme.colors.stageError
                            : "#8DA09A"
                        font.family: theme.fontFamily
                        font.pixelSize: 28
                        font.weight: Font.Medium
                    }
                }

                Column {
                    id: ledgerList
                    y: 6
                    width: parent.width
                    spacing: 20
                    visible: root.filteredItems.length > 0

                    Repeater {
                        model: root.filteredItems
                        delegate: Rectangle {
                            id: entryCard
                            readonly property var item: modelData
                            readonly property bool canOpen: root.canOpenItem(item)
                            readonly property bool highlighted: root.isHighlightedStatus(item.status)
                            readonly property bool waiting: root.isWaitingStatus(item.status)
                            readonly property bool running: item.status === "running"
                            readonly property bool errored: root.isErrorStatus(item.status)
                            readonly property color accent: root.statusAccent(item.status)
                            readonly property string sourceText: root.sourceLabel(item.sourceApp, item.kind)
                            readonly property string timeText: i18n.formatLedgerTime(item.askedAtMs)
                            readonly property string previewText: root.previewTextFor(item)

                            width: ledgerList.width
                            implicitHeight: cardCol.implicitHeight + 52
                            height: implicitHeight
                            radius: 28
                            border.width: (waiting || running) ? 1.5 : 1
                            border.color: errored
                                          ? "#6E4339"
                                          : (waiting
                                             ? "#9E763E"
                                             : (running ? "#3A7D82" : (highlighted ? "#42776A" : "#24332E")))
                            scale: (cardArea.pressed && canOpen) ? 0.992 : 1.0
                            opacity: (cardArea.pressed && canOpen) ? 0.86 : 1.0
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                            Behavior on opacity { NumberAnimation { duration: 100 } }

                            gradient: Gradient {
                                GradientStop {
                                    position: 0.0
                                    color: entryCard.errored
                                           ? "#251A18"
                                           : (entryCard.waiting
                                              ? "#2B2115"
                                              : (entryCard.running
                                                 ? "#182D2E"
                                                 : (entryCard.highlighted ? "#1B2D28" : "#131B19")))
                                }
                                GradientStop {
                                    position: 1.0
                                    color: entryCard.errored
                                           ? "#14100F"
                                           : (entryCard.waiting
                                              ? "#14100B"
                                              : (entryCard.running
                                                 ? "#0C1517"
                                                 : (entryCard.highlighted ? "#101917" : "#0D1211")))
                                }
                            }

                            // Subtle top glass rim highlight matching HomePage's proactive card
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.leftMargin: 28
                                anchors.rightMargin: 28
                                anchors.top: parent.top
                                anchors.topMargin: 1
                                height: 1
                                color: entryCard.errored
                                       ? "#2CEFA38E"
                                       : (entryCard.waiting
                                          ? "#44E7BD7D"
                                          : (entryCard.running
                                             ? "#445DE2EC"
                                             : (entryCard.highlighted ? "#3381D8D7" : "#16FFFFFF")))
                            }

                            MouseArea {
                                id: cardArea
                                anchors.fill: parent
                                enabled: entryCard.canOpen
                                onClicked: root.openDetail(entryCard.item)
                            }

                            Column {
                                id: cardCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 36
                                anchors.rightMargin: 36
                                anchors.topMargin: 26
                                spacing: 12

                                // Row 1: [● Status · Source] .................. [Time]
                                Item {
                                    width: parent.width
                                    height: 34

                                    Row {
                                        id: metaLeftRow
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(120, parent.width - timeLabel.implicitWidth - 24)
                                        spacing: 12

                                        Rectangle {
                                            id: statusDot
                                            width: 10
                                            height: 10
                                            radius: 5
                                            color: entryCard.accent
                                            opacity: (entryCard.running || entryCard.waiting) ? root.pulseLevel : 1.0
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            id: statusText
                                            text: root.statusLabel(entryCard.item.status)
                                            textFormat: Text.PlainText
                                            color: entryCard.accent
                                            font.family: theme.fontFamily
                                            font.pixelSize: 24
                                            font.weight: Font.DemiBold
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            visible: entryCard.sourceText.length > 0
                                            width: Math.min(implicitWidth,
                                                            Math.max(0, metaLeftRow.width
                                                                     - statusDot.width
                                                                     - statusText.implicitWidth
                                                                     - 24))
                                            text: "·  " + entryCard.sourceText
                                            textFormat: Text.PlainText
                                            color: "#8FA39C"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 24
                                            elide: Text.ElideRight
                                            maximumLineCount: 1
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    Text {
                                        id: timeLabel
                                        visible: entryCard.timeText.length > 0
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: entryCard.timeText
                                        textFormat: Text.PlainText
                                        color: "#7D908A"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 23
                                    }
                                }

                                // Row 2: Crisp card title
                                Text {
                                    width: parent.width
                                    text: (entryCard.item.fromWho && entryCard.item.fromWho.length > 0)
                                        ? entryCard.item.fromWho
                                        : i18n.ledgerDefaultTitle
                                    textFormat: Text.PlainText
                                    color: "#F4F7F5"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 32
                                    font.weight: Font.DemiBold
                                    lineHeight: 1.28
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                // Row 3: Concise 2-line preview (tap card for full reader)
                                Text {
                                    visible: entryCard.previewText.length > 0
                                    width: parent.width
                                    text: entryCard.previewText
                                    textFormat: Text.PlainText
                                    color: "#9FB0AA"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 25
                                    lineHeight: 1.48
                                    wrapMode: Text.WordWrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                }

                                // Optional inline segmented energy strip for active running/waiting tasks
                                Row {
                                    visible: entryCard.running || entryCard.waiting
                                    width: parent.width
                                    spacing: 8

                                    Repeater {
                                        model: 12
                                        delegate: Rectangle {
                                            width: (cardCol.width - 11 * 8) / 12
                                            height: 8
                                            radius: 4
                                            color: entryCard.accent
                                            opacity: root.inlineBarOpacity(index, 12, entryCard.item)
                                        }
                                    }
                                }

                                // Row 4: Quiet right-aligned detail / progress affordance
                                Item {
                                    visible: entryCard.canOpen
                                    width: parent.width
                                    height: 30

                                    Row {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6

                                        Text {
                                            text: entryCard.item.isLiveTask === true
                                                  ? i18n.ledgerViewProgress
                                                  : i18n.ledgerViewDetail
                                            color: entryCard.waiting ? "#E8C78E" : "#96CFC2"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 23
                                            font.weight: Font.Medium
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            text: "›"
                                            color: entryCard.waiting ? "#E8C78E" : "#96CFC2"
                                            font.pixelSize: 28
                                            font.weight: Font.Medium
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Soft bottom fade when cards extend below the viewport
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 52
                visible: ledgerViewport.listOverflows
                         && (ledgerFlick.contentY + ledgerFlick.height < ledgerFlick.contentHeight - 8)
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#00090D0E" }
                    GradientStop { position: 1.0; color: "#FF090D0E" }
                }
            }
        }
    }

    // Fullscreen detail reader matching ScheduleNoticeOverlay's editorial layout
    Rectangle {
        id: ledgerDetailOverlay
        z: 10
        anchors.fill: parent
        color: theme.colors.stageSurface
        visible: root.detailOpen

        // Consume pointer input so taps cannot fall through to underlying cards.
        MouseArea {
            anchors.fill: parent
        }

        // Exact same ambient cyan wash as HomePage and list view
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
            anchors.leftMargin: 56
            anchors.rightMargin: 56
            anchors.topMargin: root.topInset
            anchors.bottomMargin: 36

            // Fixed top bar: [‹ 返回台账] ................ [● 状态]
            Item {
                id: detailTopBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 92

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: 84
                    width: detailBackRow.implicitWidth + 68
                    radius: 42
                    color: detailBackArea.pressed ? "#1E2B27" : "#151D1B"
                    border.width: 1.5
                    border.color: "#324640"

                    Row {
                        id: detailBackRow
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
                            text: i18n.ledgerBack
                            color: "#E4EFEA"
                            font.family: theme.fontFamily
                            font.pixelSize: 36
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: detailBackArea
                        anchors.fill: parent
                        anchors.margins: -14
                        onClicked: root.closeDetail()
                    }
                }

                Rectangle {
                    visible: root.detailStatus.length > 0
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 54
                    width: detailStatusRow.implicitWidth + 36
                    radius: 27
                    color: root.statusChipBg(root.detailStatus)
                    border.width: 1.5
                    border.color: root.statusAccent(root.detailStatus)

                    Row {
                        id: detailStatusRow
                        anchors.centerIn: parent
                        spacing: 10

                        Rectangle {
                            width: 12
                            height: 12
                            radius: 6
                            color: root.statusAccent(root.detailStatus)
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: root.statusLabel(root.detailStatus)
                            color: root.statusAccent(root.detailStatus)
                            font.family: theme.fontFamily
                            font.pixelSize: 26
                            font.weight: Font.DemiBold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // Fixed meta + title header
            Column {
                id: detailHeaderCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: detailTopBar.bottom
                anchors.topMargin: 22
                spacing: 12

                Row {
                    visible: root.detailSource.length > 0 || root.detailTimeText.length > 0
                    width: parent.width
                    spacing: 14

                    Rectangle {
                        width: 10
                        height: 10
                        radius: 5
                        color: root.statusAccent(root.detailStatus)
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        visible: root.detailSource.length > 0
                        text: root.detailSource
                        textFormat: Text.PlainText
                        color: "#A8C3BC"
                        font.family: theme.fontFamily
                        font.pixelSize: 26
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        visible: root.detailTimeText.length > 0
                        text: (root.detailSource.length > 0 ? "·  " : "") + root.detailTimeText
                        textFormat: Text.PlainText
                        color: "#8EA29C"
                        font.family: theme.fontFamily
                        font.pixelSize: 26
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    width: parent.width
                    text: root.detailTitle
                    textFormat: Text.PlainText
                    color: "#F5F7F5"
                    font.family: theme.fontFamily
                    font.pixelSize: 44
                    font.weight: Font.DemiBold
                    lineHeight: 1.24
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#22302C"
                }
            }

            // Scrollable transcript / result viewport
            Item {
                id: detailViewport
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: detailHeaderCol.bottom
                anchors.topMargin: 18
                anchors.bottom: parent.bottom

                readonly property var turns: root.detailTurns
                readonly property bool isLoading: root.detailUsesSession && homeFeedStore.activeChatLoading
                readonly property bool chatLoadFailed: root.detailUsesSession && homeFeedStore.activeChatError.length > 0
                readonly property bool hasError: detailViewport.chatLoadFailed && detailViewport.turns.length === 0
                readonly property bool detailOverflows: ledgerTurnsCol.implicitHeight + 48 > ledgerDetailFlick.height + 4

                Flickable {
                    id: ledgerDetailFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: Math.max(height, ledgerTurnsCol.implicitHeight + 56)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Text {
                        visible: detailViewport.isLoading
                                 || detailViewport.hasError
                                 || detailViewport.turns.length === 0
                        anchors.centerIn: parent
                        text: detailViewport.isLoading
                              ? i18n.chatLoading
                              : (detailViewport.hasError
                                 ? i18n.chatLoadFailed
                                 : i18n.chatEmpty)
                        color: detailViewport.hasError
                               ? theme.colors.stageError
                               : "#8FA29C"
                        font.family: theme.fontFamily
                        font.pixelSize: 28
                    }

                    Column {
                        id: ledgerTurnsCol
                        width: parent.width
                        visible: !detailViewport.isLoading
                                 && !detailViewport.hasError
                                 && detailViewport.turns.length > 0
                        spacing: 22

                        // Surface transcript fetch failure even when fallback ledger fields are shown
                        Rectangle {
                            visible: detailViewport.chatLoadFailed
                            width: parent.width
                            height: 46
                            radius: 14
                            color: "#261B18"
                            border.width: 1
                            border.color: "#5C3931"

                            Text {
                                anchors.centerIn: parent
                                text: i18n.chatLoadFailed
                                color: theme.colors.stageError
                                font.family: theme.fontFamily
                                font.pixelSize: 22
                            }
                        }

                        Repeater {
                            model: detailViewport.turns
                            delegate: Item {
                                readonly property bool isUser: modelData.role === "user"
                                readonly property bool isSystem: modelData.role === "system"
                                readonly property bool showSpeaker: !isSystem && detailViewport.turns.length > 1
                                width: ledgerTurnsCol.width
                                implicitHeight: isUser || isSystem
                                    ? turnBox.implicitHeight
                                    : assistantCol.implicitHeight
                                height: implicitHeight

                                // User / system turn rendered in a quiet dark-glass inset card
                                Rectangle {
                                    id: turnBox
                                    visible: isUser || isSystem
                                    width: parent.width
                                    implicitHeight: boxCol.implicitHeight + 36
                                    height: implicitHeight
                                    radius: 22
                                    color: isUser ? "#14201D" : "#111819"
                                    border.width: 1
                                    border.color: isUser ? "#2A3E38" : "#222E2C"

                                    Column {
                                        id: boxCol
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.leftMargin: 28
                                        anchors.rightMargin: 28
                                        anchors.topMargin: 18
                                        spacing: 8

                                        Text {
                                            visible: showSpeaker
                                            text: i18n.chatRoleUser
                                            color: "#96B5AA"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 22
                                            font.weight: Font.Medium
                                        }

                                        Text {
                                            width: parent.width
                                            text: modelData.content || ""
                                            textFormat: Text.PlainText
                                            color: isUser ? "#EBF2EE" : "#A6B6B1"
                                            font.family: theme.fontFamily
                                            font.pixelSize: isUser ? 27 : 25
                                            lineHeight: 1.52
                                            wrapMode: Text.Wrap
                                        }
                                    }
                                }

                                // Vio assistant result rendered directly on the editorial dark canvas
                                Column {
                                    id: assistantCol
                                    visible: !isUser && !isSystem
                                    width: parent.width
                                    spacing: 10

                                    Text {
                                        visible: showSpeaker
                                        text: "Vio"
                                        color: "#96CFC2"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 23
                                        font.weight: Font.DemiBold
                                    }

                                    Text {
                                        width: parent.width
                                        text: modelData.content || ""
                                        textFormat: Text.PlainText
                                        color: "#D5DFDB"
                                        font.family: theme.fontFamily
                                        font.pixelSize: 29
                                        lineHeight: 1.58
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }
                }

                // Soft bottom fade when transcript overflows
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 48
                    visible: detailViewport.detailOverflows
                             && (ledgerDetailFlick.contentY + ledgerDetailFlick.height < ledgerDetailFlick.contentHeight - 8)
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#00090D0E" }
                        GradientStop { position: 1.0; color: "#FF090D0E" }
                    }
                }
            }
        }
    }

    // Left-edge swipe-right shortcut back to HomePage (matching TaskStagePage)
    Item {
        visible: !root.detailOpen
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
