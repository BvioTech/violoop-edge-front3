#include <QSignalSpy>
#include <QtTest>

#include "../src/VoiceCallStore.h"

class TestVoiceCallStore : public QObject
{
    Q_OBJECT

private slots:
    void startAndStopLifecycle()
    {
        VoiceCallStore store(60000, 120);
        QSignalSpy startSpy(&store, &VoiceCallStore::startRequested);
        QSignalSpy stopSpy(&store, &VoiceCallStore::stopRequested);

        QVERIFY(!store.active());
        store.toggleCall();
        QCOMPARE(startSpy.count(), 1);
        QVERIFY(store.active());
        QCOMPARE(store.phase(), QStringLiteral("connecting"));

        // Duplicate start while already starting/active is ignored.
        store.startCall();
        QCOMPARE(startSpy.count(), 1);

        // Backend returns runId; subsequent SSE transitions update phase & link.
        store.responseReceived(VoiceCallStore::startPath(), 200,
                               QStringLiteral(R"({"ok":true,"runId":"r1","mode":"connecting","state":"connecting"})"));
        QCOMPARE(store.runId(), QStringLiteral("r1"));

        store.eventReceived(QStringLiteral("realtime:state"),
                            QStringLiteral(R"({"state":"listening","runId":"r1"})"));
        QCOMPARE(store.phase(), QStringLiteral("listening"));

        // Live microphone level updates while listening, ignores stale runIds,
        // and clears when stalled or leaving listening.
        store.eventReceived(QStringLiteral("realtime:level"),
                            QStringLiteral(R"({"runId":"r1","rms01":0.64})"));
        QVERIFY(qAbs(store.inputLevel() - 0.64) < 0.01);
        store.eventReceived(QStringLiteral("realtime:level"),
                            QStringLiteral(R"({"runId":"stale-run","rms01":0.95})"));
        QVERIFY(qAbs(store.inputLevel() - 0.64) < 0.01);

        store.eventReceived(QStringLiteral("realtime:link"),
                            QStringLiteral(R"({"state":"stalled","runId":"r1"})"));
        QVERIFY(store.stalled());
        QCOMPARE(store.inputLevel(), 0.0);

        // After an SSE reconnect gap, a live status snapshot clears a stale
        // stall whose recovery event may have been missed.
        store.eventsConnected();
        store.responseReceived(VoiceCallStore::statusPath(), 200,
                               QStringLiteral(R"({"mode":"live","state":"speaking","runId":"r1"})"));
        QVERIFY(!store.stalled());
        store.eventReceived(QStringLiteral("realtime:level"),
                            QStringLiteral(R"({"runId":"r1","rms01":0.10,"playbackRms01":0.52})"));
        QCOMPARE(store.inputLevel(), 0.0);
        QVERIFY(qAbs(store.playbackLevel() - 0.52) < 0.01);

        // Hang up stops the active runId; redial is gated while stop is in
        // flight, and late SSE for the stopped run is ignored.
        store.toggleCall();
        QVERIFY(!store.active());
        QCOMPARE(stopSpy.count(), 1);
        QCOMPARE(stopSpy.at(0).at(0).toString(), QStringLiteral("r1"));

        store.startCall();
        QCOMPARE(startSpy.count(), 1);
        QVERIFY(!store.active());

        store.responseReceived(VoiceCallStore::stopPath() + QStringLiteral("?runId=r1"), 200,
                               QStringLiteral(R"({"ok":true,"mode":"idle"})"));

        store.eventReceived(QStringLiteral("realtime:state"),
                            QStringLiteral(R"({"state":"speaking","runId":"r1"})"));
        QVERIFY(!store.active());
    }

    void failedHangupReconcilesLiveSession()
    {
        VoiceCallStore store(30, 120);
        QSignalSpy statusSpy(&store, &VoiceCallStore::statusRequested);

        store.startCall();
        store.responseReceived(VoiceCallStore::startPath(), 200,
                               QStringLiteral(R"({"ok":true,"runId":"r-live","mode":"live","state":"listening"})"));
        QVERIFY(store.active());

        store.stopCall();
        QVERIFY(!store.active());

        // If /stop fails and the immediate status probe also fails, the guard
        // timer keeps retrying status until the backend confirms live/idle.
        store.requestFailed(VoiceCallStore::stopPathFor(QStringLiteral("r-live")),
                            QStringLiteral("Connection reset"));
        QVERIFY(!store.errorText().isEmpty());
        QCOMPARE(statusSpy.count(), 1);
        store.requestFailed(VoiceCallStore::statusPath(), QStringLiteral("Timeout"));
        QTRY_VERIFY(statusSpy.count() >= 2);

        store.responseReceived(VoiceCallStore::statusPath(), 200,
                               QStringLiteral(R"({"mode":"live","state":"listening","runId":"r-live"})"));
        QVERIFY(store.active());
        QCOMPARE(store.runId(), QStringLiteral("r-live"));
    }

    void hangupWhileStartInFlightCleansUpOrphanRun()
    {
        VoiceCallStore store(60000, 120);
        QSignalSpy stopSpy(&store, &VoiceCallStore::stopRequested);
        QSignalSpy statusSpy(&store, &VoiceCallStore::statusRequested);

        store.startCall();
        QVERIFY(store.active());

        // User hangs up before POST /audio/realtime/start responds: no unscoped
        // /stop is sent before a runId is known.
        store.stopCall();
        QVERIFY(!store.active());
        QCOMPARE(stopSpy.count(), 0);

        // Early SSE arriving before /start confirms ownership must neither
        // revive the call nor stop an unverified run that another client may own.
        store.eventReceived(QStringLiteral("realtime:state"),
                            QStringLiteral(R"({"state":"connecting","runId":"r-abort"})"));
        QVERIFY(!store.active());
        QCOMPARE(stopSpy.count(), 0);

        // Once HTTP 200 confirms this cancelled /start created r-abort, issue
        // a single targeted cleanup stop for its runId.
        store.responseReceived(VoiceCallStore::startPath(), 200,
                               QStringLiteral(R"({"ok":true,"runId":"r-abort","mode":"connecting","state":"connecting"})"));
        QVERIFY(!store.active());
        QCOMPARE(stopSpy.count(), 1);
        QCOMPARE(stopSpy.at(0).at(0).toString(), QStringLiteral("r-abort"));

        // A failure of the targeted cleanup stop triggers status reconciliation.
        store.requestFailed(VoiceCallStore::stopPathFor(QStringLiteral("r-abort")), QStringLiteral("Timeout"));
        QCOMPARE(statusSpy.count(), 1);
    }

    void startupErrors_data()
    {
        QTest::addColumn<int>("status");
        QTest::addColumn<QString>("expected");
        QTest::newRow("credits") << 402 << QStringLiteral("额度不足");
        QTest::newRow("network") << 502 << QStringLiteral("检查网络");
        QTest::newRow("service") << 503 << QStringLiteral("暂不可用");
        QTest::newRow("timeout") << 504 << QStringLiteral("超时");
    }

    void startupErrors()
    {
        QFETCH(int, status);
        QFETCH(QString, expected);
        VoiceCallStore store;
        store.startCall();
        store.responseReceived(VoiceCallStore::startPath(), status, QStringLiteral(R"({"ok":false})"));
        QVERIFY(store.errorText().contains(expected));
        QVERIFY(!store.active());
    }

    void startFailureAndTransportErrorResetCall()
    {
        VoiceCallStore store(60000, 60);
        QSignalSpy statusSpy(&store, &VoiceCallStore::statusRequested);

        store.startCall();
        store.responseReceived(VoiceCallStore::startPath(), 503,
                               QStringLiteral(R"({"ok":false,"reason":"no-gateway-grant"})"));
        QVERIFY(!store.active());
        QVERIFY(!store.errorText().isEmpty());
        QTRY_VERIFY(store.errorText().isEmpty());

        // Transport failure before runId reconciles via /status rather than
        // sending an unscoped /stop.
        store.startCall();
        store.requestFailed(VoiceCallStore::startPath(), QStringLiteral("Connection refused"));
        QVERIFY(!store.active());
        QCOMPARE(statusSpy.count(), 1);
        QVERIFY(!store.errorText().isEmpty());

        // Clear the pending snapshot, then verify an early matching `ended` SSE
        // arriving before /start replies keeps the call ended.
        store.responseReceived(VoiceCallStore::statusPath(), 200, QStringLiteral(R"({"mode":"idle"})"));
        store.startCall();
        store.eventReceived(QStringLiteral("realtime:state"),
                            QStringLiteral(R"({"state":"ended","runId":"r-fast-end","reason":"ws closed"})"));
        store.responseReceived(VoiceCallStore::startPath(), 200,
                               QStringLiteral(R"({"ok":true,"runId":"r-fast-end","mode":"connecting","state":"connecting"})"));
        QVERIFY(!store.active());
        QVERIFY(store.errorText().contains(QStringLiteral("ws closed")));
    }

    void remoteEndIgnoresStaleRunId()
    {
        VoiceCallStore store(60000, 120);

        store.startCall();
        store.responseReceived(VoiceCallStore::startPath(), 200,
                               QStringLiteral(R"({"ok":true,"runId":"r2","mode":"live","state":"listening"})"));
        QVERIFY(store.active());

        // Delayed ended event for an older run does not drop the live call.
        store.eventReceived(QStringLiteral("realtime:state"),
                            QStringLiteral(R"({"state":"ended","runId":"r1","reason":"stopped"})"));
        QVERIFY(store.active());
        QCOMPARE(store.runId(), QStringLiteral("r2"));

        // Matching remote drop ends the call and surfaces the reason.
        store.eventReceived(QStringLiteral("realtime:state"),
                            QStringLiteral(R"({"state":"ended","runId":"r2","reason":"ws closed"})"));
        QVERIFY(!store.active());
        QVERIFY(store.errorText().contains(QStringLiteral("ws closed")));
    }

    void sseReconnectSnapshotAndEndedRace()
    {
        VoiceCallStore store(60000, 120);
        QSignalSpy statusSpy(&store, &VoiceCallStore::statusRequested);

        // Adopt an already-running external voice session on SSE connect.
        store.eventsConnected();
        QCOMPARE(statusSpy.count(), 1);
        store.responseReceived(VoiceCallStore::statusPath(), 200,
                               QStringLiteral(R"({"mode":"live","state":"speaking","runId":"ext-1"})"));
        QVERIFY(store.active());
        QCOMPARE(store.phase(), QStringLiteral("speaking"));
        QCOMPARE(store.runId(), QStringLiteral("ext-1"));

        // Backend idle snapshot clears a missed remote end.
        store.eventsConnected();
        store.responseReceived(VoiceCallStore::statusPath(), 200,
                               QStringLiteral(R"({"mode":"idle"})"));
        QVERIFY(!store.active());

        // If ended arrives for ext-2 while a snapshot is in flight, a stale
        // snapshot claiming ext-2 is still live must be ignored.
        store.eventsConnected();
        store.eventReceived(QStringLiteral("realtime:state"),
                            QStringLiteral(R"({"state":"ended","runId":"ext-2","reason":"stopped"})"));
        store.responseReceived(VoiceCallStore::statusPath(), 200,
                               QStringLiteral(R"({"mode":"live","state":"listening","runId":"ext-2"})"));
        QVERIFY(!store.active());

        // A pre-start idle snapshot arriving after a new call starts must not
        // clear the newly started call.
        store.eventsConnected();
        store.startCall();
        store.responseReceived(VoiceCallStore::startPath(), 200,
                               QStringLiteral(R"({"ok":true,"runId":"r-new","mode":"connecting","state":"connecting"})"));
        store.responseReceived(VoiceCallStore::statusPath(), 200,
                               QStringLiteral(R"({"mode":"idle"})"));
        QVERIFY(store.active());
        QCOMPARE(store.runId(), QStringLiteral("r-new"));
    }
};

QTEST_MAIN(TestVoiceCallStore)
#include "test_voice_call_store.moc"
