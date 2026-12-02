import QtQuick
import EdgeFrontQt

// edge-front2's home task/suggestion card (`_TaskCard`): a 1132 x 239
// design-pixel card (radius 20, `borderCard` hairline, `card` fill), a
// corner tag, a one-line title, and a bottom row pairing the date pill
// with the action label.
//
// `large` picks the headline role: scheduled-task cards use
// headlineLarge (40 / w800), the suggestion card headlineMedium (36 /
// w700). Action colour and pill fill come from the caller, matching
// upstream's per-card choices.
Rectangle {
    id: root

    property string title: ""
    property string dateText: ""
    property string actionLabel: ""
    property string tagLabel: ""
    property color actionColor: Theme.colors.accent
    property color datePillColor: Theme.colors.pillNeutral
    property bool large: false

    implicitWidth: 1132
    implicitHeight: width * 239 / 1132
    radius: Theme.radii.taskCard
    color: Theme.colors.card
    border.width: 1
    border.color: Theme.colors.borderCard
    clip: true

    CornerTag {
        id: tag
        anchors.top: parent.top
        anchors.right: parent.right
        label: root.tagLabel
    }

    Text {
        id: titleText
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: 56
        anchors.topMargin: 40
        // Reserve the tag's width plus breathing room so a long title never
        // runs under the corner tag (upstream reserves a literal 300 px).
        width: parent.width - 112 - Math.max(300, tag.width + 24)
        text: root.title
        color: Theme.colors.text
        font: root.large ? Theme.type.headlineLarge : Theme.type.headlineMedium
        elide: Text.ElideRight
        maximumLineCount: 1
    }

    Row {
        id: bottomRow
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 56
        anchors.rightMargin: 56
        anchors.bottomMargin: 40

        DatePill {
            id: datePill
            anchors.verticalCenter: parent.verticalCenter
            text: root.dateText
            fill: root.datePillColor
        }

        Item {
            width: Math.max(0, bottomRow.width - datePill.width - actionText.width)
            height: 1
        }

        Text {
            id: actionText
            anchors.verticalCenter: parent.verticalCenter
            text: root.actionLabel
            color: root.actionColor
            font: Theme.type.labelLarge
        }
    }
}
