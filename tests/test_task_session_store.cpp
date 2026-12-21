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

    void projectsPlanStepsFailureStatusAndSelectedSession()
    {
        TaskSessionStore store(5000);
        store.setSelectedSessionId(QStringLiteral("s-plan"));
        QCOMPARE(store.selectedSessionId(), QStringLiteral("s-plan"));

        store.eventReceived(QStringLiteral("task_sessions.updated"), QStringLiteral(R"({
            "sessions": [{
                "sessionId": "s-plan",
                "state": "busy",
                "plan": {
                    "planId": "p2",
                    "title": "巡检报告",
                    "steps": [
                        {"number": 1, "title": "采集日志", "status": "failed", "result_summary": "首次超时"},
                        {"number": 2, "title": "分析异常", "status": "in_progress", "description": "重试定位"}
                    ]
                }
            }],
            "recentlyCompleted": [{
                "sessionId": "s-err",
                "title": "导出表格",
                "state": "failed",
                "plan": {
                    "planId": "p3",
                    "steps": [{"number": 1, "title": "写入磁盘", "status": "failed", "result_summary": "ENOSPC"}]
                }
            }]
        })"));

        QCOMPARE(store.sessions().size(), 2);
        const QVariantMap running = store.sessions().at(0).toMap();
        // Recoverable failed step inside an active session keeps task status running.
        QCOMPARE(running.value(QStringLiteral("status")).toString(), QStringLiteral("running"));
        QCOMPARE(running.value(QStringLiteral("hasPlan")).toBool(), true);
        const QVariantList steps = running.value(QStringLiteral("steps")).toList();
        QCOMPARE(steps.size(), 2);
        QCOMPARE(steps.at(0).toMap().value(QStringLiteral("isFailed")).toBool(), true);
        QCOMPARE(steps.at(0).toMap().value(QStringLiteral("detail")).toString(), QStringLiteral("首次超时"));
        QCOMPARE(steps.at(1).toMap().value(QStringLiteral("isCurrent")).toBool(), true);

        const QVariantMap failed = store.sessions().at(1).toMap();
        QCOMPARE(failed.value(QStringLiteral("status")).toString(), QStringLiteral("error"));
        QCOMPARE(failed.value(QStringLiteral("completedSteps")).toInt(), 0);
        QCOMPARE(failed.value(QStringLiteral("progress")).toDouble(), 0.0);
        QCOMPARE(failed.value(QStringLiteral("steps")).toList().first().toMap().value(QStringLiteral("isFailed")).toBool(), true);
    }

    void waitingReplyAndApprovalStatesProjectCleanly()
    {
        TaskSessionStore store(10000);
        store.eventReceived(QStringLiteral("task_sessions.updated"), QStringLiteral(R"({
            "sessions": [
                {
                    "sessionId": "s-reply",
                    "title": "发送测试邮件",
                    "state": "waiting_reply",
                    "pendingConfirmation": {
                        "id": "conf_1",
                        "kind": "reply",
                        "message": "你希望怎么登录邮箱？"
                    }
                },
                {
                    "sessionId": "s-approve",
                    "title": "清理缓存",
                    "state": "waiting_approval",
                    "pendingConfirmation": {
                        "id": "conf_2",
                        "kind": "approval",
                        "message": "确认删除临时目录？"
                    }
                }
            ],
            "recentlyCompleted": []
        })"));

        QCOMPARE(store.sessions().size(), 2);
        const QVariantMap reply = store.sessions().at(0).toMap();
        QCOMPARE(reply.value(QStringLiteral("status")).toString(), QStringLiteral("waiting_reply"));
        QCOMPARE(reply.value(QStringLiteral("isWaiting")).toBool(), true);
        QCOMPARE(reply.value(QStringLiteral("isBusy")).toBool(), false);
        QCOMPARE(reply.value(QStringLiteral("pendingPrompt")).toString(), QStringLiteral("你希望怎么登录邮箱？"));

        const QVariantMap approval = store.sessions().at(1).toMap();
        QCOMPARE(approval.value(QStringLiteral("status")).toString(), QStringLiteral("approval"));
        QCOMPARE(approval.value(QStringLiteral("isWaiting")).toBool(), true);
        QCOMPARE(approval.value(QStringLiteral("pendingConfirmationId")).toString(), QStringLiteral("conf_2"));
        QCOMPARE(approval.value(QStringLiteral("pendingPrompt")).toString(), QStringLiteral("确认删除临时目录？"));

        // Account switch clears cached tasks, discards stale in-flight reply,
        // and triggers a fresh snapshot for the new account.
        QStringList requested;
        QObject::connect(&store, &TaskSessionStore::snapshotWanted, &store,
                         [&requested](const QString &p) { requested.append(p); });
        store.setAccountId(QStringLiteral("acc-A"));
        QCOMPARE(store.sessions().size(), 0);
        QCOMPARE(requested.size(), 1);
        store.setAccountId(QStringLiteral("acc-B"));
        // Stale response for acc-A arrives after switching to acc-B: must be
        // ignored and immediately trigger the replacement fetch for acc-B.
        store.snapshotReceived(TaskSessionStore::activePath(), 200,
                               QStringLiteral(R"({"success":true,"data":{"sessions":[{"sessionId":"s-old","title":"Old","state":"busy"}],"recentlyCompleted":[]}})"));
        QCOMPARE(store.sessions().size(), 0);
        QCOMPARE(requested.size(), 2);
    }
};

QTEST_GUILESS_MAIN(TestTaskSessionStore)
#include "test_task_session_store.moc"
