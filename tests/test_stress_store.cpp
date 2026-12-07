#include <QSignalSpy>
#include <QtTest>

#include "../src/StressStore.h"

class TestStressStore : public QObject
{
    Q_OBJECT

private slots:
    void initialProbePicksRunningOrLatestRecord()
    {
        StressStore store(500);
        QSignalSpy getSpy(&store, &StressStore::getRequested);

        // Checks aging first; when idle, checks stress and selects newer lastRun.
        store.loadInitial();
        QCOMPARE(getSpy.count(), 1);
        QCOMPARE(getSpy.last().at(0).toString(), StressStore::agingStatusPath());

        store.responseReceived(StressStore::agingStatusPath(), 200, QStringLiteral(R"({
            "running": false,
            "lastRun": {
                "endReason": "stopped",
                "endedAt": 1000,
                "elapsedMs": 60000,
                "cpu": {"alive": false, "restarts": 0, "missing": false}
            }
        })"));
        QCOMPARE(getSpy.count(), 2);
        QCOMPARE(getSpy.last().at(0).toString(), StressStore::stressStatusPath());

        // Newer interrupted stress record wins and must be judged as NOT ok.
        store.responseReceived(StressStore::stressStatusPath(), 200, QStringLiteral(R"({
            "running": false,
            "lastRun": {
                "endReason": "interrupted",
                "endedAt": 2000,
                "endedAtApprox": true,
                "elapsedMs": 95000,
                "cpu": {"alive": false, "restarts": 0, "missing": false}
            }
        })"));
        QVERIFY(!store.running());
        QVERIFY(store.hasRecord());
        QCOMPARE(store.endReason(), QStringLiteral("interrupted"));
        QVERIFY(store.endedAtApprox());
        QCOMPARE(store.elapsedText(), QStringLiteral("1:35"));
        QVERIFY(!store.statusOk());
    }

    void startPollAndTerminalVerdict()
    {
        StressStore store(500);
        QSignalSpy postSpy(&store, &StressStore::postRequested);
        QSignalSpy getSpy(&store, &StressStore::getRequested);

        store.startAging();
        QVERIFY(store.starting());
        QCOMPARE(postSpy.count(), 1);
        QCOMPARE(postSpy.last().at(0).toString(), StressStore::agingStartPath());

        store.responseReceived(StressStore::agingStartPath(), 200, QStringLiteral(R"({"ok":true})"));
        QVERIFY(store.running());
        QVERIFY(store.runningAging());
        QCOMPARE(store.runningKey(), QStringLiteral("aging"));
        QCOMPARE(getSpy.count(), 1);

        // Live snapshot: alive + 0 restarts -> ok.
        store.responseReceived(StressStore::agingStatusPath(), 200, QStringLiteral(R"({
            "running": true,
            "elapsedMs": 3665000,
            "socTempC": 58.2,
            "socTempCMax": 61.5,
            "cpu": {"alive": true, "restarts": 0, "missing": false},
            "audio": {"alive": true, "restarts": 0, "missing": false}
        })"));
        QVERIFY(store.statusOk());
        QCOMPARE(store.elapsedText(), QStringLiteral("1:01:05"));
        QCOMPARE(store.socTempText(), QStringLiteral("58.2 °C"));

        // Stop returns inlined terminal record where alive=false is normal and clean -> ok.
        store.stop();
        QVERIFY(store.stopping());
        QCOMPARE(postSpy.last().at(0).toString(), StressStore::agingStopPath());
        store.responseReceived(StressStore::agingStopPath(), 200, QStringLiteral(R"({
            "ok": true,
            "running": false,
            "endReason": "stopped",
            "endedAt": 5000,
            "elapsedMs": 3670000,
            "cpu": {"alive": false, "restarts": 0, "missing": false},
            "audio": {"alive": false, "restarts": 0, "missing": false}
        })"));
        QVERIFY(!store.running());
        QVERIFY(!store.stopping());
        QVERIFY(store.hasRecord());
        QVERIFY(store.statusOk());
        QCOMPARE(store.cardVerdicts().value(QStringLiteral("aging")).toString(), QStringLiteral("ok"));
    }

    void discardsInFlightStatusAfterStop()
    {
        StressStore store(20);
        QSignalSpy getSpy(&store, &StressStore::getRequested);

        store.startAging();
        store.responseReceived(StressStore::agingStartPath(), 200, QStringLiteral(R"({"ok":true})"));
        QVERIFY(store.running());
        // Initial poll immediately after start leaves one aging/status GET in flight.
        QCOMPARE(getSpy.count(), 1);
        QCOMPARE(getSpy.last().at(0).toString(), StressStore::agingStatusPath());

        // User stops before that GET returns; stop finishes cleanly.
        store.stop();
        store.responseReceived(StressStore::agingStopPath(), 200, QStringLiteral(R"({
            "running": false,
            "endReason": "stopped",
            "endedAt": 6000,
            "elapsedMs": 12000,
            "cpu": {"alive": false, "restarts": 0, "missing": false}
        })"));
        QVERIFY(!store.running());
        QVERIFY(store.statusOk());

        // Delayed pre-stop status GET arrives with running=true -> must be discarded.
        store.responseReceived(StressStore::agingStatusPath(), 200, QStringLiteral(R"({
            "running": true,
            "elapsedMs": 11000,
            "cpu": {"alive": true, "restarts": 0, "missing": false}
        })"));
        QVERIFY(!store.running());
        QCOMPARE(store.endReason(), QStringLiteral("stopped"));
    }

    void serializesStatusGetsAndIsolatesHistoryVerdicts()
    {
        StressStore store(5000);
        QSignalSpy getSpy(&store, &StressStore::getRequested);

        // Start aging, then leave page while initial status GET is still in flight.
        store.startAging();
        store.responseReceived(StressStore::agingStartPath(), 200, QStringLiteral(R"({"ok":true})"));
        QCOMPARE(getSpy.count(), 1);
        store.deactivate();

        // Reopen while old aging GET is still in flight: must queue instead of
        // issuing a second overlapping GET for the same path.
        store.loadInitial();
        QCOMPARE(getSpy.count(), 1);
        QVERIFY(store.probing());

        // Old reply arrives -> discarded, queued fresh probe GET is now emitted.
        store.responseReceived(StressStore::agingStatusPath(), 200, QStringLiteral(R"({"running":true})"));
        QCOMPARE(getSpy.count(), 2);

        // Fresh aging probe says interrupted; stress probe says a newer clean run.
        store.responseReceived(StressStore::agingStatusPath(), 200, QStringLiteral(R"({
            "running": false,
            "lastRun": {
                "endReason": "interrupted",
                "endedAt": 1000,
                "elapsedMs": 5000,
                "cpu": {"alive": false, "restarts": 0, "missing": false}
            }
        })"));
        QCOMPARE(getSpy.count(), 3);
        QCOMPARE(getSpy.last().at(0).toString(), StressStore::stressStatusPath());
        store.responseReceived(StressStore::stressStatusPath(), 200, QStringLiteral(R"({
            "running": false,
            "lastRun": {
                "endReason": "stopped",
                "endedAt": 2000,
                "elapsedMs": 5000,
                "cpu": {"alive": false, "restarts": 0, "missing": false}
            }
        })"));

        // History panel shows the newer clean stress run, but aging card must NOT
        // inherit its PASS verdict.
        QVERIFY(!store.probing());
        QVERIFY(!store.running());
        QVERIFY(store.statusOk());
        QVERIFY(!store.cardVerdicts().contains(QStringLiteral("aging")));
    }

    void failsOnNpuErrorsAndRequiresMatchingRunIdForVerdict()
    {
        StressStore store(5000);
        store.startStress(QStringLiteral("stress-npu"), QStringLiteral(R"({"subsystems":["npu"]})"));
        store.responseReceived(StressStore::stressStartPath(), 200,
                               QStringLiteral(R"({"ok":true,"runId":"run-A"})"));
        QVERIFY(store.running());

        // Live NPU reports alive=true, restarts=0, but errors=3 -> must fail live verdict.
        store.responseReceived(StressStore::stressStatusPath(), 200, QStringLiteral(R"({
            "running": true,
            "runId": "run-A",
            "elapsedMs": 3000,
            "npu": {"alive": true, "restarts": 0, "errors": 3, "firstError": "rknn_run failed", "missing": false}
        })"));
        QVERIFY(store.running());
        QVERIFY(!store.statusOk());

        // Another client stopped run-A and completed a clean run-B before our next poll:
        // status shows run-B clean, but stress-npu card must NOT inherit run-B's verdict.
        store.responseReceived(StressStore::stressStatusPath(), 200, QStringLiteral(R"({
            "running": false,
            "lastRun": {
                "runId": "run-B",
                "endReason": "stopped",
                "endedAt": 9000,
                "elapsedMs": 1000,
                "npu": {"alive": false, "restarts": 0, "errors": 0, "missing": false}
            }
        })"));
        QVERIFY(!store.running());
        QVERIFY(store.statusOk());
        QVERIFY(!store.cardVerdicts().contains(QStringLiteral("stress-npu")));
    }

    void stopBlockedDuringProbeAndAgingFailureDoesNotMislabelStandalone()
    {
        // 1. Stop is ignored while reopen ownership probe is pending; once probe
        // finishes with a matching runId terminal record, card verdict is updated.
        StressStore s1(5000);
        s1.startAging();
        s1.responseReceived(StressStore::agingStartPath(), 200, QStringLiteral(R"({"ok":true,"runId":"ag-1"})"));
        s1.deactivate();
        s1.loadInitial();
        QVERIFY(s1.probing());
        s1.stop();
        QVERIFY(!s1.stopping());
        QVERIFY(s1.probing());

        // Flush old in-flight GET from startAging, then finish probe with matching runId.
        s1.responseReceived(StressStore::agingStatusPath(), 200, QStringLiteral(R"({"running":true})"));
        s1.responseReceived(StressStore::agingStatusPath(), 200, QStringLiteral(R"({
            "running": false,
            "lastRun": {
                "runId": "ag-1",
                "endReason": "stopped",
                "endedAt": 9500,
                "elapsedMs": 2000,
                "cpu": {"alive": false, "restarts": 0, "missing": false}
            }
        })"));
        s1.responseReceived(StressStore::stressStatusPath(), 200, QStringLiteral(R"({"running": false})"));
        QVERIFY(!s1.running());
        QVERIFY(!s1.probing());
        QCOMPARE(s1.cardVerdicts().value(QStringLiteral("aging")).toString(), QStringLiteral("ok"));

        // 2. If /aging/status fails (500) on fresh probe, /stress/status running=true
        // must NOT be adopted as standalone (sending /stress/stop would leak aging).
        StressStore s2(5000);
        s2.loadInitial();
        s2.responseReceived(StressStore::agingStatusPath(), 500, QStringLiteral(R"({"error":"busy"})"));
        s2.responseReceived(StressStore::stressStatusPath(), 200, QStringLiteral(R"({
            "running": true,
            "elapsedMs": 1000,
            "cpu": {"alive": true, "restarts": 0, "missing": false}
        })"));
        QVERIFY(!s2.running());
        QVERIFY(!s2.errorText().isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestStressStore)
#include "test_stress_store.moc"
