import QtQuick
import "TestDefinitions.js" as TestDefs

// Shared chrome for factory-test sub-pages: the DevScaffold header with the
// recorded verdict pill, the description, a content slot for the page's own
// bit, and the 通过 / 不通过 footer every one of edge-front2's 19 test pages
// has. The shell is the design system's DevPage/DevButton/StatusPill now;
// the page bodies are being moved over gradually.
Item {
    id: root

    property string testId: ""
    property string title: ""
    property string description: ""
    default property alias contentChildren: contentArea.data

    readonly property string verdict: testVerdictStore.verdicts[testId] ?? "pending"

    // Emitted just before the pass/fail button records the verdict and
    // advances. Pages with side effects on leaving (e.g. audio playback that
    // should stop) hook this instead of duplicating the footer buttons.
    signal verdictRecorded(string verdict)

    // Tapping 通过/不通过 both record the verdict AND jump straight to the
    // next test in TestDefinitions.js's canonical order (operator workflow:
    // mark and move on). `nav.replace()` rather than pop()+push(): those are
    // two currentPageChanged() emissions, which flash the landing page for a
    // frame in between. End of the list (or a testId not listed, e.g.
    // TestUsbInputPage) falls back to the landing page.
    function goToNext() {
        const items = TestDefs.items.filter(function (it) {
            return !it.llmOnly || testVerdictStore.verdicts["llmModel"] !== undefined
        })
        const idx = items.findIndex(function (it) { return it.id === root.testId })
        if (idx >= 0 && idx + 1 < items.length)
            nav.replace(items[idx + 1].page)
        else
            nav.pop()
    }

    DevPage {
        anchors.fill: parent
        title: root.title
        status: root.verdict
        onBack: nav.pop()

        Column {
            anchors.fill: parent
            spacing: theme.spacing.lg

            Text {
                visible: root.description.length > 0
                text: root.description
                color: theme.colors.textMuted
                font: theme.type.devBody
                width: parent.width
                wrapMode: Text.WordWrap
            }

            Item {
                id: contentArea
                width: parent.width
                height: Math.max(0, parent.height - y - footer.height - parent.spacing)
            }

            // front2's DevScaffoldWithPassFail bar: two equal-width,
            // colour-coded buttons, 不通过 on the left and 通过 on the right.
            Row {
                id: footer
                width: parent.width
                spacing: theme.spacing.md

                DevButton {
                    width: (footer.width - footer.spacing) / 2
                    text: "不通过"
                    variant: "filled"
                    background: theme.colors.errPillBg
                    foreground: theme.colors.errPillText
                    onClicked: {
                        testVerdictStore.setVerdict(root.testId, "failed")
                        root.verdictRecorded("failed")
                        root.goToNext()
                    }
                }
                DevButton {
                    width: (footer.width - footer.spacing) / 2
                    text: "通过"
                    variant: "filled"
                    background: theme.colors.okPillBg
                    foreground: theme.colors.okPillText
                    onClicked: {
                        testVerdictStore.setVerdict(root.testId, "passed")
                        root.verdictRecorded("passed")
                        root.goToNext()
                    }
                }
            }
        }
    }
}
