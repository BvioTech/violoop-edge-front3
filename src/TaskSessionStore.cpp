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

void TaskSessionStore::setSelectedSessionId(const QString &sessionId)
{
    if (m_selectedSessionId == sessionId)
        return;
    m_selectedSessionId = sessionId;
    emit selectedSessionIdChanged();
}

void TaskSessionStore::setAccountId(const QString &accountId)
{
    if (m_hasAccountId && m_accountId == accountId)
        return;
    m_hasAccountId = true;
    m_accountId = accountId;
    m_hasAuthoritativeFeed = false;
    noteMutation();
    const bool hadData = !m_projected.isEmpty() || !m_primarySessionId.isEmpty();
    m_projected.clear();
    m_primarySessionId.clear();
    if (hadData)
        emit sessionsChanged();
    updatePoll();
    if (!accountId.isEmpty())
        requestSnapshot();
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

    const QJsonArray rawSteps = plan.value(QLatin1String("steps")).toArray();
    QVariantList projectedSteps;
    projectedSteps.reserve(rawSteps.size());
    bool anyFailedStep = false;
    for (int i = 0; i < rawSteps.size(); ++i) {
        const QJsonObject st = rawSteps.at(i).toObject();
        const int number = st.value(QLatin1String("number")).toInt(i + 1);
        const QString stStatus = st.value(QLatin1String("status")).toString().trimmed().toLower();
        const QString summary = st.value(QLatin1String("result_summary")).toString().trimmed();
        const QString desc = st.value(QLatin1String("description")).toString().trimmed();
        const QString approach = st.value(QLatin1String("approach")).toString().trimmed();
        const QString detail = !summary.isEmpty() ? summary : (!desc.isEmpty() ? desc : approach);
        const bool isFailed = stStatus == QLatin1String("failed");
        const bool isSkipped = stStatus == QLatin1String("skipped");
        const bool isDone = stStatus == QLatin1String("completed") || isSkipped;
        const bool isCurrent = isBusy && stStatus == QLatin1String("in_progress");
        if (isFailed)
            anyFailedStep = true;

        QVariantMap stepMap;
        stepMap.insert(QStringLiteral("number"), number);
        stepMap.insert(QStringLiteral("title"), st.value(QLatin1String("title")).toString().trimmed());
        stepMap.insert(QStringLiteral("status"), stStatus.isEmpty() ? QStringLiteral("pending") : stStatus);
        stepMap.insert(QStringLiteral("detail"), detail);
        stepMap.insert(QStringLiteral("isCurrent"), isCurrent);
        stepMap.insert(QStringLiteral("isDone"), isDone);
        stepMap.insert(QStringLiteral("isFailed"), isFailed);
        stepMap.insert(QStringLiteral("isSkipped"), isSkipped);
        projectedSteps.append(stepMap);
    }

    int totalSteps = card.value(QLatin1String("totalSteps")).toInt(-1);
    int completedSteps = card.value(QLatin1String("completedSteps")).toInt(-1);
    qreal progress = card.value(QLatin1String("progress")).toDouble(-1.0);
    int currentStepNumber = card.value(QLatin1String("currentStepNumber")).toInt(0);
    QString currentStepTitle = card.value(QLatin1String("currentStepTitle")).toString();
    QString currentStepDetail = card.value(QLatin1String("currentStepDetail")).toString();

    const QString rawState = item.value(QLatin1String("state")).toString().trimmed().toLower();
    const QString planStatus = plan.value(QLatin1String("status")).toString().trimmed().toLower();
    const QJsonObject pendingConf = item.value(QLatin1String("pendingConfirmation")).toObject();
    const QString pendingKind = pendingConf.value(QLatin1String("kind")).toString().trimmed().toLower();
    QString pendingPrompt = pendingConf.value(QLatin1String("message")).toString().trimmed();
    if (pendingPrompt.isEmpty())
        pendingPrompt = card.value(QLatin1String("pendingPrompt")).toString().trimmed();

    const bool isWaitingReply = isBusy
        && (rawState == QLatin1String("waiting_reply")
            || (rawState != QLatin1String("busy") && pendingKind == QLatin1String("reply")));
    const bool isWaitingApproval = isBusy && !isWaitingReply
        && (rawState == QLatin1String("waiting_approval")
            || rawState == QLatin1String("approval")
            || (rawState != QLatin1String("busy") && !pendingConf.isEmpty()));
    const bool isWaiting = isWaitingReply || isWaitingApproval;
    const bool effectivelyBusy = isBusy && !isWaiting;

    const bool isError = rawState == QLatin1String("failed") || rawState == QLatin1String("error")
        || planStatus == QLatin1String("failed") || planStatus == QLatin1String("error")
        || (!isBusy && anyFailedStep);

    // Minimal fallback projection when talking to an older violoop-edge without `card`.
    if (totalSteps < 0) {
        totalSteps = rawSteps.size();
        completedSteps = 0;
        QJsonObject chosen;
        QJsonObject firstPending;
        for (const QJsonValue &v : rawSteps) {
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
            chosen = !firstPending.isEmpty() ? firstPending : (!rawSteps.isEmpty() ? rawSteps.last().toObject() : QJsonObject());
        if (!chosen.isEmpty()) {
            currentStepNumber = chosen.value(QLatin1String("number")).toInt(0);
            currentStepTitle = chosen.value(QLatin1String("title")).toString();
            const QString summary = chosen.value(QLatin1String("result_summary")).toString();
            const QString desc = chosen.value(QLatin1String("description")).toString();
            currentStepDetail = !summary.isEmpty() ? summary : (!desc.isEmpty() ? desc : chosen.value(QLatin1String("approach")).toString());
        }
        // Only force 100% completion on non-error finished runs; failed runs
        // keep their actual completed-step count so the meter never shows PASS.
        if (!isBusy && !isError)
            completedSteps = totalSteps;
        progress = (!isBusy && !isError) ? 1.0 : (totalSteps > 0 ? qreal(completedSteps) / qreal(totalSteps) : 0.0);
    }

    const QString uiStatus = isError ? QStringLiteral("error")
        : (isWaitingReply ? QStringLiteral("waiting_reply")
           : (isWaitingApproval ? QStringLiteral("approval")
              : (effectivelyBusy ? QStringLiteral("running") : QStringLiteral("done"))));

    qint64 updatedAtMs = static_cast<qint64>(item.value(QLatin1String("completedAt")).toDouble(0.0));
    if (updatedAtMs <= 0)
        updatedAtMs = static_cast<qint64>(item.value(QLatin1String("stateUpdatedAt")).toDouble(0.0));

    QVariantMap map;
    map.insert(QStringLiteral("sessionId"), sessionId);
    map.insert(QStringLiteral("title"), title);
    map.insert(QStringLiteral("state"),
               isWaitingReply ? QStringLiteral("waiting_reply")
               : (isWaitingApproval ? QStringLiteral("waiting_approval")
                  : (effectivelyBusy ? QStringLiteral("busy") : QStringLiteral("completed"))));
    map.insert(QStringLiteral("status"), uiStatus);
    map.insert(QStringLiteral("planId"), plan.value(QLatin1String("planId")).toString());
    map.insert(QStringLiteral("hasPlan"), !projectedSteps.isEmpty());
    map.insert(QStringLiteral("steps"), projectedSteps);
    map.insert(QStringLiteral("totalSteps"), qMax(0, totalSteps));
    map.insert(QStringLiteral("completedSteps"), qMax(0, completedSteps));
    map.insert(QStringLiteral("progress"),
               qBound<qreal>(0.0, progress < 0.0 ? ((!isBusy && !isError) ? 1.0 : 0.0) : progress, 1.0));
    map.insert(QStringLiteral("currentStepNumber"), currentStepNumber);
    map.insert(QStringLiteral("currentStepTitle"), currentStepTitle);
    map.insert(QStringLiteral("currentStepDetail"), currentStepDetail);
    map.insert(QStringLiteral("pendingConfirmationId"), pendingConf.value(QLatin1String("id")).toString());
    map.insert(QStringLiteral("pendingPrompt"), pendingPrompt);
    map.insert(QStringLiteral("updatedAtMs"), QVariant::fromValue<qint64>(updatedAtMs));
    map.insert(QStringLiteral("isWaiting"), isWaiting);
    map.insert(QStringLiteral("isBusy"), effectivelyBusy);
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
