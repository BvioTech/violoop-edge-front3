#pragma once

#include <QJsonObject>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantMap>

// The global prompt drawer (弹窗), ported from edge-front2's NotificationStore
// (lib/stores/notification_store.dart) and its NotificationLayer: the teal
// info drawer of the 首页弹窗 frames and the amber drawer of the 需要审批的弹窗
// frame, floated over whatever page is up.
//
// Three slots, because the prompts answer different questions and must not
// replace each other:
//
//   ambient        one at a time: a hub toast (`kind:'generic'`), the
//                  factory-reset receipt, or a dev preview. Tap-dismissible
//                  unless the prompt says otherwise, and it closes itself
//                  after `timeoutSec`.
//   keygen         the physical-button prompt (`kind:'keygen'`); resolved by
//                  pressing the KEYC button, never tap-dismissed, never timed
//                  out locally.
//   authorization  the armed-target prompt (`kind:'authorization'`); the
//                  button press approves, `POST /sign/authorize-reject` is
//                  the only way out from the kiosk.
//
// Like MascotInputs, this class talks to nothing itself: main.cpp feeds it
// from SseClient/RestClient and sends its requests out. That keeps it
// testable without a network (tests/test_prompt_store.cpp).
//
// The device's unified `notification` frame is documented in
// ../../device/docs/protocols/local-http-events.md §3.1; the factory-reset
// receipt in §3.4.
//
// Each slot is a QVariantMap so QML can bind it directly:
//
//   id           stable identity; a new id replays the drawer's entrance
//   tone         "info" (teal) | "alert" (amber)
//   title        headline
//   body         free text under the headline ("" when unused)
//   bodyMaxLines 2 normally, 3 for the factory-reset guidance
//   summary      one-line pill under the headline ("" when unused)
//   summaryIcon  "mail" | "eye" | "shield" | "touch" | "info" | "check" | ""
//   countdownTo  epoch msecs for the keygen countdown, 0 when none
//   attachments  QStringList of file names (result prompts)
//   actions      list of { id, label, primary } (at most two)
//   timeoutSec   seconds until it closes itself, -1 for sticky
//   dismissible  whether a scrim tap closes it
//   mascot       whether the mascot peeks up from the bottom edge
//   expanded     start with the attachment list expanded (dev preview)
class PromptStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap ambient READ ambient NOTIFY ambientChanged)
    Q_PROPERTY(QVariantMap keygen READ keygen NOTIFY keygenChanged)
    Q_PROPERTY(QVariantMap authorization READ authorization NOTIFY authorizationChanged)

public:
    explicit PromptStore(QObject *parent = nullptr);

    QVariantMap ambient() const { return m_ambient; }
    QVariantMap keygen() const { return m_keygen; }
    QVariantMap authorization() const { return m_authorization; }

    static QString authorizationPath() { return QStringLiteral("/sign/authorize-status"); }
    static QString rejectPath() { return QStringLiteral("/sign/authorize-reject"); }

    // QML: a scrim tap or a footer action. `id` guards against a prompt that
    // has already been replaced by a newer one; a toast's durationSec is
    // timed out inside the store, not by QML.
    Q_INVOKABLE void dismiss(const QString &id = QString());
    // QML: a footer action was tapped. "decline" on the authorization prompt
    // rejects the request; everything else just dismisses.
    Q_INVOKABLE void activate(const QString &actionId);
    Q_INVOKABLE void rejectAuthorization();

    // Dev preview (Developer entry → 全局弹窗预览), the same variants
    // edge-front2's PromptPreviewPage fires.
    Q_INVOKABLE void showPreview(const QString &variant);


    // Switches localized fallback copy (authorization / keygen / factory-reset)
    // to match LocaleStore. Defaults to Chinese to keep existing tests unchanged.
    void setChinese(bool zh);

    // Fed by main.cpp (or a test).
    void eventReceived(const QString &type, const QString &data);
    void eventsConnected();
    void snapshotReceived(const QString &path, int statusCode, const QString &body);

signals:
    void ambientChanged();
    void keygenChanged();
    void authorizationChanged();
    void snapshotWanted(const QString &path);
    void rejectWanted(const QString &context);

private:
    QString loc(const char *zh, const char *en) const;
    void applyNotification(const QJsonObject &event);
    void applyGeneric(const QJsonObject &event);
    void applyKeygen(const QJsonObject &event);
    void applyAuthorization(const QJsonObject &event);
    void applyFactoryReset(const QJsonObject &event);

    void setAmbient(const QVariantMap &prompt, const QString &notifId = QString());
    void clearAmbient();
    void syncAuthorizationFromSnapshot(const QJsonObject &body);

    QVariantMap m_ambient;
    QVariantMap m_keygen;
    QVariantMap m_authorization;

    // The `notifId` of the hub toast backing m_ambient, if any: a `resolved`
    // frame only takes the prompt down when its id matches.
    QString m_ambientNotifId;
    // The context the in-flight reject call was made for, so the answer only
    // clears the prompt it belongs to.
    QString m_rejectingContext;
    // Authorization-event counter: an answer to a snapshot asked for at N
    // is stale once an event has moved the slot past N (the event is newer).
    quint64 m_authorizationSeq = 0;
    quint64 m_authSnapshotSeq = 0;

    // A resolved keygen prompt lingers briefly so its outcome can be read.
    QTimer m_keygenLinger;
    // The toast's own durationSec. Kept here, not in the drawer: the timer has
    // to outlive any QML-side re-creation, and the store is what QML binds to.
    QTimer m_ambientTimer;
    quint64 m_seq = 0;
    bool m_chinese = true;
    // Tracks which active prompt fields are locally generated so setChinese()
    // can re-localize visible prompts without overwriting backend copy.
    bool m_authHasCustomDesc = false;
    enum class KeygenMode { None, Open, Resolved };
    KeygenMode m_keygenMode = KeygenMode::None;
    bool m_keygenHasCustomDesc = false;
    QString m_keygenResolveReason;
    bool m_ambientFactoryReset = false;
    QString m_factoryResetState;
    bool m_factoryResetHasCustomReason = false;
};
