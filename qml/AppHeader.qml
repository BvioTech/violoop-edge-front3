import QtQuick

// Shared kiosk header.
// - On HomePage (`showClock: true`), matches VioLoop-Box-UI's topbar: clean
//   tabular clock on the left, compact connection icons + device pill on the
//   right, and a subtle `#292B2C` bottom hairline.
// - On sub-pages (`showClock: false`), keeps the full hardware status cluster
//   on the left and the device pill on the right.
Item {
    id: root

    readonly property string fallbackDeviceName: "Violoop ai"
    property string deviceName: statusStore.deviceName.length > 0
                                ? statusStore.deviceName : fallbackDeviceName
    property bool devEntryEnabled: false
    property bool showClock: false

    signal devMenuRequested()

    implicitHeight: showClock ? 104 : theme.spacing.headerHeight

    // Live wall clock for the home topbar (respects 12h / 24h display setting).
    property var now: new Date()
    readonly property bool twelveHour: homeStore.timeFormat === "12h"
    readonly property string clockText: {
        const h = root.twelveHour ? (root.now.getHours() % 12 || 12) : root.now.getHours()
        const hh = root.twelveHour ? ("" + h) : (h < 10 ? ("0" + h) : ("" + h))
        const mm = root.now.getMinutes() < 10 ? ("0" + root.now.getMinutes()) : ("" + root.now.getMinutes())
        return hh + ":" + mm
    }
    readonly property string periodText: root.now.getHours() < 12 ? "AM" : "PM"

    Timer {
        interval: 1000
        repeat: true
        running: root.showClock && root.visible
        triggeredOnStart: true
        onTriggered: root.now = new Date()
    }

    readonly property color wifiColor: !statusStore.wifiKnown
                                       ? theme.colors.neutral
                                       : !statusStore.wifiConnected
                                         ? theme.colors.err
                                         : statusStore.wifiSignal < 35
                                           ? theme.colors.warningText
                                           : (root.showClock ? "#A5AEAE" : theme.colors.accent)
    readonly property int wifiBars: wifiLevel(statusStore.wifiSignal)

    readonly property color cloudColor: !statusStore.connectivityKnown
                                        ? theme.colors.neutral
                                        : !statusStore.connectivityOk
                                          ? theme.colors.err
                                          : statusStore.connectivityLatencyMs >= 1000
                                            ? theme.colors.warningStrong
                                            : statusStore.connectivityLatencyMs >= 300
                                              ? theme.colors.warningText
                                              : (root.showClock ? "#A5AEAE" : theme.colors.accent)
    readonly property string cloudMark: !statusStore.connectivityKnown
                                        ? "" : statusStore.connectivityOk ? "check" : "off"

    readonly property color hdmiColor: triState(statusStore.hdmiKnown,
                                                statusStore.hdmiConnected)

    readonly property var secondaryInputs: {
        if (!statusStore.hdmiKnown)
            return []
        const all = statusStore.hdmiInputs || []
        const out = []
        for (let i = 0; i < all.length; ++i) {
            if (!all[i].primary)
                out.push(all[i])
        }
        return out
    }

    readonly property color usbColor: triState(statusStore.hardwareKnown,
                                               statusStore.usbHostConnected)
    readonly property color serialColor: triState(statusStore.hardwareKnown,
                                                  statusStore.pairingSerialOpen)

    Item {
        id: contentArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.showClock ? 56 : theme.spacing.headerHorizontal
        anchors.rightMargin: root.showClock ? 56 : theme.spacing.headerHorizontal
        anchors.topMargin: root.showClock ? 16 : theme.spacing.headerTop
        anchors.bottomMargin: root.showClock ? 16 : theme.spacing.headerBottom

        // Home mode: left tabular clock (VioLoop-Box-UI `.home-stamp .clock`)
        Row {
            visible: root.showClock
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Text {
                text: root.clockText
                color: "#F3F3F1"
                font.family: theme.fontFamily
                font.pixelSize: 64
                font.weight: Font.Medium
                font.letterSpacing: -2.2
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: root.twelveHour
                text: root.periodText
                color: "#9C9F9F"
                font.family: theme.fontFamily
                font.pixelSize: 22
                font.weight: Font.Medium
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
            }
        }

        // Sub-page mode: full hardware status glyph cluster on the left
        Row {
            id: statusCluster
            visible: !root.showClock
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: theme.spacing.statusIconGap

            StatusGlyph {
                kind: "wifi"
                glyphSize: 34
                level: root.wifiBars
                connected: statusStore.wifiConnected
                tint: root.wifiColor
                anchors.verticalCenter: parent.verticalCenter
            }
            StatusGlyph {
                kind: "cloud"
                glyphSize: 36
                mark: root.cloudMark
                tint: root.cloudColor
                anchors.verticalCenter: parent.verticalCenter
            }
            StatusGlyph {
                kind: "hdmi"
                glyphSize: 36
                tint: root.hdmiColor
                anchors.verticalCenter: parent.verticalCenter
            }
            Repeater {
                model: root.secondaryInputs
                delegate: StatusGlyph {
                    glyphSize: 36
                    kind: modelData.isUsbcDp ? "usbc" : "hdmi"
                    tint: root.triState(true, modelData.connected)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            StatusGlyph {
                kind: "usb"
                glyphSize: 36
                tint: root.usbColor
                anchors.verticalCenter: parent.verticalCenter
            }
            StatusGlyph {
                kind: "cable"
                glyphSize: 36
                tint: root.serialColor
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Right side: on HomePage show compact wifi + cloud/link + sleek device pill
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: root.showClock ? 20 : 0

            Row {
                visible: root.showClock
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                StatusGlyph {
                    kind: "wifi"
                    glyphSize: 30
                    level: root.wifiBars
                    connected: statusStore.wifiConnected
                    tint: root.wifiColor
                    anchors.verticalCenter: parent.verticalCenter
                }

                StatusGlyph {
                    kind: "cloud"
                    glyphSize: 30
                    mark: root.cloudMark
                    tint: root.cloudColor
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            HiddenTapTarget {
                anchors.verticalCenter: parent.verticalCenter
                width: root.showClock ? homeDeviceRow.implicitWidth + 16 : devicePill.implicitWidth
                height: root.showClock ? 52 : devicePill.implicitHeight
                enabled: root.devEntryEnabled
                onTriggered: root.devMenuRequested()

                // Compact translucent device selector matching VioLoop-Box-UI screenshot
                Row {
                    id: homeDeviceRow
                    visible: root.showClock
                    anchors.centerIn: parent
                    spacing: 10

                    Rectangle {
                        width: 10
                        height: 10
                        radius: 5
                        color: statusStore.pairingSerialOpen ? "#9FE3DB" : theme.colors.neutral
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.deviceName
                        textFormat: Text.PlainText
                        color: "#D5D8D7"
                        font.family: theme.fontFamily
                        font.pixelSize: 24
                        font.weight: Font.Medium
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "⌄"
                        color: "#A5AEAE"
                        font.pixelSize: 22
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                DevicePill {
                    id: devicePill
                    visible: !root.showClock
                    anchors.fill: parent
                    name: root.deviceName
                }
            }
        }
    }

    // Bottom hairline divider on HomePage matching VioLoop-Box-UI `.topbar`
    Rectangle {
        visible: root.showClock
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 56
        anchors.rightMargin: 56
        anchors.bottom: parent.bottom
        height: 1
        color: "#292B2C"
    }

    function wifiLevel(signal) {
        if (signal >= 75)
            return 4
        if (signal >= 50)
            return 3
        if (signal >= 25)
            return 2
        if (signal >= 1)
            return 1
        return 0
    }

    function triState(known, up) {
        if (!known)
            return theme.colors.neutral
        return up ? theme.colors.accent : theme.colors.err
    }
}
