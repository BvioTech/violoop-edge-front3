#pragma once

#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Network-agnostic store backing the redesigned VioLoop-Box-UI HomePage:
//   - Active proactive offer, TabTab notification drafts, and unread helper
//     messages from `GET /home/feed` + SSE `home:feed`;
//   - Offer actions (`POST /home/offer/action`: accept / useful / dismiss);
//   - Helper notice acknowledgement (`POST /home/helper-notices/read`);
//   - On-demand transcript reader (`GET /chat/history?sessionId=...&limit=50`).
class HomeFeedStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString accountId READ accountId NOTIFY feedChanged)
    Q_PROPERTY(QVariantMap offer READ offer NOTIFY feedChanged)
    Q_PROPERTY(bool hasOffer READ hasOffer NOTIFY feedChanged)
    Q_PROPERTY(QVariantList drafts READ drafts NOTIFY feedChanged)
    Q_PROPERTY(QVariantMap topReadyDraft READ topReadyDraft NOTIFY feedChanged)
    Q_PROPERTY(bool hasReadyDraft READ hasReadyDraft NOTIFY feedChanged)
    Q_PROPERTY(QVariantList helperNotices READ helperNotices NOTIFY feedChanged)
    Q_PROPERTY(QVariantMap nextSchedule READ nextSchedule NOTIFY feedChanged)
    Q_PROPERTY(QVariantMap lastReadNotice READ lastReadNotice NOTIFY feedChanged)
    Q_PROPERTY(bool hasHelpers READ hasHelpers NOTIFY feedChanged)
    Q_PROPERTY(bool helperPresenceKnown READ helperPresenceKnown NOTIFY feedChanged)
    Q_PROPERTY(bool desktopConnected READ desktopConnected NOTIFY feedChanged)
    Q_PROPERTY(bool desktopConnectionKnown READ desktopConnectionKnown NOTIFY feedChanged)
    Q_PROPERTY(bool offerActionPending READ offerActionPending NOTIFY offerActionChanged)
    Q_PROPERTY(QString offerActionName READ offerActionName NOTIFY offerActionChanged)
    Q_PROPERTY(QString offerActionError READ offerActionError NOTIFY offerActionChanged)
    Q_PROPERTY(QString offerActionErrorAction READ offerActionErrorAction NOTIFY offerActionChanged)
    Q_PROPERTY(QString noticeBusyId READ noticeBusyId NOTIFY noticeActionChanged)
    Q_PROPERTY(QString noticeErrorId READ noticeErrorId NOTIFY noticeActionChanged)
    Q_PROPERTY(QString activeChatId READ activeChatId NOTIFY activeChatChanged)
    Q_PROPERTY(QVariantList activeChatMessages READ activeChatMessages NOTIFY activeChatChanged)
    Q_PROPERTY(bool activeChatLoading READ activeChatLoading NOTIFY activeChatChanged)
    Q_PROPERTY(QString activeChatError READ activeChatError NOTIFY activeChatChanged)

public:
    explicit HomeFeedStore(int fallbackPollMs = 30000, QObject *parent = nullptr);

    static QString feedPath() { return QStringLiteral("/home/feed"); }
    static QString offerActionPath() { return QStringLiteral("/home/offer/action"); }
    static QString helperReadPath() { return QStringLiteral("/home/helper-notices/read"); }
    static QString chatHistoryPathFor(const QString &sessionId);

    QString accountId() const { return m_accountId; }
    QVariantMap offer() const { return m_offer; }
    bool hasOffer() const { return !m_offer.isEmpty(); }
    QVariantList drafts() const { return m_drafts; }
    QVariantMap topReadyDraft() const { return m_topReadyDraft; }
    bool hasReadyDraft() const { return !m_topReadyDraft.isEmpty(); }
    QVariantList helperNotices() const { return m_helperNotices; }
    QVariantMap nextSchedule() const { return m_nextSchedule; }
    QVariantMap lastReadNotice() const { return m_lastReadNotice; }
    bool hasHelpers() const { return m_hasHelpers; }
    bool helperPresenceKnown() const { return m_helperPresenceKnown; }
    bool desktopConnected() const { return m_desktopConnected; }
    bool desktopConnectionKnown() const { return m_desktopConnectionKnown; }

    bool offerActionPending() const { return m_offerActionInFlight && m_offerActionEpoch == m_accountEpoch; }
    QString offerActionName() const { return offerActionPending() ? m_offerActionName : QString(); }
    QString offerActionError() const { return m_offerActionError; }
    QString offerActionErrorAction() const { return m_offerActionErrorAction; }
    QString noticeBusyId() const { return m_noticeBusyId; }
    QString noticeErrorId() const { return m_noticeErrorId; }

    QString activeChatId() const { return m_activeChatId; }
    QVariantList activeChatMessages() const { return m_activeChatMessages; }
    bool activeChatLoading() const { return m_activeChatLoading; }
    QString activeChatError() const { return m_activeChatError; }

    Q_INVOKABLE void start();
    Q_INVOKABLE void refreshAll();
    Q_INVOKABLE void actOnOffer(const QString &id, const QString &action,
                                const QString &instanceId = QString());
    Q_INVOKABLE void markHelperNoticeRead(const QString &id);
    Q_INVOKABLE void loadChatHistory(const QString &sessionId);
    Q_INVOKABLE void clearActiveChat();

public slots:
    void eventsConnected();
    void eventReceived(const QString &type, const QString &data);
    void responseReceived(const QString &path, int statusCode, const QString &body);
    void requestFailed(const QString &path, const QString &errorString);

signals:
    void feedChanged();
    void offerActionChanged();
    void noticeActionChanged();
    void activeChatChanged();
    void getRequested(const QString &path);
    void postRequested(const QString &path, const QString &bodyJson);

private:
    void applyFeedObject(const QJsonObject &obj);
    void applyChatHistoryObject(const QJsonObject &obj);
    void handleAccountChanged(const QString &nextAccountId, bool clearFeedNow, bool refreshFeedNow);
    void requestFeed();
    void dispatchChatHistory();
    static qint64 parseTimestampMs(const QJsonValue &val);
    static QString stripThinkingTags(const QString &text);

    QVariantMap m_offer;
    QVariantList m_drafts;
    QVariantMap m_topReadyDraft;
    QVariantList m_helperNotices;
    QVariantMap m_nextSchedule;
    QVariantMap m_lastReadNotice;
    bool m_hasHelpers = false;
    bool m_helperPresenceKnown = false;
    bool m_desktopConnected = false;
    bool m_desktopConnectionKnown = false;

    bool m_offerActionInFlight = false;
    QString m_offerActionId;
    QString m_offerActionInstanceId;
    QString m_offerActionName;
    QString m_offerActionError;
    QString m_offerActionErrorAction;
    quint64 m_offerActionEpoch = 0;
    quint64 m_accountEpoch = 0;

    QString m_noticeBusyId;
    QString m_noticeErrorId;
    QVariantMap m_pendingReadNotice;

    QString m_activeChatId;
    QString m_activeChatPath;
    QVariantList m_activeChatMessages;
    bool m_activeChatLoading = false;
    QString m_activeChatError;
    bool m_chatHistoryInFlight = false;
    QString m_chatHistoryInFlightPath;
    quint64 m_chatHistorySeq = 0;
    quint64 m_chatHistoryInFlightSeq = 0;
    bool m_chatHistoryQueued = false;

    bool m_started = false;
    QString m_accountId;
    bool m_hasAccountId = false;
    bool m_feedInFlight = false;
    bool m_feedQueued = false;
    quint64 m_feedVersion = 0;
    quint64 m_feedRequestVersion = 0;
    QTimer m_fallbackTimer;
};
