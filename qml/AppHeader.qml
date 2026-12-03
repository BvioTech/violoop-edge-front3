import QtQuick

// The shared kiosk header: live status glyphs on the left, device pill on
// the right, over the page background. Port of edge-front2's
// `AppStatusHeader`/`_StatusIcons` (lib/shared/widgets/app_scaffold.dart):
// same 112 px band, same 40/24/40/20 padding, same 44 px gap, same colour
// rules. The state comes from StatusStore, which AppShell starts once for
// the process.
//
// Differences from upstream that are deliberate for now:
//  - no `compact` variant (upstream's workbench-only two-icon header);
//  - no centred `headerCenter` slot (voice page's "Private Vision Active…"
//    pill does not exist in this app yet).
Item {
    id: root

    // Upstream's kDeviceNameFallback. StatusStore.deviceName is empty until
    // /status/client lands, and stays empty when the backend omits a name.
    readonly property string fallbackDeviceName: "Violoop ai"
    property string deviceName: statusStore.deviceName.length > 0
                                ? statusStore.deviceName : fallbackDeviceName
    property bool devEntryEnabled: false

    signal devMenuRequested()

    implicitHeight: theme.spacing.headerHeight

    // WiFi: neutral until known, red when the association is down, amber
    // when connected but weak (< 35), accent otherwise. Flutter's
    // signal_wifi_N_bar tiers map to `wifiBars`.
    readonly property color wifiColor: !statusStore.wifiKnown
                                       ? theme.colors.neutral
                                       : !statusStore.wifiConnected
                                         ? theme.colors.err
                                         : statusStore.wifiSignal < 35
                                           ? theme.colors.warningText
                                           : theme.colors.accent
    readonly property int wifiBars: wifiLevel(statusStore.wifiSignal)

    // Cloud: unreachable is red; reachable grades by round-trip latency
    // (>= 1000 ms orange, >= 300 ms amber, else accent), same thresholds as
    // upstream.
    readonly property color cloudColor: !statusStore.connectivityKnown
                                        ? theme.colors.neutral
                                        : !statusStore.connectivityOk
                                          ? theme.colors.err
                                          : statusStore.connectivityLatencyMs >= 1000
                                            ? theme.colors.warningStrong
                                            : statusStore.connectivityLatencyMs >= 300
                                              ? theme.colors.warningText
                                              : theme.colors.accent
    readonly property string cloudMark: !statusStore.connectivityKnown
                                        ? "" : statusStore.connectivityOk ? "check" : "off"

    readonly property color hdmiColor: triState(statusStore.hdmiKnown,
                                                statusStore.hdmiConnected)

    // Everything past the primary input. VLA10 reports none; VLA11 adds the
    // USB-C DP input. Filtering on `primary` (rather than dropping inputs[0])
    // matches the backend contract.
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

    // The 68 px band left after the header's 24 top / 20 bottom padding.
    // Centring the icons and the pill in this band (rather than in the full
    // 112 px) is what makes the 2 px difference from upstream disappear.
    Item {
        id: contentArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: theme.spacing.headerHorizontal
        anchors.rightMargin: theme.spacing.headerHorizontal
        anchors.topMargin: theme.spacing.headerTop
        anchors.bottomMargin: theme.spacing.headerBottom

        Row {
            id: statusCluster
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

        HiddenTapTarget {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: devicePill.implicitWidth
            height: devicePill.implicitHeight
            enabled: root.devEntryEnabled
            onTriggered: root.devMenuRequested()

            DevicePill {
                id: devicePill
                anchors.fill: parent
                name: root.deviceName
            }
        }
    }

    // 0–100 nmcli quality to the four Material bar tiers.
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

    // Neutral while the feed is unknown, accent up, red down.
    function triState(known, up) {
        if (!known)
            return theme.colors.neutral
        return up ? theme.colors.accent : theme.colors.err
    }
}
