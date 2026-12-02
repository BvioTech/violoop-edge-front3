import QtQuick
import EdgeFrontQt

// edge-front2's FilledPillButton / OutlinedPillButton in one QML control:
// 2 px hairline, 12 px radius, 24 px horizontal / 16 px vertical padding,
// label in labelLarge (24 / w600 / 1 px tracking), exactly the
// `OutlinedButton.styleFrom` values upstream uses.
//
// Deliberately a Rectangle + MouseArea rather than QtQuick.Controls Button:
// the kiosk has no pointer hover/focus ring to preserve, and this keeps the
// design values in one place instead of overriding a style.
Item {
    id: root

    // "filled" (accent fill, dark label) or "outlined" (hairline, white
    // label). Upstream's names, so a port of a page reads the same.
    property string variant: "outlined"
    property string text: ""
    property color background: Theme.colors.accent
    property color foreground: variant === "filled" ? Theme.colors.background : Theme.colors.text

    signal clicked()

    implicitWidth: label.implicitWidth + Theme.spacing.lg * 2
    implicitHeight: label.implicitHeight + Theme.spacing.md * 2
    opacity: enabled ? 1.0 : 0.45

    Rectangle {
        id: chrome
        anchors.fill: parent
        radius: Theme.radii.button
        color: root.variant === "filled" ? root.background : "transparent"
        border.width: root.variant === "outlined" ? 2 : 0
        border.color: Theme.colors.borderStrong
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: root.text
        color: root.foreground
        font: Theme.type.labelLarge
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        onClicked: root.clicked()
        // A quiet press state: the panel has no ripple, and a 12 px inset
        // keeps the feedback inside the hairline.
        onPressedChanged: chrome.opacity = pressed ? 0.82 : 1.0
    }
}
