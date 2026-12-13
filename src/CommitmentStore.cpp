#include "CommitmentStore.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QVariantMap>

#include <algorithm>

CommitmentStore::CommitmentStore(int statusPollMs, int listPollMs, QObject *parent)
    : QObject(parent)
{
    m_statusTimer.setInterval(qMax(10, statusPollMs));
    connect(&m_statusTimer, &QTimer::timeout, this, &CommitmentStore::pollStatus);

    m_listTimer.setInterval(qMax(10, listPollMs));
    connect(&m_listTimer, &QTimer::timeout, this, &CommitmentStore::pollList);
}

void CommitmentStore::startStatus()
{
    if (m_statusRunning)
        return;
    m_statusRunning = true;
    pollStatus();
    m_statusTimer.start();
}

void CommitmentStore::stopStatus()
{
    m_statusRunning = false;
    m_statusTimer.stop();
}

void CommitmentStore::startList()
{
    if (m_listRunning)
        return;
    m_listRunning = true;
    pollList();
    m_listTimer.start();
}

void CommitmentStore::stopList()
{
    m_listRunning = false;
    m_listTimer.stop();
    m_listQueued = false;
    if (m_listInFlight)
        m_listDiscard = true;
}

void CommitmentStore::refreshList()
{
    if (!m_listRunning)
        return;
    pollList();
}

void CommitmentStore::resetForAccountChange()
{
    const bool hadState = !m_items.isEmpty() || m_loaded || !m_errorText.isEmpty();
    m_items.clear();
    m_loaded = false;
    m_errorText.clear();
    if (m_listInFlight) {
        m_listDiscard = true;
        if (m_listRunning)
            m_listQueued = true;
    } else if (m_listRunning) {
        pollList();
    }
    if (hadState)
        emit itemsChanged();
}

void CommitmentStore::setAccountId(const QString &accountId)
{
    const QString clean = accountId.trimmed();
    if (!m_hasAccountId) {
        m_hasAccountId = true;
        m_accountId = clean;
        if (!m_items.isEmpty() || m_loaded || m_listInFlight)
            resetForAccountChange();
        return;
    }
    if (clean == m_accountId)
        return;
    m_accountId = clean;
    resetForAccountChange();
}

void CommitmentStore::pollStatus()
{
    if (!m_statusRunning || m_statusInFlight)
        return;
    m_statusInFlight = true;
    emit getRequested(statusPath());
}

void CommitmentStore::pollList()
{
    if (!m_listRunning)
        return;
    if (m_listInFlight) {
        m_listQueued = true;
        return;
    }
    m_listInFlight = true;
    m_listDiscard = false;
    m_listQueued = false;
    emit getRequested(listPath());
}

qint64 CommitmentStore::parseEpochMs(const QJsonValue &val)
{
    if (val.isDouble()) {
        const double d = val.toDouble();
        if (d > 0.0 && d <= 8640000000000000.0)
            return static_cast<qint64>(d);
        return 0;
    }
    if (val.isString()) {
        bool ok = false;
        const qint64 n = val.toString().trimmed().toLongLong(&ok);
        return (ok && n > 0) ? n : 0;
    }
    return 0;
}

void CommitmentStore::responseReceived(const QString &path, int statusCode, const QString &body)
{
    if (path == statusPath()) {
        m_statusInFlight = false;
        if (statusCode < 200 || statusCode >= 300)
            return;
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        if (err.error != QJsonParseError::NoError || !doc.isObject())
            return;
        const bool nextEnabled = doc.object().value(QLatin1String("enabled")).toBool(false);
        if (nextEnabled != m_enabled) {
            m_enabled = nextEnabled;
            emit enabledChanged();
        }
        return;
    }

    if (path != listPath())
        return;

    m_listInFlight = false;
    const bool discard = m_listDiscard;
    m_listDiscard = false;
    const bool queued = m_listQueued;
    m_listQueued = false;

    if (discard || !m_listRunning) {
        if (queued && m_listRunning)
            pollList();
        return;
    }

    if (statusCode < 200 || statusCode >= 300) {
        handleListError(QStringLiteral("HTTP %1").arg(statusCode));
        if (queued && m_listRunning)
            pollList();
        return;
    }

    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        handleListError(QStringLiteral("Invalid JSON"));
        if (queued && m_listRunning)
            pollList();
        return;
    }

    // Availability (`m_enabled`) is owned exclusively by `/todo/status` so an
    // overlapping `/todo/list` reply can never overwrite a fresher gate change.
    const QJsonObject root = doc.object();
    const QJsonValue dataVal = root.value(QLatin1String("data"));
    if (!dataVal.isArray()) {
        handleListError(QStringLiteral("Missing data array"));
        if (queued && m_listRunning)
            pollList();
        return;
    }

    QVariantList nextItems;
    const QJsonArray arr = dataVal.toArray();
    nextItems.reserve(arr.size());
    for (const QJsonValue &entryVal : arr) {
        if (!entryVal.isObject())
            continue;
        const QJsonObject obj = entryVal.toObject();
        const QString id = obj.value(QLatin1String("commitmentId")).toVariant().toString();
        const QString ask = obj.value(QLatin1String("ask")).toString().trimmed();
        if (id.isEmpty() && ask.isEmpty())
            continue;

        QStringList keywords;
        for (const QJsonValue &kw : obj.value(QLatin1String("keywords")).toArray()) {
            const QString s = kw.toString().trimmed();
            if (!s.isEmpty())
                keywords.append(s);
        }

        QVariantMap row;
        row.insert(QStringLiteral("id"), id);
        row.insert(QStringLiteral("sessionId"), obj.value(QLatin1String("sessionId")).toString().trimmed());
        row.insert(QStringLiteral("fromWho"), obj.value(QLatin1String("fromWho")).toString().trimmed());
        row.insert(QStringLiteral("ask"), ask);
        row.insert(QStringLiteral("kind"), obj.value(QLatin1String("kind")).toString().trimmed().toLower());
        row.insert(QStringLiteral("status"), obj.value(QLatin1String("status")).toString().trimmed().toLower());
        row.insert(QStringLiteral("sourceApp"), obj.value(QLatin1String("sourceApp")).toString().trimmed());
        row.insert(QStringLiteral("draftRef"), obj.value(QLatin1String("draftRef")).toString().trimmed());
        row.insert(QStringLiteral("keywords"), keywords.join(QStringLiteral(" · ")));
        row.insert(QStringLiteral("askedAtMs"), parseEpochMs(obj.value(QLatin1String("askedAt"))));
        nextItems.append(row);
    }

    // Sort newest-first by askedAtMs (stable so backend order wins on ties).
    std::stable_sort(nextItems.begin(), nextItems.end(),
                     [](const QVariant &a, const QVariant &b) {
                         return a.toMap().value(QStringLiteral("askedAtMs")).toLongLong()
                             > b.toMap().value(QStringLiteral("askedAtMs")).toLongLong();
                     });

    const bool changed = (nextItems != m_items) || !m_loaded || !m_errorText.isEmpty();
    m_items = std::move(nextItems);
    m_loaded = true;
    m_errorText.clear();
    if (changed)
        emit itemsChanged();

    if (queued && m_listRunning)
        pollList();
}

void CommitmentStore::requestFailed(const QString &path, const QString &errorString)
{
    if (path == statusPath()) {
        // Keep last-known enabled state across transient errors so the HomePage
        // entry button never flickers off on a single dropped poll.
        m_statusInFlight = false;
        return;
    }
    if (path != listPath())
        return;
    m_listInFlight = false;
    const bool discard = m_listDiscard;
    m_listDiscard = false;
    const bool queued = m_listQueued;
    m_listQueued = false;

    if (!discard && m_listRunning)
        handleListError(errorString);
    if (queued && m_listRunning)
        pollList();
}

void CommitmentStore::handleListError(const QString &message)
{
    const bool changed = !m_loaded || m_errorText != message;
    m_loaded = true;
    m_errorText = message;
    if (changed)
        emit itemsChanged();
}
