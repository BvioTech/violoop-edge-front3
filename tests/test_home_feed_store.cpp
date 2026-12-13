#include <QSignalSpy>
#include <QtTest>

#include "../src/HomeFeedStore.h"

class TestHomeFeedStore : public QObject
{
    Q_OBJECT

private slots:
    void feedSyncAndTopReadyDraftSelection()
    {
        HomeFeedStore store(60000);
        QSignalSpy getSpy(&store, &HomeFeedStore::getRequested);
        QSignalSpy feedSpy(&store, &HomeFeedStore::feedChanged);

        QVERIFY(!store.helperPresenceKnown());
        QVERIFY(!store.hasHelpers());

        store.start();
        QCOMPARE(getSpy.count(), 1);
        QCOMPARE(getSpy.at(0).at(0).toString(), HomeFeedStore::feedPath());

        const QString payload = QString::fromUtf8(
            "{"
            "\"desktopConnected\":true,"
            "\"offer\":{\"id\":\"workflow_schedule\",\"instanceId\":\"1\",\"title\":\"确认下周排期\","
            "\"body\":\"讨论里提了三个时间。要我起草一条消息确认吗？\",\"actionType\":\"draft\","
            "\"primaryLabel\":\"开始任务\",\"dismissLabel\":\"暂不需要\","
            "\"localExecution\":true,\"status\":\"offer\"},"
            "\"drafts\":["
            "{\"id\":\"d1\",\"app\":\"lark\",\"label\":\"Jaylen\",\"message\":\"发我流程\","
            "\"draft\":\"好的\",\"state\":\"ready\",\"updatedAt\":1700000002000},"
            "{\"id\":\"d2\",\"app\":\"wechat\",\"label\":\"Bob\",\"message\":\"旧的\","
            "\"draft\":\"\",\"state\":\"preparing\",\"updatedAt\":1700000009000}"
            "],"
            "\"helperNotices\":["
            "{\"id\":\"n1\",\"helperId\":\"h1\",\"source\":\"产品动态\","
            "\"title\":\"纸舟笔记支持 Markdown 导出了\",\"body\":\"今早查到更新\","
            "\"createdAt\":\"2026-12-08T01:00:00Z\"}"
            "]"
            "}");
        store.eventReceived(QStringLiteral("home:feed"), payload);

        QVERIFY(store.hasOffer());
        QVERIFY(store.desktopConnected());
        QCOMPARE(store.offer().value(QStringLiteral("title")).toString(), QStringLiteral("确认下周排期"));
        QCOMPARE(store.offer().value(QStringLiteral("instanceId")).toString(), QStringLiteral("1"));
        QCOMPARE(store.offer().value(QStringLiteral("primaryLabel")).toString(), QStringLiteral("开始任务"));
        QCOMPARE(store.offer().value(QStringLiteral("dismissLabel")).toString(), QStringLiteral("暂不需要"));
        QVERIFY(store.hasReadyDraft());
        QCOMPARE(store.topReadyDraft().value(QStringLiteral("id")).toString(), QStringLiteral("d1"));
        QCOMPARE(store.helperNotices().size(), 1);
        QVERIFY(store.helperPresenceKnown());
        QVERIFY(store.hasHelpers());
        QVERIFY(feedSpy.count() >= 1);

        // Explicit hasHelpers=false marks helper presence known so setup prompt can render.
        store.eventReceived(QStringLiteral("home:feed"), QString::fromUtf8(
            "{\"desktopConnected\":true,\"hasHelpers\":false,\"helperNotices\":[]}"));
        QVERIFY(store.helperPresenceKnown());
        QVERIFY(!store.hasHelpers());

        // Missing hasHelpers with empty notices keeps presence unknown (no false prompt on older backends).
        store.eventReceived(QStringLiteral("home:feed"), QString::fromUtf8(
            "{\"desktopConnected\":true,\"helperNotices\":[]}"));
        QVERIFY(!store.helperPresenceKnown());
        QVERIFY(!store.hasHelpers());

        // Signed-out feed keeps helper presence unknown even if hasHelpers is false.
        store.eventReceived(QStringLiteral("home:feed"), QString::fromUtf8(
            "{\"accountId\":\"\",\"desktopConnected\":false,\"hasHelpers\":false,\"helperNotices\":[]}"));
        QVERIFY(!store.helperPresenceKnown());
        QVERIFY(!store.hasHelpers());
    }

    void offerActionSingleFlightAndErrorScoping()
    {
        HomeFeedStore store(60000);
        QSignalSpy postSpy(&store, &HomeFeedStore::postRequested);

        store.eventReceived(QStringLiteral("home:feed"), QString::fromUtf8(
            "{\"offer\":{\"id\":\"wf-1\",\"instanceId\":\"1\",\"title\":\"确认下周排期\","
            "\"localExecution\":true,\"status\":\"offer\"},"
            "\"helperNotices\":[{\"id\":\"n1\",\"source\":\"产品动态\",\"title\":\"更新\",\"body\":\"正文\"}]}"));

        // Single-flight guard blocks concurrent offer action and tracks action name.
        store.actOnOffer(QStringLiteral("wf-1"), QStringLiteral("accept"), QStringLiteral("1"));
        store.actOnOffer(QStringLiteral("wf-1"), QStringLiteral("dismiss"), QStringLiteral("1"));
        QCOMPARE(postSpy.count(), 1);
        QVERIFY(store.offerActionPending());
        QCOMPARE(store.offerActionName(), QStringLiteral("accept"));

        // If a newer offer replaces wf-1 before wf-1 fails, wf-1's error must not taint wf-2.
        store.eventReceived(QStringLiteral("home:feed"), QString::fromUtf8(
            "{\"offer\":{\"id\":\"wf-2\",\"instanceId\":\"2\",\"title\":\"新建议\","
            "\"primaryLabel\":\"开始任务\",\"dismissLabel\":\"暂不需要\","
            "\"localExecution\":true,\"status\":\"offer\"},"
            "\"helperNotices\":[{\"id\":\"n1\",\"source\":\"产品动态\",\"title\":\"更新\",\"body\":\"正文\"}]}"));
        store.requestFailed(HomeFeedStore::offerActionPath(), QStringLiteral("timeout"));
        QVERIFY(!store.offerActionPending());
        QVERIFY(store.offerActionError().isEmpty());
        QVERIFY(store.offerActionErrorAction().isEmpty());

        // Failed dismiss scopes error to dismiss; accepted offer clears stale pre-accept primaryLabel.
        store.actOnOffer(QStringLiteral("wf-2"), QStringLiteral("dismiss"), QStringLiteral("2"));
        QCOMPARE(store.offerActionName(), QStringLiteral("dismiss"));
        store.requestFailed(HomeFeedStore::offerActionPath(), QStringLiteral("offline"));
        QCOMPARE(store.offerActionError(), QStringLiteral("offline"));
        QCOMPARE(store.offerActionErrorAction(), QStringLiteral("dismiss"));

        store.actOnOffer(QStringLiteral("wf-2"), QStringLiteral("accept"), QStringLiteral("2"));
        store.responseReceived(HomeFeedStore::offerActionPath(), 200,
                               QStringLiteral("{\"ok\":true,\"status\":\"submitted\",\"sessionId\":\"sess-2\"}"));
        QCOMPARE(store.offer().value(QStringLiteral("status")).toString(), QStringLiteral("submitted"));
        QVERIFY(!store.offer().contains(QStringLiteral("primaryLabel")));
        QVERIFY(store.offerActionError().isEmpty());
        QVERIFY(store.offerActionErrorAction().isEmpty());

        // Mark helper notice read failure sets errorId; retry success removes notice.
        store.markHelperNoticeRead(QStringLiteral("n1"));
        QCOMPARE(store.noticeBusyId(), QStringLiteral("n1"));
        store.requestFailed(HomeFeedStore::helperReadPath(), QStringLiteral("offline"));
        QVERIFY(store.noticeBusyId().isEmpty());
        QCOMPARE(store.noticeErrorId(), QStringLiteral("n1"));
        QCOMPARE(store.helperNotices().size(), 1);

        store.markHelperNoticeRead(QStringLiteral("n1"));
        store.responseReceived(HomeFeedStore::helperReadPath(), 200, QStringLiteral("{\"ok\":true}"));
        QVERIFY(store.noticeBusyId().isEmpty());
        QVERIFY(store.noticeErrorId().isEmpty());
        QCOMPARE(store.helperNotices().size(), 0);
    }

    void stalePollAndSerializedChatHistoryGuard()
    {
        HomeFeedStore store(60000);
        QSignalSpy getSpy(&store, &HomeFeedStore::getRequested);
        store.start();
        getSpy.clear();

        // A newer SSE update lands before the initial /home/feed poll returns.
        store.eventReceived(QStringLiteral("home:feed"), QString::fromUtf8(
            "{\"offer\":{\"id\":\"wf-new\",\"instanceId\":\"5\",\"title\":\"新建议\",\"status\":\"offer\"}}"));
        store.responseReceived(HomeFeedStore::feedPath(), 200, QString::fromUtf8(
            "{\"offer\":{\"id\":\"wf-old\",\"instanceId\":\"4\",\"title\":\"旧建议\",\"status\":\"offer\"}}"));
        QCOMPARE(store.offer().value(QStringLiteral("id")).toString(), QStringLiteral("wf-new"));

        // Reopening the same chat while first fetch is in flight serializes behind it.
        store.loadChatHistory(QStringLiteral("s2"));
        QCOMPARE(getSpy.count(), 1);
        store.clearActiveChat();
        store.loadChatHistory(QStringLiteral("s2"));
        QCOMPARE(getSpy.count(), 1);

        // First fetch finishes -> automatically dispatches the queued fresh fetch.
        store.responseReceived(HomeFeedStore::chatHistoryPathFor(QStringLiteral("s2")), 200,
                               QStringLiteral("{\"data\":[{\"role\":\"user\",\"content\":\"stale\"}]}"));
        QCOMPARE(getSpy.count(), 2);
        QVERIFY(store.activeChatLoading());
        QCOMPARE(store.activeChatMessages().size(), 0);

        // Fresh reply preserves ordinary JSON text and strips <thinking> tags.
        store.responseReceived(HomeFeedStore::chatHistoryPathFor(QStringLiteral("s2")), 200,
                               QString::fromUtf8(
                                   "{\"data\":["
                                   "{\"role\":\"user\",\"content\":\"{\\\"type\\\":\\\"event\\\"}\",\"injected\":false},"
                                   "{\"role\":\"user\",\"content\":\"hidden\",\"injected\":true},"
                                   "{\"role\":\"assistant\",\"content\":\"<thinking>secret</thinking>好的，已整理。\"}"
                                   "]}"));
        QVERIFY(!store.activeChatLoading());
        QCOMPARE(store.activeChatMessages().size(), 2);
        QCOMPARE(store.activeChatMessages().at(0).toMap().value(QStringLiteral("content")).toString(),
                 QStringLiteral("{\"type\":\"event\"}"));
        QCOMPARE(store.activeChatMessages().at(1).toMap().value(QStringLiteral("content")).toString(),
                 QStringLiteral("好的，已整理。"));
    }

    void inFlightChatRefreshAppliesFirstReplyAndClearsLoading()
    {
        HomeFeedStore store(60000);
        QSignalSpy getSpy(&store, &HomeFeedStore::getRequested);
        const QString s3Path = HomeFeedStore::chatHistoryPathFor(QStringLiteral("s3"));

        // Start initial fetch, then receive a same-session message:created before it returns.
        store.loadChatHistory(QStringLiteral("s3"));
        QCOMPARE(getSpy.count(), 1);
        QVERIFY(store.activeChatLoading());
        store.eventReceived(QStringLiteral("message:created"), QStringLiteral("{\"sessionId\":\"s3\"}"));
        QCOMPARE(getSpy.count(), 1);

        // First valid response must render immediately, clear loading, and queue exactly one refresh.
        store.responseReceived(s3Path, 200, QString::fromUtf8(
            "{\"data\":[{\"role\":\"user\",\"content\":\"帮我发邮件\"}]}"));
        QVERIFY(!store.activeChatLoading());
        QCOMPARE(store.activeChatError(), QString());
        QCOMPARE(store.activeChatMessages().size(), 1);
        QCOMPARE(store.activeChatMessages().at(0).toMap().value(QStringLiteral("content")).toString(),
                 QStringLiteral("帮我发邮件"));
        QCOMPARE(getSpy.count(), 2);

        // Follow-up refresh updates the message list without re-entering loading.
        store.responseReceived(s3Path, 200, QString::fromUtf8(
            "{\"data\":[{\"role\":\"user\",\"content\":\"帮我发邮件\"},{\"role\":\"assistant\",\"content\":\"已发送。\"}]}"));
        QVERIFY(!store.activeChatLoading());
        QCOMPARE(store.activeChatMessages().size(), 2);
        QCOMPARE(store.activeChatMessages().at(1).toMap().value(QStringLiteral("content")).toString(),
                 QStringLiteral("已发送。"));
        QCOMPARE(getSpy.count(), 2);

        // If a queued refresh fails after initial load, loading stays false and error is reported cleanly.
        store.eventReceived(QStringLiteral("message:created"), QStringLiteral("{\"sessionId\":\"s3\"}"));
        QCOMPARE(getSpy.count(), 3);
        store.requestFailed(s3Path, QStringLiteral("timeout"));
        QVERIFY(!store.activeChatLoading());
        QCOMPARE(store.activeChatError(), QStringLiteral("timeout"));
    }

    void accountSwitchClearsOldFeedAndDropsStalePoll()
    {
        HomeFeedStore store(60000);
        QSignalSpy getSpy(&store, &HomeFeedStore::getRequested);
        store.start();
        // Seed initial account A feed with unread notice + upcoming schedule, then mark read.
        store.responseReceived(HomeFeedStore::feedPath(), 200, QString::fromUtf8(
            "{\"accountId\":\"acc-A\",\"hasHelpers\":true,\"offer\":{\"id\":\"proactive:p1\",\"source\":\"device_proactive\","
            "\"title\":\"旧账号建议\",\"status\":\"submitted\",\"sessionId\":\"p1\"},"
            "\"helperNotices\":[{\"id\":\"agenda_exec:e1\",\"title\":\"每日 AI 资讯早报\",\"body\":\"早报全文\",\"createdAt\":\"2026-12-09T08:00:00Z\"}],"
            "\"nextSchedule\":{\"id\":\"ag1\",\"title\":\"每日 AI 资讯早报\",\"nextRunAt\":\"2026-12-10T00:00:00Z\"}}"));
        store.markHelperNoticeRead(QStringLiteral("agenda_exec:e1"));
        store.responseReceived(HomeFeedStore::helperReadPath(), 200, QStringLiteral("{\"ok\":true}"));
        QVERIFY(store.helperNotices().isEmpty());
        QCOMPARE(store.lastReadNotice().value(QStringLiteral("id")).toString(), QStringLiteral("agenda_exec:e1"));
        QCOMPARE(store.nextSchedule().value(QStringLiteral("title")).toString(), QStringLiteral("每日 AI 资讯早报"));
        store.loadChatHistory(QStringLiteral("p1"));
        QCOMPARE(store.activeChatId(), QStringLiteral("p1"));
        QVERIFY(store.helperPresenceKnown());

        // Start a feed refresh for acc-A, then switch account via auth:changed before it returns.
        getSpy.clear();
        store.refreshAll();
        store.eventReceived(QStringLiteral("auth:changed"), QStringLiteral("{\"accountId\":\"acc-B\"}"));
        QVERIFY(!store.hasOffer());
        QVERIFY(!store.helperPresenceKnown());
        QVERIFY(store.nextSchedule().isEmpty());
        QVERIFY(store.lastReadNotice().isEmpty());
        QVERIFY(store.activeChatId().isEmpty());

        // Stale acc-A /home/feed reply must be dropped and queued replacement dispatched.
        store.responseReceived(HomeFeedStore::feedPath(), 200, QString::fromUtf8(
            "{\"accountId\":\"acc-A\",\"hasHelpers\":true,\"offer\":{\"id\":\"proactive:p1\",\"title\":\"旧账号建议\"}}"));
        QVERIFY(!store.hasOffer());
        QVERIFY(!store.helperPresenceKnown());
        QCOMPARE(getSpy.count(), 2);

        // Fresh acc-B /home/feed reply populates cleanly and records explicit desktop connection state.
        QVERIFY(!store.desktopConnectionKnown());
        store.responseReceived(HomeFeedStore::feedPath(), 200, QString::fromUtf8(
            "{\"accountId\":\"acc-B\",\"hasHelpers\":false,\"desktopConnected\":true,\"offer\":{\"id\":\"proactive:p2\",\"title\":\"账号B建议\"}}"));
        QVERIFY(store.hasOffer());
        QCOMPARE(store.offer().value(QStringLiteral("id")).toString(), QStringLiteral("proactive:p2"));
        QVERIFY(store.desktopConnectionKnown());
        QVERIFY(store.desktopConnected());
        QVERIFY(store.helperPresenceKnown());
        QVERIFY(!store.hasHelpers());

        // A later feed omitting desktopConnected resets connection status to unknown rather than keeping stale state.
        store.responseReceived(HomeFeedStore::feedPath(), 200, QString::fromUtf8(
            "{\"accountId\":\"acc-B\",\"hasHelpers\":false}"));
        QVERIFY(!store.desktopConnectionKnown());
        QVERIFY(!store.desktopConnected());
    }
};

QTEST_GUILESS_MAIN(TestHomeFeedStore)
#include "test_home_feed_store.moc"
