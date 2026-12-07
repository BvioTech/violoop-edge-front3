#include "StressStore.h"

#include <QJsonDocument>
#include <QJsonValue>

namespace {

QString parseEndReason(const QString &raw)
{
    if (raw == QLatin1String("stopped"))
        return QStringLiteral("stopped");
    if (raw == QLatin1String("interrupted"))
        return QStringLiteral("interrupted");
    return QStringLiteral("unknown");
}

QString extractErrorMessage(int statusCode, const QString &body)
{
    const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8());
    if (doc.isObject()) {
        const QString err = doc.object().value(QLatin1String("error")).toString().trimmed();
        if (!err.isEmpty())
            return QStringLiteral("HTTP %1: %2").arg(statusCode).arg(err);
    }
    return QStringLiteral("HTTP %1").arg(statusCode);
}

bool isOurPath(const QString &path)
{
    return path == StressStore::agingStartPath()
        || path == StressStore::agingStatusPath()
        || path == StressStore::agingStopPath()
        || path == StressStore::stressStartPath()
        || path == StressStore::stressStatusPath()
        || path == StressStore::stressStopPath();
}

} // namespace

StressStore::StressStore(int pollMs, QObject *parent)
    : QObject(parent)
{
    m_pollTimer.setInterval(qMax(500, pollMs));
    connect(&m_pollTimer, &QTimer::timeout, this, &StressStore::pollOnce);
}

QString StressStore::formatElapsed(qint64 ms)
{
    if (ms < 0)
        return QString();
    const qint64 totalSec = ms / 1000;
    const qint64 h = totalSec / 3600;
    const qint64 m = (totalSec % 3600) / 60;
    const qint64 s = totalSec % 60;
    if (h > 0) {
        return QStringLiteral("%1:%2:%3")
            .arg(h)
            .arg(m, 2, 10, QLatin1Char('0'))
            .arg(s, 2, 10, QLatin1Char('0'));
    }
    return QStringLiteral("%1:%2")
        .arg(m)
        .arg(s, 2, 10, QLatin1Char('0'));
}

bool StressStore::endedLater(const ParsedStatus &a, const ParsedStatus &b)
{
    if (!a.hasRecord || a.endedAtMs <= 0)
        return false;
    if (!b.hasRecord || b.endedAtMs <= 0)
        return true;
    return a.endedAtMs > b.endedAtMs;
}

StressStore::ParsedStatus StressStore::parseStatus(const QString &body)
{
    ParsedStatus out;
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return out;

    const QJsonObject root = doc.object();
    out.valid = true;
    out.running = root.value(QLatin1String("running")).toBool(false);
    out.prettyJson = QString::fromUtf8(doc.toJson(QJsonDocument::Indented));

    // Idle `/status` carries `lastRun`, while `/stop` inlines the same fields
    // at top level with `endReason`. Normalize both onto one snapshot source.
    QJsonObject snap = root;
    bool terminal = false;
    if (!out.running) {
        if (root.value(QLatin1String("lastRun")).isObject()) {
            snap = root.value(QLatin1String("lastRun")).toObject();
            terminal = true;
        } else if (root.contains(QLatin1String("endReason")) && !root.value(QLatin1String("endReason")).isNull()) {
            terminal = true;
        }
    }

    out.hasRecord = terminal;
    out.runId = snap.value(QLatin1String("runId")).toString();
    if (out.runId.isEmpty())
        out.runId = root.value(QLatin1String("runId")).toString();
    if (terminal) {
        out.rawEndReason = snap.value(QLatin1String("endReason")).toString();
        out.endReason = parseEndReason(out.rawEndReason);
        if (snap.value(QLatin1String("endedAt")).isDouble())
            out.endedAtMs = static_cast<qint64>(snap.value(QLatin1String("endedAt")).toDouble());
        out.endedAtApprox = snap.value(QLatin1String("endedAtApprox")).toBool(false);
    }

    if (snap.value(QLatin1String("elapsedMs")).isDouble())
        out.elapsedMs = static_cast<qint64>(snap.value(QLatin1String("elapsedMs")).toDouble());
    if (snap.value(QLatin1String("socTempC")).isDouble()) {
        out.hasSocTemp = true;
        out.socTempC = snap.value(QLatin1String("socTempC")).toDouble();
    }
    if (snap.value(QLatin1String("socTempCMax")).isDouble()) {
        out.hasSocTempMax = true;
        out.socTempCMax = snap.value(QLatin1String("socTempCMax")).toDouble();
    }

    static const QList<QPair<QLatin1String, QString>> kSubs = {
        {QLatin1String("cpu"), QStringLiteral("CPU")},
        {QLatin1String("io"), QStringLiteral("IO")},
        {QLatin1String("npu"), QStringLiteral("NPU")},
        {QLatin1String("audio"), QStringLiteral("Audio")},
    };

    bool anyActiveSub = false;
    bool allHealthy = true;
    for (const auto &entry : kSubs) {
        const QJsonValue val = snap.value(entry.first);
        if (!val.isObject())
            continue;
        const QJsonObject sub = val.toObject();
        const bool alive = sub.value(QLatin1String("alive")).toBool(false);
        const int restarts = sub.value(QLatin1String("restarts")).toInt(0);
        const int errors = sub.value(QLatin1String("errors")).toInt(0);
        const bool missing = sub.value(QLatin1String("missing")).toBool(false);
        if (!missing)
            anyActiveSub = true;
        const QString rawErr = sub.value(QLatin1String("error")).toString();
        const QString firstErr = sub.value(QLatin1String("firstError")).toString();
        const QString subErr = !rawErr.isEmpty() ? rawErr
            : !firstErr.isEmpty() ? firstErr
            : (errors > 0 ? QStringLiteral("%1 error(s)").arg(errors) : QString());
        const bool finishedClean = missing || (restarts == 0 && errors == 0 && subErr.isEmpty());
        const bool liveClean = missing || (alive && restarts == 0 && errors == 0 && subErr.isEmpty());

        if (terminal ? !finishedClean : !liveClean)
            allHealthy = false;

        QVariantMap row;
        row.insert(QStringLiteral("name"), entry.second);
        row.insert(QStringLiteral("alive"), alive);
        row.insert(QStringLiteral("restarts"), restarts);
        row.insert(QStringLiteral("errors"), errors);
        row.insert(QStringLiteral("missing"), missing);
        row.insert(QStringLiteral("error"), subErr);
        row.insert(QStringLiteral("terminal"), terminal);
        row.insert(QStringLiteral("finishedClean"), finishedClean);
        out.subsystems.append(row);
    }

    if (out.running) {
        out.ok = anyActiveSub && allHealthy;
    } else if (terminal) {
        out.ok = (out.endReason == QLatin1String("stopped")) && anyActiveSub && allHealthy;
    } else {
        out.ok = false;
    }

    return out;
}

void StressStore::requestStatus(const QString &path)
{
    if (path == agingStatusPath()) {
        if (m_agingStatusInFlight) {
            m_agingStatusQueued = true;
            return;
        }
        m_agingStatusInFlight = true;
        m_agingStatusDiscard = false;
        m_agingStatusQueued = false;
        emit getRequested(path);
        return;
    }
    if (path == stressStatusPath()) {
        if (m_stressStatusInFlight) {
            m_stressStatusQueued = true;
            return;
        }
        m_stressStatusInFlight = true;
        m_stressStatusDiscard = false;
        m_stressStatusQueued = false;
        emit getRequested(path);
        return;
    }
    emit getRequested(path);
}

void StressStore::invalidateStatusRequests()
{
    if (m_agingStatusInFlight)
        m_agingStatusDiscard = true;
    m_agingStatusQueued = false;
    if (m_stressStatusInFlight)
        m_stressStatusDiscard = true;
    m_stressStatusQueued = false;
}

bool StressStore::consumeStatusReply(const QString &path)
{
    if (path == agingStatusPath()) {
        m_agingStatusInFlight = false;
        const bool discard = m_agingStatusDiscard;
        m_agingStatusDiscard = false;
        const bool queued = m_agingStatusQueued;
        m_agingStatusQueued = false;
        if (queued)
            requestStatus(agingStatusPath());
        return !discard;
    }
    if (path == stressStatusPath()) {
        m_stressStatusInFlight = false;
        const bool discard = m_stressStatusDiscard;
        m_stressStatusDiscard = false;
        const bool queued = m_stressStatusQueued;
        m_stressStatusQueued = false;
        if (queued)
            requestStatus(stressStatusPath());
        return !discard;
    }
    return true;
}

bool StressStore::hasLiveStatusRequest(const QString &path) const
{
    if (path == agingStatusPath())
        return (m_agingStatusInFlight && !m_agingStatusDiscard) || m_agingStatusQueued;
    if (path == stressStatusPath())
        return (m_stressStatusInFlight && !m_stressStatusDiscard) || m_stressStatusQueued;
    return false;
}

void StressStore::startProbe()
{
    invalidateStatusRequests();
    m_probeStage = ProbeStage::WaitingAging;
    m_agingProbe = ParsedStatus{};
    m_agingProbeUncertain = false;
    emit stateChanged();
    requestStatus(agingStatusPath());
}

void StressStore::loadInitial()
{
    m_activePage = true;
    m_errorText.clear();
    if (m_starting || m_stopping)
        return;
    startProbe();
}

void StressStore::startAging()
{
    if (m_running || m_starting || m_stopping || probing())
        return;
    m_activePage = true;
    m_pollTimer.stop();
    invalidateStatusRequests();
    m_starting = true;
    m_pendingKey = QStringLiteral("aging");
    m_pendingAging = true;
    m_errorText.clear();
    m_cardVerdicts.remove(m_pendingKey);
    emit stateChanged();
    emit postRequested(agingStartPath(), QStringLiteral("{}"));
}

void StressStore::startStress(const QString &key, const QString &bodyJson)
{
    if (m_running || m_starting || m_stopping || probing() || key.isEmpty())
        return;
    m_activePage = true;
    m_pollTimer.stop();
    invalidateStatusRequests();
    m_starting = true;
    m_pendingKey = key;
    m_pendingAging = false;
    m_errorText.clear();
    m_cardVerdicts.remove(key);
    emit stateChanged();
    emit postRequested(stressStartPath(), bodyJson);
}

void StressStore::stop()
{
    if (!m_running || m_stopping || probing())
        return;
    m_pollTimer.stop();
    invalidateStatusRequests();
    m_stopping = true;
    m_errorText.clear();
    emit stateChanged();
    emit postRequested(m_runningAging ? agingStopPath() : stressStopPath(), QStringLiteral("{}"));
}

void StressStore::deactivate()
{
    m_activePage = false;
    m_probeStage = ProbeStage::Idle;
    m_pollTimer.stop();
    invalidateStatusRequests();
}

void StressStore::pollOnce()
{
    if (!m_activePage || !m_running || m_starting || m_stopping) {
        if (!m_activePage || !m_running)
            m_pollTimer.stop();
        return;
    }
    const QString path = m_runningAging ? agingStatusPath() : stressStatusPath();
    if (hasLiveStatusRequest(path))
        return;
    requestStatus(path);
}

void StressStore::responseReceived(const QString &path, int statusCode, const QString &body)
{
    if (!isOurPath(path))
        return;

    if (path == agingStartPath() || path == stressStartPath()) {
        if (!m_starting)
            return;
        if (statusCode < 200 || statusCode >= 300) {
            handleStartError(extractErrorMessage(statusCode, body), statusCode == 409);
            return;
        }
        m_starting = false;
        m_running = true;
        m_runningKey = m_pendingKey;
        m_runningAging = m_pendingAging;
        const QJsonObject startObj = QJsonDocument::fromJson(body.toUtf8()).object();
        m_runningId = startObj.value(QLatin1String("runId")).toString();
        m_pendingKey.clear();
        m_errorText.clear();
        emit stateChanged();
        pollOnce();
        if (m_activePage)
            m_pollTimer.start();
        return;
    }

    if (path == agingStopPath() || path == stressStopPath()) {
        if (!m_stopping)
            return;
        if (statusCode < 200 || statusCode >= 300) {
            handleStopError(extractErrorMessage(statusCode, body));
            return;
        }
        m_stopping = false;
        const ParsedStatus parsed = parseStatus(body);
        if (!parsed.valid) {
            handleStopError(QStringLiteral("Invalid stop response"));
            return;
        }
        applyParsedStatus(parsed, true, true);
        return;
    }

    // Status GET replies (/aging/status or /stress/status).
    if (!consumeStatusReply(path))
        return;

    if (m_probeStage == ProbeStage::WaitingAging && path == agingStatusPath()) {
        if (statusCode >= 200 && statusCode < 300) {
            const ParsedStatus parsed = parseStatus(body);
            if (parsed.valid && parsed.running) {
                m_probeStage = ProbeStage::Idle;
                if (!m_runningAging)
                    m_runningKey.clear();
                m_runningAging = true;
                applyParsedStatus(parsed, false, false);
                if (m_activePage)
                    m_pollTimer.start();
                return;
            }
            m_agingProbe = parsed;
            if (!parsed.valid)
                m_agingProbeUncertain = true;
        } else if (statusCode != 404) {
            // Non-404 aging failure: if we were already tracking an aging run,
            // keep it and resume polling instead of mislabeling its CPU load as
            // a standalone stress run.
            if (m_running && m_runningAging) {
                m_probeStage = ProbeStage::Idle;
                m_errorText = extractErrorMessage(statusCode, body);
                if (m_activePage)
                    m_pollTimer.start();
                emit stateChanged();
                return;
            }
            m_agingProbeUncertain = true;
        }
        m_probeStage = ProbeStage::WaitingStress;
        requestStatus(stressStatusPath());
        return;
    }

    if (m_probeStage == ProbeStage::WaitingStress && path == stressStatusPath()) {
        m_probeStage = ProbeStage::Idle;
        ParsedStatus stressParsed;
        if (statusCode >= 200 && statusCode < 300)
            stressParsed = parseStatus(body);
        if (stressParsed.valid && stressParsed.running) {
            // Aging runs its CPU load through the same stress backend: if
            // /aging/status failed unexpectedly, do not mislabel it standalone
            // (sending /stress/stop would leave aging audio/LED running).
            if (m_agingProbeUncertain) {
                m_errorText = QStringLiteral("Aging status unavailable; unable to verify run owner");
                emit stateChanged();
                return;
            }
            if (m_runningAging) {
                m_runningKey.clear();
                m_runningId.clear();
            }
            m_runningAging = false;
            applyParsedStatus(stressParsed, false, false);
            if (m_activePage)
                m_pollTimer.start();
            return;
        }
        // If /stress/status itself failed while we were tracking an active
        // stress run, keep the tracked run and resume polling instead of
        // overwriting it with an idle aging history record.
        if (!stressParsed.valid && m_running && !m_runningAging) {
            m_errorText = extractErrorMessage(statusCode, body);
            if (m_activePage)
                m_pollTimer.start();
            emit stateChanged();
            return;
        }
        // Neither endpoint is running: attribute a card verdict only if the
        // returned history record matches our tracked runId verbatim.
        const ParsedStatus *chosen = nullptr;
        if (stressParsed.valid && (!m_agingProbe.valid || endedLater(stressParsed, m_agingProbe)))
            chosen = &stressParsed;
        else if (m_agingProbe.valid)
            chosen = &m_agingProbe;
        if (chosen) {
            const bool exactTrackedRun =
                !m_runningId.isEmpty() && !chosen->runId.isEmpty() && chosen->runId == m_runningId;
            if (!exactTrackedRun) {
                m_runningKey.clear();
                m_runningId.clear();
            }
            m_runningAging = false;
            applyParsedStatus(*chosen, false, exactTrackedRun);
        } else {
            m_runningKey.clear();
            m_runningId.clear();
            emit stateChanged();
        }
        return;
    }

    // Regular 2s polling while running.
    if (!m_running || m_starting || m_stopping)
        return;
    const QString expectedStatus = m_runningAging ? agingStatusPath() : stressStatusPath();
    if (path != expectedStatus)
        return;
    if (statusCode < 200 || statusCode >= 300) {
        m_errorText = extractErrorMessage(statusCode, body);
        emit stateChanged();
        return;
    }
    const ParsedStatus parsed = parseStatus(body);
    if (!parsed.valid)
        return;
    applyParsedStatus(parsed, false, true);
}

void StressStore::requestFailed(const QString &path, const QString &errorString)
{
    if (!isOurPath(path))
        return;
    if (path == agingStartPath() || path == stressStartPath()) {
        if (m_starting)
            handleStartError(errorString);
        return;
    }
    if (path == agingStopPath() || path == stressStopPath()) {
        if (m_stopping)
            handleStopError(errorString);
        return;
    }
    if (!consumeStatusReply(path))
        return;
    if (m_probeStage == ProbeStage::WaitingAging && path == agingStatusPath()) {
        if (m_running && m_runningAging) {
            m_probeStage = ProbeStage::Idle;
            m_errorText = errorString;
            if (m_activePage)
                m_pollTimer.start();
            emit stateChanged();
            return;
        }
        m_agingProbeUncertain = true;
        m_probeStage = ProbeStage::WaitingStress;
        requestStatus(stressStatusPath());
        return;
    }
    if (m_probeStage == ProbeStage::WaitingStress && path == stressStatusPath()) {
        m_probeStage = ProbeStage::Idle;
        if (m_running && !m_runningAging) {
            m_errorText = errorString;
            if (m_activePage)
                m_pollTimer.start();
            emit stateChanged();
            return;
        }
        m_runningKey.clear();
        m_runningId.clear();
        if (m_agingProbe.valid)
            applyParsedStatus(m_agingProbe, false, false);
        else
            emit stateChanged();
        return;
    }
    if (m_running && !m_starting && !m_stopping) {
        m_errorText = errorString;
        emit stateChanged();
    }
}

void StressStore::applyParsedStatus(const ParsedStatus &parsed, bool fromStop, bool allowCardVerdict)
{
    const bool wasRunning = m_running;
    m_hasStatus = true;
    m_running = parsed.running;
    m_hasRecord = parsed.hasRecord;
    m_statusOk = parsed.ok;
    m_endReason = parsed.endReason;
    m_rawEndReason = parsed.rawEndReason;
    m_elapsedText = formatElapsed(parsed.elapsedMs);
    m_endedAtMs = parsed.endedAtMs;
    m_endedAtApprox = parsed.endedAtApprox;
    m_socTempText = parsed.hasSocTemp ? QString::number(parsed.socTempC, 'f', 1) + QStringLiteral(" °C") : QString();
    m_socTempMaxText = parsed.hasSocTempMax ? QString::number(parsed.socTempCMax, 'f', 1) + QStringLiteral(" °C") : QString();
    m_subsystems = parsed.subsystems;
    m_rawJson = parsed.prettyJson;
    m_errorText.clear();

    if (m_running && m_runningId.isEmpty() && !parsed.runId.isEmpty())
        m_runningId = parsed.runId;

    if (!m_running && (wasRunning || fromStop)) {
        const bool idMatches = m_runningId.isEmpty() || parsed.runId.isEmpty() || parsed.runId == m_runningId;
        if (allowCardVerdict && idMatches && !m_runningKey.isEmpty()) {
            m_cardVerdicts.insert(m_runningKey,
                                  (parsed.hasRecord && parsed.ok) ? QStringLiteral("ok") : QStringLiteral("error"));
        }
        m_runningKey.clear();
        m_runningId.clear();
        m_pollTimer.stop();
    }
    emit stateChanged();
}

void StressStore::handleStartError(const QString &message, bool conflict)
{
    m_starting = false;
    m_errorText = message;
    if (!m_pendingKey.isEmpty()) {
        if (!conflict)
            m_cardVerdicts.insert(m_pendingKey, QStringLiteral("error"));
        m_pendingKey.clear();
    }
    emit stateChanged();
    if (conflict && m_activePage)
        startProbe();
}

void StressStore::handleStopError(const QString &message)
{
    m_stopping = false;
    m_errorText = message;
    if (!m_runningKey.isEmpty())
        m_cardVerdicts.insert(m_runningKey, QStringLiteral("error"));
    if (m_activePage && m_running)
        m_pollTimer.start();
    emit stateChanged();
}
