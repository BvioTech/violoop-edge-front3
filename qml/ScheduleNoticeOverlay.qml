import QtQuick

// Fullscreen immersive reader for Schedule & Helper notices (Plan 1).
// Owns its own internal scrollable body viewport while keeping HomePage
// strictly single-screen and non-scrollable.
Rectangle {
    id: overlay

    property bool open: false
    property bool reviewMode: false
    property int topInset: 0
    property var notices: []
    property string selectedNoticeId: ""
    property string busyNoticeId: ""
    property string errorNoticeId: ""

    signal closed()
    signal noticeSelected(string noticeId)
    signal markReadRequested(string noticeId)

    property int lastIndex: 0

    readonly property int resolvedIndex: {
        const list = overlay.notices || []
        if (list.length === 0)
            return -1
        if (overlay.selectedNoticeId.length > 0) {
            for (let i = 0; i < list.length; ++i) {
                if (list[i] && list[i].id === overlay.selectedNoticeId)
                    return i
            }
        }
        return Math.max(0, Math.min(overlay.lastIndex, list.length - 1))
    }

    readonly property var currentNotice: {
        const list = overlay.notices || []
        const idx = overlay.resolvedIndex
        return (idx >= 0 && idx < list.length) ? list[idx] : null
    }

    readonly property var nextUnreadNotice: {
        const list = overlay.notices || []
        if (list.length <= 1)
            return null
        const idx = overlay.resolvedIndex
        const nextIdx = (idx + 1 < list.length) ? (idx + 1) : (idx - 1)
        return (nextIdx >= 0 && nextIdx !== idx && nextIdx < list.length) ? list[nextIdx] : null
    }

    readonly property string displayedNoticeId: currentNotice ? (currentNotice.id || "") : ""
    readonly property bool anyBusy: overlay.busyNoticeId.length > 0
    readonly property bool marking: currentNotice !== null && overlay.busyNoticeId === currentNotice.id
    readonly property bool failed: currentNotice !== null && overlay.errorNoticeId === currentNotice.id
    readonly property bool hasPrev: resolvedIndex > 0
    readonly property bool hasNext: resolvedIndex >= 0 && resolvedIndex + 1 < (overlay.notices ? overlay.notices.length : 0)

    function stepBy(delta) {
        const list = overlay.notices || []
        if (list.length <= 1)
            return
        const target = Math.max(0, Math.min(list.length - 1, overlay.resolvedIndex + delta))
        if (target === overlay.resolvedIndex)
            return
        overlay.lastIndex = target
        overlay.noticeSelected(list[target].id)
    }

    onResolvedIndexChanged: {
        if (resolvedIndex >= 0)
            lastIndex = resolvedIndex
    }

    // Only reset scroll position when the displayed notice ID actually changes
    // (preserving scroll across unrelated feed updates for the same notice), and
    // pin any index-resolved fallback notice by ID so new incoming notices do
    // not jump the reader away from what the user is currently reading.
    onDisplayedNoticeIdChanged: {
        bodyFlick.contentY = 0
        if (!open)
            return
        if (displayedNoticeId.length === 0) {
            closed()
        } else if (displayedNoticeId !== selectedNoticeId) {
            noticeSelected(displayedNoticeId)
        }
    }

    onOpenChanged: {
        if (open) {
            bodyFlick.contentY = 0
            if (resolvedIndex >= 0)
                lastIndex = resolvedIndex
            if (displayedNoticeId.length > 0 && displayedNoticeId !== selectedNoticeId)
                noticeSelected(displayedNoticeId)
        }
    }

    color: theme.colors.stageSurface
    visible: overlay.open && overlay.currentNotice !== null

    // Absorb all taps so nothing bleeds through to HomePage or MascotScene.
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

    Item {
        anchors.fill: parent
        anchors.leftMargin: 56
        anchors.rightMargin: 56
        anchors.topMargin: overlay.topInset
        anchors.bottomMargin: 36

        // ── Fixed Top Bar: [‹ 返回首页] ................ [‹ 1 / N ›] ─────────
        Item {
            id: topBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 92

            Rectangle {
                id: backBtn
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: 84
                width: backRow.implicitWidth + 68
                radius: 42
                color: backArea.pressed ? "#1E2B27" : "#151D1B"
                border.width: 1.5
                border.color: "#324640"

                Row {
                    id: backRow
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
                    id: backArea
                    anchors.fill: parent
                    anchors.margins: -14
                    onClicked: overlay.closed()
                }
            }

            Row {
                visible: !overlay.reviewMode && (overlay.notices ? overlay.notices.length : 0) > 1
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 18

                Rectangle {
                    width: 76
                    height: 76
                    radius: 38
                    color: prevArea.pressed && overlay.hasPrev ? "#20302B" : "#151D1B"
                    border.width: 1.5
                    border.color: "#324640"
                    opacity: overlay.hasPrev ? 1.0 : 0.35

                    Text {
                        anchors.centerIn: parent
                        text: "‹"
                        color: "#BEECE0"
                        font.pixelSize: 42
                    }

                    MouseArea {
                        id: prevArea
                        anchors.fill: parent
                        anchors.margins: -8
                        enabled: overlay.hasPrev
                        onClicked: overlay.stepBy(-1)
                    }
                }

                Text {
                    text: (overlay.resolvedIndex + 1) + " / " + (overlay.notices ? overlay.notices.length : 0)
                    color: "#9DB3AC"
                    font.family: theme.fontFamily
                    font.pixelSize: 30
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    width: 76
                    height: 76
                    radius: 38
                    color: nextArea.pressed && overlay.hasNext ? "#20302B" : "#151D1B"
                    border.width: 1.5
                    border.color: "#324640"
                    opacity: overlay.hasNext ? 1.0 : 0.35

                    Text {
                        anchors.centerIn: parent
                        text: "›"
                        color: "#BEECE0"
                        font.pixelSize: 42
                    }

                    MouseArea {
                        id: nextArea
                        anchors.fill: parent
                        anchors.margins: -8
                        enabled: overlay.hasNext
                        onClicked: overlay.stepBy(1)
                    }
                }
            }
        }

        // ── Fixed Meta & Title Header ────────────────────────────────────────
        Column {
            id: readerHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: topBar.bottom
            anchors.topMargin: 24
            spacing: 14

            Row {
                id: metaRow
                width: parent.width
                spacing: 14

                Rectangle {
                    id: metaDot
                    width: 12
                    height: 12
                    radius: 6
                    color: "#A2D9CD"
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    id: metaLabel
                    text: overlay.reviewMode
                          ? (i18n.helperMessageLabel + " · " + i18n.scheduleReviewTag)
                          : i18n.helperMessageLabel
                    color: overlay.reviewMode ? "#8DB5AA" : "#A2D9CD"
                    font.family: theme.fontFamily
                    font.pixelSize: 28
                    font.weight: Font.DemiBold
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    id: metaSource
                    visible: overlay.currentNotice !== null && (overlay.currentNotice.source || "").length > 0
                    width: Math.min(implicitWidth,
                                    Math.max(0, metaRow.width
                                             - metaDot.width
                                             - metaLabel.width
                                             - (metaTime.visible ? (metaTime.implicitWidth + 14) : 0)
                                             - 42))
                    text: overlay.currentNotice ? ("·  " + overlay.currentNotice.source) : ""
                    textFormat: Text.PlainText
                    color: "#B5C4BF"
                    font.family: theme.fontFamily
                    font.pixelSize: 28
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    id: metaTime
                    visible: overlay.currentNotice !== null && overlay.currentNotice.createdAtMs > 0
                    text: overlay.currentNotice ? ("·  " + i18n.formatHomeTime(overlay.currentNotice.createdAtMs)) : ""
                    textFormat: Text.PlainText
                    color: "#9EB1AB"
                    font.family: theme.fontFamily
                    font.pixelSize: 28
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Text {
                width: parent.width
                text: overlay.currentNotice ? (overlay.currentNotice.title || "") : ""
                textFormat: Text.PlainText
                color: "#F5F7F5"
                font.family: theme.fontFamily
                font.pixelSize: 50
                font.weight: Font.DemiBold
                lineHeight: 1.24
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }

        // ── Scrollable Body Viewport (isolated to fullscreen reader only) ────
        Item {
            id: bodyViewport
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: readerHeader.bottom
            anchors.topMargin: 26
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 16

            readonly property bool bodyOverflows: bodyText.implicitHeight > bodyFlick.height + 4

            Flickable {
                id: bodyFlick
                anchors.fill: parent
                clip: true
                contentWidth: width
                contentHeight: bodyViewport.bodyOverflows ? (bodyText.implicitHeight + 56) : height
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    id: bodyText
                    width: bodyFlick.width
                    text: overlay.currentNotice && (overlay.currentNotice.body || "").length > 0
                          ? overlay.currentNotice.body
                          : (overlay.currentNotice ? (overlay.currentNotice.title || "") : "")
                    textFormat: Text.PlainText
                    color: "#CFD8D4"
                    font.family: theme.fontFamily
                    font.pixelSize: 32
                    lineHeight: 1.58
                    wrapMode: Text.Wrap
                }
            }

            // Soft bottom fade when more text lies below the viewport.
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 64
                visible: bodyViewport.bodyOverflows && !bodyFlick.atYEnd
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#00090D0E" }
                    GradientStop { position: 1.0; color: "#FF090D0E" }
                }
            }
        }

        // ── Fixed Bottom Action Bar ──────────────────────────────────────────
        Item {
            id: footerBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 112

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 1
                color: "#222B29"
            }

            Text {
                anchors.left: parent.left
                anchors.right: markReadBtn.left
                anchors.rightMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 10
                text: {
                    if (overlay.reviewMode)
                        return ""
                    if (overlay.failed)
                        return i18n.helperMarkReadFailed
                    const count = overlay.notices ? overlay.notices.length : 0
                    if (count > 1) {
                        const nextTitle = overlay.nextUnreadNotice ? (overlay.nextUnreadNotice.title || "") : ""
                        return i18n.scheduleMoreUnread(count - 1, nextTitle)
                    }
                    return ""
                }
                textFormat: Text.PlainText
                color: overlay.failed ? "#E6B6A9" : "#889993"
                font.family: theme.fontFamily
                font.pixelSize: 26
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            Rectangle {
                id: markReadBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 10
                height: 80
                width: Math.max(220, markReadBtnText.implicitWidth + 84)
                radius: 40
                color: overlay.reviewMode
                       ? (markReadBtnArea.pressed ? "#22322D" : "#182420")
                       : (markReadBtnArea.pressed ? "#A6DBC9" : "#C4EEE3")
                border.width: overlay.reviewMode ? 1.5 : 0
                border.color: overlay.reviewMode ? "#45635B" : "transparent"
                opacity: (!overlay.reviewMode && overlay.anyBusy) ? 0.6 : 1.0

                Text {
                    id: markReadBtnText
                    anchors.centerIn: parent
                    text: {
                        if (overlay.reviewMode)
                            return i18n.scheduleBackHome
                        if (overlay.marking)
                            return i18n.helperMarkingRead
                        const count = overlay.notices ? overlay.notices.length : 0
                        return count > 1 ? i18n.scheduleMarkReadNext : i18n.helperMarkRead
                    }
                    color: overlay.reviewMode ? "#D8ECE5" : "#0D1614"
                    font.family: theme.fontFamily
                    font.pixelSize: 32
                    font.weight: Font.DemiBold
                }

                MouseArea {
                    id: markReadBtnArea
                    anchors.fill: parent
                    enabled: overlay.reviewMode || (!overlay.anyBusy && overlay.currentNotice !== null)
                    onClicked: {
                        if (overlay.reviewMode) {
                            overlay.closed()
                        } else if (overlay.currentNotice) {
                            overlay.markReadRequested(overlay.currentNotice.id)
                        }
                    }
                }
            }
        }
    }
}
