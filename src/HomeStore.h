#pragma once

#include <QObject>
#include <QSet>
#include <QTimer>
#include <QVariantList>

class RestClient;

// The home page's two card feeds, ported from edge-front2's HomeStore
// (lib/stores/home_store.dart) and HomeService:
//
//   GET /agenda/list      scheduled tasks ("Scheduled tasks" card)
//   GET /suggestion/list  suggestions ("Suggestion" card)
//
// Both answer `{ "data": [...] }` with agenda-shaped rows; suggestion is a
// stub on today's backend (404 on dev1, 2026-12-02), which is treated like
// any other failure: keep the last list, warn once.
//
// Also polls `GET /settings/display` for the 12h/24h preference the clock
// uses (edge-front2's DisplaySettingsStore does the same poll).
//
// Parsing is deliberately lossless-then-simple: the QML side decides which
// tasks are "next" (drop executed one-shots, sort by fire time, fall back to
// the full list) exactly as front2's HomeStore.nextTasks does. Times become
// msecsSinceEpoch, 0 when absent.
class HomeStore : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList tasks READ tasks NOTIFY tasksChanged)
    Q_PROPERTY(QVariantList suggestions READ suggestions NOTIFY suggestionsChanged)
    Q_PROPERTY(QString timeFormat READ timeFormat NOTIFY timeFormatChanged)
    Q_PROPERTY(bool displaySeeded READ displaySeeded NOTIFY displaySeededChanged)

public:
    explicit HomeStore(RestClient *rest, QObject *parent = nullptr);

    // Idempotent, same contract as StatusStore::start().
    Q_INVOKABLE void start();

    QVariantList tasks() const { return m_tasks; }
    QVariantList suggestions() const { return m_suggestions; }
    QString timeFormat() const { return m_timeFormat; }
    bool displaySeeded() const { return m_displaySeeded; }

signals:
    void tasksChanged();
    void suggestionsChanged();
    void timeFormatChanged();
    void displaySeededChanged();

private:
    void refreshAll();
    void onSucceeded(const QString &path, int statusCode, const QString &body);
    void onFailed(const QString &path, const QString &errorString);

    // The backend's two time encodings: ISO-8601 with a Z, and SQLite's
    // zone-less "YYYY-MM-DD HH:MM:SS" (UTC). 0 when the field is absent or
    // unparseable.
    static qint64 parseTimeMs(const QString &value);

    RestClient *m_rest;
    QTimer m_pollTimer;
    bool m_started = false;
    QSet<QString> m_failingPaths;

    QVariantList m_tasks;
    QVariantList m_suggestions;
    QString m_timeFormat = QStringLiteral("24h");
    bool m_displaySeeded = false;
};
