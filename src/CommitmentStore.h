#pragma once

#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>

// Read-only view-model store for the proactive ledger / to-do page
// (`qml/CommitmentPage.qml`), consuming violoop-device's loopback endpoints:
//
//   GET /todo/status             {"enabled": bool}
//   GET /todo/list?limit=200     {"enabled": bool, "data": [...], "total": int}
//
// Follows the same testable, HTTP-agnostic pattern as LocaleStore,
// StressStore, and TaskSessionStore: main.cpp wires `getRequested` to a
// dedicated RestClient so status/list polls stay isolated and unit-testable.
class CommitmentStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled NOTIFY enabledChanged)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(bool loaded READ loaded NOTIFY itemsChanged)
    Q_PROPERTY(QString errorText READ errorText NOTIFY itemsChanged)

public:
    explicit CommitmentStore(int statusPollMs = 10000, int listPollMs = 5000,
                             QObject *parent = nullptr);

    static QString statusPath() { return QStringLiteral("/todo/status"); }
    // Aligns with violoop-device's 200-row commitment.list page cap so the
    // on-device 5s ledger poll shows the latest 200 entries cleanly.
    static QString listPath() { return QStringLiteral("/todo/list?limit=200"); }

    bool enabled() const { return m_enabled; }
    QVariantList items() const { return m_items; }
    bool loaded() const { return m_loaded; }
    QString errorText() const { return m_errorText; }

    // App-lifetime availability gate poll (decides whether HomePage shows the
    // ledger entry). Idempotent.
    Q_INVOKABLE void startStatus();
    Q_INVOKABLE void stopStatus();

    // Page-lifetime ledger list poll (active only while CommitmentPage is open).
    Q_INVOKABLE void startList();
    Q_INVOKABLE void stopList();
    Q_INVOKABLE void refreshList();
    Q_INVOKABLE void resetForAccountChange();
    void setAccountId(const QString &accountId);

public slots:
    void responseReceived(const QString &path, int statusCode, const QString &body);
    void requestFailed(const QString &path, const QString &errorString);

signals:
    void enabledChanged();
    void itemsChanged();
    void getRequested(const QString &path);

private:
    static qint64 parseEpochMs(const QJsonValue &val);

    void pollStatus();
    void pollList();
    void handleListError(const QString &message);

    QTimer m_statusTimer;
    QTimer m_listTimer;

    bool m_statusRunning = false;
    bool m_statusInFlight = false;
    bool m_listRunning = false;
    bool m_listInFlight = false;
    bool m_listDiscard = false;
    bool m_listQueued = false;

    bool m_enabled = false;
    QVariantList m_items;
    bool m_loaded = false;
    QString m_errorText;
    QString m_accountId;
    bool m_hasAccountId = false;
};
