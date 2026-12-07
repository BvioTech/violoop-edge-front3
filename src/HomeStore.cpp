#include "HomeStore.h"
#include "RestClient.h"

#include <QDateTime>
#include <QDebug>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace {
const QString kAgendaPath = QStringLiteral("/agenda/list");
const QString kSuggestionPath = QStringLiteral("/suggestion/list");
const QString kDisplayPath = QStringLiteral("/settings/display");
constexpr int kPollIntervalMs = 5000;
}

HomeStore::HomeStore(RestClient *rest, QObject *parent)
    : QObject(parent)
    , m_rest(rest)
{
    connect(m_rest, &RestClient::requestSucceeded, this,
            [this](const QString &path, int statusCode, const QString &body, qint64, const QVariantMap &) {
                if (path == kAgendaPath || path == kSuggestionPath || path == kDisplayPath)
                    onSucceeded(path, statusCode, body);
            });
    connect(m_rest, &RestClient::requestFailed, this,
            [this](const QString &path, const QString &errorString) {
                if (path == kAgendaPath || path == kSuggestionPath || path == kDisplayPath)
                    onFailed(path, errorString);
            });

    m_pollTimer.setInterval(kPollIntervalMs);
    connect(&m_pollTimer, &QTimer::timeout, this, &HomeStore::refreshAll);
}

void HomeStore::start()
{
    if (m_started)
        return;
    m_started = true;
    refreshAll();
    m_pollTimer.start();
}

void HomeStore::refreshAll()
{
    m_rest->get(kAgendaPath);
    m_rest->get(kSuggestionPath);
    m_rest->get(kDisplayPath);
}

void HomeStore::onSucceeded(const QString &path, int statusCode, const QString &body)
{
    if (statusCode < 200 || statusCode >= 300) {
        onFailed(path, QStringLiteral("HTTP %1").arg(statusCode));
        return;
    }
    m_failingPaths.remove(path);

    const QJsonObject obj = QJsonDocument::fromJson(body.toUtf8()).object();

    if (path == kDisplayPath) {
        const QString format = obj.value("timeFormat").toString();
        if (format == QLatin1String("12h") || format == QLatin1String("24h")) {
            if (format != m_timeFormat) {
                m_timeFormat = format;
                emit timeFormatChanged();
            }
        }
        if (!m_displaySeeded) {
            m_displaySeeded = true;
            emit displaySeededChanged();
        }
        return;
    }

    // Both feeds share the `{data: [...]}` envelope and the agenda row
    // shape. A body without the envelope is a failure, not an empty list -
    // otherwise a proxy/error page would silently blank the home.
    const QJsonValue data = obj.value(QLatin1String("data"));
    if (!data.isArray()) {
        onFailed(path, QStringLiteral("expected {data: [...]}"));
        return;
    }

    QVariantList rows;
    const QJsonArray list = data.toArray();
    rows.reserve(list.size());
    for (const QJsonValue &value : list) {
        if (!value.isObject())
            continue;
        const QJsonObject item = value.toObject();
        const QString cron = item.value(QLatin1String("cron")).toString();
        const qint64 runAtMs = parseTimeMs(item.value(QLatin1String("runAt")).toString());
        const qint64 nextRunMs = parseTimeMs(item.value(QLatin1String("nextRun")).toString());

        QVariantMap row;
        row[QStringLiteral("id")] = item.value(QLatin1String("id")).toVariant().toString();
        row[QStringLiteral("name")] = item.value(QLatin1String("name")).toString();
        row[QStringLiteral("scheduleType")] =
            item.value(QLatin1String("scheduleType")).toString(
                cron.trimmed().isEmpty() ? QStringLiteral("once") : QStringLiteral("cron"));
        row[QStringLiteral("enabled")] = item.value(QLatin1String("enabled")).toBool(true);
        row[QStringLiteral("fireTimeMs")] = runAtMs > 0 ? runAtMs : nextRunMs;
        row[QStringLiteral("lastRunMs")] = parseTimeMs(item.value(QLatin1String("lastRun")).toString());
        rows.append(row);
    }

    if (path == kAgendaPath) {
        if (rows != m_tasks) {
            m_tasks = rows;
            emit tasksChanged();
        }
    } else if (path == kSuggestionPath) {
        if (rows != m_suggestions) {
            m_suggestions = rows;
            emit suggestionsChanged();
        }
    }
}

void HomeStore::onFailed(const QString &path, const QString &errorString)
{
    if (path == kDisplayPath && !m_displaySeeded) {
        m_displaySeeded = true;
        emit displaySeededChanged();
    }
    // Leave the last list in place and warn once per bad streak: the poll
    // runs every 5s and the suggestion endpoint is a 404 on today's
    // backend, so warning every time would flood the ship-to-cloud log.
    if (m_failingPaths.contains(path))
        return;
    m_failingPaths.insert(path);
    qWarning("HomeStore: %s failed: %s", qPrintable(path), qPrintable(errorString));
}

qint64 HomeStore::parseTimeMs(const QString &value)
{
    if (value.isEmpty())
        return 0;
    QString iso = value;
    // SQLite's datetime('now') shape is UTC without a zone marker.
    if (!iso.contains(QLatin1Char('T')) && iso.contains(QLatin1Char(' '))) {
        iso.replace(QLatin1Char(' '), QLatin1Char('T'));
        iso += QLatin1Char('Z');
    }
    const QDateTime time = QDateTime::fromString(iso, Qt::ISODate);
    return time.isValid() ? time.toMSecsSinceEpoch() : 0;
}
