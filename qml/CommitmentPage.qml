import QtQuick

// Proactive Ledger / To-do page ported from VioLoop-Box-UI
// (`ui/helpers/proactive-ledger.css` + `proactive-ledger.js`), backed by
// `commitmentStore` (`GET /todo/list?limit=5000`). Polls only while open.
Rectangle {
    id: root

    gradient: Gradient {
        GradientStop { position: 0.0; color: "#121718" }
        GradientStop { position: 0.36; color: "#0B0E0F" }
        GradientStop { position: 1.0; color: "#070909" }
    }

    Component.onCompleted: commitmentStore.startList()
    Component.onDestruction: commitmentStore.stopList()

    // Merge real-time PC TabTab drafts (via homeFeedStore) with persisted
    // `/todo/list` commitments (via commitmentStore), deduplicated by id and
    // ordered newest-first.
    readonly property var combinedItems: {
        const out = []
        const seen = {}
        const drafts = homeFeedStore.drafts || []
        for (let i = 0; i < drafts.length; ++i) {
            const d = drafts[i]
            const key = "draft:" + (d.id || i)
            if (seen[key])
                continue
            seen[key] = true
            out.push({
                id: key,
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
        const persisted = commitmentStore.items || []
        for (let i = 0; i < persisted.length; ++i) {
            const item = persisted[i]
            const key = item.id || ("row:" + i)
            if (seen[key])
                continue
            seen[key] = true
            out.push(item)
        }
        out.sort(function (a, b) { return (b.askedAtMs || 0) - (a.askedAtMs || 0) })
        return out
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
            return i18n.ledgerStatePreparing
        case "drafted":
        case "ready":
            return i18n.ledgerStateReady
        case "fulfilled":
        case "done":
            return i18n.ledgerStateCompleted
        case "confirmed":
            return i18n.ledgerStateConfirmed
        case "dropped":
        case "dismissed":
            return i18n.ledgerStateDismissed
        case "stale":
            return i18n.ledgerStateStale
        default:
            return status && status.length > 0 ? status : i18n.ledgerStateUnknown
        }
    }

    function statusGlyph(status) {
        switch (status) {
        case "fulfilled":
        case "confirmed":
        case "done":
            return "✓"
        case "drafted":
        case "ready":
            return "✦"
        case "dropped":
        case "dismissed":
        case "stale":
            return "—"
        case "failed":
        case "error":
            return "!"
        default:
            return "•"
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
        if (kind && kind.length > 0)
            return kind.toUpperCase()
        return i18n.ledgerSourceAgent
    }

    Column {
        anchors.fill: parent
        anchors.leftMargin: 48
        anchors.rightMargin: 48

        // Header matching proactive-ledger.css `.pl-heading`
        Item {
            id: ledgerHeader
            width: parent.width
            height: 92

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 18

                BackArrowButton {
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: nav.pop()
                }

                Text {
                    text: i18n.ledgerTitle
                    color: theme.colors.stagePaper
                    font.family: theme.fontFamily
                    font.pixelSize: 40
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                visible: commitmentStore.errorText.length > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: i18n.ledgerRefreshFailed
                color: theme.colors.stageError
                font.family: theme.fontFamily
                font.pixelSize: 20
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: theme.colors.stageRule
            }
        }

        // Scrollable ledger timeline
        Flickable {
            id: ledgerFlick
            width: parent.width
            height: parent.height - ledgerHeader.height
            contentWidth: width
            contentHeight: Math.max(height, ledgerList.implicitHeight + 56)
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            // Loading / Error / Empty states (never show "empty" on a failed initial load)
            Text {
                visible: root.combinedItems.length === 0
                anchors.centerIn: parent
                text: !commitmentStore.loaded
                    ? i18n.ledgerLoading
                    : (commitmentStore.errorText.length > 0 ? i18n.ledgerRefreshFailed : i18n.ledgerEmpty)
                color: (commitmentStore.loaded && commitmentStore.errorText.length > 0)
                    ? theme.colors.stageError
                    : theme.colors.stageMuted
                font.family: theme.fontFamily
                font.pixelSize: 28
            }

            Column {
                id: ledgerList
                y: 24
                width: parent.width
                spacing: 24
                visible: root.combinedItems.length > 0

                Repeater {
                    model: root.combinedItems
                    delegate: Item {
                        id: entryRow
                        width: ledgerList.width
                        implicitHeight: cardRect.implicitHeight
                        height: implicitHeight

                        readonly property var item: modelData
                        readonly property bool isLast: index === root.combinedItems.length - 1
                        readonly property color accent: root.statusAccent(item.status)
                        readonly property color chipBg: root.statusChipBg(item.status)
                        readonly property string resultText: (item.draftRef && item.draftRef.length > 0)
                            ? item.draftRef
                            : (item.keywords || "")
                        readonly property string timeText: i18n.formatLedgerTime(item.askedAtMs)

                        // Vertical timeline line linking entries (`pl-entry::before`)
                        Rectangle {
                            visible: !entryRow.isLast
                            x: 21
                            y: 66
                            width: 1
                            height: Math.max(0, entryRow.height - 18)
                            color: "#39423F"
                        }

                        // Left semantic status marker (`pl-marker`)
                        Rectangle {
                            x: 0
                            y: 24
                            width: 42
                            height: 42
                            radius: 21
                            color: entryRow.chipBg
                            border.width: 1.5
                            border.color: entryRow.accent

                            Text {
                                anchors.centerIn: parent
                                text: root.statusGlyph(item.status)
                                color: entryRow.accent
                                font.pixelSize: 20
                                font.weight: Font.Bold
                            }
                        }

                        // Right rounded ledger card (`pl-card`)
                        Rectangle {
                            id: cardRect
                            x: 60
                            width: parent.width - 60
                            implicitHeight: cardCol.implicitHeight + 48
                            height: implicitHeight
                            radius: 20
                            color: theme.colors.stageCard
                            border.width: 1
                            border.color: theme.colors.stageRule

                            Column {
                                id: cardCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.leftMargin: 30
                                anchors.rightMargin: 30
                                anchors.topMargin: 24
                                spacing: 14

                                // Card head: sender + source pill on left, status pill on right
                                Item {
                                    width: parent.width
                                    height: Math.max(originRow.implicitHeight, statePill.implicitHeight)

                                    Row {
                                        id: originRow
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.max(120, parent.width - statePill.width - 20)
                                        spacing: 12

                                        Text {
                                            text: (item.fromWho && item.fromWho.length > 0)
                                                ? item.fromWho
                                                : i18n.ledgerDefaultTitle
                                            textFormat: Text.PlainText
                                            color: theme.colors.stagePaper
                                            font.family: theme.fontFamily
                                            font.pixelSize: 28
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            width: Math.min(implicitWidth, Math.max(80, originRow.width - sourceBadge.width - 12))
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        Rectangle {
                                            id: sourceBadge
                                            radius: 10
                                            color: theme.colors.stageSourceBg
                                            width: sourceLabelText.implicitWidth + 22
                                            height: sourceLabelText.implicitHeight + 10
                                            anchors.verticalCenter: parent.verticalCenter

                                            Text {
                                                id: sourceLabelText
                                                anchors.centerIn: parent
                                                text: root.sourceLabel(item.sourceApp, item.kind)
                                                textFormat: Text.PlainText
                                                color: theme.colors.stageSourceText
                                                font.family: theme.fontFamily
                                                font.pixelSize: 19
                                                font.weight: Font.Medium
                                            }
                                        }
                                    }

                                    Rectangle {
                                        id: statePill
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        radius: 10
                                        color: entryRow.chipBg
                                        width: statePillText.implicitWidth + 26
                                        height: statePillText.implicitHeight + 12

                                        Text {
                                            id: statePillText
                                            anchors.centerIn: parent
                                            text: root.statusLabel(item.status)
                                            color: entryRow.accent
                                            font.family: theme.fontFamily
                                            font.pixelSize: 20
                                            font.weight: Font.Medium
                                        }
                                    }
                                }

                                // Ask body (`pl-message`)
                                Text {
                                    visible: item.ask && item.ask.length > 0
                                    width: parent.width
                                    text: item.ask || ""
                                    textFormat: Text.PlainText
                                    color: "#C3CDCF"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 24
                                    wrapMode: Text.WordWrap
                                    lineHeight: 1.38
                                }

                                // Draft / file result strip (`pl-result` + `pl-payload`)
                                Row {
                                    visible: entryRow.resultText.length > 0
                                    width: parent.width
                                    spacing: 12

                                    Text {
                                        text: "↳"
                                        color: "#68838B"
                                        font.pixelSize: 28
                                        anchors.top: parent.top
                                        anchors.topMargin: 8
                                    }

                                    Rectangle {
                                        width: parent.width - 36
                                        implicitHeight: payloadText.implicitHeight + 24
                                        height: implicitHeight
                                        radius: 12
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: theme.colors.stagePayloadStart }
                                            GradientStop { position: 1.0; color: theme.colors.stagePayloadEnd }
                                        }

                                        Text {
                                            id: payloadText
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.leftMargin: 18
                                            anchors.rightMargin: 18
                                            anchors.topMargin: 12
                                            text: (item.kind === "file" ? "📄 " : "") + entryRow.resultText
                                            textFormat: Text.PlainText
                                            color: "#D5E0E2"
                                            font.family: theme.fontFamily
                                            font.pixelSize: 22
                                            wrapMode: Text.WordWrap
                                            lineHeight: 1.35
                                        }
                                    }
                                }

                                // Footer timestamp (`pl-time`)
                                Text {
                                    visible: entryRow.timeText.length > 0
                                    text: entryRow.timeText
                                    color: "#98A7A9"
                                    font.family: theme.fontFamily
                                    font.pixelSize: 18
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Top-edge swipe-down shortcut back to HomePage (starts right of BackArrowButton
    // so tapping the back button is never shadowed).
    Item {
        anchors.left: parent.left
        anchors.leftMargin: 128
        anchors.right: parent.right
        anchors.top: parent.top
        height: 88

        DragHandler {
            target: null
            xAxis.enabled: false
            dragThreshold: 24
            onActiveChanged: {
                if (!active) {
                    const dx = centroid.position.x - centroid.pressPosition.x
                    const dy = centroid.position.y - centroid.pressPosition.y
                    if (dy > 48 && Math.abs(dy) > Math.abs(dx) * 1.4)
                        nav.pop()
                }
            }
        }
    }
}
