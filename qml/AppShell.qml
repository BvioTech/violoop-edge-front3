import QtQuick
import QtQuick.Controls

// Root window: physical-panel rotation (same convention as both spikes -
// see ../demos/qt3d-spike/primitive_test.qml and
// ../demos/ui-interface-spike/combined.qml, real-machine-confirmed in the
// latter's validation item A), the persistent AppHeader, the home page,
// and a `Loader` driven by `nav.currentPage` (src/NavController.h/.cpp)
// for every other page.
//
// This is the third navigation mechanism tried - both QML-native ones
// failed in ways invisible until real-device touch testing (see
// NavController.h's comment for the full story): a hand-rolled `pragma
// Singleton` QtObject's own `function push()` threw "not a function" at
// call time despite loading cleanly, and `StackView`'s documented
// `StackView.view` attached property read back `null` from inside the
// pushed item's own handlers, for both `initialItem` and an explicitly
// `push()`-ed item alike. Plain C++ QObject + Q_PROPERTY, the same
// pattern RestClient/StatusStore/etc. already use reliably all through
// this app, sidesteps both failure classes entirely.
// ApplicationWindow, NOT plain Window: this crashed the whole app in a
// restart loop on first deploy ("Cannot assign to non-existent property
// 'font'", caught via an offscreen run - should have run that *before*
// deploying, not after) - plain QtQuick `Window` has no `font` property
// to cascade to child Controls, only QtQuick.Controls' `ApplicationWindow`
// does. ApplicationWindow is otherwise a drop-in superset of Window (same
// width/height/visible/color/title), so nothing else here changes.
ApplicationWindow {
    id: window
    width: 1080
    height: 1240
    visible: true
    color: theme.colors.background
    title: "violoop-edge-kiosk-qt"

    // Base font for the whole app, matching the "开发菜单" home button's
    // size exactly (font.pixelSize: 54) per explicit request - every
    // Button/TextField/etc. across all ~30 pages that doesn't set its own
    // font inherits this. Rows that hold more than one button were
    // switched to Flow (auto-wrapping) wherever they could otherwise
    // overflow the 1240px logical width at this size - see individual
    // page comments.
    font.pixelSize: 54

    // StatusStore's `sn`/`boardProfile` land asynchronously after the
    // first /status/system poll - keep TestVerdictStore in sync whenever
    // they change rather than reading them once at startup.
    Connections {
        target: statusStore
        function onSystemChanged() {
            testVerdictStore.setDeviceSn(statusStore.deviceSn)
            testVerdictStore.setLlmModelVisible(statusStore.boardProfile === "VLA11")
        }
    }

    Item {
        id: rotatedRoot
        // Bound to window.width/height directly, NOT parent.width/height
        // (parent here is window.contentItem): under the wayland QPA
        // backend, contentItem's size lags window.width/height by at
        // least one event-loop tick at startup (confirmed via a one-off
        // diagnostic log: window was already 1080x1240 while
        // parent.height/parent.width both still read 0). StackView's
        // initialItem push happens synchronously against whatever size
        // rotatedRoot has at that moment and does not retry once the
        // real size arrives, so the old parent.height/parent.width
        // bindings left it permanently stuck pushing against a 0-sized
        // stack (depth stayed 0, nothing ever rendered). window.width/
        // height are the literal properties set a few lines up, correct
        // from the very first synchronous evaluation.
        width: window.height // 1240 logical width after rotation
        height: window.width // 1080 logical height after rotation
        anchors.centerIn: parent
        rotation: -90

        Item {
            id: stage
            anchors.fill: parent

            // The home page is the bottom of nav's stack (depth 1). It is
            // created once and only hidden while another page is up, not
            // loaded through the Loader like the rest: its 3D model takes
            // about two seconds to load, which would otherwise be spent
            // again at every return to it. It fills rotatedRoot so its
            // MascotScene can expand to true full screen (covering the
            // header band too) without reparenting the View3D or reloading
            // the model; in normal mode its feed and mascot slot sit below
            // `topInset`.
            HomePage {
                id: homePage
                anchors.fill: parent
                topInset: header.height
                visible: nav.depth === 1
            }

            Loader {
                id: pageLoader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: header.bottom
                anchors.bottom: parent.bottom
                source: nav.depth > 1 ? nav.currentPage : ""
                onSourceChanged: {
                    if (source != "")
                        console.log("AppShell: loading", source)
                }
                onStatusChanged: {
                    if (status === Loader.Error)
                        console.error("AppShell: FAILED to load", source)
                }
            }

            // edge-front2's shared header band: 112 px, status glyphs on the
            // left (AppHeader/StatusGlyph), device pill on the right, over
            // the page background - not a separate darker strip. Smoothly
            // fades and lifts away via a Translate transform (keeping
            // header.bottom stable for pageLoader) as the mascot zooms in.
            AppHeader {
                id: header
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: implicitHeight
                opacity: nav.depth === 1 ? homePage.homeUiOpacity : 1.0
                visible: opacity > 0.001
                devEntryEnabled: nav.depth === 1 && !homePage.mascotFullscreen && homePage.fullscreenProgress < 0.05
                onDevMenuRequested: nav.push("DevMenuPage.qml")
                transform: Translate {
                    y: nav.depth === 1 ? -16.0 * (1.0 - homePage.homeUiOpacity) : 0.0
                }
            }
        }

        // Global prompt drawers (global toast / factory-reset receipt /
        // button prompts), floating over the header and every page. Like the
        // display overlay below, it has to live inside rotatedRoot: a
        // Controls Popup or the window Overlay is outside the rotation and
        // renders sideways on the panel.
        PromptLayer {
            anchors.fill: parent
        }

        // Window-level full-screen test overlay (display colour / grayscale
        // sweep). It lives inside rotatedRoot, unlike a Controls Popup, so it
        // shares the panel rotation - and covers the header band too.
        Item {
            id: fullscreenOverlay
            anchors.fill: parent
            visible: screenOverlay.visible
            z: 1000

            Rectangle {
                anchors.fill: parent
                visible: !screenOverlay.grayscale
                color: screenOverlay.color
            }

            Column {
                anchors.fill: parent
                visible: screenOverlay.grayscale

                Repeater {
                    model: 16
                    delegate: Rectangle {
                        width: parent.width
                        height: parent.height / 16
                        color: {
                            const v = Math.round(index * 255 / 15)
                            return Qt.rgba(v / 255, v / 255, v / 255, 1)
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: screenOverlay.tap()
            }
        }
    }
}
