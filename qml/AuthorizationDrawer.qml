import QtQuick

// An armed KEYC request. Only the description reaches the screen, so show
// it verbatim, including paths, newlines, and every operation in a batch.
Item {
    id: root

    required property var prompt
    readonly property bool preview: prompt.authorizationPreview === true
    readonly property string description: prompt.summary || ""
    readonly property string taskTitle: {
        if (!prompt.sessionId || !prompt.confirmationId)
            return ""
        // The task feed can trail the hardware queue. Don't use the selected
        // task or a previous request in the same session as context.
        const sessions = taskSessionStore.sessions
        for (const task of sessions) {
            if (task.sessionId === prompt.sessionId && task.pendingConfirmationId === prompt.confirmationId)
                return task.title || ""
        }
        return ""
    }
    readonly property string requestKey: JSON.stringify([preview, prompt.id, prompt.context, prompt.confirmationId])
    readonly property bool canDecline: !preview && !!prompt.context && !!prompt.actions && prompt.actions.length > 0

    anchors.fill: parent
    visible: !!prompt.id

    onRequestKeyChanged: {
        reader.cancelFlick()
        reader.contentY = 0
    }

    // Keep touches inside this layer even when a toast is queued beneath it.
    MouseArea { anchors.fill: parent }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#4A1803" }
            GradientStop { position: 0.36; color: "#24130E" }
            GradientStop { position: 1; color: "#150D0B" }
        }
    }

    Item {
        id: header
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 64 }
        height: Math.max(hero.height, heading.implicitHeight)

        Image {
            id: hero
            anchors.verticalCenter: parent.verticalCenter
            width: 132
            height: 132
            source: promptAlertHeroUrl
            fillMode: Image.PreserveAspectFit
        }

        Column {
            id: heading
            anchors { left: hero.right; leftMargin: 32; right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8

            Text {
                width: parent.width
                text: root.prompt.title || ""
                textFormat: Text.PlainText
                font.pixelSize: 52
                font.weight: Font.Bold
                color: theme.colors.text
                wrapMode: Text.Wrap
            }
            Text {
                width: parent.width
                visible: root.taskTitle.length > 0
                text: i18n.authorizationTask + "  " + root.taskTitle
                textFormat: Text.PlainText
                font.pixelSize: 28
                color: "#F6CBA0"
                maximumLineCount: 1
                elide: Text.ElideRight
            }
        }
    }

    Rectangle {
        id: surface
        anchors {
            top: header.bottom; topMargin: 44
            left: header.left; right: header.right
            bottom: footer.top; bottomMargin: 48
        }
        radius: 36
        color: "#0DFFFFFF"
        border.color: theme.colors.borderSubtle

        Flickable {
            id: reader
            anchors.fill: parent
            anchors.margins: 40
            clip: true
            contentWidth: width
            contentHeight: copy.implicitHeight
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Text {
                id: copy
                width: reader.width
                text: root.description
                textFormat: Text.PlainText
                color: theme.colors.text
                font.pixelSize: 35
                lineHeight: 1.32
                wrapMode: Text.Wrap
            }
        }

        Rectangle {
            visible: reader.interactive
            anchors { right: parent.right; rightMargin: 16 }
            width: 7
            radius: width / 2
            height: Math.max(40, reader.height * reader.visibleArea.heightRatio)
            y: reader.y + (reader.height - height) * reader.contentY / Math.max(1, reader.contentHeight - reader.height)
            color: "#F6CBA0"
        }

        Text {
            visible: reader.interactive && !reader.atYEnd
            anchors { top: parent.bottom; topMargin: 6; horizontalCenter: parent.horizontalCenter }
            text: i18n.authorizationScroll
            font.pixelSize: 24
            color: "#F6CBA0"
        }
    }

    Item {
        id: footer
        anchors { left: header.left; right: header.right; bottom: parent.bottom; bottomMargin: 56 }
        height: Math.max(instructions.implicitHeight, decline.height)

        Text {
            id: instructions
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (decline.visible ? decline.width + 40 : 0)
            text: root.preview ? i18n.authorizationPreview : i18n.authorizationPress
            color: theme.colors.text
            font.pixelSize: 31
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        PromptActionButton {
            id: decline
            visible: root.preview || root.canDecline
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            width: 340
            primary: false
            label: root.preview ? i18n.authorizationClose : (root.canDecline ? root.prompt.actions[0].label : "")
            // A new armed request can replace a preview or a resolved request
            // while the finger is down. Never apply that tap to its successor.
            property string pressedKey: ""
            onPressedChanged: {
                if (pressed)
                    pressedKey = root.requestKey
            }
            onClicked: {
                if (pressedKey !== root.requestKey)
                    return
                if (root.preview)
                    promptStore.dismiss(root.prompt.id)
                else if (root.canDecline)
                    promptStore.rejectAuthorization()
            }
        }
    }
}
