import QtQuick

// Hosts every global prompt drawer, above the pages and the header and below
// the display test's full-screen overlay. Mounted once by AppShell.qml inside
// its rotated root, because anything outside the rotation (a Controls Popup,
// the window Overlay) would appear sideways on the panel.
//
// Layer order (back to front): the scrim, the ambient drawer (hub toast /
// factory-reset receipt / dev preview), then the physical-button prompts - a
// pending KEYC press must stay visible over a toast. Keygen and authorization
// are mutually exclusive on the device, but if both ever land the
// authorization drawer sits on top (same order as edge-front2's
// NotificationLayer).
Item {
    id: layer

    anchors.fill: parent
    z: 900

    readonly property var ambient: promptStore.ambient
    readonly property var keygen: promptStore.keygen
    readonly property var authorization: promptStore.authorization

    readonly property bool ambientActive: ambient && ambient.id !== undefined
                                          && ambient.id !== ""
    readonly property bool keygenActive: keygen && keygen.id !== undefined
                                         && keygen.id !== ""
    readonly property bool authorizationActive: authorization && authorization.id !== undefined
                                                && authorization.id !== ""
    readonly property bool physicalPromptActive: keygenActive || authorizationActive
    readonly property bool anyActive: ambientActive || physicalPromptActive

    visible: anyActive

    Rectangle {
        id: scrim

        anchors.fill: parent
        color: Qt.rgba(0.004, 0.012, 0.004, 0.88)
        opacity: 0

        Behavior on opacity {
            NumberAnimation { duration: 340; easing.type: Easing.OutCubic }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                // A physical-button prompt's scrim is inert: hiding it locally
                // would not cancel the pending request.
                if (layer.physicalPromptActive)
                    return
                if (layer.ambientActive && layer.ambient.dismissible === true)
                    promptStore.dismiss(layer.ambient.id)
            }
        }
    }

    onAnyActiveChanged: scrim.opacity = anyActive ? 1 : 0

    PromptDrawer {
        prompt: layer.ambient.authorizationPreview ? ({}) : layer.ambient
    }

    PromptDrawer {
        prompt: promptStore.keygen
        z: 1
    }

    // Physical prompts take precedence over the developer preview.
    AuthorizationDrawer {
        prompt: layer.authorizationActive ? layer.authorization
                : (!layer.keygenActive && layer.ambient.authorizationPreview ? layer.ambient : ({}))
        z: 2
    }
}
