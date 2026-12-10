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
    readonly property bool modalOverlayOpen: root.detailOpen

    property string selectedFilter: "all"
    property string detailItemId: ""
    property string detailSessionId: ""
    property bool detailSessionlessOpen: false
    property var detailSnapshot: null
    property string lastAccountId: ""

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

    // Merge persisted account-scoped proactive handoffs (`/todo/list`),
    // real-time PC TabTab drafts, and the live active offer (`homeFeedStore`),
    // deduplicated by id/sessionId and ordered newest-first.
    readonly property var combinedItems: {
        const out = []
        const seen = {}
        const seenSessions = {}
        const persisted = commitmentStore.items || []
        for (let i = 0; i < persisted.length; ++i) {
            const item = persisted[i]
            const key = item.id || ("row:" + i)
            if (seen[key])
                continue
            seen[key] = true
            if (item.sessionId && item.sessionId.length > 0)
                seenSessions[item.sessionId] = true
            out.push(item)
        }
        if (homeFeedStore.hasOffer) {
            const o = homeFeedStore.offer
            const oSid = o.sessionId || ""
            const oInst = o.instanceId || ""
            const oKey = "offer:" + (o.id || "live") + (oInst.length > 0 ? (":" + oInst) : "")
            if (!seen[oKey] && (oSid.length === 0 || !seenSessions[oSid])) {
                seen[oKey] = true
                if (oSid.length > 0)
                    seenSessions[oSid] = true
                out.push({
                    id: oKey,
                    sessionId: oSid,
                    fromWho: o.title || i18n.ledgerDefaultTitle,
                    ask: o.body || o.rationale || "",
                    kind: "proactive",
                    status: o.status === "submitted"
                        ? (o.source === "device_proactive" ? "fulfilled" : "running")
                        : (o.status || "offer"),
                    sourceApp: o.recipient || "",
                    draftRef: o.statusDetail || "",
                    keywords: "",
                    askedAtMs: o.updatedAtMs || 0
                })
            }
        }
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
        out.sort(function (a, b) { return (b.askedAtMs || 0) - (a.askedAtMs || 0) })
        return out
    }

    function itemBucket(status) {
        switch (status) {
        case "fulfilled":
        case "done":
        case "confirmed":
        case "dropped":
        case "dismissed":
        case "stale":
            return "done"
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
            if (root.itemBucket(all[i].status) === root.selectedFilter)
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
            return theme.colors.stageWorking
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
        if (kind === "task")
            return i18n.ledgerSourceTask
        if (kind && kind.length > 0)
            return kind.toUpperCase()
        return i18n.ledgerSourceAgent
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

        // ── Top Navigation & Filter Bar ──────────────────────────────────────
        Item {
            id: ledgerHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 82

            Row {
                id: headerLeftRow
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 22

                // Pill back button matching ScheduleNoticeOverlay
                Rectangle {
                    id: homeBackBtn
                    anchors.verticalCenter: parent.verticalCenter
                    height: 60
                    width: homeBackRow.implicitWidth + 44
                    radius: 30
                    color: homeBackArea.pressed ? "#1E2B27" : "#151D1B"
                    border.width: 1
                    border.color: "#2C3D38"

                    Row {
                        id: homeBackRow
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            text: "‹"
                            color: "#DCE8E4"
                            font.pixelSize: 34
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: i18n.scheduleBackHome
                            color: "#DCE8E4"
                            font.family: theme.fontFamily
                            font.pixelSize: 27
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: homeBackArea
                        anchors.fill: parent
                        anchors.margins: -8
                        onClicked: nav.pop()
                    }
                }

                Text {
                    text: i18n.ledgerTitle
                    color: "#F5F7F5"
                    font.family: theme.fontFamily
                    font.pixelSize: 38
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    visible: root.combinedItems.length > 0
                    text: i18n.ledgerCountLabel(root.filteredItems.length)
                    color: "#7E938C"
                    font.family: theme.fontFamily
                    font.pixelSize: 24
                    font.weight: Font.Medium
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 2
                }
            }

            // Segmented filter capsule (All / Active / Done)
            Rectangle {
                id: filterCapsule
                visible: root.combinedItems.length > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 54
                width: filterRow.implicitWidth + 8
                radius: 27
                color: "#111817"
                border.width: 1
                border.color: "#24322E"

                Row {
                    id: filterRow
                    anchors.centerIn: parent
                    spacing: 4

                    Repeater {
                        model: [
                            { id: "all",    label: i18n.stageFilterAll },
                            { id: "active", label: i18n.stageFilterActive },
                            { id: "done",   label: i18n.stageFilterFinished }
                        ]
                        delegate: Rectangle {
                            readonly property bool active: root.selectedFilter === modelData.id
                            height: 46
                            width: filterLabel.implicitWidth + 36
                            radius: 23
                            color: active
                                   ? "#1D322C"
                                   : (filterArea.pressed ? "#182320" : "transparent")
                            border.width: active ? 1 : 0
                            border.color: active ? "#43776A" : "transparent"

                            Text {
                                id: filterLabel
                                anchors.centerIn: parent
                                text: modelData.label
                                color: active ? "#E2F4EE" : "#879A94"
                                font.family: theme.fontFamily
                                font.pixelSize: 23
                                font.weight: active ? Font.DemiBold : Font.Medium
                            }

                            MouseArea {
                                id: filterArea
                                anchors.fill: parent
                                onClicked: root.selectedFilter = modelData.id
                            }
                        }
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
            anchors.top: ledgerHeader.bottom
            anchors.topMargin: 8
            height: visible ? 44 : 0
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
            anchors.top: refreshErrorBar.visible ? refreshErrorBar.bottom : ledgerHeader.bottom
            anchors.topMargin: 16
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
                            readonly property bool errored: root.isErrorStatus(item.status)
                            readonly property color accent: root.statusAccent(item.status)
                            readonly property string sourceText: root.sourceLabel(item.sourceApp, item.kind)
                            readonly property string timeText: i18n.formatLedgerTime(item.askedAtMs)
                            readonly property string previewText: root.previewTextFor(item)

                            width: ledgerList.width
                            implicitHeight: cardCol.implicitHeight + 52
                            height: implicitHeight
                            radius: 28
                            border.width: 1
                            border.color: errored
                                          ? "#6E4339"
                                          : (highlighted ? "#42776A" : "#24332E")
                            scale: (cardArea.pressed && canOpen) ? 0.992 : 1.0
                            opacity: (cardArea.pressed && canOpen) ? 0.86 : 1.0
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }
                            Behavior on opacity { NumberAnimation { duration: 100 } }

                            gradient: Gradient {
                                GradientStop {
                                    position: 0.0
                                    color: entryCard.errored
                                           ? "#251A18"
                                           : (entryCard.highlighted ? "#1B2D28" : "#131B19")
                                }
                                GradientStop {
                                    position: 1.0
                                    color: entryCard.errored
                                           ? "#14100F"
                                           : (entryCard.highlighted ? "#101917" : "#0D1211")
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
                                       : (entryCard.highlighted ? "#3381D8D7" : "#16FFFFFF")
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

                                // Row 4: Quiet right-aligned detail affordance
                                Item {
                                    visible: entryCard.canOpen
                                    width: parent.width
                                    height: 30

                                    Row {
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6

                                        Text {
                                            text: i18n.ledgerViewDetail
                                            color: "#96CFC2"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 23
                                            font.weight: Font.Medium
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Text {
                                            text: "›"
                                            color: "#96CFC2"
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

        // Same ambient cyan wash as HomePage and list view
        Rectangle {
            x: -120
            y: -140
            width: 760
            height: 580
            radius: 380
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#1681D8D7" }
                GradientStop { position: 0.65; color: "#0581D8D7" }
                GradientStop { position: 1.0; color: "#00000000" }
            }
        }

        Item {
            anchors.fill: parent
            anchors.leftMargin: 58
            anchors.rightMargin: 58
            anchors.topMargin: 44
            anchors.bottomMargin: 36

            // Fixed top bar: [‹ 返回台账] ................ [● 状态]
            Item {
                id: detailTopBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 72

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: 64
                    width: detailBackRow.implicitWidth + 48
                    radius: 32
                    color: detailBackArea.pressed ? "#1E2B27" : "#151D1B"
                    border.width: 1
                    border.color: "#2C3D38"

                    Row {
                        id: detailBackRow
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            text: "‹"
                            color: "#DCE8E4"
                            font.pixelSize: 36
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: i18n.ledgerBack
                            color: "#DCE8E4"
                            font.family: theme.fontFamily
                            font.pixelSize: 28
                            font.weight: Font.Medium
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: detailBackArea
                        anchors.fill: parent
                        anchors.margins: -8
                        onClicked: root.closeDetail()
                    }
                }

                Rectangle {
                    visible: root.detailStatus.length > 0
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: 46
                    width: detailStatusRow.implicitWidth + 32
                    radius: 23
                    color: root.statusChipBg(root.detailStatus)
                    border.width: 1
                    border.color: root.statusAccent(root.detailStatus)

                    Row {
                        id: detailStatusRow
                        anchors.centerIn: parent
                        spacing: 10

                        Rectangle {
                            width: 10
                            height: 10
                            radius: 5
                            color: root.statusAccent(root.detailStatus)
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: root.statusLabel(root.detailStatus)
                            color: root.statusAccent(root.detailStatus)
                            font.family: theme.fontFamily
                            font.pixelSize: 23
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
