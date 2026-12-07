#include <QSignalSpy>
#include <QtTest>

#include "../src/TaskSessionStore.h"

class TestTaskSessionStore : public QObject
{
    Q_OBJECT

private slots:
    void consumesAuthoritativeFeedAndSingleFlightReconcile()
    {
        TaskSessionStore store(30);
        QSignalSpy changedSpy(&store, &TaskSessionStore::sessionsChanged);
        QSignalSpy snapSpy(&store, &TaskSessionStore::snapshotWanted);

        // Stream connect requests one authoritative snapshot.
        store.eventsConnected();
        QCOMPARE(snapSpy.count(), 1);
        QVERIFY(!store.busy());

        // Authoritative SSE `task_sessions.updated` updates immediately and
        // invalidates the older in-flight GET snapshot.
        store.eventReceived(QStringLiteral("task_sessions.updated"), QStringLiteral(R"({
            "sessions": [{
                "sessionId": "voice_1",
                "title": "查询上海天气",
                "state": "busy",
                "card": {
                    "title": "整理天气简报",
                    "totalSteps": 2,
                    "completedSteps": 1,
                    "progress": 0.5,
                    "currentStepNumber": 2,
                    "currentStepTitle": "汇总结果",
                    "currentStepDetail": "生成摘要"
                }
            }],
            "recentlyCompleted": []
        })"));
        QVERIFY(store.busy());
        QCOMPARE(store.primarySessionId(), QStringLiteral("voice_1"));
        QCOMPARE(store.sessions().size(), 1);
        const QVariantMap active = store.sessions().first().toMap();
        QCOMPARE(active.value(QStringLiteral("title")).toString(), QStringLiteral("整理天气简报"));
        QCOMPARE(active.value(QStringLiteral("completedSteps")).toInt(), 1);
        QCOMPARE(active.value(QStringLiteral("totalSteps")).toInt(), 2);
        QCOMPARE(active.value(QStringLiteral("isBusy")).toBool(), true);

        // Stale empty GET reply from before the SSE frame must be ignored.
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[],"recentlyCompleted":[]}})"));
        QVERIFY(store.busy());
        QCOMPARE(store.sessions().size(), 1);

        // Backend transitions the task into `recentlyCompleted`: busy() clears
        // immediately while HomePage keeps the completed card until backend expires it.
        store.eventReceived(QStringLiteral("task_sessions.updated"), QStringLiteral(R"({
            "sessions": [],
            "recentlyCompleted": [{
                "sessionId": "voice_1",
                "title": "查询上海天气",
                "state": "completed",
                "card": {
                    "title": "整理天气简报",
                    "totalSteps": 2,
                    "completedSteps": 2,
                    "progress": 1.0,
                    "currentStepNumber": 2,
                    "currentStepTitle": "汇总结果",
                    "currentStepDetail": "已完成"
                }
            }]
        })"));
        QVERIFY(!store.busy());
        QCOMPARE(store.primarySessionId(), QString());
        QCOMPARE(store.sessions().size(), 1);
        QCOMPARE(store.sessions().first().toMap().value(QStringLiteral("isBusy")).toBool(), false);
        QCOMPARE(store.sessions().first().toMap().value(QStringLiteral("progress")).toDouble(), 1.0);

        // Backend expiry push clears the card cleanly.
        store.eventReceived(QStringLiteral("task_sessions.updated"),
                            QStringLiteral(R"({"sessions":[],"recentlyCompleted":[]})"));
        QVERIFY(store.sessions().isEmpty());
        QCOMPARE(changedSpy.count(), 3);
    }

    void transientErrorsMalformedPayloadAndLegacyFallback()
    {
        TaskSessionStore store(30);
        QSignalSpy snapSpy(&store, &TaskSessionStore::snapshotWanted);

        // Legacy edge without `task_sessions.updated` triggers GET refresh on session.state.
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"s1","state":"busy"})"));
        QCOMPARE(snapSpy.count(), 1);

        // Snapshot without `card` falls back to parsing `plan` cleanly.
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral(R"({
            "success": true,
            "data": {
                "sessions": [{
                    "sessionId": "s1",
                    "title": "旧版快照",
                    "state": "busy",
                    "plan": {
                        "planId": "p1",
                        "title": "旧版计划",
                        "steps": [{"number": 1, "title": "步骤一", "status": "in_progress"}]
                    }
                }]
            }
        })"));
        QVERIFY(store.busy());
        QCOMPARE(store.sessions().first().toMap().value(QStringLiteral("title")).toString(),
                 QStringLiteral("旧版计划"));

        // Transient 503 and malformed HTTP 200 preserve state and retry via poll.
        store.eventsConnected();
        const int beforeFail = snapSpy.count();
        store.snapshotReceived(TaskSessionStore::activePath(), 503, QString());
        QVERIFY(store.busy());
        QTRY_VERIFY(snapSpy.count() > beforeFail);

        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral("{broken"));
        QVERIFY(store.busy());
    }
};

QTEST_GUILESS_MAIN(TestTaskSessionStore)
#include "test_task_session_store.moc"
