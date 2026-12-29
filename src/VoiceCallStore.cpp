#include "VoiceCallStore.h"

#include <QDebug>
#include <QJsonDocument>
#include <QJsonObject>
#include <QUrl>

namespace {
constexpr int kMaxStoppedRunIds = 8;

bool isStopPath(const QString &path)
{
    return path == VoiceCallStore::stopPath()
        || path.startsWith(VoiceCallStore::stopPath() + QLatin1Char('?'));
}
} // namespace

QString VoiceCallStore::stopPathFor(const QString &runId)
{
    if (runId.isEmpty())
        return stopPath();
    return stopPath() + QStringLiteral("?runId=")
        + QString::fromUtf8(QUrl::toPercentEncoding(runId));
}

VoiceCallStore::VoiceCallStore(int guardPollMs, int errorDisplayMs, QObject *parent)
    : QObject(parent)
{
    m_guardTimer.setInterval(guardPollMs);
    connect(&m_guardTimer, &QTimer::timeout, this, [this]() {
        if ((!active() && !m_reconcilePending) || m_startInFlight) {
            m_guardTimer.stop();
            return;
        }
        requestSnapshot();
    });

    m_errorTimer.setSingleShot(true);
    m_errorTimer.setInterval(errorDisplayMs);
    connect(&m_errorTimer, &QTimer::timeout, this, [this]() {
        if (!m_errorText.isEmpty()) {
            clearTransientError();
            emit stateChanged();
        }
    });
}

void VoiceCallStore::setChinese(bool zh)
{
    if (m_isZh == zh)
        return;
    m_isZh = zh;
    if (m_hasLastError && !m_errorText.isEmpty()) {
        m_errorText = formatError(m_lastErrorStatus, m_lastErrorReason, m_lastErrorIsStop);
        emit stateChanged();
    }
}

void VoiceCallStore::issueStop(const QString &runId)
{
    m_pendingStops.append(PendingStop{stopPathFor(runId), runId, m_generation});
    emit stopRequested(runId);
}

bool VoiceCallStore::takePendingStop(const QString &path, PendingStop *out)
{
    for (int i = 0; i < m_pendingStops.size(); ++i) {
        if (m_pendingStops.at(i).path == path) {
            if (out)
                *out = m_pendingStops.at(i);
            m_pendingStops.removeAt(i);
            return true;
        }
    }
    return false;
}

void VoiceCallStore::requestSnapshot()
{
    if (m_snapshotInFlight || m_startInFlight)
        return;
    m_snapshotGeneration = m_generation;
    m_snapshotRevision = m_stateRevision;
    m_snapshotLinkRevision = m_linkRevision;
    m_endedDuringSnapshot.clear();
    m_snapshotInFlight = true;
    emit statusRequested();
}

void VoiceCallStore::startCall()
{
    if (active() || m_startInFlight || !m_pendingStops.isEmpty())
        return;

    ++m_generation;
    m_reconcilePending = false;
    m_startInFlight = true;
    m_startPendingGen = m_generation;
    m_startRevision = m_stateRevision;
    m_endedDuringStart.clear();
    m_phase = QStringLiteral("connecting");
    m_runId.clear();
    m_stalled = false;
    m_stalledFromLink = false;
    clearTransientError();
    m_errorTimer.stop();
    qInfo() << "VoiceCallStore: startCall requested";
    emit stateChanged();
    emit startRequested();
}

void VoiceCallStore::stopCall()
{
    if (!active() && !m_startInFlight)
        return;

    const QString stoppedRunId = m_runId;
    const bool startPending = m_startInFlight;
    if (!startPending)
        rememberStoppedRun(stoppedRunId);
    ++m_generation;
    m_reconcilePending = false;
    clearSession();
    clearTransientError();
    m_errorTimer.stop();
    qInfo() << "VoiceCallStore: stopCall requested, runId=" << stoppedRunId;
    emit stateChanged();
    // While /start is still in flight, defer teardown until the start response
    // confirms this request actually created the run (never stop an unverified
    // SSE runId that may belong to another client).
    if (!startPending)
        issueStop(stoppedRunId);
}

void VoiceCallStore::toggleCall()
{
    if (active() || m_startInFlight)
        stopCall();
    else
        startCall();
}

void VoiceCallStore::eventsConnected()
{
    // Any realtime:link recovery during an SSE disconnect was not replayed, so
    // let the reconnect status snapshot settle link health afresh.
    m_stalledFromLink = false;
    requestSnapshot();
}

void VoiceCallStore::eventReceived(const QString &type, const QString &data)
{
    if (type == QLatin1String("realtime:state")) {
        const QJsonObject obj = QJsonDocument::fromJson(data.toUtf8()).object();
        const QString state = obj.value(QLatin1String("state")).toString();
        if (state.isEmpty())
            return;
        const QString runId = obj.value(QLatin1String("runId")).toString();
        const QString reason = obj.value(QLatin1String("reason")).toString();

        if (state == QLatin1String("ended")) {
            if (m_snapshotInFlight && !runId.isEmpty())
                m_endedDuringSnapshot.insert(runId);
            if (!runId.isEmpty() && m_stoppedRunIds.contains(runId)) {
                m_stoppedRunIds.removeAll(runId);
                return;
            }
            if (!runId.isEmpty() && !m_runId.isEmpty() && runId != m_runId)
                return;
            // Retain ended events while a fresh start is dialing without a
            // runId yet so a matching end is applied once /start replies, while
            // unrelated previous runs are still ignored.
            if (m_startInFlight && m_startPendingGen == m_generation && m_runId.isEmpty()) {
                if (!runId.isEmpty())
                    m_endedDuringStart.insert(runId, reason);
                return;
            }
            if (!active())
                return;

            ++m_stateRevision;
            m_reconcilePending = false;
            clearSession();
            if (!reason.isEmpty() && reason != QLatin1String("stopped"))
                setTransientError(0, reason);
            qInfo() << "VoiceCallStore: session ended remotely, reason=" << reason;
            emit stateChanged();
            return;
        }

        if (!runId.isEmpty() && m_stoppedRunIds.contains(runId))
            return;

        // A cancelled start is still in flight; ignore early SSE until the
        // /start reply confirms whether this request actually created the run
        // (avoids tearing down a concurrent session started by another client).
        if (m_startInFlight && m_startPendingGen != m_generation)
            return;

        ++m_stateRevision;
        m_reconcilePending = false;
        const bool newRun = !active() || (!runId.isEmpty() && runId != m_runId);
        const bool changed = newRun || m_phase != state || !m_errorText.isEmpty();
        m_phase = state;
        if (!runId.isEmpty())
            m_runId = runId;
        if (newRun) {
            m_stalled = false;
            m_stalledFromLink = false;
            ++m_linkRevision;
        }
        clearTransientError();
        m_errorTimer.stop();
        if (m_phase != QLatin1String("listening"))
            setInputLevel(0.0);
        if (m_phase != QLatin1String("speaking"))
            setPlaybackLevel(0.0);
        ensureGuardRunning();
        if (changed)
            emit stateChanged();
        return;
    }

    if (type == QLatin1String("realtime:level")) {
        if (!active() || m_stalled)
            return;
        const bool isListening = (m_phase == QLatin1String("listening"));
        const bool isSpeaking = (m_phase == QLatin1String("speaking"));
        if (!isListening && !isSpeaking)
            return;
        const QJsonObject obj = QJsonDocument::fromJson(data.toUtf8()).object();
        const QString runId = obj.value(QLatin1String("runId")).toString();
        if (!m_runId.isEmpty() && !runId.isEmpty() && runId != m_runId)
            return;
        if (!runId.isEmpty() && m_stoppedRunIds.contains(runId))
            return;
        if (isListening)
            setInputLevel(obj.value(QLatin1String("rms01")).toDouble());
        if (isSpeaking && obj.contains(QLatin1String("playbackRms01")))
            setPlaybackLevel(obj.value(QLatin1String("playbackRms01")).toDouble());
        return;
    }

    if (type == QLatin1String("realtime:link")) {
        if (!active())
            return;
        const QJsonObject obj = QJsonDocument::fromJson(data.toUtf8()).object();
        const QString runId = obj.value(QLatin1String("runId")).toString();
        if (!m_runId.isEmpty() && !runId.isEmpty() && runId != m_runId)
            return;
        ++m_linkRevision;
        const bool nextStalled = obj.value(QLatin1String("state")).toString() == QLatin1String("stalled");
        m_stalledFromLink = nextStalled;
        if (nextStalled) {
            setInputLevel(0.0);
            setPlaybackLevel(0.0);
        }
        if (nextStalled != m_stalled) {
            m_stalled = nextStalled;
            emit stateChanged();
        }
    }
}

void VoiceCallStore::responseReceived(const QString &path, int statusCode, const QString &body)
{
    if (path == startPath()) {
        if (!m_startInFlight)
            return;
        m_startInFlight = false;
        const bool cancelled = (m_startPendingGen != m_generation);
        const QJsonObject obj = QJsonDocument::fromJson(body.toUtf8()).object();
        const QString returnedRunId = obj.value(QLatin1String("runId")).toString();
        const bool ok = statusCode >= 200 && statusCode < 300
            && obj.value(QLatin1String("ok")).toBool(true);

        if (cancelled) {
            // Tear down only a run actually created by this cancelled /start
            // (never an `already: true` session owned by another client).
            const bool alreadyRunning = obj.value(QLatin1String("already")).toBool(false);
            if (ok && !alreadyRunning && !returnedRunId.isEmpty()
                && !m_stoppedRunIds.contains(returnedRunId)) {
                rememberStoppedRun(returnedRunId);
                qInfo() << "VoiceCallStore: tearing down cancelled start, runId=" << returnedRunId;
                issueStop(returnedRunId);
            } else if (alreadyRunning) {
                // Another client's live session was already running while our
                // dial was cancelled: refresh status so the handset stays in
                // sync without stopping their call.
                m_reconcilePending = true;
                ensureGuardRunning();
                requestSnapshot();
            }
            m_endedDuringStart.clear();
            return;
        }

        if (!ok) {
            m_endedDuringStart.clear();
            const QString reason = !obj.value(QLatin1String("reason")).toString().isEmpty()
                ? obj.value(QLatin1String("reason")).toString()
                : obj.value(QLatin1String("error")).toString();
            qWarning() << "VoiceCallStore: start failed, status=" << statusCode << "reason=" << reason;
            // If SSE already confirmed a live session while this /start was in
            // flight (e.g. another client started one and our /start got 409),
            // reconcile via /status instead of dropping the live session.
            if (m_stateRevision != m_startRevision && active()) {
                m_reconcilePending = true;
                ensureGuardRunning();
                requestSnapshot();
                return;
            }
            clearSession();
            setTransientError(statusCode, reason);
            emit stateChanged();
            return;
        }

        // If SSE already delivered `ended` for this exact runId before /start
        // replied, honour the end instead of showing a dead call as active.
        if (!returnedRunId.isEmpty() && m_endedDuringStart.contains(returnedRunId)) {
            const QString endReason = m_endedDuringStart.take(returnedRunId);
            m_endedDuringStart.clear();
            clearSession();
            if (!endReason.isEmpty() && endReason != QLatin1String("stopped"))
                setTransientError(0, endReason);
            emit stateChanged();
            return;
        }
        m_endedDuringStart.clear();

        if (!returnedRunId.isEmpty() && m_runId.isEmpty())
            m_runId = returnedRunId;

        if (m_stateRevision == m_startRevision) {
            const QString state = obj.value(QLatin1String("state")).toString();
            const QString mode = obj.value(QLatin1String("mode")).toString();
            m_phase = state.isEmpty() ? QStringLiteral("connecting") : state;
            m_stalled = (mode == QLatin1String("reconnecting"));
        }
        ensureGuardRunning();
        emit stateChanged();
        return;
    }

    if (isStopPath(path)) {
        PendingStop pending;
        if (!takePendingStop(path, &pending))
            return;
        if (statusCode >= 200 && statusCode < 300)
            return;
        // 409 means the backend's active runId no longer matches: keep
        // reconciling until a fresh status snapshot confirms any replacement.
        if (statusCode == 409) {
            m_reconcilePending = true;
            ensureGuardRunning();
            requestSnapshot();
            return;
        }
        const QJsonObject obj = QJsonDocument::fromJson(body.toUtf8()).object();
        const QString reason = obj.value(QLatin1String("error")).toString();
        handleStopFailure(pending, reason.isEmpty() ? QString::number(statusCode) : reason);
        return;
    }

    if (path == statusPath()) {
        if (!m_snapshotInFlight)
            return;
        m_snapshotInFlight = false;
        if (m_startInFlight || statusCode != 200)
            return;
        if (m_snapshotGeneration != m_generation || m_stateRevision != m_snapshotRevision) {
            if (m_reconcilePending)
                requestSnapshot();
            return;
        }

        m_reconcilePending = false;
        const QJsonObject obj = QJsonDocument::fromJson(body.toUtf8()).object();
        const QString mode = obj.value(QLatin1String("mode")).toString();
        const QString state = obj.value(QLatin1String("state")).toString();
        const QString runId = obj.value(QLatin1String("runId")).toString();
        const QString error = obj.value(QLatin1String("error")).toString();
        const bool backendActive = mode == QLatin1String("connecting")
            || mode == QLatin1String("live")
            || mode == QLatin1String("reconnecting");

        if (backendActive) {
            if (!runId.isEmpty()
                && (m_endedDuringSnapshot.contains(runId) || m_stoppedRunIds.contains(runId))) {
                return;
            }
            const bool newRun = !active() || (!runId.isEmpty() && runId != m_runId);
            const QString nextPhase = state.isEmpty() ? QStringLiteral("connecting") : state;
            bool nextStalled = m_stalled;
            if (newRun) {
                nextStalled = (mode == QLatin1String("reconnecting"));
                m_stalledFromLink = false;
            } else if (m_linkRevision == m_snapshotLinkRevision) {
                if (mode == QLatin1String("reconnecting"))
                    nextStalled = true;
                else if (!m_stalledFromLink)
                    nextStalled = false;
            }

            const bool changed = newRun || (m_phase != nextPhase) || (m_stalled != nextStalled);
            m_phase = nextPhase;
            if (!runId.isEmpty())
                m_runId = runId;
            m_stalled = nextStalled;
            if (m_stalled || m_phase != QLatin1String("listening"))
                setInputLevel(0.0);
            if (m_stalled || m_phase != QLatin1String("speaking"))
                setPlaybackLevel(0.0);
            ensureGuardRunning();
            if (changed)
                emit stateChanged();
        } else if (active()) {
            clearSession();
            if (!error.isEmpty() && error != QLatin1String("stopped"))
                setTransientError(0, error);
            emit stateChanged();
        } else if (!m_reconcilePending) {
            m_guardTimer.stop();
        }
        return;
    }
}

void VoiceCallStore::requestFailed(const QString &path, const QString &errorString)
{
    if (path == startPath()) {
        if (!m_startInFlight)
            return;
        m_startInFlight = false;
        m_endedDuringStart.clear();
        const bool cancelled = (m_startPendingGen != m_generation);
        if (!cancelled) {
            qWarning() << "VoiceCallStore: start transport failed:" << errorString;
            clearSession();
            setTransientError(0, errorString);
            emit stateChanged();
        }
        // Ownership of any backend session is unknown after a lost /start reply:
        // reconcile via /status without issuing an unverified /stop.
        m_reconcilePending = true;
        ensureGuardRunning();
        requestSnapshot();
        return;
    }

    if (isStopPath(path)) {
        PendingStop pending;
        if (!takePendingStop(path, &pending))
            return;
        handleStopFailure(pending, errorString);
        return;
    }

    if (path == statusPath())
        m_snapshotInFlight = false;
}

void VoiceCallStore::handleStopFailure(const PendingStop &pending, const QString &reason)
{
    if (pending.generation != m_generation)
        return;

    // Allow backend snapshots/SSE to restore the still-live call and keep the
    // guard timer polling until a fresh status response settles whether the
    // backend microphone actually stopped.
    if (!pending.runId.isEmpty())
        m_stoppedRunIds.removeAll(pending.runId);

    m_reconcilePending = true;
    qWarning() << "VoiceCallStore: stop failed:" << reason;
    setTransientError(0, QString(), true);
    emit stateChanged();
    ensureGuardRunning();
    requestSnapshot();
}

void VoiceCallStore::ensureGuardRunning()
{
    if ((active() || m_reconcilePending) && !m_guardTimer.isActive())
        m_guardTimer.start();
}

void VoiceCallStore::rememberStoppedRun(const QString &runId)
{
    if (runId.isEmpty() || m_stoppedRunIds.contains(runId))
        return;
    m_stoppedRunIds.append(runId);
    while (m_stoppedRunIds.size() > kMaxStoppedRunIds)
        m_stoppedRunIds.removeFirst();
}

void VoiceCallStore::clearSession()
{
    m_phase.clear();
    m_runId.clear();
    m_stalled = false;
    m_stalledFromLink = false;
    setInputLevel(0.0);
    setPlaybackLevel(0.0);
    if (!m_reconcilePending)
        m_guardTimer.stop();
}

void VoiceCallStore::setInputLevel(qreal level)
{
    const qreal clamped = qBound(0.0, level, 1.0);
    if ((clamped == 0.0 && m_inputLevel == 0.0) || qAbs(clamped - m_inputLevel) < 0.005)
        return;
    m_inputLevel = clamped;
    emit inputLevelChanged();
}

void VoiceCallStore::setPlaybackLevel(qreal level)
{
    const qreal clamped = qBound(0.0, level, 1.0);
    if ((clamped == 0.0 && m_playbackLevel == 0.0) || qAbs(clamped - m_playbackLevel) < 0.005)
        return;
    m_playbackLevel = clamped;
    emit playbackLevelChanged();
}

void VoiceCallStore::setTransientError(int statusCode, const QString &reason, bool isStopError)
{
    m_hasLastError = true;
    m_lastErrorIsStop = isStopError;
    m_lastErrorStatus = statusCode;
    m_lastErrorReason = reason;
    m_errorText = formatError(statusCode, reason, isStopError);
    if (!m_errorText.isEmpty())
        m_errorTimer.start();
}

void VoiceCallStore::clearTransientError()
{
    m_errorText.clear();
    m_hasLastError = false;
    m_lastErrorIsStop = false;
    m_lastErrorStatus = 0;
    m_lastErrorReason.clear();
}

QString VoiceCallStore::loc(const char *zh, const char *en) const
{
    return m_isZh ? QString::fromUtf8(zh) : QString::fromUtf8(en);
}

QString VoiceCallStore::formatError(int statusCode, const QString &reason, bool isStopError) const
{
    if (isStopError)
        return loc("挂断失败，请重试", "Failed to hang up, please try again");
    if (statusCode == 401)
        return loc("设备未登录，无法开启语音通话", "Device not signed in; cannot start voice call");
    if (statusCode == 402)
        return loc("云端额度不足，请在电脑端查看用量", "Insufficient cloud credits. Check usage on your computer.");
    if (statusCode == 502)
        return loc("无法连接语音服务，请检查网络后重试", "Cannot reach the voice service. Check your network and retry.");
    if (statusCode == 504)
        return loc("语音连接超时，请检查网络后重试", "Voice connection timed out. Check your network and retry.");
    if (statusCode == 409)
        return loc("音频设备正忙，请稍后再试", "Audio device is busy, please try again later");
    if (reason == QLatin1String("no-realtime-model"))
        return loc("暂无可用的实时语音模型，请稍后重试", "No realtime voice model available. Try again later.");
    if (statusCode == 503)
        return loc("语音服务暂不可用，请稍后重试", "Voice service unavailable. Try again later.");
    if (!reason.isEmpty())
        return loc("语音通话已断开：", "Voice call disconnected: ") + reason;
    return loc("语音连接失败，请重试", "Voice connection failed, please try again");
}
