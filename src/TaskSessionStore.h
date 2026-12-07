#pragma once

#include <QHash>
#include <QJsonArray>
#include <QJsonObject>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantList>

// Reconnect-safe store for active Agent task sessions & execution plans
// (`GET /task-sessions/active` + SSE `plan.{created,updated,completed,modified}`,
// `session.state`, `session.title`, `task_session.state`, `task_sessions.changed`).
//
// Like MascotInputs and VoiceCallStore, holds no HTTP/SSE client of its own:
// main.cpp wires snapshotWanted() to a dedicated RestClient (or shared client
// via path filtering) and feeds SseClient events back in, keeping all state
// transitions directly unit-testable without a network.
class TaskSessionStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList sessions READ sessions NOTIFY sessionsChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY sessionsChanged)
    Q_PROPERTY(QString primarySessionId READ primarySessionId NOTIFY sessionsChanged)

public:
    explicit TaskSessionStore(int pollMs = 5000, QObject *parent = nullptr);

    // How long a recently finished task remains visible on HomePage as
    // "completed" before clearing (0 disables grace retention).
    void setCompletedHoldMs(int ms);

    static QString activePath() { return QStringLiteral("/task-sessions/active"); }

    QVariantList sessions() const { return m_projected; }
    bool busy() const { return !m_primarySessionId.isEmpty(); }
    QString primarySessionId() const { return m_primarySessionId; }

public slots:
    void eventsConnected();
    void eventReceived(const QString &type, const QString &data);
    void snapshotReceived(const QString &path, int statusCode, const QString &body);

signals:
    void sessionsChanged();
    void snapshotWanted(const QString &path);

private:
    struct Step {
        int number = 0;
        QString title;
        QString detail;
        QString status = QStringLiteral("pending"); // pending | in_progress | completed | failed | skipped
        QString resultSummary;
    };

    struct Session {
        QString sessionId;
        QString title;
        QString state = QStringLiteral("busy");
        QString planId;
        QString planTitle;
        QString successCriteria;
        QList<Step> steps;
        int reportedTotalSteps = 0;
        bool confirmedBySnapshot = false;
        bool planCompleted = false;
        bool interrupted = false;
    };

    struct CompletedSession {
        Session session;
        qint64 expiresAtMs = 0;
    };

    static QString normalizeStatus(const QString &raw);
    static bool isTerminalStep(const QString &status);
    static bool allStepsTerminal(const QList<Step> &steps);
    static bool isExcludedSessionId(const QString &sessionId);
    static bool isHelperSessionId(const QString &sessionId);
    static QList<Step> parseSteps(const QJsonArray &array);

    bool canRetainCompleted(const Session &session) const;
    void requestSnapshot();
    void noteMutation();
    QString findSessionKey(const QString &sessionId, const QString &planId) const;
    void applySessionState(const QJsonObject &obj);
    void applyGoalState(const QJsonObject &obj);
    void applyPlanCreated(const QJsonObject &obj);
    void applyPlanUpdated(const QJsonObject &obj);
    void applyPlanCompleted(const QJsonObject &obj);
    void applyPlanModified(const QJsonObject &obj);
    void recordCompleted(Session session);
    void removeCompleted(const QString &sessionId);
    void purgeExpiredCompleted();
    void scheduleCompletedExpiry();
    QVariantMap projectSession(const Session &session, bool forceCompleted) const;
    void rebuildProjection();
    void updatePoll();

    struct PendingFinish {
        Session session;
        qint64 finishedAtMs = 0;
    };

    QHash<QString, Session> m_sessions;
    QStringList m_order;
    QSet<QString> m_succeededSessions;
    QHash<QString, PendingFinish> m_pendingFinished;
    QList<CompletedSession> m_recentlyCompleted;
    QVariantList m_projected;
    QString m_primarySessionId;

    int m_completedHoldMs = 8000;
    int m_mutationSeq = 0;
    bool m_snapshotInFlight = false;
    bool m_snapshotQueued = false;
    int m_inFlightSeq = 0;
    bool m_reconcilePending = false;
    QTimer m_pollTimer;
    QTimer m_completedExpiryTimer;
};
