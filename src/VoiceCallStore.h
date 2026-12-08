#pragma once

#include <QHash>
#include <QList>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QTimer>

// Lifecycle and state-machine store for the device's full-duplex realtime
// voice session (`/audio/realtime/{start,stop,status}` + SSE `realtime:state` /
// `realtime:link`), bound to the 3D wall phone on HomePage.
//
// Like MascotInputs and PromptStore, this class holds no HTTP/SSE client of its
// own: main.cpp wires its request signals to a dedicated RestClient (avoiding
// status-reply cross-talk with MascotInputs) and feeds SseClient events back
// in. That keeps all race/lifecycle transitions directly unit-testable without
// a network (tests/test_voice_call_store.cpp).
class VoiceCallStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY stateChanged)
    Q_PROPERTY(QString phase READ phase NOTIFY stateChanged)
    Q_PROPERTY(bool stalled READ stalled NOTIFY stateChanged)
    Q_PROPERTY(QString runId READ runId NOTIFY stateChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY stateChanged)
    Q_PROPERTY(qreal inputLevel READ inputLevel NOTIFY inputLevelChanged)
    Q_PROPERTY(qreal playbackLevel READ playbackLevel NOTIFY playbackLevelChanged)

public:
    explicit VoiceCallStore(int guardPollMs = 3000, int errorDisplayMs = 4000, QObject *parent = nullptr);

    static QString startPath() { return QStringLiteral("/audio/realtime/start"); }
    static QString stopPath() { return QStringLiteral("/audio/realtime/stop"); }
    static QString stopPathFor(const QString &runId);
    static QString statusPath() { return QStringLiteral("/audio/realtime/status"); }

    bool active() const { return !m_phase.isEmpty(); }
    QString phase() const { return m_phase; }
    bool stalled() const { return m_stalled; }
    QString runId() const { return m_runId; }
    QString errorText() const { return m_errorText; }
    qreal inputLevel() const { return m_inputLevel; }
    qreal playbackLevel() const { return m_playbackLevel; }

    Q_INVOKABLE void startCall();
    Q_INVOKABLE void stopCall();
    Q_INVOKABLE void toggleCall();
    void setChinese(bool zh);

public slots:
    void eventsConnected();
    void eventReceived(const QString &type, const QString &data);
    void responseReceived(const QString &path, int statusCode, const QString &body);
    void requestFailed(const QString &path, const QString &errorString);

signals:
    void stateChanged();
    void inputLevelChanged();
    void playbackLevelChanged();
    void startRequested();
    void stopRequested(const QString &runId);
    void statusRequested();

private:
    struct PendingStop {
        QString path;
        QString runId;
        int generation = 0;
    };

    void issueStop(const QString &runId);
    bool takePendingStop(const QString &path, PendingStop *out);
    void requestSnapshot();
    void ensureGuardRunning();
    void rememberStoppedRun(const QString &runId);
    void handleStopFailure(const PendingStop &pending, const QString &reason);
    void clearSession();
    void setInputLevel(qreal level);
    void setPlaybackLevel(qreal level);
    void setTransientError(int statusCode, const QString &reason, bool isStopError = false);
    void clearTransientError();
    QString formatError(int statusCode, const QString &reason, bool isStopError = false) const;
    QString loc(const char *zh, const char *en) const;

    bool m_isZh = true;
    bool m_hasLastError = false;
    bool m_lastErrorIsStop = false;
    int m_lastErrorStatus = 0;
    QString m_lastErrorReason;

    QString m_phase;
    QString m_runId;
    QString m_errorText;
    bool m_stalled = false;
    bool m_stalledFromLink = false;
    qreal m_inputLevel = 0.0;
    qreal m_playbackLevel = 0.0;

    int m_generation = 0;
    int m_stateRevision = 0;
    int m_linkRevision = 0;

    bool m_startInFlight = false;
    int m_startPendingGen = 0;
    int m_startRevision = 0;
    QHash<QString, QString> m_endedDuringStart;

    QList<PendingStop> m_pendingStops;
    bool m_reconcilePending = false;

    bool m_snapshotInFlight = false;
    int m_snapshotGeneration = 0;
    int m_snapshotRevision = 0;
    int m_snapshotLinkRevision = 0;
    QSet<QString> m_endedDuringSnapshot;
    QStringList m_stoppedRunIds;

    QTimer m_guardTimer;
    QTimer m_errorTimer;
};
