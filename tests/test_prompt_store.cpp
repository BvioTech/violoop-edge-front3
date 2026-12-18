#include "../src/PromptStore.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTest>

// Feeds PromptStore the frames main.cpp would hand it, and checks the maps QML
// binds. No network, no screen - the drawer itself is covered by the offscreen
// smoke run.
class TestPromptStore : public QObject
{
    Q_OBJECT

private:
    static QString frame(const QJsonObject &event)
    {
        return QString::fromUtf8(QJsonDocument(event).toJson(QJsonDocument::Compact));
    }

    static QJsonObject notification(const QString &kind, const QString &state,
                                    const QString &notifId, const QJsonObject &data = {},
                                    const QJsonValue &durationSec = QJsonValue::Undefined)
    {
        QJsonObject event{{QStringLiteral("kind"), kind},
                          {QStringLiteral("state"), state},
                          {QStringLiteral("notifId"), notifId},
                          {QStringLiteral("data"), data}};
        if (!durationSec.isUndefined())
            event.insert(QStringLiteral("durationSec"), durationSec);
        return event;
    }

private slots:
    void genericToastOpensAndRetracts()
    {
        PromptStore store;
        const QJsonObject event = notification(
            QStringLiteral("generic"), QStringLiteral("open"), QStringLiteral("hub-1"),
            {{QStringLiteral("title"), QStringLiteral("周报已生成")},
             {QStringLiteral("content"), QStringLiteral("已发送到 12 位收件人")}},
            6);
        store.eventReceived(QStringLiteral("notification"), frame(event));

        QCOMPARE(store.ambient().value(QStringLiteral("title")).toString(),
                 QStringLiteral("周报已生成"));
        QCOMPARE(store.ambient().value(QStringLiteral("body")).toString(),
                 QStringLiteral("已发送到 12 位收件人"));
        QCOMPARE(store.ambient().value(QStringLiteral("timeoutSec")).toInt(), 6);
        QCOMPARE(store.ambient().value(QStringLiteral("tone")).toString(),
                 QStringLiteral("info"));
        QVERIFY(store.ambient().value(QStringLiteral("mascot")).toBool());
        // The hub's actions are ignored: the kiosk cannot report them back.
        QCOMPARE(store.ambient().value(QStringLiteral("actions")).toList().size(), 0);

        // A different id does not take it down.
        const QJsonObject other = notification(
            QStringLiteral("generic"), QStringLiteral("resolved"), QStringLiteral("hub-2"));
        store.eventReceived(QStringLiteral("notification"), frame(other));
        QVERIFY(!store.ambient().isEmpty());

        const QJsonObject resolved = notification(
            QStringLiteral("generic"), QStringLiteral("resolved"), QStringLiteral("hub-1"));
        store.eventReceived(QStringLiteral("notification"), frame(resolved));
        QVERIFY(store.ambient().isEmpty());
    }

    void stickyToastHasNoTimeout()
    {
        PromptStore store;
        const QJsonObject event = notification(
            QStringLiteral("generic"), QStringLiteral("open"), QStringLiteral("hub-3"),
            {{QStringLiteral("title"), QStringLiteral("常驻")}}, QJsonValue::Null);
        store.eventReceived(QStringLiteral("notification"), frame(event));
        QCOMPARE(store.ambient().value(QStringLiteral("timeoutSec")).toInt(), -1);
    }

    void toastTimesOut()
    {
        PromptStore store;
        const QJsonObject event = notification(
            QStringLiteral("generic"), QStringLiteral("open"), QStringLiteral("hub-timeout"),
            {{QStringLiteral("title"), QStringLiteral("短通知")}}, 1);
        store.eventReceived(QStringLiteral("notification"), frame(event));
        QVERIFY(!store.ambient().isEmpty());
        QTRY_VERIFY_WITH_TIMEOUT(store.ambient().isEmpty(), 3000);
    }

    void keygenPrompt()
    {
        PromptStore store;
        QJsonObject open = notification(
            QStringLiteral("keygen"), QStringLiteral("open"), QStringLiteral("sign.keygen"),
            {{QStringLiteral("description"), QStringLiteral("请按设备按钮")}});
        open.insert(QStringLiteral("expiresAt"), 1733400030000.0);
        store.eventReceived(QStringLiteral("notification"), frame(open));

        QCOMPARE(store.keygen().value(QStringLiteral("tone")).toString(),
                 QStringLiteral("alert"));
        QCOMPARE(store.keygen().value(QStringLiteral("summary")).toString(),
                 QStringLiteral("请按设备按钮"));
        QCOMPARE(store.keygen().value(QStringLiteral("summaryIcon")).toString(),
                 QStringLiteral("touch"));
        QCOMPARE(store.keygen().value(QStringLiteral("countdownTo")).toLongLong(),
                 1733400030000LL);
        QCOMPARE(store.keygen().value(QStringLiteral("dismissible")).toBool(), false);

        const QJsonObject ok = notification(
            QStringLiteral("keygen"), QStringLiteral("resolved"), QStringLiteral("sign.keygen"),
            {{QStringLiteral("reason"), QStringLiteral("ok")}});
        store.eventReceived(QStringLiteral("notification"), frame(ok));
        QVERIFY(store.keygen().isEmpty());

        // Timeout lingers with its outcome, then goes.
        QJsonObject timeout = notification(
            QStringLiteral("keygen"), QStringLiteral("resolved"), QStringLiteral("sign.keygen"),
            {{QStringLiteral("reason"), QStringLiteral("timeout")}});
        store.eventReceived(QStringLiteral("notification"), frame(open));
        store.eventReceived(QStringLiteral("notification"), frame(timeout));
        QCOMPARE(store.keygen().value(QStringLiteral("summary")).toString(),
                 QStringLiteral("超时未按，已取消"));
        QTRY_VERIFY_WITH_TIMEOUT(store.keygen().isEmpty(), 4000);
    }

    void authorizationPromptAndReject()
    {
        PromptStore store;
        QSignalSpy wanted(&store, &PromptStore::rejectWanted);
        const QJsonObject open = notification(
            QStringLiteral("authorization"), QStringLiteral("open"),
            QStringLiteral("conf-1"),
            {{QStringLiteral("description"), QStringLiteral("发送周报")},
             {QStringLiteral("context"), QStringLiteral("ctx-1")}});
        store.eventReceived(QStringLiteral("notification"), frame(open));

        QCOMPARE(store.authorization().value(QStringLiteral("title")).toString(),
                 QStringLiteral("需要授权"));
        QCOMPARE(store.authorization().value(QStringLiteral("summary")).toString(),
                 QStringLiteral("发送周报"));
        const QVariantList actions =
            store.authorization().value(QStringLiteral("actions")).toList();
        QCOMPARE(actions.size(), 1);
        QCOMPARE(actions.first().toMap().value(QStringLiteral("id")).toString(),
                 QStringLiteral("decline"));

        store.rejectAuthorization();
        QCOMPARE(wanted.count(), 1);
        QCOMPARE(wanted.first().first().toString(), QStringLiteral("ctx-1"));
        // Still up until the reject is answered.
        QVERIFY(!store.authorization().isEmpty());

        store.snapshotReceived(PromptStore::rejectPath(), 200, QStringLiteral("{\"ok\":true}"));
        QVERIFY(store.authorization().isEmpty());

        // A resolved frame pairs by context even when the notifId differs.
        store.eventReceived(QStringLiteral("notification"), frame(open));
        const QJsonObject resolvedOther = notification(
            QStringLiteral("authorization"), QStringLiteral("resolved"),
            QStringLiteral("conf-2"),
            {{QStringLiteral("context"), QStringLiteral("ctx-1")},
             {QStringLiteral("reason"), QStringLiteral("satisfied")}});
        store.eventReceived(QStringLiteral("notification"), frame(resolvedOther));
        QVERIFY(store.authorization().isEmpty());
    }

    void authorizationKeepsFullDescriptionAndExactIdentity()
    {
        PromptStore store;
        const QString description = QStringLiteral("创建文件\n/demo/cleanup.js\n\n")
            + QString(500, QLatin1Char('x')) + QStringLiteral("\n运行前请核对删除路径。");
        const QJsonObject open = notification(
            QStringLiteral("authorization"), QStringLiteral("open"), QStringLiteral("notice"),
            {{QStringLiteral("description"), description},
             {QStringLiteral("sessionId"), QStringLiteral("session")},
             {QStringLiteral("confirmationId"), QStringLiteral("conf")},
             {QStringLiteral("context"), QStringLiteral("ctx")}});
        store.eventReceived(QStringLiteral("notification"), frame(open));
        store.setChinese(false);
        const auto prompt = store.authorization();
        QCOMPARE(prompt.value(QStringLiteral("summary")).toString(), description);
        QCOMPARE(prompt.value(QStringLiteral("sessionId")).toString(), QStringLiteral("session"));
        QCOMPARE(prompt.value(QStringLiteral("confirmationId")).toString(), QStringLiteral("conf"));
        QCOMPARE(prompt.value(QStringLiteral("id")).toString(), QStringLiteral("notice"));
    }

    void authorizationSnapshotReseedsAfterReconnect()
    {
        PromptStore store;
        QSignalSpy wanted(&store, &PromptStore::snapshotWanted);
        store.eventsConnected();
        QCOMPARE(wanted.count(), 1);
        QCOMPARE(wanted.first().first().toString(), PromptStore::authorizationPath());

        const QString body = QStringLiteral(
            "{\"active\":{\"context\":\"ctx-9\",\"description\":\"读取日历\","
            "\"meta\":{\"sessionId\":\"s-9\",\"confirmationId\":\"conf-9\"}},\"queue_length\":0}");
        store.snapshotReceived(PromptStore::authorizationPath(), 200, body);
        QCOMPARE(store.authorization().value(QStringLiteral("id")).toString(),
                 QStringLiteral("conf-9"));
        QCOMPARE(store.authorization().value(QStringLiteral("summary")).toString(),
                 QStringLiteral("读取日历"));

        QCOMPARE(store.authorization().value(QStringLiteral("sessionId")).toString(), QStringLiteral("s-9"));
        QCOMPARE(store.authorization().value(QStringLiteral("confirmationId")).toString(), QStringLiteral("conf-9"));

        // Reconnect drops the stale slot; an empty snapshot leaves it empty.
        store.eventsConnected();
        QVERIFY(store.authorization().isEmpty());
        store.snapshotReceived(PromptStore::authorizationPath(), 200,
                               QStringLiteral("{\"active\":null,\"queue_length\":0}"));
        QVERIFY(store.authorization().isEmpty());

        // A late answer for an older request must not resurrect a prompt an
        // event has since resolved.
        store.eventsConnected();
        const QJsonObject resolved = notification(
            QStringLiteral("authorization"), QStringLiteral("resolved"),
            QStringLiteral("conf-9"),
            {{QStringLiteral("context"), QStringLiteral("ctx-9")}});
        store.eventReceived(QStringLiteral("notification"), frame(resolved));
        store.snapshotReceived(PromptStore::authorizationPath(), 200, body);
        QVERIFY(store.authorization().isEmpty());
    }

    void factoryResetReceipt()
    {
        PromptStore store;
        store.eventReceived(
            QStringLiteral("factory-reset:result"),
            QStringLiteral("{\"state\":\"armed\",\"powerCycleRequired\":true,"
                           "\"triggeredAt\":\"2026-12-02T05:00:00Z\"}"));
        QCOMPARE(store.ambient().value(QStringLiteral("title")).toString(),
                 QStringLiteral("恢复出厂已就绪"));
        QVERIFY(store.ambient().value(QStringLiteral("body")).toString().contains(
            QStringLiteral("拔掉设备电源")));
        QCOMPARE(store.ambient().value(QStringLiteral("timeoutSec")).toInt(), -1);

        store.eventReceived(
            QStringLiteral("factory-reset:result"),
            QStringLiteral("{\"state\":\"failed\",\"reason\":\"/data 未挂载\"}"));
        QCOMPARE(store.ambient().value(QStringLiteral("title")).toString(),
                 QStringLiteral("恢复出厂失败"));
        QCOMPARE(store.ambient().value(QStringLiteral("body")).toString(),
                 QStringLiteral("/data 未挂载"));

        store.eventReceived(
            QStringLiteral("factory-reset:result"),
            QStringLiteral("{\"state\":\"unconfirmed\"}"));
        QCOMPARE(store.ambient().value(QStringLiteral("title")).toString(),
                 QStringLiteral("恢复出厂未确认"));
    }

    void previewVariants()
    {
        PromptStore store;
        store.showPreview(QStringLiteral("infoMany"));
        QCOMPARE(store.ambient().value(QStringLiteral("attachments")).toStringList().size(), 3);
        QVERIFY(store.ambient().value(QStringLiteral("mascot")).toBool());
        store.dismiss(store.ambient().value(QStringLiteral("id")).toString());
        QVERIFY(store.ambient().isEmpty());

        store.showPreview(QStringLiteral("approvalTwo"));
        QCOMPARE(store.ambient().value(QStringLiteral("tone")).toString(),
                 QStringLiteral("alert"));
        QCOMPARE(store.ambient().value(QStringLiteral("actions")).toList().size(), 2);
        store.activate(QStringLiteral("dismiss"));
        QVERIFY(store.ambient().isEmpty());

        store.showPreview(QStringLiteral("keygen"));
        QVERIFY(store.ambient().value(QStringLiteral("countdownTo")).toLongLong() > 0);
        store.showPreview(QStringLiteral("nonexistent"));
        // An unknown variant leaves the current prompt alone.
        QCOMPARE(store.ambient().value(QStringLiteral("title")).toString(),
                 QStringLiteral("生成设备密钥"));
    }

    void relocalizesVisibleAuthorizationWithoutClobberingCustomDescription()
    {
        PromptStore store;
        store.setChinese(false);
        store.eventsConnected();
        store.snapshotReceived(
            PromptStore::authorizationPath(), 200,
            QStringLiteral(R"({"active":{"context":"ctx-1","description":"Send weekly report","meta":{"confirmationId":"c1"}}})"));
        QCOMPARE(store.authorization().value(QStringLiteral("title")).toString(),
                 QStringLiteral("Authorization required"));
        QCOMPARE(store.authorization().value(QStringLiteral("summary")).toString(),
                 QStringLiteral("Send weekly report"));
        QCOMPARE(store.authorization().value(QStringLiteral("actions")).toList().first().toMap().value(QStringLiteral("label")).toString(),
                 QStringLiteral("DECLINE"));

        // Switching to Chinese updates generated title/button but preserves custom description.
        store.setChinese(true);
        QCOMPARE(store.authorization().value(QStringLiteral("title")).toString(),
                 QStringLiteral("需要授权"));
        QCOMPARE(store.authorization().value(QStringLiteral("summary")).toString(),
                 QStringLiteral("Send weekly report"));
        QCOMPARE(store.authorization().value(QStringLiteral("actions")).toList().first().toMap().value(QStringLiteral("label")).toString(),
                 QStringLiteral("拒绝"));
    }
};

QTEST_MAIN(TestPromptStore)
#include "test_prompt_store.moc"
