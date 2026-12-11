#pragma once

#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>

// Thin UI view-model store for HomePage's Agent task cards and MascotInputs'
// Working linkage. Consumes authoritative snapshots from `violoop-device`
// (`GET /task-sessions/active` + SSE `task_sessions.updated`), keeping all
// eligibility, plan reconciliation, and completion-outcome business rules on
// the device backend.
class TaskSessionStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList sessions READ sessions NOTIFY sessionsChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY sessionsChanged)
    Q_PROPERTY(QString primarySessionId READ primarySessionId NOTIFY sessionsChanged)
    Q_PROPERTY(QString selectedSessionId READ selectedSessionId WRITE setSelectedSessionId NOTIFY selectedSessionIdChanged)

public:
    explicit TaskSessionStore(int pollMs = 5000, QObject *parent = nullptr);

    static QString activePath() { return QStringLiteral("/task-sessions/active"); }

    QVariantList sessions() const { return m_projected; }
    bool busy() const { return !m_primarySessionId.isEmpty(); }
    QString primarySessionId() const { return m_primarySessionId; }
    QString selectedSessionId() const { return m_selectedSessionId; }
    void setSelectedSessionId(const QString &sessionId);
    void setAccountId(const QString &accountId);
    Q_INVOKABLE void requestSnapshot();

public slots:
    void eventsConnected();
    void eventReceived(const QString &type, const QString &data);
    void snapshotReceived(const QString &path, int statusCode, const QString &body);

signals:
    void sessionsChanged();
    void selectedSessionIdChanged();
    void snapshotWanted(const QString &path);

private:
    static QVariantMap projectEntry(const QJsonObject &item, bool isBusy);

    void noteMutation();
    bool applySnapshotPayload(const QJsonObject &payload);
    void updatePoll();

    QVariantList m_projected;
    QString m_primarySessionId;
    QString m_selectedSessionId;
    QString m_accountId;
    bool m_hasAccountId = false;

    int m_mutationSeq = 0;
    bool m_snapshotInFlight = false;
    bool m_snapshotQueued = false;
    int m_inFlightSeq = 0;
    bool m_reconcilePending = false;
    bool m_hasAuthoritativeFeed = false;
    QTimer m_pollTimer;
};
