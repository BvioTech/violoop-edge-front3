#include "TaskSessionStore.h"

#include <QDateTime>
#include <QDebug>
#include <QJsonDocument>
#include <QVariantMap>

namespace {

constexpr int kMaxRecentlyCompleted = 2;

QString readSessionId(const QJsonObject &obj)
{
    const QString camel = obj.value(QLatin1String("sessionId")).toString();
    if (!camel.isEmpty())
        return camel;
    return obj.value(QLatin1String("session_id")).toString();
}

} // namespace

TaskSessionStore::TaskSessionStore(int pollMs, QObject *parent)
    : QObject(parent)
{
    m_pollTimer.setInterval(pollMs);
    connect(&m_pollTimer, &QTimer::timeout, this, [this]() {
        if (busy() || m_reconcilePending)
            requestSnapshot();
    });
    m_completedExpiryTimer.setSingleShot(true);
    connect(&m_completedExpiryTimer, &QTimer::timeout, this, &TaskSessionStore::purgeExpiredCompleted);
}

void TaskSessionStore::setCompletedHoldMs(int ms)
{
    m_completedHoldMs = qMax(0, ms);
    if (m_completedHoldMs == 0 && !m_recentlyCompleted.isEmpty()) {
        m_recentlyCompleted.clear();
        m_completedExpiryTimer.stop();
        rebuildProjection();
    }
}

QString TaskSessionStore::normalizeStatus(const QString &raw)
{
    if (raw == QLatin1String("in_progress")
        || raw == QLatin1String("completed")
        || raw == QLatin1String("failed")
        || raw == QLatin1String("skipped")) {
        return raw;
    }
    return QStringLiteral("pending");
}

bool TaskSessionStore::isTerminalStep(const QString &status)
{
    return status == QLatin1String("completed") || status == QLatin1String("skipped");
}

bool TaskSessionStore::allStepsTerminal(const QList<Step> &steps)
{
    if (steps.isEmpty())
        return false;
    for (const Step &step : steps) {
        if (!isTerminalStep(step.status))
            return false;
    }
    return true;
}

bool TaskSessionStore::isExcludedSessionId(const QString &sessionId)
{
    return sessionId.startsWith(QLatin1String("agenda:"))
        || sessionId == QLatin1String("autonomy");
}

bool TaskSessionStore::isHelperSessionId(const QString &sessionId)
{
    return sessionId.startsWith(QLatin1String("session_helper_"));
}

bool TaskSessionStore::canRetainCompleted(const Session &session) const
{
    // Only retain sessions confirmed eligible by /task-sessions/active, not
    // interrupted/cancelled, and positively completed via `goal.state: done`.
    if (!session.confirmedBySnapshot || session.interrupted)
        return false;
    if (!m_succeededSessions.contains(session.sessionId))
        return false;
    if (!session.steps.isEmpty()) {
        for (const Step &step : session.steps) {
            if (step.status == QLatin1String("failed"))
                return false;
        }
        return session.planCompleted || allStepsTerminal(session.steps);
    }
    const QString trimmed = !session.planTitle.trimmed().isEmpty()
        ? session.planTitle.trimmed()
        : session.title.trimmed();
    return !trimmed.isEmpty() && trimmed != QLatin1String("正在处理任务");
}

QList<TaskSessionStore::Step> TaskSessionStore::parseSteps(const QJsonArray &array)
{
    QList<Step> result;
    result.reserve(array.size());
    for (const QJsonValue &val : array) {
        if (!val.isObject())
            continue;
        const QJsonObject obj = val.toObject();
        Step step;
        step.number = obj.value(QLatin1String("number")).toInt();
        step.title = obj.value(QLatin1String("title")).toString();
        step.status = normalizeStatus(obj.value(QLatin1String("status")).toString());
        const QString desc = obj.value(QLatin1String("description")).toString();
        step.detail = !desc.isEmpty() ? desc : obj.value(QLatin1String("approach")).toString();
        step.resultSummary = obj.value(QLatin1String("result_summary")).toString();
        result.append(step);
    }
    return result;
}

void TaskSessionStore::requestSnapshot()
{
    // Keep at most one /task-sessions/active GET in flight so out-of-order
    // REST completions can never swap sequence numbers or clobber newer state.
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
    requestSnapshot();
}

void TaskSessionStore::eventReceived(const QString &type, const QString &data)
{
    if (type == QLatin1String("task_sessions.changed")
        || type == QLatin1String("session.title")) {
        noteMutation();
        requestSnapshot();
        return;
    }

    if (type != QLatin1String("session.state")
        && type != QLatin1String("task_session.state")
        && type != QLatin1String("goal.state")
        && type != QLatin1String("plan.created")
        && type != QLatin1String("plan.updated")
        && type != QLatin1String("plan.completed")
        && type != QLatin1String("plan.modified")) {
        return;
    }

    const QJsonObject obj = QJsonDocument::fromJson(data.toUtf8()).object();
    if (obj.isEmpty())
        return;

    if (type == QLatin1String("goal.state")) {
        applyGoalState(obj);
        return;
    }

    if (type == QLatin1String("session.state")) {
        const QString sid = readSessionId(obj);
        if (sid.isEmpty() || isExcludedSessionId(sid))
            return;
        noteMutation();
        // Bound helper conversations may or may not be eligible depending on
        // archived/purged status: defer projection to /task-sessions/active
        // rather than optimistically showing or silently dropping them.
        if (!isHelperSessionId(sid))
            applySessionState(obj);
        requestSnapshot();
        return;
    }

    noteMutation();
    if (type == QLatin1String("task_session.state")) {
        applySessionState(obj);
        if (obj.value(QLatin1String("state")).toString() == QLatin1String("busy"))
            requestSnapshot();
    } else if (type == QLatin1String("plan.created")) {
        applyPlanCreated(obj);
    } else if (type == QLatin1String("plan.updated")) {
        applyPlanUpdated(obj);
    } else if (type == QLatin1String("plan.completed")) {
        applyPlanCompleted(obj);
    } else if (type == QLatin1String("plan.modified")) {
        applyPlanModified(obj);
    }
}

void TaskSessionStore::snapshotReceived(const QString &path, int statusCode, const QString &body)
{
    if (path != activePath() || !m_snapshotInFlight)
        return;
    m_snapshotInFlight = false;

    const bool overtaken = (m_inFlightSeq < m_mutationSeq);
    if (overtaken) {
        // Older than an SSE event received since this request was issued:
        // discard and fetch one fresh snapshot.
        m_snapshotQueued = false;
        requestSnapshot();
        return;
    }

    if (statusCode != 200) {
        qWarning() << "TaskSessionStore: /task-sessions/active failed, status=" << statusCode;
        // Preserve last known state on transient REST errors/503 and keep the
        // poll timer active until a 200 snapshot confirms actual backend state.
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
    const QJsonObject root = doc.object();
    const QJsonValue dataVal = root.value(QLatin1String("data"));
    const QJsonValue sessionsVal = dataVal.isObject()
        ? dataVal.toObject().value(QLatin1String("sessions"))
        : QJsonValue();
    if (parseError.error != QJsonParseError::NoError || !doc.isObject() || !sessionsVal.isArray()) {
        qWarning() << "TaskSessionStore: invalid /task-sessions/active JSON payload";
        m_reconcilePending = true;
        updatePoll();
        if (m_snapshotQueued) {
            m_snapshotQueued = false;
            requestSnapshot();
        }
        return;
    }

    m_reconcilePending = false;
    const QJsonArray rawSessions = sessionsVal.toArray();

    QHash<QString, Session> next;
    QStringList nextOrder;
    for (const QJsonValue &val : rawSessions) {
        if (!val.isObject())
            continue;
        const QJsonObject item = val.toObject();
        const QString sessionId = readSessionId(item);
        if (sessionId.isEmpty())
            continue;
        Session s;
        s.sessionId = sessionId;
        s.title = item.value(QLatin1String("title")).toString();
        s.state = item.value(QLatin1String("state")).toString(QStringLiteral("idle"));
        s.confirmedBySnapshot = true;
        if (item.value(QLatin1String("plan")).isObject()) {
            const QJsonObject plan = item.value(QLatin1String("plan")).toObject();
            s.planId = plan.value(QLatin1String("planId")).toString();
            if (s.planId.isEmpty())
                s.planId = plan.value(QLatin1String("plan_id")).toString();
            s.planTitle = plan.value(QLatin1String("title")).toString();
            s.successCriteria = plan.value(QLatin1String("successCriteria")).toString();
            if (s.successCriteria.isEmpty())
                s.successCriteria = plan.value(QLatin1String("success_criteria")).toString();
            s.steps = parseSteps(plan.value(QLatin1String("steps")).toArray());
        }
        if (m_sessions.contains(sessionId)) {
            const Session &prev = m_sessions.value(sessionId);
            s.interrupted = prev.interrupted;
            if (!item.value(QLatin1String("plan")).isObject()
                && prev.planCompleted && !prev.planId.isEmpty()) {
                // /task-sessions/active omits terminal plans while the chat session
                // is still finishing its wrap-up reply; preserve completed plan
                // details until the session itself ends.
                s.planId = prev.planId;
                s.planTitle = prev.planTitle;
                s.successCriteria = prev.successCriteria;
                s.steps = prev.steps;
                s.reportedTotalSteps = prev.reportedTotalSteps;
                s.planCompleted = true;
            }
        }
        if (!m_sessions.contains(sessionId))
            m_succeededSessions.remove(sessionId);
        removeCompleted(sessionId);
        next.insert(sessionId, s);
        nextOrder.append(sessionId);
    }

    // Retain any previously busy, authoritative session briefly as "completed"
    // so users returning to HomePage right as a short task finishes still see
    // its completion state instead of an abrupt disappearance.
    for (const QString &oldId : std::as_const(m_order)) {
        if (!next.contains(oldId))
            recordCompleted(m_sessions.value(oldId));
    }

    m_sessions = std::move(next);
    m_order = std::move(nextOrder);
    rebuildProjection();
    updatePoll();

    if (m_snapshotQueued) {
        m_snapshotQueued = false;
        requestSnapshot();
    }
}

QString TaskSessionStore::findSessionKey(const QString &sessionId, const QString &planId) const
{
    auto matchesPlan = [&](const Session &s) {
        return planId.isEmpty() || s.planId == planId;
    };
    if (!sessionId.isEmpty() && m_sessions.contains(sessionId)) {
        if (matchesPlan(m_sessions.value(sessionId)))
            return sessionId;
        return QString();
    }
    if (!planId.isEmpty()) {
        for (const QString &key : m_order) {
            if (m_sessions.value(key).planId == planId)
                return key;
        }
        return QString();
    }
    if (sessionId.isEmpty() && m_order.size() == 1)
        return m_order.first();
    return QString();
}

void TaskSessionStore::applyGoalState(const QJsonObject &obj)
{
    const QString state = obj.value(QLatin1String("state")).toString();
    QString sid = readSessionId(obj);
    if (sid.isEmpty()) {
        const QJsonObject last = obj.value(QLatin1String("last")).toObject();
        sid = readSessionId(last);
    }
    if (sid.isEmpty()) {
        const QJsonObject active = obj.value(QLatin1String("active")).toObject();
        sid = readSessionId(active);
    }
    if (sid.isEmpty() || isExcludedSessionId(sid))
        return;

    if (state == QLatin1String("done")) {
        const qint64 now = QDateTime::currentMSecsSinceEpoch();
        const bool isActive = m_sessions.contains(sid);
        const auto pendingIt = m_pendingFinished.constFind(sid);
        const bool isRecentFinished = !isActive
            && pendingIt != m_pendingFinished.constEnd()
            && (now - pendingIt->finishedAtMs) <= 2000;
        if (!isActive && !isRecentFinished)
            return;
        m_succeededSessions.insert(sid);
        // Handle the reverse ordering where session.state(idle) arrived just
        // before goal.state(done) for the same session.
        if (isRecentFinished) {
            Session finished = m_pendingFinished.take(sid).session;
            recordCompleted(std::move(finished));
            rebuildProjection();
        }
    } else if (state == QLatin1String("working")
               || state == QLatin1String("failed")
               || state == QLatin1String("cancelled")) {
        m_succeededSessions.remove(sid);
        if (m_sessions.contains(sid)) {
            if (state == QLatin1String("working"))
                m_sessions[sid].interrupted = false;
            else
                m_sessions[sid].interrupted = true;
        }
        const qsizetype before = m_recentlyCompleted.size();
        removeCompleted(sid);
        if (m_recentlyCompleted.size() != before)
            rebuildProjection();
    }
}

void TaskSessionStore::applySessionState(const QJsonObject &obj)
{
    const QString sessionId = readSessionId(obj);
    if (sessionId.isEmpty() || isExcludedSessionId(sessionId))
        return;
    const QString state = obj.value(QLatin1String("state")).toString(QStringLiteral("idle"));
    if (state != QLatin1String("busy")) {
        if (m_sessions.contains(sessionId)) {
            Session finished = m_sessions.take(sessionId);
            m_order.removeAll(sessionId);
            recordCompleted(std::move(finished));
            rebuildProjection();
            updatePoll();
        }
        return;
    }

    m_succeededSessions.remove(sessionId);
    removeCompleted(sessionId);
    if (m_sessions.contains(sessionId)) {
        m_sessions[sessionId].state = QStringLiteral("busy");
    } else {
        Session s;
        s.sessionId = sessionId;
        s.title = QStringLiteral("正在处理任务");
        s.state = QStringLiteral("busy");
        m_sessions.insert(sessionId, s);
        m_order.append(sessionId);
    }
    rebuildProjection();
    updatePoll();
}

void TaskSessionStore::applyPlanCreated(const QJsonObject &obj)
{
    const QString rawSid = readSessionId(obj);
    if (isExcludedSessionId(rawSid))
        return;
    if (isHelperSessionId(rawSid) && !m_sessions.contains(rawSid)) {
        requestSnapshot();
        return;
    }
    const QString sessionId = rawSid.isEmpty() ? QStringLiteral("legacy") : rawSid;
    m_succeededSessions.remove(sessionId);
    removeCompleted(sessionId);
    const bool existed = m_sessions.contains(sessionId);
    Session s = existed ? m_sessions.value(sessionId) : Session{};
    s.sessionId = sessionId;
    const QString title = obj.value(QLatin1String("title")).toString();
    if (s.title.isEmpty() || s.title == QLatin1String("正在处理任务"))
        s.title = title;
    s.state = QStringLiteral("busy");
    s.planId = obj.value(QLatin1String("plan_id")).toString();
    s.planTitle = title;
    s.successCriteria = obj.value(QLatin1String("success_criteria")).toString();
    s.steps = parseSteps(obj.value(QLatin1String("steps")).toArray());
    s.planCompleted = false;
    m_sessions.insert(sessionId, s);
    if (!existed) {
        m_order.append(sessionId);
        // Reconcile unknown sessions immediately against /task-sessions/active
        // so backend-excluded sessions are filtered out before confirmation.
        requestSnapshot();
    }
    rebuildProjection();
    updatePoll();
}

void TaskSessionStore::applyPlanUpdated(const QJsonObject &obj)
{
    const QString key = findSessionKey(readSessionId(obj), obj.value(QLatin1String("plan_id")).toString());
    if (key.isEmpty()) {
        requestSnapshot();
        return;
    }
    Session &s = m_sessions[key];
    const int reportedTotal = obj.value(QLatin1String("total_steps")).toInt(0);
    const int stepNumber = obj.value(QLatin1String("step_number")).toInt();
    for (Step &step : s.steps) {
        if (step.number != stepNumber)
            continue;
        step.status = normalizeStatus(obj.value(QLatin1String("status")).toString());
        const QString title = obj.value(QLatin1String("title")).toString();
        if (!title.isEmpty())
            step.title = title;
        const QString approach = obj.value(QLatin1String("approach")).toString();
        if (!approach.isEmpty())
            step.detail = approach;
        const QString summary = obj.value(QLatin1String("result_summary")).toString();
        if (!summary.isEmpty())
            step.resultSummary = summary;
        s.state = QStringLiteral("busy");
        if (reportedTotal > 0 && reportedTotal != s.steps.size())
            requestSnapshot();
        rebuildProjection();
        updatePoll();
        return;
    }
    // Step number not present in our cached plan (e.g. plan steps were added
    // alongside this update): reconcile from /task-sessions/active.
    requestSnapshot();
}

void TaskSessionStore::applyPlanCompleted(const QJsonObject &obj)
{
    const QString key = findSessionKey(readSessionId(obj), obj.value(QLatin1String("plan_id")).toString());
    if (key.isEmpty()) {
        requestSnapshot();
        return;
    }
    Session &s = m_sessions[key];
    s.planCompleted = true;
    const int reportedTotal = obj.value(QLatin1String("total_steps")).toInt(0);
    if (reportedTotal > 0)
        s.reportedTotalSteps = reportedTotal;
    const QString criteria = obj.value(QLatin1String("success_criteria")).toString();
    if (!criteria.isEmpty())
        s.successCriteria = criteria;
    for (Step &step : s.steps) {
        if (step.status == QLatin1String("pending") || step.status == QLatin1String("in_progress"))
            step.status = QStringLiteral("completed");
    }
    rebuildProjection();
    updatePoll();
}

void TaskSessionStore::applyPlanModified(const QJsonObject &obj)
{
    const QString key = findSessionKey(readSessionId(obj), obj.value(QLatin1String("plan_id")).toString());
    if (key.isEmpty()) {
        requestSnapshot();
        return;
    }
    Session &s = m_sessions[key];
    s.steps = parseSteps(obj.value(QLatin1String("steps")).toArray());
    s.reportedTotalSteps = 0;
    s.planCompleted = s.planCompleted && allStepsTerminal(s.steps);
    rebuildProjection();
    updatePoll();
}

void TaskSessionStore::recordCompleted(Session session)
{
    const bool hadSuccess = m_succeededSessions.remove(session.sessionId);
    if (m_completedHoldMs <= 0)
        return;
    // Re-check eligibility using the consumed success marker so ineligible
    // sessions never leak entries in m_succeededSessions.
    if (hadSuccess)
        m_succeededSessions.insert(session.sessionId);
    const bool eligible = canRetainCompleted(session);
    m_succeededSessions.remove(session.sessionId);
    if (!eligible) {
        if (session.confirmedBySnapshot && !session.interrupted) {
            const qint64 now = QDateTime::currentMSecsSinceEpoch();
            for (auto it = m_pendingFinished.begin(); it != m_pendingFinished.end();) {
                if ((now - it->finishedAtMs) > 2000)
                    it = m_pendingFinished.erase(it);
                else
                    ++it;
            }
            m_pendingFinished.insert(session.sessionId, PendingFinish{std::move(session), now});
        }
        return;
    }
    session.state = QStringLiteral("completed");
    removeCompleted(session.sessionId);
    const qint64 expiresAt = QDateTime::currentMSecsSinceEpoch() + m_completedHoldMs;
    m_recentlyCompleted.prepend(CompletedSession{std::move(session), expiresAt});
    while (m_recentlyCompleted.size() > kMaxRecentlyCompleted)
        m_recentlyCompleted.removeLast();
    scheduleCompletedExpiry();
}

void TaskSessionStore::removeCompleted(const QString &sessionId)
{
    if (sessionId.isEmpty() || m_recentlyCompleted.isEmpty())
        return;
    for (qsizetype i = m_recentlyCompleted.size() - 1; i >= 0; --i) {
        if (m_recentlyCompleted.at(i).session.sessionId == sessionId)
            m_recentlyCompleted.removeAt(i);
    }
    scheduleCompletedExpiry();
}

void TaskSessionStore::purgeExpiredCompleted()
{
    if (m_recentlyCompleted.isEmpty())
        return;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    bool removed = false;
    for (qsizetype i = m_recentlyCompleted.size() - 1; i >= 0; --i) {
        if (m_recentlyCompleted.at(i).expiresAtMs <= now) {
            m_recentlyCompleted.removeAt(i);
            removed = true;
        }
    }
    scheduleCompletedExpiry();
    if (removed)
        rebuildProjection();
}

void TaskSessionStore::scheduleCompletedExpiry()
{
    if (m_recentlyCompleted.isEmpty()) {
        m_completedExpiryTimer.stop();
        return;
    }
    qint64 earliest = m_recentlyCompleted.first().expiresAtMs;
    for (const CompletedSession &entry : std::as_const(m_recentlyCompleted))
        earliest = qMin(earliest, entry.expiresAtMs);
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const int delayMs = int(qMax<qint64>(10, earliest - now));
    m_completedExpiryTimer.start(delayMs);
}

QVariantMap TaskSessionStore::projectSession(const Session &s, bool forceCompleted) const
{
    const QString displayTitle = !s.planTitle.trimmed().isEmpty()
        ? s.planTitle.trimmed()
        : (!s.title.trimmed().isEmpty() ? s.title.trimmed() : QStringLiteral("正在处理任务"));

    int completedCount = 0;
    const Step *currentStep = nullptr;
    const Step *firstPending = nullptr;
    for (const Step &step : s.steps) {
        if (isTerminalStep(step.status))
            ++completedCount;
        if (!currentStep && step.status == QLatin1String("in_progress"))
            currentStep = &step;
        if (!firstPending && step.status == QLatin1String("pending"))
            firstPending = &step;
    }
    if (!currentStep)
        currentStep = firstPending ? firstPending : (!s.steps.isEmpty() ? &s.steps.last() : nullptr);

    const int totalSteps = (s.planCompleted && s.reportedTotalSteps > 0)
        ? s.reportedTotalSteps
        : s.steps.size();
    const bool isBusy = !forceCompleted && (s.state == QLatin1String("busy"));
    const int shownCompleted = (forceCompleted || (s.planCompleted && s.reportedTotalSteps > 0))
        ? totalSteps
        : completedCount;
    const qreal progress = (forceCompleted || (s.planCompleted && totalSteps > 0))
        ? 1.0
        : (totalSteps > 0 ? qreal(shownCompleted) / qreal(totalSteps) : 0.0);

    QVariantMap map;
    map.insert(QStringLiteral("sessionId"), s.sessionId);
    map.insert(QStringLiteral("title"), displayTitle);
    map.insert(QStringLiteral("state"), forceCompleted ? QStringLiteral("completed") : s.state);
    map.insert(QStringLiteral("planId"), s.planId);
    map.insert(QStringLiteral("totalSteps"), totalSteps);
    map.insert(QStringLiteral("completedSteps"), shownCompleted);
    map.insert(QStringLiteral("progress"), progress);
    map.insert(QStringLiteral("currentStepNumber"), currentStep ? currentStep->number : 0);
    map.insert(QStringLiteral("currentStepTitle"), currentStep ? currentStep->title : QString());
    map.insert(QStringLiteral("currentStepDetail"),
               currentStep ? (!currentStep->resultSummary.isEmpty() ? currentStep->resultSummary : currentStep->detail)
                           : QString());
    map.insert(QStringLiteral("isBusy"), isBusy);
    return map;
}

void TaskSessionStore::rebuildProjection()
{
    QVariantList nextList;
    QString nextPrimary;

    for (const QString &key : std::as_const(m_order)) {
        const Session s = m_sessions.value(key);
        const QVariantMap map = projectSession(s, false);
        if (map.value(QLatin1String("isBusy")).toBool() && nextPrimary.isEmpty())
            nextPrimary = s.sessionId;
        nextList.append(map);
    }

    for (const CompletedSession &entry : std::as_const(m_recentlyCompleted)) {
        if (m_sessions.contains(entry.session.sessionId))
            continue;
        nextList.append(projectSession(entry.session, true));
    }

    if (nextList == m_projected && nextPrimary == m_primarySessionId)
        return;
    const QString prevPrimary = m_primarySessionId;
    const qsizetype prevCount = m_projected.size();
    m_projected = std::move(nextList);
    m_primarySessionId = nextPrimary;
    if (prevPrimary != m_primarySessionId || prevCount != m_projected.size()) {
        qInfo() << "TaskSessionStore: sessions=" << m_projected.size()
                << "busy=" << !m_primarySessionId.isEmpty()
                << "primary=" << m_primarySessionId;
    }
    emit sessionsChanged();
}

void TaskSessionStore::updatePoll()
{
    const bool wanted = busy() || m_reconcilePending;
    if (wanted && !m_pollTimer.isActive())
        m_pollTimer.start();
    else if (!wanted && m_pollTimer.isActive())
        m_pollTimer.stop();
}
