#pragma once

#include <QJsonObject>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Soak-mode stress & combined burn-in (老化) test store, ported from
// edge-front2's StressPage + StressService + AgingService.
//
// Like VoiceCallStore and TaskSessionStore, holds no HTTP client of its own:
// main.cpp wires getRequested/postRequested to a dedicated RestClient so all
// state transitions and live/terminal verdict rules are unit-testable offline.
class StressStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool running READ running NOTIFY stateChanged)
    Q_PROPERTY(bool probing READ probing NOTIFY stateChanged)
    Q_PROPERTY(bool starting READ starting NOTIFY stateChanged)
    Q_PROPERTY(bool stopping READ stopping NOTIFY stateChanged)
    Q_PROPERTY(QString runningKey READ runningKey NOTIFY stateChanged)
    Q_PROPERTY(bool runningAging READ runningAging NOTIFY stateChanged)
    Q_PROPERTY(bool hasStatus READ hasStatus NOTIFY stateChanged)
    Q_PROPERTY(bool hasRecord READ hasRecord NOTIFY stateChanged)
    Q_PROPERTY(bool statusOk READ statusOk NOTIFY stateChanged)
    Q_PROPERTY(QString endReason READ endReason NOTIFY stateChanged)
    Q_PROPERTY(QString rawEndReason READ rawEndReason NOTIFY stateChanged)
    Q_PROPERTY(QString elapsedText READ elapsedText NOTIFY stateChanged)
    Q_PROPERTY(qint64 endedAtMs READ endedAtMs NOTIFY stateChanged)
    Q_PROPERTY(bool endedAtApprox READ endedAtApprox NOTIFY stateChanged)
    Q_PROPERTY(QString socTempText READ socTempText NOTIFY stateChanged)
    Q_PROPERTY(QString socTempMaxText READ socTempMaxText NOTIFY stateChanged)
    Q_PROPERTY(QVariantList subsystems READ subsystems NOTIFY stateChanged)
    Q_PROPERTY(QVariantMap cardVerdicts READ cardVerdicts NOTIFY stateChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY stateChanged)
    Q_PROPERTY(QString rawJson READ rawJson NOTIFY stateChanged)

public:
    explicit StressStore(int pollMs = 2000, QObject *parent = nullptr);

    static QString agingStartPath() { return QStringLiteral("/system/factory-test/aging/start"); }
    static QString agingStatusPath() { return QStringLiteral("/system/factory-test/aging/status"); }
    static QString agingStopPath() { return QStringLiteral("/system/factory-test/aging/stop"); }
    static QString stressStartPath() { return QStringLiteral("/system/factory-test/stress/start"); }
    static QString stressStatusPath() { return QStringLiteral("/system/factory-test/stress/status"); }
    static QString stressStopPath() { return QStringLiteral("/system/factory-test/stress/stop"); }

    bool running() const { return m_running; }
    bool probing() const { return m_probeStage != ProbeStage::Idle; }
    bool starting() const { return m_starting; }
    bool stopping() const { return m_stopping; }
    QString runningKey() const { return m_runningKey; }
    bool runningAging() const { return m_runningAging; }
    bool hasStatus() const { return m_hasStatus; }
    bool hasRecord() const { return m_hasRecord; }
    bool statusOk() const { return m_statusOk; }
    QString endReason() const { return m_endReason; }
    QString rawEndReason() const { return m_rawEndReason; }
    QString elapsedText() const { return m_elapsedText; }
    qint64 endedAtMs() const { return m_endedAtMs; }
    bool endedAtApprox() const { return m_endedAtApprox; }
    QString socTempText() const { return m_socTempText; }
    QString socTempMaxText() const { return m_socTempMaxText; }
    QVariantList subsystems() const { return m_subsystems; }
    QVariantMap cardVerdicts() const { return m_cardVerdicts; }
    QString errorText() const { return m_errorText; }
    QString rawJson() const { return m_rawJson; }

    Q_INVOKABLE void loadInitial();
    Q_INVOKABLE void startAging();
    Q_INVOKABLE void startStress(const QString &key, const QString &bodyJson);
    Q_INVOKABLE void stop();
    Q_INVOKABLE void deactivate();

public slots:
    void responseReceived(const QString &path, int statusCode, const QString &body);
    void requestFailed(const QString &path, const QString &errorString);

signals:
    void stateChanged();
    void getRequested(const QString &path);
    void postRequested(const QString &path, const QString &bodyJson);

private:
    struct ParsedStatus {
        bool valid = false;
        bool running = false;
        bool hasRecord = false;
        bool ok = false;
        QString runId;
        QString endReason;
        QString rawEndReason;
        qint64 elapsedMs = -1;
        qint64 endedAtMs = 0;
        bool endedAtApprox = false;
        bool hasSocTemp = false;
        double socTempC = 0.0;
        bool hasSocTempMax = false;
        double socTempCMax = 0.0;
        QVariantList subsystems;
        QString prettyJson;
    };

    static ParsedStatus parseStatus(const QString &body);
    static QString formatElapsed(qint64 ms);
    static bool endedLater(const ParsedStatus &a, const ParsedStatus &b);

    void requestStatus(const QString &path);
    void invalidateStatusRequests();
    bool consumeStatusReply(const QString &path);
    bool hasLiveStatusRequest(const QString &path) const;
    void startProbe();
    void pollOnce();
    void applyParsedStatus(const ParsedStatus &parsed, bool fromStop, bool allowCardVerdict);
    void handleStartError(const QString &message, bool conflict = false);
    void handleStopError(const QString &message);

    QTimer m_pollTimer;
    bool m_activePage = false;
    bool m_running = false;
    bool m_starting = false;
    bool m_stopping = false;
    QString m_runningKey;
    QString m_runningId;
    QString m_pendingKey;
    bool m_runningAging = false;
    bool m_pendingAging = false;

    enum class ProbeStage { Idle, WaitingAging, WaitingStress };
    ProbeStage m_probeStage = ProbeStage::Idle;
    ParsedStatus m_agingProbe;
    bool m_agingProbeUncertain = false;
    bool m_agingStatusInFlight = false;
    bool m_agingStatusDiscard = false;
    bool m_agingStatusQueued = false;
    bool m_stressStatusInFlight = false;
    bool m_stressStatusDiscard = false;
    bool m_stressStatusQueued = false;

    bool m_hasStatus = false;
    bool m_hasRecord = false;
    bool m_statusOk = false;
    QString m_endReason;
    QString m_rawEndReason;
    QString m_elapsedText;
    qint64 m_endedAtMs = 0;
    bool m_endedAtApprox = false;
    QString m_socTempText;
    QString m_socTempMaxText;
    QVariantList m_subsystems;
    QVariantMap m_cardVerdicts;
    QString m_errorText;
    QString m_rawJson;
};
