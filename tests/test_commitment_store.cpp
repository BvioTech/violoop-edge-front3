#include <QSignalSpy>
#include <QtTest>

#include "../src/CommitmentStore.h"

class TestCommitmentStore : public QObject
{
    Q_OBJECT

private slots:
    void statusGatePreservesStateOnTransientFailure()
    {
        CommitmentStore store(5000, 5000);
        QSignalSpy getSpy(&store, &CommitmentStore::getRequested);
        QSignalSpy enabledSpy(&store, &CommitmentStore::enabledChanged);

        QVERIFY(!store.enabled());
        store.startStatus();
        QCOMPARE(getSpy.count(), 1);
        QCOMPARE(getSpy.last().at(0).toString(), CommitmentStore::statusPath());

        store.responseReceived(CommitmentStore::statusPath(), 200, QStringLiteral(R"({"enabled":true})"));
        QVERIFY(store.enabled());
        QCOMPARE(enabledSpy.count(), 1);

        // Transient transport or 503 failure must keep enabled=true.
        store.requestFailed(CommitmentStore::statusPath(), QStringLiteral("connection refused"));
        QVERIFY(store.enabled());
        QCOMPARE(enabledSpy.count(), 1);
    }

    void listSortingSerializationAndStopDiscard()
    {
        CommitmentStore store(5000, 5000);
        QSignalSpy getSpy(&store, &CommitmentStore::getRequested);

        QVERIFY(!store.loaded());
        store.startList();
        QCOMPARE(getSpy.count(), 1);
        QCOMPARE(getSpy.last().at(0).toString(), CommitmentStore::listPath());

        // Second refresh while first is in flight queues rather than overlapping.
        store.refreshList();
        QCOMPARE(getSpy.count(), 1);

        store.responseReceived(CommitmentStore::listPath(), 200, QStringLiteral(R"({
            "enabled": true,
            "data": [
                {
                    "commitmentId": "c1",
                    "fromWho": "张三",
                    "ask": "发我合同",
                    "kind": "file",
                    "status": "open",
                    "sourceApp": "WeChat",
                    "keywords": ["合同", "Q4"],
                    "askedAt": 1700000001000
                },
                {
                    "commitmentId": "c2",
                    "sessionId": "session_proactive_1",
                    "fromWho": "Alice",
                    "ask": "Confirm schedule",
                    "kind": "reply",
                    "status": "drafted",
                    "sourceApp": "Feishu",
                    "draftRef": "Tomorrow 3pm works",
                    "askedAt": 1700000009000
                }
            ]
        })"));

        QVERIFY(store.loaded());
        // `/todo/status` is the sole authority for `enabled`, so a list reply
        // carrying `"enabled": true` cannot re-enable a disabled gate.
        QVERIFY(!store.enabled());
        QVERIFY(store.errorText().isEmpty());
        QCOMPARE(store.items().size(), 2);
        // Sorted newest-first by askedAtMs.
        QCOMPARE(store.items().at(0).toMap().value(QStringLiteral("id")).toString(), QStringLiteral("c2"));
        QCOMPARE(store.items().at(0).toMap().value(QStringLiteral("sessionId")).toString(), QStringLiteral("session_proactive_1"));
        QCOMPARE(store.items().at(0).toMap().value(QStringLiteral("draftRef")).toString(), QStringLiteral("Tomorrow 3pm works"));
        QCOMPARE(store.items().at(1).toMap().value(QStringLiteral("id")).toString(), QStringLiteral("c1"));
        QCOMPARE(store.items().at(1).toMap().value(QStringLiteral("keywords")).toString(), QStringLiteral("合同 · Q4"));

        // Queued follow-up GET was emitted right after first reply completed.
        QCOMPARE(getSpy.count(), 2);

        // Closing page while that GET is in flight discards its reply.
        store.stopList();
        store.responseReceived(CommitmentStore::listPath(), 200, QStringLiteral(R"({"enabled":true,"data":[]})"));
        QCOMPARE(store.items().size(), 2);

        // Account change immediately clears stale items, discards any in-flight reply,
        // and queues a fresh fetch under the new account.
        store.startList();
        QCOMPARE(getSpy.count(), 3);
        store.resetForAccountChange();
        QCOMPARE(store.items().size(), 0);
        QVERIFY(!store.loaded());
        store.responseReceived(CommitmentStore::listPath(), 200, QStringLiteral(R"({
            "enabled": true,
            "data": [{"commitmentId":"stale-acc-A","ask":"secret","status":"fulfilled","askedAt":1700000010000}]
        })"));
        QCOMPARE(store.items().size(), 0);
        QCOMPARE(getSpy.count(), 4);
    }
};

QTEST_GUILESS_MAIN(TestCommitmentStore)
#include "test_commitment_store.moc"
