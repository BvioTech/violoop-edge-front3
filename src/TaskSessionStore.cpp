#include "TaskSessionStore.h"

#include <QDebug>
#include <QJsonDocument>
#include <QSet>
#include <QVariantMap>

namespace {

QString readSessionId(const QJsonObject &obj)
{
    const QString camel = obj.value(QLatin1String("sessionId")).toString();
    if (!camel.isEmpty())
        return camel;
    return obj.value(QLatin1String("session_id")).toString();
}

bool isLegacyRefreshEvent(const QString &type)
{
    return type == QLatin1String("task_sessions.changed")
        || type == QLatin1String("session.state")
        || type == QLatin1String("session.title")
        || type == QLatin1String("task_session.state")
        || type == QLatin1String("plan.created")
        || type == QLatin1String("plan.updated")
        || type == QLatin1String("plan.completed")
        || type == QLatin1String("plan.modified");
}

} // namespace

TaskSessionStore::TaskSessionStore(int pollMs, QObject *parent)
    : QObject(parent)
{
    m_pollTimer.setInterval(pollMs);
    connect(&m_pollTimer, &QTimer::timeout, this, [this]() {
        if (!m_projected.isEmpty() || m_reconcilePending)
            requestSnapshot();
    });
}

void TaskSessionStore::requestSnapshot()
{
    // Keep at most one /task-sessions/active GET in flight so out-of-order
    // REST completions can never overwrite newer SSE snapshots.
    if (m_snapshotInFlight) {
        m_snapshotQueued = true;
        return;
    }
    m_snapshotInFlight = true;
    m_snapshotQueued = false;
    m_inFlightSeq = m_mutationSeq;
    emit snapshotWanted(activePath());
}

void TaskSessionStore::noteMutation()
{
    ++m_mutationSeq;
}

void TaskSessionStore::eventsConnected()
{
    m_hasAuthoritativeFeed = false;
    requestSnapshot();
}

void TaskSessionStore::eventReceived(const QString &type, const QString &data)
{
    if (type == QLatin1String("task_sessions.updated")) {
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(data.toUtf8(), &err);
        if (err.error != QJsonParseError::NoError || !doc.isObject()) {
            qWarning() << "TaskSessionStore: invalid task_sessions.updated JSON";
            return;
        }
        const QJsonObject obj = doc.object();
        if (!obj.value(QLatin1String("sessions")).isArray())
            return;
        m_hasAuthoritativeFeed = true;
        noteMutation();
        applySnapshotPayload(obj);
        return;
    }

    // Backward-compatibility fallback when running against an older
    // violoop-edge that does not yet broadcast `task_sessions.updated`:
    // delegate all eligibility & plan rules to GET /task-sessions/active.
    if (!m_hasAuthoritativeFeed && isLegacyRefreshEvent(type)) {
        noteMutation();
        requestSnapshot();
    }
}

void TaskSessionStore::snapshotReceived(const QString &path, int statusCode, const QString &body)
{
    if (path != activePath() || !m_snapshotInFlight)
        return;
    m_snapshotInFlight = false;

    if (m_inFlightSeq < m_mutationSeq) {
        // Older than an SSE update received while this GET was in flight.
        m_snapshotQueued = false;
        if (!m_hasAuthoritativeFeed)
            requestSnapshot();
        return;
    }

    if (statusCode != 200) {
        qWarning() << "TaskSessionStore: /task-sessions/active failed, status=" << statusCode;
        m_reconcilePending = true;
        updatePoll();
        if (m_snapshotQueued) {
            m_snapshotQueued = false;
            requestSnapshot();
        }
        return;
    }

    QJsonParseError parseError;
    const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &parseError);
    const QJsonValue dataVal = doc.isObject() ? doc.object().value(QLatin1String("data")) : QJsonValue();
    if (parseError.error != QJsonParseError::NoError
        || !dataVal.isObject()
        || !applySnapshotPayload(dataVal.toObject())) {
        qWarning() << "TaskSessionStore: invalid /task-sessions/active JSON payload";
        m_reconcilePending = true;
        updatePoll();
        if (m_snapshotQueued) {
            m_snapshotQueued = false;
            requestSnapshot();
        }
        return;
    }

    if (m_snapshotQueued) {
        m_snapshotQueued = false;
        requestSnapshot();
    }
}

QVariantMap TaskSessionStore::projectEntry(const QJsonObject &item, bool isBusy)
{
    const QString sessionId = readSessionId(item);
    const QJsonObject card = item.value(QLatin1String("card")).toObject();
    const QJsonObject plan = item.value(QLatin1String("plan")).toObject();

    QString title = card.value(QLatin1String("title")).toString().trimmed();
    if (title.isEmpty())
        title = plan.value(QLatin1String("title")).toString().trimmed();
    if (title.isEmpty())
        title = item.value(QLatin1String("title")).toString().trimmed();
    if (title.isEmpty())
        title = QStringLiteral("正在处理任务");

    int totalSteps = card.value(QLatin1String("totalSteps")).toInt(-1);
    int completedSteps = card.value(QLatin1String("completedSteps")).toInt(-1);
    qreal progress = card.value(QLatin1String("progress")).toDouble(-1.0);
    int currentStepNumber = card.value(QLatin1String("currentStepNumber")).toInt(0);
    QString currentStepTitle = card.value(QLatin1String("currentStepTitle")).toString();
    QString currentStepDetail = card.value(QLatin1String("currentStepDetail")).toString();

    // Minimal fallback projection when talking to an older violoop-edge without `card`.
    if (totalSteps < 0) {
        const QJsonArray steps = plan.value(QLatin1String("steps")).toArray();
        totalSteps = steps.size();
        completedSteps = 0;
        QJsonObject chosen;
        QJsonObject firstPending;
        for (const QJsonValue &v : steps) {
            const QJsonObject st = v.toObject();
            const QString status = st.value(QLatin1String("status")).toString();
            if (status == QLatin1String("completed") || status == QLatin1String("skipped"))
                ++completedSteps;
            if (chosen.isEmpty() && status == QLatin1String("in_progress"))
                chosen = st;
            if (firstPending.isEmpty() && status == QLatin1String("pending"))
                firstPending = st;
        }
        if (chosen.isEmpty())
            chosen = !firstPending.isEmpty() ? firstPending : (!steps.isEmpty() ? steps.last().toObject() : QJsonObject());
        if (!chosen.isEmpty()) {
            currentStepNumber = chosen.value(QLatin1String("number")).toInt(0);
            currentStepTitle = chosen.value(QLatin1String("title")).toString();
            const QString summary = chosen.value(QLatin1String("result_summary")).toString();
            const QString desc = chosen.value(QLatin1String("description")).toString();
            currentStepDetail = !summary.isEmpty() ? summary : (!desc.isEmpty() ? desc : chosen.value(QLatin1String("approach")).toString());
        }
        if (!isBusy)
            completedSteps = totalSteps;
        progress = !isBusy ? 1.0 : (totalSteps > 0 ? qreal(completedSteps) / qreal(totalSteps) : 0.0);
    }

    QVariantMap map;
    map.insert(QStringLiteral("sessionId"), sessionId);
    map.insert(QStringLiteral("title"), title);
    map.insert(QStringLiteral("state"), isBusy ? QStringLiteral("busy") : QStringLiteral("completed"));
    map.insert(QStringLiteral("planId"), plan.value(QLatin1String("planId")).toString());
    map.insert(QStringLiteral("totalSteps"), qMax(0, totalSteps));
    map.insert(QStringLiteral("completedSteps"), qMax(0, completedSteps));
    map.insert(QStringLiteral("progress"), qBound<qreal>(0.0, progress < 0.0 ? (isBusy ? 0.0 : 1.0) : progress, 1.0));
    map.insert(QStringLiteral("currentStepNumber"), currentStepNumber);
    map.insert(QStringLiteral("currentStepTitle"), currentStepTitle);
    map.insert(QStringLiteral("currentStepDetail"), currentStepDetail);
    map.insert(QStringLiteral("isBusy"), isBusy);
    return map;
}

bool TaskSessionStore::applySnapshotPayload(const QJsonObject &payload)
{
    const QJsonValue sessionsVal = payload.value(QLatin1String("sessions"));
    if (!sessionsVal.isArray())
        return false;

    m_reconcilePending = false;
    QVariantList nextList;
    QString nextPrimary;
    QSet<QString> activeIds;

    const QJsonArray rawSessions = sessionsVal.toArray();
    for (const QJsonValue &val : rawSessions) {
        if (!val.isObject())
            continue;
        const QJsonObject item = val.toObject();
        const QString sid = readSessionId(item);
        if (sid.isEmpty())
            continue;
        activeIds.insert(sid);
        if (nextPrimary.isEmpty())
            nextPrimary = sid;
        nextList.append(projectEntry(item, true));
    }

    const QJsonArray rawCompleted = payload.value(QLatin1String("recentlyCompleted")).toArray();
    for (const QJsonValue &val : rawCompleted) {
        if (!val.isObject())
            continue;
        const QJsonObject item = val.toObject();
        const QString sid = readSessionId(item);
        if (sid.isEmpty() || activeIds.contains(sid))
            continue;
        nextList.append(projectEntry(item, false));
    }

    if (nextList != m_projected || nextPrimary != m_primarySessionId) {
        m_projected = std::move(nextList);
        m_primarySessionId = nextPrimary;
        qInfo() << "TaskSessionStore: sessions=" << m_projected.size()
                << "busy=" << !m_primarySessionId.isEmpty()
                << "primary=" << m_primarySessionId;
        emit sessionsChanged();
    }
    updatePoll();
    return true;
}

void TaskSessionStore::updatePoll()
{
    const bool wanted = !m_projected.isEmpty() || m_reconcilePending;
    if (wanted && !m_pollTimer.isActive())
        m_pollTimer.start();
    else if (!wanted && m_pollTimer.isActive())
        m_pollTimer.stop();
}
