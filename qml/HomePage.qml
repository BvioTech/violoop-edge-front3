import QtQuick
import QtQuick.Effects
import EdgeFrontQt.Core

// The home page, laid out like edge-front2's `lib/pages/home/home_page.dart`:
// a large 13:40 clock, the artwork carousel, and the suggestion / scheduled
// task cards underneath, over a scrollable feed. The 3D mascot takes the
// place of front2's 220 x 220 robot picture in the top-right corner - the
// same slot, the same five-taps-within-1.5s hidden way into the developer
// menu (front2's `_DevTapTarget`), plus the seven touch zones the designer
// drew for this model.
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

    // front2's `_fireText`: Today/Tomorrow + HH:MM, else "Mon D HH:MM".
    function fireText(ms) {
        if (!ms)
            return "No upcoming run"
        const when = new Date(ms)
        const nowDate = new Date()
        const today = new Date(nowDate.getFullYear(), nowDate.getMonth(), nowDate.getDate())
        const day = new Date(when.getFullYear(), when.getMonth(), when.getDate())
        const clock = root.pad2(when.getHours()) + ":" + root.pad2(when.getMinutes())
        const days = Math.round((day - today) / 86400000)
        if (days === 0)
            return "Today " + clock
        if (days === 1)
            return "Tomorrow " + clock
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
        if (!visible)
            scene.clips.stop()
    }

    Connections {
        target: mascot
        function onDirective(clip, loop, fadeMs) { scene.clips.play(clip, loop, fadeMs) }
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

    // Hidden developer entry: five taps on the mascot within 1.5 s. The
    // taps also poke the mascot (front2's robot tap only counts, but here
    // the same surface is the toy), so the streak timer is independent of
    // the director.
    property int devTapCount: 0

    Timer {
        id: devTapReset
        interval: 1500
        onTriggered: root.devTapCount = 0
    }

    function handleMascotTap(position) {
        const x = position.x / mascotSlot.width
        const y = position.y / mascotSlot.height
        if (x < 0.34)
            mascot.cue(y < 0.38 ? Mascot.TouchUpperLeft : Mascot.TouchLeft)
        else if (x >= 0.66)
            mascot.cue(y < 0.38 ? Mascot.TouchUpperRight : Mascot.TouchRight)
        else
            mascot.cue(y < 0.34 ? Mascot.TouchUpperMiddle
                       : y >= 0.68 ? Mascot.TouchLowerMiddle : Mascot.TouchMiddle)

        root.devTapCount += 1
        devTapReset.restart()
        if (root.devTapCount >= 5) {
            root.devTapCount = 0
            devTapReset.stop()
            nav.push("DevMenuPage.qml")
        }
    }

    // Feed ---------------------------------------------------------------
    Flickable {
        id: feed
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: content.implicitHeight + theme.spacing.xxl
        boundsBehavior: Flickable.StopAtBounds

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

            Item { width: 1; height: 36 }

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

            // Cards. Each feed section is omitted while its list is empty,
            // same as front2 (the suggestion feed is a stub today).
            Column {
                id: cards
                width: parent.width
                spacing: 28

                TaskCard {
                    visible: root.latestSuggestion !== null
                    width: cards.width
                    title: root.latestSuggestion ? root.latestSuggestion.name : ""
                    dateText: root.latestSuggestion ? root.fireText(root.latestSuggestion.fireTimeMs) : ""
                    actionLabel: "START"
                    tagLabel: "Suggestion"
                    actionColor: theme.colors.accent
                    datePillColor: theme.colors.pillNeutral
                }

                Repeater {
                    model: root.nextTasks
                    delegate: TaskCard {
                        width: cards.width
                        title: modelData.name
                        dateText: root.fireText(modelData.fireTimeMs)
                        actionLabel: "START SOON"
                        tagLabel: "Scheduled tasks"
                        actionColor: theme.colors.accentDim
                        datePillColor: theme.colors.pillScrim
                        large: true
                    }
                }
            }
        }
    }

    // The mascot in front2's robot slot: 220 x 220, 12 px below the header,
    // 24 px from the right edge, pinned while the feed scrolls under it.
    Item {
        id: mascotSlot
        width: 220
        height: 220
        anchors.top: parent.top
        anchors.topMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 24

        MascotScene {
            id: scene
            anchors.fill: parent
            steadyLamp: mascot.steadyLamp
            // Closer than the designer's full-screen framing so the model
            // fills the slot, but far enough that its 1.6 m width and height
            // fit with margin; tuned on dev1 against the real panel.
            // Some clips move the character (the working desk clip walks it
            // to the props), so leave margin for that motion rather than
            // framing the idle pose edge-to-edge.
            cameraDistance: 4.00
            cameraHeight: 0.92
            cameraPitch: -3
            transparentBackground: true
            showFloor: false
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
            font.pixelSize: 16
            text: scene.loadState === "error" ? "模型加载失败" : "模型加载中…"
        }
    }

    // The performance readout only appears while a recording is running.
    // Its one-second timer is what feeds perfRecorder, so this doubles as
    // the recorder's heartbeat; with no recording there is nothing to show
    // and nothing to measure.
    PerfOverlay {
        visible: perfRecorder.file.length > 0
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        clipName: scene.clips.currentClip
        paused: scene.clips.paused
    }
}
