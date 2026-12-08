#include "HomeFeedStore.h"

#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>

#include <algorithm>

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

    m_chatDebounceTimer.setSingleShot(true);
    m_chatDebounceTimer.setInterval(250);
    connect(&m_chatDebounceTimer, &QTimer::timeout, this, &HomeFeedStore::requestSessions);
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
    requestSessions();
}

void HomeFeedStore::refreshChats()
{
    requestSessions();
}

void HomeFeedStore::eventsConnected()
{
    if (!m_started)
        return;
    refreshAll();
}

void HomeFeedStore::eventReceived(const QString &type, const QString &data)
{
    if (type == QLatin1String("home:feed")) {
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(data.toUtf8(), &err);
        if (err.error == QJsonParseError::NoError && doc.isObject()) {
            ++m_feedVersion;
            applyFeedObject(doc.object());
        }
        return;
    }

    if (type == QLatin1String("session:created")
        || type == QLatin1String("session:updated")
        || type == QLatin1String("session:deleted")
        || type == QLatin1String("session:titleUpdated")
        || type == QLatin1String("message:created")) {
        if (m_started)
            m_chatDebounceTimer.start();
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
}

void HomeFeedStore::actOnOffer(const QString &id, const QString &action, const QString &instanceId)
{
    const QString cleanId = id.trimmed();
    const QString cleanAction = action.trimmed();
    const QString cleanInstance = instanceId.trimmed();
    if (cleanId.isEmpty() || m_offerActionPending)
        return;
    if (cleanAction != QLatin1String("accept")
        && cleanAction != QLatin1String("useful")
        && cleanAction != QLatin1String("dismiss")) {
        return;
    }

    m_offerActionPending = true;
    m_offerActionId = cleanId;
    m_offerActionInstanceId = cleanInstance;
    m_offerActionName = cleanAction;
    m_offerActionError.clear();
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
    m_chatHistoryQueued = false;
    emit getRequested(m_chatHistoryInFlightPath);
}

void HomeFeedStore::responseReceived(const QString &path, int statusCode, const QString &body)
{
    if (path == feedPath()) {
        m_feedInFlight = false;
        // Reject poll replies superseded by a newer SSE update or local action ack.
        if (m_feedRequestVersion != m_feedVersion)
            return;
        if (statusCode < 200 || statusCode >= 300)
            return;
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        if (err.error == QJsonParseError::NoError && doc.isObject())
            applyFeedObject(doc.object());
        return;
    }

    if (path == sessionListPath()) {
        m_sessionsInFlight = false;
        const bool runQueued = m_sessionsQueued;
        m_sessionsQueued = false;
        if (statusCode < 200 || statusCode >= 300) {
            m_chatsLoaded = true;
            m_chatsError = QStringLiteral("HTTP %1").arg(statusCode);
            emit chatsChanged();
            if (runQueued)
                requestSessions();
            return;
        }
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        if (err.error != QJsonParseError::NoError || !doc.isObject()) {
            m_chatsLoaded = true;
            m_chatsError = QStringLiteral("Invalid JSON");
            emit chatsChanged();
            if (runQueued)
                requestSessions();
            return;
        }
        applySessionsObject(doc.object());
        if (runQueued)
            requestSessions();
        return;
    }

    if (path == offerActionPath()) {
        if (!m_offerActionPending)
            return;
        m_offerActionPending = false;
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        const QJsonObject obj = (err.error == QJsonParseError::NoError && doc.isObject())
            ? doc.object() : QJsonObject();
        const bool ok = statusCode >= 200 && statusCode < 300 && obj.value(QLatin1String("ok")).toBool(true);
        const bool sameOffer = (m_offer.value(QStringLiteral("id")).toString() == m_offerActionId)
            && (m_offerActionInstanceId.isEmpty()
                || m_offer.value(QStringLiteral("instanceId")).toString() == m_offerActionInstanceId);
        if (ok) {
            ++m_feedVersion;
            m_offerActionError.clear();
            if (sameOffer && (m_offerActionName == QLatin1String("useful") || m_offerActionName == QLatin1String("dismiss"))) {
                m_offer.clear();
                emit feedChanged();
            } else if (sameOffer && m_offerActionName == QLatin1String("accept")) {
                m_offer.insert(QStringLiteral("status"),
                               obj.value(QLatin1String("status")).toString(QStringLiteral("submitted")));
                const QString sid = obj.value(QLatin1String("sessionId")).toString();
                if (!sid.isEmpty())
                    m_offer.insert(QStringLiteral("sessionId"), sid);
                emit feedChanged();
            }
        } else if (sameOffer) {
            const QString msg = obj.value(QLatin1String("error")).toString();
            m_offerActionError = msg.isEmpty() ? QStringLiteral("HTTP %1").arg(statusCode) : msg;
        }
        m_offerActionId.clear();
        m_offerActionInstanceId.clear();
        m_offerActionName.clear();
        emit offerActionChanged();
        return;
    }

    if (path == helperReadPath()) {
        if (m_noticeBusyId.isEmpty())
            return;
        const QString targetId = m_noticeBusyId;
        m_noticeBusyId.clear();
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        const QJsonObject obj = (err.error == QJsonParseError::NoError && doc.isObject())
            ? doc.object() : QJsonObject();
        const bool ok = statusCode >= 200 && statusCode < 300 && obj.value(QLatin1String("ok")).toBool(true);
        if (ok) {
            ++m_feedVersion;
            m_noticeErrorId.clear();
            QVariantList remaining;
            for (const QVariant &item : m_helperNotices) {
                if (item.toMap().value(QStringLiteral("id")).toString() != targetId)
                    remaining.append(item);
            }
            if (remaining != m_helperNotices) {
                m_helperNotices = std::move(remaining);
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
        if (m_chatHistoryQueued && !m_activeChatPath.isEmpty()) {
            dispatchChatHistory();
            return;
        }
        if (m_activeChatId.isEmpty() || path != m_activeChatPath)
            return;
        m_activeChatLoading = false;
        if (statusCode < 200 || statusCode >= 300) {
            m_activeChatError = QStringLiteral("HTTP %1").arg(statusCode);
            emit activeChatChanged();
            return;
        }
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        if (err.error != QJsonParseError::NoError || !doc.isObject()) {
            m_activeChatError = QStringLiteral("Invalid JSON");
            emit activeChatChanged();
            return;
        }
        applyChatHistoryObject(doc.object());
    }
}

void HomeFeedStore::requestFailed(const QString &path, const QString &errorString)
{
    if (path == feedPath()) {
        m_feedInFlight = false;
        return;
    }
    if (path == sessionListPath()) {
        m_sessionsInFlight = false;
        const bool runQueued = m_sessionsQueued;
        m_sessionsQueued = false;
        m_chatsLoaded = true;
        m_chatsError = errorString;
        emit chatsChanged();
        if (runQueued)
            requestSessions();
        return;
    }
    if (path == offerActionPath()) {
        if (!m_offerActionPending)
            return;
        m_offerActionPending = false;
        const bool sameOffer = (m_offer.value(QStringLiteral("id")).toString() == m_offerActionId)
            && (m_offerActionInstanceId.isEmpty()
                || m_offer.value(QStringLiteral("instanceId")).toString() == m_offerActionInstanceId);
        if (sameOffer)
            m_offerActionError = errorString.isEmpty() ? QStringLiteral("request_failed") : errorString;
        m_offerActionId.clear();
        m_offerActionInstanceId.clear();
        m_offerActionName.clear();
        emit offerActionChanged();
        return;
    }
    if (path == helperReadPath()) {
        if (m_noticeBusyId.isEmpty())
            return;
        m_noticeErrorId = m_noticeBusyId;
        m_noticeBusyId.clear();
        emit noticeActionChanged();
        return;
    }
    if (isChatHistoryPath(path)) {
        if (!m_chatHistoryInFlight || path != m_chatHistoryInFlightPath)
            return;
        m_chatHistoryInFlight = false;
        m_chatHistoryInFlightPath.clear();
        if (m_chatHistoryQueued && !m_activeChatPath.isEmpty()) {
            dispatchChatHistory();
            return;
        }
        if (!m_activeChatId.isEmpty() && path == m_activeChatPath) {
            m_activeChatLoading = false;
            m_activeChatError = errorString.isEmpty() ? QStringLiteral("request_failed") : errorString;
            emit activeChatChanged();
        }
    }
}

void HomeFeedStore::requestFeed()
{
    if (m_feedInFlight)
        return;
    m_feedInFlight = true;
    m_feedRequestVersion = m_feedVersion;
    emit getRequested(feedPath());
}

void HomeFeedStore::requestSessions()
{
    if (m_sessionsInFlight) {
        m_sessionsQueued = true;
        return;
    }
    m_sessionsInFlight = true;
    m_sessionsQueued = false;
    emit getRequested(sessionListPath());
}

void HomeFeedStore::applyFeedObject(const QJsonObject &obj)
{
    QVariantMap nextOffer;
    const QJsonValue offerVal = obj.value(QLatin1String("offer"));
    if (offerVal.isObject()) {
        const QJsonObject o = offerVal.toObject();
        const QString id = o.value(QLatin1String("id")).toString().trimmed();
        const QString title = o.value(QLatin1String("title")).toString().trimmed();
        if (!id.isEmpty() && !title.isEmpty()) {
            nextOffer.insert(QStringLiteral("id"), id);
            nextOffer.insert(QStringLiteral("instanceId"), o.value(QLatin1String("instanceId")).toString().trimmed());
            nextOffer.insert(QStringLiteral("title"), title);
            nextOffer.insert(QStringLiteral("body"), o.value(QLatin1String("body")).toString().trimmed());
            nextOffer.insert(QStringLiteral("rationale"), o.value(QLatin1String("rationale")).toString().trimmed());
            nextOffer.insert(QStringLiteral("actionType"), o.value(QLatin1String("actionType")).toString().trimmed());
            nextOffer.insert(QStringLiteral("recipient"), o.value(QLatin1String("recipient")).toString().trimmed());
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

    QVariantList nextNotices;
    const QJsonArray noticeArr = obj.value(QLatin1String("helperNotices")).toArray();
    for (const QJsonValue &val : noticeArr) {
        if (!val.isObject())
            continue;
        const QJsonObject n = val.toObject();
        const QString id = n.value(QLatin1String("id")).toString().trimmed();
        const QString title = n.value(QLatin1String("title")).toString().trimmed();
        if (id.isEmpty() || title.isEmpty())
            continue;
        QVariantMap row;
        row.insert(QStringLiteral("id"), id);
        row.insert(QStringLiteral("helperId"), n.value(QLatin1String("helperId")).toString().trimmed());
        row.insert(QStringLiteral("source"), n.value(QLatin1String("source")).toString().trimmed());
        row.insert(QStringLiteral("title"), title);
        row.insert(QStringLiteral("body"), n.value(QLatin1String("body")).toString().trimmed());
        row.insert(QStringLiteral("createdAtMs"), parseTimestampMs(n.value(QLatin1String("createdAt"))));
        nextNotices.append(row);
    }

    const bool nextConnected = obj.value(QLatin1String("desktopConnected")).toBool(m_desktopConnected);
    const bool offerChanged = (nextOffer != m_offer);
    const bool changed = offerChanged
        || (nextDrafts != m_drafts)
        || (nextTopReady != m_topReadyDraft)
        || (nextNotices != m_helperNotices)
        || (nextConnected != m_desktopConnected);

    if (offerChanged
        && (nextOffer.value(QStringLiteral("id")) != m_offer.value(QStringLiteral("id"))
            || nextOffer.value(QStringLiteral("instanceId")) != m_offer.value(QStringLiteral("instanceId")))) {
        if (!m_offerActionError.isEmpty()) {
            m_offerActionError.clear();
            emit offerActionChanged();
        }
    }

    m_offer = std::move(nextOffer);
    m_drafts = std::move(nextDrafts);
    m_topReadyDraft = std::move(nextTopReady);
    m_helperNotices = std::move(nextNotices);
    m_desktopConnected = nextConnected;

    if (changed)
        emit feedChanged();
}

void HomeFeedStore::applySessionsObject(const QJsonObject &obj)
{
    QJsonArray arr;
    const QJsonValue dataVal = obj.value(QLatin1String("data"));
    if (dataVal.isArray()) {
        arr = dataVal.toArray();
    } else if (dataVal.isObject() && dataVal.toObject().value(QLatin1String("sessions")).isArray()) {
        arr = dataVal.toObject().value(QLatin1String("sessions")).toArray();
    } else if (obj.value(QLatin1String("sessions")).isArray()) {
        arr = obj.value(QLatin1String("sessions")).toArray();
    }

    QVariantList rows;
    rows.reserve(arr.size());
    for (const QJsonValue &val : arr) {
        if (!val.isObject())
            continue;
        const QJsonObject s = val.toObject();
        const QString id = s.value(QLatin1String("id")).toString().trimmed();
        if (id.isEmpty())
            continue;
        const qint64 updatedMs = parseTimestampMs(s.value(QLatin1String("updatedAt")));
        const qint64 createdMs = parseTimestampMs(s.value(QLatin1String("createdAt")));
        QVariantMap row;
        row.insert(QStringLiteral("id"), id);
        row.insert(QStringLiteral("title"), s.value(QLatin1String("title")).toString().trimmed());
        row.insert(QStringLiteral("updatedAtMs"), updatedMs > 0 ? updatedMs : createdMs);
        rows.append(row);
    }

    std::stable_sort(rows.begin(), rows.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap().value(QStringLiteral("updatedAtMs")).toLongLong()
            > b.toMap().value(QStringLiteral("updatedAtMs")).toLongLong();
    });
    if (rows.size() > 6)
        rows = rows.mid(0, 6);

    const bool changed = (rows != m_recentChats) || !m_chatsLoaded || !m_chatsError.isEmpty();
    m_recentChats = std::move(rows);
    m_chatsLoaded = true;
    m_chatsError.clear();
    if (changed)
        emit chatsChanged();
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
        QString content = m.value(QLatin1String("content")).toString().trimmed();
        if (content.isEmpty())
            continue;
        if (role == QLatin1String("assistant"))
            content = stripThinkingTags(content);
        if (content.isEmpty())
            continue;
        QVariantMap turn;
        turn.insert(QStringLiteral("role"), role);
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
