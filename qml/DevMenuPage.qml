import QtQuick

// Developer launcher for the otherwise-unreachable pages, styled after
// edge-front2's dev_menu_page.dart: DevScaffold with a list of launcher
// cards (title, one-line description, chevron).
DevPage {
    id: root

    title: i18n.devMenuTitle
    onBack: nav.pop()

    // Five launchers no longer fit one screen at the dev scale; scroll so the
    // last one stays reachable.
    Flickable {
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: menu.implicitHeight

        Column {
            id: menu
            width: parent.width
            spacing: theme.spacing.lg

            NavCard {
                width: parent.width
                title: i18n.devFactoryTestTitle
                description: i18n.devFactoryTestDesc
                onClicked: nav.push("TestLandingPage.qml")
            }
            NavCard {
                width: parent.width
                title: i18n.devDebugTitle
                description: i18n.devDebugDesc
                onClicked: nav.push("DebugPage.qml")
            }
            NavCard {
                width: parent.width
                title: i18n.devVersionTitle
                description: i18n.devVersionDesc
                onClicked: nav.push("VersionPage.qml")
            }
            NavCard {
                width: parent.width
                title: i18n.devDesignTitle
                description: i18n.devDesignDesc
                onClicked: nav.push("DevDesignPage.qml")
            }
            NavCard {
                width: parent.width
                title: i18n.devPromptPreviewTitle
                description: i18n.devPromptPreviewDesc
                onClicked: nav.push("PromptPreviewPage.qml")
            }
        }
    }
}
