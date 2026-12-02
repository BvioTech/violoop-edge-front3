import QtQuick
import QtQuick.Controls

// Slider styled with the design tokens for the dev tool pages (DebugPage's
// volume, TestBacklightPage's backlight). QtQuick.Controls' default Basic
// style draws a white line and a small handle, which reads as a different
// product next to the pill buttons.
Slider {
    id: control

    width: 560
    height: 96

    background: Rectangle {
        x: control.leftPadding
        y: control.topPadding + control.availableHeight / 2 - height / 2
        width: control.availableWidth
        height: 6
        radius: 3
        color: theme.colors.border

        Rectangle {
            width: control.visualPosition * parent.width
            height: parent.height
            radius: 3
            color: theme.colors.accent
        }
    }

    handle: Rectangle {
        x: control.leftPadding + control.visualPosition * (control.availableWidth - width)
        y: control.topPadding + control.availableHeight / 2 - height / 2
        width: 40
        height: 40
        radius: 20
        color: theme.colors.accent
    }
}
