#include "HomeFeedStore.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>

namespace {
bool isChatHistoryPath(const QString &path)
{
    return path.startsWith(QLatin1String("/chat/history?"));
}
} // namespace

QString HomeFeedStore::chatHistoryPathFor(const QString &sessionId)
{
    return QStringLiteral("/chat/history?sessionId=")
        + QString::fromUtf8(QUrl::toPercentEncoding(sessionId))
        + QStringLiteral("&limit=50");
}

HomeFeedStore::HomeFeedStore(int fallbackPollMs, QObject *parent)
    : QObject(parent)
{
    m_fallbackTimer.setInterval(qMax(1000, fallbackPollMs));
    connect(&m_fallbackTimer, &QTimer::timeout, this, &HomeFeedStore::refreshAll);
}

void HomeFeedStore::start()
{
    if (m_started)
        return;
    m_started = true;
    refreshAll();
    m_fallbackTimer.start();
}

void HomeFeedStore::refreshAll()
{
    requestFeed();
}

void HomeFeedStore::eventsConnected()
{
    if (!m_started)
        return;
    refreshAll();
}

void HomeFeedStore::eventReceived(const QString &type, const QString &data)
{
    if (type == QLatin1String("auth:changed")) {
        const QJsonObject obj = QJsonDocument::fromJson(data.toUtf8()).object();
        const QString nextAccount = obj.value(QLatin1String("accountId")).toString().trimmed();
        handleAccountChanged(nextAccount, true, true);
        return;
    }

    if (type == QLatin1String("home:feed")) {
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(data.toUtf8(), &err);
        if (err.error == QJsonParseError::NoError && doc.isObject()) {
            ++m_feedVersion;
            applyFeedObject(doc.object());
        }
        return;
    }

    if (type == QLatin1String("message:created") && !m_activeChatId.isEmpty()) {
        const QJsonObject obj = QJsonDocument::fromJson(data.toUtf8()).object();
        const QString sid = obj.value(QLatin1String("sessionId")).toString();
        if (sid.isEmpty() || sid == m_activeChatId) {
            if (m_chatHistoryInFlight)
                m_chatHistoryQueued = true;
            else
                dispatchChatHistory();
        }
    }
}

void HomeFeedStore::actOnOffer(const QString &id, const QString &action, const QString &instanceId)
{
    const QString cleanId = id.trimmed();
    const QString cleanAction = action.trimmed();
    const QString cleanInstance = instanceId.trimmed();
    if (cleanId.isEmpty() || m_offerActionInFlight)
        return;
    if (cleanAction != QLatin1String("accept")
        && cleanAction != QLatin1String("useful")
        && cleanAction != QLatin1String("dismiss")) {
        return;
    }

    m_offerActionInFlight = true;
    m_offerActionId = cleanId;
    m_offerActionInstanceId = cleanInstance;
    m_offerActionName = cleanAction;
    m_offerActionEpoch = m_accountEpoch;
    m_offerActionError.clear();
    m_offerActionErrorAction.clear();
    emit offerActionChanged();

    QJsonObject body{
        {QStringLiteral("id"), cleanId},
        {QStringLiteral("action"), cleanAction},
    };
    if (!cleanInstance.isEmpty())
        body.insert(QStringLiteral("instanceId"), cleanInstance);
    emit postRequested(offerActionPath(),
                       QString::fromUtf8(QJsonDocument(body).toJson(QJsonDocument::Compact)));
}

void HomeFeedStore::markHelperNoticeRead(const QString &id)
{
    const QString cleanId = id.trimmed();
    if (cleanId.isEmpty() || !m_noticeBusyId.isEmpty())
        return;

    m_noticeBusyId = cleanId;
    m_pendingReadNotice.clear();
    for (const QVariant &item : m_helperNotices) {
        const QVariantMap map = item.toMap();
        if (map.value(QStringLiteral("id")).toString() == cleanId) {
            m_pendingReadNotice = map;
            break;
        }
    }
    if (m_noticeErrorId == cleanId)
        m_noticeErrorId.clear();
    emit noticeActionChanged();

    const QJsonObject body{{QStringLiteral("id"), cleanId}};
    emit postRequested(helperReadPath(),
                       QString::fromUtf8(QJsonDocument(body).toJson(QJsonDocument::Compact)));
}

void HomeFeedStore::loadChatHistory(const QString &sessionId)
{
    const QString cleanId = sessionId.trimmed();
    if (cleanId.isEmpty())
        return;
    // Coalesce repeated opens while the same session is already loading.
    if (m_activeChatLoading && m_activeChatId == cleanId)
        return;

    ++m_chatHistorySeq;
    m_activeChatId = cleanId;
    m_activeChatPath = chatHistoryPathFor(cleanId);
    m_activeChatMessages.clear();
    m_activeChatLoading = true;
    m_activeChatError.clear();
    emit activeChatChanged();

    if (m_chatHistoryInFlight) {
        // Serialize behind the in-flight fetch so responses can never arrive out of order.
        m_chatHistoryQueued = true;
        return;
    }
    dispatchChatHistory();
}

void HomeFeedStore::clearActiveChat()
{
    if (m_activeChatId.isEmpty() && m_activeChatMessages.isEmpty() && !m_activeChatLoading && m_activeChatError.isEmpty())
        return;
    ++m_chatHistorySeq;
    m_activeChatId.clear();
    m_activeChatPath.clear();
    m_activeChatMessages.clear();
    m_activeChatLoading = false;
    m_activeChatError.clear();
    m_chatHistoryQueued = false;
    emit activeChatChanged();
}

void HomeFeedStore::dispatchChatHistory()
{
    if (m_chatHistoryInFlight || m_activeChatPath.isEmpty())
        return;
    m_chatHistoryInFlight = true;
    m_chatHistoryInFlightPath = m_activeChatPath;
    m_chatHistoryInFlightSeq = m_chatHistorySeq;
    m_chatHistoryQueued = false;
    emit getRequested(m_chatHistoryInFlightPath);
}

void HomeFeedStore::responseReceived(const QString &path, int statusCode, const QString &body)
{
    if (path == feedPath()) {
        m_feedInFlight = false;
        const bool stale = (m_feedRequestVersion != m_feedVersion);
        const bool runQueued = m_feedQueued;
        m_feedQueued = false;
        // Reject poll replies superseded by a newer SSE update or local action ack.
        if (stale) {
            if (runQueued && m_started)
                requestFeed();
            return;
        }
        if (statusCode >= 200 && statusCode < 300) {
            QJsonParseError err;
            const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
            if (err.error == QJsonParseError::NoError && doc.isObject())
                applyFeedObject(doc.object());
        }
        if (runQueued && m_started)
            requestFeed();
        return;
    }

    if (path == offerActionPath()) {
        if (!m_offerActionInFlight)
            return;
        m_offerActionInFlight = false;
        const bool staleAccount = (m_offerActionEpoch != m_accountEpoch);
        const QString reqId = m_offerActionId;
        const QString reqInstanceId = m_offerActionInstanceId;
        const QString reqName = m_offerActionName;
        m_offerActionId.clear();
        m_offerActionInstanceId.clear();
        m_offerActionName.clear();
        if (staleAccount)
            return;
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        const QJsonObject obj = (err.error == QJsonParseError::NoError && doc.isObject())
            ? doc.object() : QJsonObject();
        const bool ok = statusCode >= 200 && statusCode < 300 && obj.value(QLatin1String("ok")).toBool(true);
        const bool sameOffer = (m_offer.value(QStringLiteral("id")).toString() == reqId)
            && (reqInstanceId.isEmpty()
                || m_offer.value(QStringLiteral("instanceId")).toString() == reqInstanceId);
        if (ok) {
            ++m_feedVersion;
            m_offerActionError.clear();
            m_offerActionErrorAction.clear();
            if (sameOffer && (reqName == QLatin1String("useful") || reqName == QLatin1String("dismiss"))) {
                m_offer.clear();
                emit feedChanged();
            } else if (sameOffer && reqName == QLatin1String("accept")) {
                const QString prevStatus = m_offer.value(QStringLiteral("status")).toString();
                const QString nextStatus = obj.value(QLatin1String("status")).toString(QStringLiteral("submitted"));
                const bool transitioningToSubmitted = (nextStatus == QLatin1String("submitted"))
                    && (prevStatus != QLatin1String("submitted"));
                m_offer.insert(QStringLiteral("status"), nextStatus);
                if (transitioningToSubmitted)
                    m_offer.remove(QStringLiteral("primaryLabel"));
                if (nextStatus != prevStatus)
                    m_offer.remove(QStringLiteral("statusDetail"));
                const QString sid = obj.value(QLatin1String("sessionId")).toString();
                if (!sid.isEmpty())
                    m_offer.insert(QStringLiteral("sessionId"), sid);
                emit feedChanged();
            }
        } else if (sameOffer) {
            const QString msg = obj.value(QLatin1String("error")).toString();
            m_offerActionError = msg.isEmpty() ? QStringLiteral("HTTP %1").arg(statusCode) : msg;
            m_offerActionErrorAction = reqName;
        }
        emit offerActionChanged();
        return;
    }

    if (path == helperReadPath()) {
        if (m_noticeBusyId.isEmpty())
            return;
        const QString targetId = m_noticeBusyId;
        const QVariantMap pendingNotice = m_pendingReadNotice;
        m_noticeBusyId.clear();
        m_pendingReadNotice.clear();
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        const QJsonObject obj = (err.error == QJsonParseError::NoError && doc.isObject())
            ? doc.object() : QJsonObject();
        const bool ok = statusCode >= 200 && statusCode < 300 && obj.value(QLatin1String("ok")).toBool(true);
        if (ok) {
            ++m_feedVersion;
            m_noticeErrorId.clear();
            QVariantList remaining;
            QVariantMap readNotice = pendingNotice;
            for (const QVariant &item : m_helperNotices) {
                const QVariantMap map = item.toMap();
                if (map.value(QStringLiteral("id")).toString() != targetId) {
                    remaining.append(item);
                } else {
                    readNotice = map;
                }
            }
            const bool listChanged = (remaining != m_helperNotices);
            const qint64 readTs = readNotice.value(QStringLiteral("createdAtMs")).toLongLong();
            const qint64 existingTs = m_lastReadNotice.value(QStringLiteral("createdAtMs")).toLongLong();
            const bool shouldPromoteRead = !readNotice.isEmpty()
                && (m_lastReadNotice.isEmpty() || readTs >= existingTs);
            const bool lastReadChanged = shouldPromoteRead && (readNotice != m_lastReadNotice);
            if (listChanged || lastReadChanged) {
                m_helperNotices = std::move(remaining);
                if (shouldPromoteRead)
                    m_lastReadNotice = std::move(readNotice);
                emit feedChanged();
            }
        } else {
            m_noticeErrorId = targetId;
        }
        emit noticeActionChanged();
        return;
    }

    if (isChatHistoryPath(path)) {
        if (!m_chatHistoryInFlight || path != m_chatHistoryInFlightPath)
            return;
        m_chatHistoryInFlight = false;
        m_chatHistoryInFlightPath.clear();
        const bool stale = m_activeChatId.isEmpty()
            || path != m_activeChatPath
            || m_chatHistoryInFlightSeq != m_chatHistorySeq;
        const bool runQueued = m_chatHistoryQueued;
        m_chatHistoryQueued = false;
        if (stale) {
            if (runQueued && !m_activeChatPath.isEmpty())
                dispatchChatHistory();
            return;
        }
        if (statusCode < 200 || statusCode >= 300) {
            if (runQueued && !m_activeChatPath.isEmpty()) {
                dispatchChatHistory();
                return;
            }
            m_activeChatLoading = false;
            m_activeChatError = QStringLiteral("HTTP %1").arg(statusCode);
            emit activeChatChanged();
            return;
        }
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        if (err.error != QJsonParseError::NoError || !doc.isObject()) {
            if (runQueued && !m_activeChatPath.isEmpty()) {
                dispatchChatHistory();
                return;
            }
            m_activeChatLoading = false;
            m_activeChatError = QStringLiteral("Invalid JSON");
            emit activeChatChanged();
            return;
        }
        m_activeChatLoading = false;
        applyChatHistoryObject(doc.object());
        if (runQueued && !m_activeChatPath.isEmpty())
            dispatchChatHistory();
    }
}

void HomeFeedStore::requestFailed(const QString &path, const QString &errorString)
{
    if (path == feedPath()) {
        m_feedInFlight = false;
        const bool runQueued = m_feedQueued;
        m_feedQueued = false;
        if (runQueued && m_started)
            requestFeed();
        return;
    }
    if (path == offerActionPath()) {
        if (!m_offerActionInFlight)
            return;
        m_offerActionInFlight = false;
        const bool staleAccount = (m_offerActionEpoch != m_accountEpoch);
        const QString reqId = m_offerActionId;
        const QString reqInstanceId = m_offerActionInstanceId;
        const QString reqName = m_offerActionName;
        m_offerActionId.clear();
        m_offerActionInstanceId.clear();
        m_offerActionName.clear();
        if (staleAccount)
            return;
        const bool sameOffer = (m_offer.value(QStringLiteral("id")).toString() == reqId)
            && (reqInstanceId.isEmpty()
                || m_offer.value(QStringLiteral("instanceId")).toString() == reqInstanceId);
        if (sameOffer) {
            m_offerActionError = errorString.isEmpty() ? QStringLiteral("request_failed") : errorString;
            m_offerActionErrorAction = reqName;
        }
        emit offerActionChanged();
        return;
    }
    if (path == helperReadPath()) {
        if (m_noticeBusyId.isEmpty())
            return;
        m_noticeErrorId = m_noticeBusyId;
        m_noticeBusyId.clear();
        m_pendingReadNotice.clear();
        emit noticeActionChanged();
        return;
    }
    if (isChatHistoryPath(path)) {
        if (!m_chatHistoryInFlight || path != m_chatHistoryInFlightPath)
            return;
        m_chatHistoryInFlight = false;
        m_chatHistoryInFlightPath.clear();
        const bool stale = m_activeChatId.isEmpty()
            || path != m_activeChatPath
            || m_chatHistoryInFlightSeq != m_chatHistorySeq;
        const bool runQueued = m_chatHistoryQueued;
        m_chatHistoryQueued = false;
        if (runQueued && !m_activeChatPath.isEmpty()) {
            dispatchChatHistory();
            return;
        }
        if (!stale) {
            m_activeChatLoading = false;
            m_activeChatError = errorString.isEmpty() ? QStringLiteral("request_failed") : errorString;
            emit activeChatChanged();
        }
    }
}

void HomeFeedStore::handleAccountChanged(const QString &nextAccountId, bool clearFeedNow, bool refreshFeedNow)
{
    const bool changed = !m_hasAccountId || (nextAccountId != m_accountId);
    m_accountId = nextAccountId;
    m_hasAccountId = true;
    if (!changed) {
        if (refreshFeedNow && m_started) {
            ++m_feedVersion;
            requestFeed();
        }
        return;
    }

    const bool wasPending = offerActionPending();
    ++m_accountEpoch;
    m_pendingReadNotice.clear();
    // Keep m_offerActionInFlight intact so no concurrent POST can race on the same endpoint;
    // incrementing m_accountEpoch hides the old spinner and discards its late reply.
    if (wasPending || !m_offerActionError.isEmpty()) {
        m_offerActionError.clear();
        m_offerActionErrorAction.clear();
        emit offerActionChanged();
    }

    if (clearFeedNow) {
        m_offer.clear();
        m_drafts.clear();
        m_topReadyDraft.clear();
        m_helperNotices.clear();
        m_nextSchedule.clear();
        m_lastReadNotice.clear();
        m_hasHelpers = false;
        m_helperPresenceKnown = false;
        emit feedChanged();
        if (!m_noticeErrorId.isEmpty()) {
            m_noticeErrorId.clear();
            emit noticeActionChanged();
        }
    } else {
        m_lastReadNotice.clear();
    }

    clearActiveChat();
    if (m_started && refreshFeedNow) {
        ++m_feedVersion;
        requestFeed();
    }
}

void HomeFeedStore::requestFeed()
{
    if (m_feedInFlight) {
        m_feedQueued = true;
        return;
    }
    m_feedInFlight = true;
    m_feedQueued = false;
    m_feedRequestVersion = m_feedVersion;
    emit getRequested(feedPath());
}

void HomeFeedStore::applyFeedObject(const QJsonObject &obj)
{
    const QString prevAccountId = m_accountId;
    if (obj.contains(QLatin1String("accountId"))) {
        const QString nextAccount = obj.value(QLatin1String("accountId")).toString().trimmed();
        if (m_hasAccountId && nextAccount != m_accountId) {
            handleAccountChanged(nextAccount, false, false);
        } else if (!m_hasAccountId) {
            m_accountId = nextAccount;
            m_hasAccountId = true;
            if (!m_activeChatId.isEmpty())
                clearActiveChat();
        }
    }

    QVariantMap nextOffer;
    const QJsonValue offerVal = obj.value(QLatin1String("offer"));
    if (offerVal.isObject()) {
        const QJsonObject o = offerVal.toObject();
        const QString id = o.value(QLatin1String("id")).toString().trimmed();
        const QString title = o.value(QLatin1String("title")).toString().trimmed();
        if (!id.isEmpty() && !title.isEmpty()) {
            nextOffer.insert(QStringLiteral("id"), id);
            nextOffer.insert(QStringLiteral("instanceId"), o.value(QLatin1String("instanceId")).toString().trimmed());
            nextOffer.insert(QStringLiteral("source"), o.value(QLatin1String("source")).toString(QStringLiteral("workflow")).trimmed());
            nextOffer.insert(QStringLiteral("title"), title);
            nextOffer.insert(QStringLiteral("body"), o.value(QLatin1String("body")).toString().trimmed());
            nextOffer.insert(QStringLiteral("rationale"), o.value(QLatin1String("rationale")).toString().trimmed());
            nextOffer.insert(QStringLiteral("actionType"), o.value(QLatin1String("actionType")).toString().trimmed());
            nextOffer.insert(QStringLiteral("recipient"), o.value(QLatin1String("recipient")).toString().trimmed());
            nextOffer.insert(QStringLiteral("primaryLabel"), o.value(QLatin1String("primaryLabel")).toString().trimmed());
            nextOffer.insert(QStringLiteral("dismissLabel"), o.value(QLatin1String("dismissLabel")).toString().trimmed());
            nextOffer.insert(QStringLiteral("localExecution"), o.value(QLatin1String("localExecution")).toBool(false));
            nextOffer.insert(QStringLiteral("status"), o.value(QLatin1String("status")).toString(QStringLiteral("offer")));
            nextOffer.insert(QStringLiteral("statusDetail"), o.value(QLatin1String("statusDetail")).toString().trimmed());
            nextOffer.insert(QStringLiteral("sessionId"), o.value(QLatin1String("sessionId")).toString().trimmed());
            nextOffer.insert(QStringLiteral("updatedAtMs"), parseTimestampMs(o.value(QLatin1String("updatedAt"))));
        }
    }

    QVariantList nextDrafts;
    QVariantMap nextTopReady;
    qint64 bestReadyStamp = -1;
    const QJsonArray draftArr = obj.value(QLatin1String("drafts")).toArray();
    for (const QJsonValue &val : draftArr) {
        if (!val.isObject())
            continue;
        const QJsonObject d = val.toObject();
        const QString id = d.value(QLatin1String("id")).toString().trimmed();
        const QString state = d.value(QLatin1String("state")).toString().trimmed().toLower();
        if (id.isEmpty())
            continue;
        const QString draftText = d.value(QLatin1String("draft")).toString().trimmed();
        const QString fileName = d.value(QLatin1String("fileName")).toString().trimmed();
        const qint64 receivedAt = parseTimestampMs(d.value(QLatin1String("receivedAt")));
        const qint64 updatedAt = parseTimestampMs(d.value(QLatin1String("updatedAt")));
        const qint64 stamp = updatedAt > 0 ? updatedAt : receivedAt;

        QVariantMap row;
        row.insert(QStringLiteral("id"), id);
        row.insert(QStringLiteral("app"), d.value(QLatin1String("app")).toString().trimmed());
        row.insert(QStringLiteral("label"), d.value(QLatin1String("label")).toString().trimmed());
        row.insert(QStringLiteral("message"), d.value(QLatin1String("message")).toString().trimmed());
        row.insert(QStringLiteral("draft"), draftText);
        row.insert(QStringLiteral("fileName"), fileName);
        row.insert(QStringLiteral("taskTitle"), d.value(QLatin1String("taskTitle")).toString().trimmed());
        row.insert(QStringLiteral("state"), state);
        row.insert(QStringLiteral("stampMs"), stamp);
        nextDrafts.append(row);

        if (state == QLatin1String("ready") && (!draftText.isEmpty() || !fileName.isEmpty()) && stamp >= bestReadyStamp) {
            bestReadyStamp = stamp;
            nextTopReady = row;
        }
    }

    auto parseNoticeObject = [](const QJsonObject &n) -> QVariantMap {
        const QString id = n.value(QLatin1String("id")).toString().trimmed();
        const QString title = n.value(QLatin1String("title")).toString().trimmed();
        if (id.isEmpty() || title.isEmpty())
            return QVariantMap();
        QVariantMap row;
        row.insert(QStringLiteral("id"), id);
        row.insert(QStringLiteral("helperId"), n.value(QLatin1String("helperId")).toString().trimmed());
        row.insert(QStringLiteral("source"), n.value(QLatin1String("source")).toString().trimmed());
        row.insert(QStringLiteral("title"), title);
        row.insert(QStringLiteral("body"), n.value(QLatin1String("body")).toString().trimmed());
        row.insert(QStringLiteral("createdAtMs"), parseTimestampMs(n.value(QLatin1String("createdAt"))));
        return row;
    };

    QVariantList nextNotices;
    const QJsonArray noticeArr = obj.value(QLatin1String("helperNotices")).toArray();
    for (const QJsonValue &val : noticeArr) {
        if (!val.isObject())
            continue;
        const QVariantMap row = parseNoticeObject(val.toObject());
        if (!row.isEmpty())
            nextNotices.append(row);
    }

    const bool signedOut = m_hasAccountId && m_accountId.isEmpty();

    QVariantMap nextScheduleMap;
    if (!signedOut && obj.value(QLatin1String("nextSchedule")).isObject()) {
        const QJsonObject sched = obj.value(QLatin1String("nextSchedule")).toObject();
        const QString schedTitle = sched.value(QLatin1String("title")).toString().trimmed();
        const qint64 nextRunAtMs = parseTimestampMs(sched.value(QLatin1String("nextRunAt")));
        if (!schedTitle.isEmpty() && nextRunAtMs > 0) {
            nextScheduleMap.insert(QStringLiteral("id"), sched.value(QLatin1String("id")).toString().trimmed());
            nextScheduleMap.insert(QStringLiteral("title"), schedTitle);
            nextScheduleMap.insert(QStringLiteral("nextRunAtMs"), nextRunAtMs);
        }
    }

    QVariantMap nextLastReadMap;
    if (!signedOut) {
        if (obj.contains(QLatin1String("lastReadNotice"))) {
            if (obj.value(QLatin1String("lastReadNotice")).isObject())
                nextLastReadMap = parseNoticeObject(obj.value(QLatin1String("lastReadNotice")).toObject());
        } else if (nextNotices.isEmpty()) {
            // Backward compatibility with older device backends that omit `lastReadNotice`:
            // keep the current account's locally captured read notice until unread arrives.
            nextLastReadMap = m_lastReadNotice;
        }
    }

    const QJsonValue hasHelpersVal = obj.value(QLatin1String("hasHelpers"));
    bool nextHelperPresenceKnown = false;
    bool nextHasHelpers = false;
    if (!signedOut) {
        if (hasHelpersVal.isBool()) {
            nextHelperPresenceKnown = true;
            nextHasHelpers = hasHelpersVal.toBool();
        } else if (!nextNotices.isEmpty()) {
            nextHelperPresenceKnown = true;
            nextHasHelpers = true;
        }
    }
    const QJsonValue connectedVal = obj.value(QLatin1String("desktopConnected"));
    const bool nextConnectedKnown = connectedVal.isBool();
    const bool nextConnected = nextConnectedKnown ? connectedVal.toBool() : false;
    const bool offerChanged = (nextOffer != m_offer);
    const bool changed = offerChanged
        || (m_accountId != prevAccountId)
        || (nextDrafts != m_drafts)
        || (nextTopReady != m_topReadyDraft)
        || (nextNotices != m_helperNotices)
        || (nextScheduleMap != m_nextSchedule)
        || (nextLastReadMap != m_lastReadNotice)
        || (nextHasHelpers != m_hasHelpers)
        || (nextHelperPresenceKnown != m_helperPresenceKnown)
        || (nextConnected != m_desktopConnected)
        || (nextConnectedKnown != m_desktopConnectionKnown);

    if (offerChanged
        && (nextOffer.value(QStringLiteral("id")) != m_offer.value(QStringLiteral("id"))
            || nextOffer.value(QStringLiteral("instanceId")) != m_offer.value(QStringLiteral("instanceId")))) {
        if (!m_offerActionError.isEmpty()) {
            m_offerActionError.clear();
            m_offerActionErrorAction.clear();
            emit offerActionChanged();
        }
    }

    m_offer = std::move(nextOffer);
    m_drafts = std::move(nextDrafts);
    m_topReadyDraft = std::move(nextTopReady);
    m_helperNotices = std::move(nextNotices);
    m_nextSchedule = std::move(nextScheduleMap);
    m_lastReadNotice = std::move(nextLastReadMap);
    m_hasHelpers = nextHasHelpers;
    m_helperPresenceKnown = nextHelperPresenceKnown;
    m_desktopConnected = nextConnected;
    m_desktopConnectionKnown = nextConnectedKnown;

    if (changed)
        emit feedChanged();
}

void HomeFeedStore::applyChatHistoryObject(const QJsonObject &obj)
{
    QJsonArray arr;
    const QJsonValue dataVal = obj.value(QLatin1String("data"));
    if (dataVal.isArray())
        arr = dataVal.toArray();
    else if (dataVal.isObject() && dataVal.toObject().value(QLatin1String("messages")).isArray())
        arr = dataVal.toObject().value(QLatin1String("messages")).toArray();
    else if (obj.value(QLatin1String("messages")).isArray())
        arr = obj.value(QLatin1String("messages")).toArray();

    QVariantList messages;
    for (const QJsonValue &val : arr) {
        if (!val.isObject())
            continue;
        const QJsonObject m = val.toObject();
        const QString role = m.value(QLatin1String("role")).toString().trimmed();
        if ((role != QLatin1String("user") && role != QLatin1String("assistant"))
            || m.value(QLatin1String("injected")).toBool(false)) {
            continue;
        }
        QString turnRole = role;
        QString content = m.value(QLatin1String("content")).toString().trimmed();
        if (content.isEmpty())
            continue;
        if (content.startsWith(QLatin1Char('{'))) {
            QJsonParseError ctrlErr;
            const QJsonDocument ctrlDoc = QJsonDocument::fromJson(content.toUtf8(), &ctrlErr);
            if (ctrlErr.error == QJsonParseError::NoError && ctrlDoc.isObject()) {
                const QJsonObject ctrl = ctrlDoc.object();
                const QString ctrlType = ctrl.value(QLatin1String("type")).toString();
                if (ctrlType == QLatin1String("confirmation_response") && role == QLatin1String("user")) {
                    if (ctrl.value(QLatin1String("cancelledByChatCancel")).toBool(false))
                        continue;
                    const QString answer = ctrl.value(QLatin1String("answerDisplay")).toString().trimmed();
                    const QString fallback = ctrl.value(QLatin1String("answer")).toString().trimmed();
                    const QString decision = ctrl.value(QLatin1String("decision")).toString().trimmed();
                    content = !answer.isEmpty() ? answer : (!fallback.isEmpty() ? fallback : decision);
                    if (content.isEmpty())
                        continue;
                } else if (ctrlType == QLatin1String("confirmation_request") && role == QLatin1String("assistant")) {
                    QStringList prompts;
                    const QJsonArray questions = ctrl.value(QLatin1String("questions")).toArray();
                    for (const QJsonValue &qVal : questions) {
                        const QString q = qVal.toObject().value(QLatin1String("question")).toString().trimmed();
                        if (!q.isEmpty())
                            prompts.append(q);
                    }
                    QString note;
                    const QJsonArray toolCalls = ctrl.value(QLatin1String("toolCalls")).toArray();
                    for (const QJsonValue &tcVal : toolCalls) {
                        const QString n = tcVal.toObject().value(QLatin1String("input")).toObject()
                            .value(QLatin1String("note")).toString().trimmed();
                        if (!n.isEmpty()) {
                            note = n;
                            break;
                        }
                    }
                    if (!prompts.isEmpty())
                        content = prompts.join(QStringLiteral("\n"));
                    else if (!note.isEmpty())
                        content = note;
                    else
                        content = ctrl.value(QLatin1String("message")).toString().trimmed();
                    if (content.isEmpty())
                        continue;
                } else if (ctrlType == QLatin1String("system_notice")) {
                    turnRole = QStringLiteral("system");
                    const QString title = ctrl.value(QLatin1String("title")).toString().trimmed();
                    const QString body = ctrl.value(QLatin1String("body")).toString().trimmed();
                    const QString fallback = ctrl.value(QLatin1String("content")).toString().trimmed();
                    const QString detail = !body.isEmpty() ? body : fallback;
                    if (!title.isEmpty() && !detail.isEmpty() && detail != title)
                        content = title + QStringLiteral("\n") + detail;
                    else if (!title.isEmpty())
                        content = title;
                    else
                        content = detail;
                    if (content.isEmpty())
                        continue;
                }
            }
        }
        if (turnRole == QLatin1String("assistant"))
            content = stripThinkingTags(content);
        if (content.isEmpty())
            continue;
        QVariantMap turn;
        turn.insert(QStringLiteral("role"), turnRole);
        turn.insert(QStringLiteral("content"), content);
        messages.append(turn);
    }

    m_activeChatMessages = std::move(messages);
    m_activeChatError.clear();
    emit activeChatChanged();
}

qint64 HomeFeedStore::parseTimestampMs(const QJsonValue &val)
{
    if (val.isDouble()) {
        const double d = val.toDouble();
        return (d > 0.0 && d <= 8640000000000000.0) ? static_cast<qint64>(d) : 0;
    }
    if (val.isString()) {
        QString s = val.toString().trimmed();
        if (s.isEmpty())
            return 0;
        bool ok = false;
        const qint64 n = s.toLongLong(&ok);
        if (ok && n > 0)
            return n;
        if (!s.contains(QLatin1Char('T')) && s.contains(QLatin1Char(' '))) {
            s.replace(QLatin1Char(' '), QLatin1Char('T'));
            s += QLatin1Char('Z');
        }
        const QDateTime dt = QDateTime::fromString(s, Qt::ISODateWithMs);
        if (dt.isValid())
            return dt.toMSecsSinceEpoch();
        const QDateTime dt2 = QDateTime::fromString(s, Qt::ISODate);
        return dt2.isValid() ? dt2.toMSecsSinceEpoch() : 0;
    }
    return 0;
}

QString HomeFeedStore::stripThinkingTags(const QString &text)
{
    static const QRegularExpression kThinkRe(
        QStringLiteral("<think(?:ing)?(?:\\s[^>]*)?>[\\s\\S]*?</think(?:ing)?>"),
        QRegularExpression::CaseInsensitiveOption);
    QString out = text;
    out.remove(kThinkRe);
    return out.trimmed();
}
