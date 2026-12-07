#include <QSignalSpy>
#include <QtTest>

#include "../src/LocaleStore.h"

class TestLocaleStore : public QObject
{
    Q_OBJECT

private slots:
    void resolvesUiThenResolvedThenEnglish()
    {
        QCOMPARE(LocaleStore::resolveUiLanguage(QJsonObject{{QStringLiteral("ui"), QStringLiteral("zh-CN")}}),
                 QStringLiteral("zh"));
        QCOMPARE(LocaleStore::resolveUiLanguage(QJsonObject{{QStringLiteral("ui"), QStringLiteral("en-US")}}),
                 QStringLiteral("en"));
        // System defers to device-resolved language; never falls back to OS LANG.
        QCOMPARE(LocaleStore::resolveUiLanguage(QJsonObject{
                     {QStringLiteral("ui"), QStringLiteral("system")},
                     {QStringLiteral("resolved"), QStringLiteral("zh_Hans")},
                 }),
                 QStringLiteral("zh"));
        // Unsupported language or empty resolved falls back to English.
        QCOMPARE(LocaleStore::resolveUiLanguage(QJsonObject{
                     {QStringLiteral("ui"), QStringLiteral("ja-JP")},
                     {QStringLiteral("resolved"), QStringLiteral("zh-CN")},
                 }),
                 QStringLiteral("en"));
        QCOMPARE(LocaleStore::resolveUiLanguage(QJsonObject{
                     {QStringLiteral("ui"), QStringLiteral("system")},
                     {QStringLiteral("resolved"), QString()},
                 }),
                 QStringLiteral("en"));
    }

    void seedTimeoutAndSsePrecedence()
    {
        LocaleStore store(30);
        QSignalSpy snapSpy(&store, &LocaleStore::snapshotWanted);
        QSignalSpy seededSpy(&store, &LocaleStore::seededChanged);

        QVERIFY(!store.seeded());
        QCOMPARE(store.language(), QStringLiteral("en"));

        // Seed is idempotent and times out gracefully if backend is unreachable.
        store.seed();
        store.seed();
        QCOMPARE(snapSpy.count(), 1);
        QTRY_VERIFY(store.seeded());
        QCOMPARE(seededSpy.count(), 1);
        QCOMPARE(store.language(), QStringLiteral("en"));

        // Live SSE hot-updates language and wins over a stale startup GET reply.
        LocaleStore liveStore(5000);
        liveStore.seed();
        liveStore.eventReceived(QStringLiteral("settings:language"),
                                QStringLiteral(R"({"ui":"zh-CN","resolved":"zh-CN"})"));
        QVERIFY(liveStore.seeded());
        QVERIFY(liveStore.isZh());

        // Stale GET reply carrying "en" must not overwrite the newer SSE update.
        liveStore.snapshotReceived(LocaleStore::languagePath(), 200,
                                   QStringLiteral(R"({"ui":"en","resolved":"en"})"));
        QVERIFY(liveStore.isZh());

        // On a subsequent SSE reconnect, a fresh snapshot resyncs language changes
        // that occurred while disconnected — including queueing a follow-up GET if
        // an older GET was already in flight when SSE reconnected.
        QSignalSpy reconnectSpy(&liveStore, &LocaleStore::snapshotWanted);
        liveStore.eventsConnected();
        QCOMPARE(reconnectSpy.count(), 1);
        liveStore.eventsConnected();
        QCOMPARE(reconnectSpy.count(), 1);
        liveStore.snapshotReceived(LocaleStore::languagePath(), 200,
                                   QStringLiteral(R"({"ui":"zh-CN","resolved":"zh-CN"})"));
        QCOMPARE(reconnectSpy.count(), 2);
        liveStore.snapshotReceived(LocaleStore::languagePath(), 200,
                                   QStringLiteral(R"({"ui":"en","resolved":"en"})"));
        QVERIFY(!liveStore.isZh());
    }
};

QTEST_GUILESS_MAIN(TestLocaleStore)
#include "test_locale_store.moc"
