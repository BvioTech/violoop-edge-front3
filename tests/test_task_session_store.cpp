#include <QSignalSpy>
#include <QtTest>

#include "../src/TaskSessionStore.h"

class TestTaskSessionStore : public QObject
{
    Q_OBJECT

private slots:
    void planLifecycleAndProgress()
    {
        TaskSessionStore store(60000);
        store.setCompletedHoldMs(0);
        QSignalSpy changedSpy(&store, &TaskSessionStore::sessionsChanged);
        QSignalSpy snapSpy(&store, &TaskSessionStore::snapshotWanted);

        QVERIFY(!store.busy());
        QVERIFY(store.sessions().isEmpty());

        // Busy session event shows immediately and requests authoritative snapshot.
        store.eventReceived(QStringLiteral("task_session.state"),
                            QStringLiteral(R"({"sessionId":"s1","state":"busy"})"));
        QVERIFY(store.busy());
        QCOMPARE(store.primarySessionId(), QStringLiteral("s1"));
        QCOMPARE(snapSpy.count(), 1);
        QCOMPARE(store.sessions().size(), 1);

        // Plan creation enriches the session with title & steps.
        store.eventReceived(QStringLiteral("plan.created"), QStringLiteral(R"({
            "plan_id": "p1",
            "session_id": "s1",
            "title": "整理周报",
            "steps": [
                {"number": 1, "title": "收集邮件", "status": "pending"},
                {"number": 2, "title": "汇总要点", "status": "pending"}
            ]
        })"));
        QVariantMap item = store.sessions().first().toMap();
        QCOMPARE(item.value(QStringLiteral("title")).toString(), QStringLiteral("整理周报"));
        QCOMPARE(item.value(QStringLiteral("totalSteps")).toInt(), 2);
        QCOMPARE(item.value(QStringLiteral("completedSteps")).toInt(), 0);
        QCOMPARE(item.value(QStringLiteral("currentStepTitle")).toString(), QStringLiteral("收集邮件"));

        // Step updates advance progress and current step title.
        store.eventReceived(QStringLiteral("plan.updated"), QStringLiteral(R"({
            "plan_id": "p1",
            "session_id": "s1",
            "step_number": 1,
            "status": "completed",
            "result_summary": "已收集 5 封邮件"
        })"));
        store.eventReceived(QStringLiteral("plan.updated"), QStringLiteral(R"({
            "plan_id": "p1",
            "session_id": "s1",
            "step_number": 2,
            "status": "in_progress"
        })"));
        item = store.sessions().first().toMap();
        QCOMPARE(item.value(QStringLiteral("completedSteps")).toInt(), 1);
        QVERIFY(qAbs(item.value(QStringLiteral("progress")).toDouble() - 0.5) < 0.01);
        QCOMPARE(item.value(QStringLiteral("currentStepNumber")).toInt(), 2);
        QCOMPARE(item.value(QStringLiteral("currentStepTitle")).toString(), QStringLiteral("汇总要点"));

        // Stale plan_id targeting the same session must not mutate p1.
        store.eventReceived(QStringLiteral("plan.updated"), QStringLiteral(R"({
            "plan_id": "p-old",
            "session_id": "s1",
            "step_number": 2,
            "status": "completed"
        })"));
        item = store.sessions().first().toMap();
        QCOMPARE(item.value(QStringLiteral("completedSteps")).toInt(), 1);

        // Idle state removes the completed session cleanly.
        store.eventReceived(QStringLiteral("task_session.state"),
                            QStringLiteral(R"({"sessionId":"s1","state":"idle"})"));
        QVERIFY(!store.busy());
        QVERIFY(store.sessions().isEmpty());
        QVERIFY(changedSpy.count() >= 4);
    }

    void singleFlightSnapshotsSessionStateAndTransientRetry()
    {
        TaskSessionStore store(30);
        store.setCompletedHoldMs(0);
        QSignalSpy snapSpy(&store, &TaskSessionStore::snapshotWanted);

        // Connect triggers snapshot #1.
        store.eventsConnected();
        QCOMPARE(snapSpy.count(), 1);

        // Before snapshot #1 replies, a new busy session arrives via SSE;
        // single-flight coalesces the follow-up request until #1 completes.
        store.eventReceived(QStringLiteral("task_session.state"),
                            QStringLiteral(R"({"sessionId":"s-new","state":"busy"})"));
        QCOMPARE(snapSpy.count(), 1);
        QVERIFY(store.busy());

        // Stale empty snapshot #1 is discarded and triggers fresh snapshot #2.
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[]}})"));
        QVERIFY(store.busy());
        QCOMPARE(snapSpy.count(), 2);

        // Fresh snapshot #2 carries the authoritative title and plan.
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral(R"({
            "success": true,
            "data": {
                "sessions": [{
                    "sessionId": "s-new",
                    "title": "查天气并建日程",
                    "state": "busy",
                    "plan": {
                        "planId": "p2",
                        "title": "查询明日天气",
                        "steps": [{"number": 1, "title": "调用天气接口", "status": "in_progress"}]
                    }
                }]
            }
        })"));
        QVERIFY(store.busy());
        QCOMPARE(store.sessions().first().toMap().value(QStringLiteral("title")).toString(),
                 QStringLiteral("查询明日天气"));

        // Transient REST error (503) preserves state and retries on poll until
        // a 200 snapshot confirms actual emptiness.
        store.eventsConnected();
        const int beforeFail = snapSpy.count();
        store.snapshotReceived(TaskSessionStore::activePath(), 503, QString());
        QVERIFY(store.busy());
        QTRY_VERIFY(snapSpy.count() > beforeFail);
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[]}})"));
        QVERIFY(!store.busy());

        // Device's `session.state` SSE updates immediately, excludes agenda/autonomy,
        // and triggers an authoritative snapshot check.
        const int beforeExcluded = snapSpy.count();
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"agenda:daily","state":"busy"})"));
        QCOMPARE(snapSpy.count(), beforeExcluded);
        QVERIFY(!store.busy());

        const int beforeSessionState = snapSpy.count();
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"s3","state":"busy"})"));
        QCOMPARE(snapSpy.count(), beforeSessionState + 1);
        QVERIFY(store.busy());

        // Placeholder-only sessions rejected by /task-sessions/active must not
        // linger as ghost "completed" cards.
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[]}})"));
        QVERIFY(!store.busy());
        QVERIFY(store.sessions().isEmpty());
    }

    void completedRetentionAndSessionTitleRefresh()
    {
        TaskSessionStore store(60000);
        store.setCompletedHoldMs(60);
        QSignalSpy snapSpy(&store, &TaskSessionStore::snapshotWanted);

        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"voice_1","state":"busy"})"));
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral(R"({
            "success": true,
            "data": {
                "sessions": [{
                    "sessionId": "voice_1",
                    "title": "查询上海天气",
                    "state": "busy",
                    "plan": null
                }]
            }
        })"));
        QVERIFY(store.busy());

        // Title updates trigger a snapshot refresh.
        const int beforeTitle = snapSpy.count();
        store.eventReceived(QStringLiteral("session.title"),
                            QStringLiteral(R"({"session_id":"voice_1","title":"上海今日天气预报"})"));
        QCOMPARE(snapSpy.count(), beforeTitle + 1);
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral(R"({
            "success": true,
            "data": {
                "sessions": [{
                    "sessionId": "voice_1",
                    "title": "上海今日天气预报",
                    "state": "busy",
                    "plan": null
                }]
            }
        })"));

        // Explicit positive goal.state(done) + session.state(idle) clears busy()
        // immediately while briefly holding a completed card.
        store.eventReceived(QStringLiteral("goal.state"),
                            QStringLiteral(R"({"state":"done","last":{"sessionId":"voice_1","state":"done"}})"));
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"voice_1","state":"idle"})"));
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[]}})"));
        QVERIFY(!store.busy());
        QCOMPARE(store.sessions().size(), 1);
        const QVariantMap doneItem = store.sessions().first().toMap();
        QCOMPARE(doneItem.value(QStringLiteral("title")).toString(), QStringLiteral("上海今日天气预报"));
        QCOMPARE(doneItem.value(QStringLiteral("isBusy")).toBool(), false);
        QCOMPARE(doneItem.value(QStringLiteral("progress")).toDouble(), 1.0);

        // Card clears automatically once the grace period expires.
        QTRY_VERIFY(store.sessions().isEmpty());

        // An unplanned session that merely pauses/goes idle without a positive
        // completion signal must not falsely show "已完成".
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"voice_paused","state":"busy"})"));
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral(R"({
            "success": true,
            "data": {
                "sessions": [{
                    "sessionId": "voice_paused",
                    "title": "等待授权的任务",
                    "state": "busy",
                    "plan": null
                }]
            }
        })"));
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"voice_paused","state":"idle"})"));
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[]}})"));
        QVERIFY(!store.busy());
        QVERIFY(store.sessions().isEmpty());

        // Excluded agenda plans must never be projected or retained as completed.
        store.eventReceived(QStringLiteral("plan.created"), QStringLiteral(R"({
            "plan_id": "p-agenda",
            "session_id": "agenda:daily",
            "title": "每日汇总",
            "steps": [{"number": 1, "title": "汇总", "status": "in_progress"}]
        })"));
        QVERIFY(!store.busy());
        QVERIFY(store.sessions().isEmpty());

        // Eligible helper sessions reconcile via snapshot instead of being ignored.
        const int beforeHelper = snapSpy.count();
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"session_helper_1","state":"busy"})"));
        QCOMPARE(snapSpy.count(), beforeHelper + 1);
        QVERIFY(!store.busy());
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral(R"({
            "success": true,
            "data": {
                "sessions": [{
                    "sessionId": "session_helper_1",
                    "title": "巡检助手",
                    "state": "busy",
                    "plan": {
                        "planId": "p-h1",
                        "title": "整理巡检报告",
                        "steps": [
                            {"number": 1, "title": "汇总", "status": "completed"},
                            {"number": 2, "title": "复核", "status": "pending"}
                        ]
                    }
                }]
            }
        })"));
        QVERIFY(store.busy());

        // Completed plan details survive plan.modified (removing the unfinished
        // step) and a subsequent snapshot where plan is null.
        store.eventReceived(QStringLiteral("plan.completed"),
                            QStringLiteral(R"({"plan_id":"p-h1","session_id":"session_helper_1"})"));
        store.eventReceived(QStringLiteral("plan.modified"), QStringLiteral(R"({
            "plan_id": "p-h1",
            "session_id": "session_helper_1",
            "steps": [{"number": 1, "title": "汇总", "status": "completed"}]
        })"));
        store.eventsConnected();
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral(R"({
            "success": true,
            "data": {
                "sessions": [{
                    "sessionId": "session_helper_1",
                    "title": "巡检助手",
                    "state": "busy",
                    "plan": null
                }]
            }
        })"));
        QCOMPARE(store.sessions().first().toMap().value(QStringLiteral("title")).toString(),
                 QStringLiteral("整理巡检报告"));
        QCOMPARE(store.sessions().first().toMap().value(QStringLiteral("totalSteps")).toInt(), 1);

        // Malformed HTTP 200 payload preserves state instead of wiping active tasks.
        store.eventsConnected();
        store.snapshotReceived(TaskSessionStore::activePath(), 200, QStringLiteral("{broken"));
        QVERIFY(store.busy());

        // Cancelled goal.state overrides completion and clears the session cleanly.
        store.eventReceived(QStringLiteral("goal.state"),
                            QStringLiteral(R"({"state":"cancelled","last":{"sessionId":"session_helper_1","state":"cancelled"}})"));
        store.eventReceived(QStringLiteral("session.state"),
                            QStringLiteral(R"({"session_id":"session_helper_1","state":"idle"})"));
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[]}})"));
        QVERIFY(!store.busy());
        QVERIFY(store.sessions().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestTaskSessionStore)
#include "test_task_session_store.moc"
