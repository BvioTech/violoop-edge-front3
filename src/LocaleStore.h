#pragma once

#include <QJsonObject>
#include <QObject>
#include <QString>
#include <QTimer>

// Holds the kiosk's active UI language ("en" or "zh"), mirroring edge-front2's
// LocaleStore (`GET /settings/language` seed during boot + live
// `settings:language` SSE hot updates).
//
// Deliberately never consults the process OS locale (`LANG=zh_CN.UTF-8` on the
// device image): resolution follows explicit `ui`, then device-resolved
// `resolved`, then English ("en").
class LocaleStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString language READ language NOTIFY languageChanged)
    Q_PROPERTY(bool isZh READ isZh NOTIFY languageChanged)
    Q_PROPERTY(bool seeded READ seeded NOTIFY seededChanged)

public:
    explicit LocaleStore(int seedTimeoutMs = 2000, QObject *parent = nullptr);

    static QString languagePath() { return QStringLiteral("/settings/language"); }
    static QString resolvePrimarySubtag(const QString &raw);
    static QString resolveUiLanguage(const QJsonObject &settings);

    QString language() const { return m_language; }
    bool isZh() const { return m_language == QLatin1String("zh"); }
    bool seeded() const { return m_seeded; }

public slots:
    // Idempotent startup read triggered by the boot gate once device status
    // lands (or on timeout). Safe to call more than once.
    void seed();
    // Called whenever the shared SSE stream connects or reconnects, so slow
    // backend startups and backend restarts always resync /settings/language.
    void eventsConnected();
    void eventReceived(const QString &type, const QString &data);
    void snapshotReceived(const QString &path, int statusCode, const QString &body);

signals:
    void languageChanged();
    void seededChanged();
    void snapshotWanted(const QString &path);

private:
    void requestSnapshot();
    void applyLanguage(const QString &lang);
    void markSeeded();

    QString m_language = QStringLiteral("en");
    bool m_seedRequested = false;
    bool m_inFlight = false;
    bool m_resyncQueued = false;
    bool m_seeded = false;
    bool m_sseAppliedDuringFetch = false;
    QTimer m_seedTimer;
};
