import QtQuick
import "TestDefinitions.js" as TestDefs

// Factory-test landing, from edge-front2's test_page.dart: the DevScaffold
// header, the run summary, and one NavCard per test with its recorded
// verdict dot. Also the entry to the /stress placeholder (front2's dev menu
// lists it separately; here it stays on this page, as before).
DevPage {
    id: root

    title: i18n.devFactoryTestTitle
    onBack: nav.pop()

    actions: [
        DevButton {
            text: i18n.testResetAll
            variant: "outlined"
            onClicked: testVerdictStore.reset()
        },
        DevButton {
            text: i18n.testStressEntry
            variant: "outlined"
            onClicked: nav.push("TestStressPage.qml")
        }
    ]

    readonly property var visibleItems: TestDefs.items.filter(function (it) {
        return !it.llmOnly || testVerdictStore.verdicts["llmModel"] !== undefined
    })

    Text {
        id: summary
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        color: theme.colors.textMuted
        font: theme.type.devBody
        text: {
            const s = testVerdictStore.summary
            return i18n.zh
                ? ("通过 " + s.passed + " / 不通过 " + s.failed + " / 待测 " + s.pending + " / 共 " + s.total)
                : ("Pass " + s.passed + " / Fail " + s.failed + " / Pending " + s.pending + " / Total " + s.total)
        }
    }

    ListView {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: summary.bottom
        anchors.topMargin: theme.spacing.lg
        anchors.bottom: parent.bottom
        clip: true
        spacing: theme.spacing.md
        model: root.visibleItems

        delegate: NavCard {
            width: ListView.view.width
            title: modelData.title
            status: {
                const verdict = testVerdictStore.verdicts[modelData.id]
                return verdict === "passed" ? "ok" : verdict === "failed" ? "error" : "pending"
            }
            onClicked: nav.push(modelData.page)
        }
    }
}
