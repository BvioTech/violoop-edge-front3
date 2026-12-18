#include "PromptStore.h"

#include <QDateTime>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonValue>
#include <QStringList>

namespace {

// Resolved keygen prompts linger so the outcome can be read before they go.
constexpr int kKeygenLingerMs = 2500;

QVariantMap basePrompt(const QString &id, const QString &tone)
{
    QVariantMap prompt;
    prompt.insert(QStringLiteral("id"), id);
    prompt.insert(QStringLiteral("tone"), tone);
    prompt.insert(QStringLiteral("title"), QString());
    prompt.insert(QStringLiteral("body"), QString());
    prompt.insert(QStringLiteral("bodyMaxLines"), 2);
    prompt.insert(QStringLiteral("summary"), QString());
    prompt.insert(QStringLiteral("summaryIcon"), QString());
    prompt.insert(QStringLiteral("countdownTo"), QVariant::fromValue<qint64>(0));
    prompt.insert(QStringLiteral("attachments"), QStringList());
    prompt.insert(QStringLiteral("actions"), QVariantList());
    prompt.insert(QStringLiteral("timeoutSec"), -1);
    prompt.insert(QStringLiteral("dismissible"), true);
    prompt.insert(QStringLiteral("mascot"), false);
    prompt.insert(QStringLiteral("expanded"), false);
    return prompt;
}

QVariantMap action(const QString &id, const QString &label, bool primary)
{
    QVariantMap a;
    a.insert(QStringLiteral("id"), id);
    a.insert(QStringLiteral("label"), label);
    a.insert(QStringLiteral("primary"), primary);
    return a;
}

// A toast is the only prompt that closes itself, and it is the only one whose
// lifetime the device dictates (`durationSec`, null = sticky).
int timeoutFromEvent(const QJsonObject &event)
{
    const QJsonValue duration = event.value(QLatin1String("durationSec"));
    if (!duration.isDouble())
        return -1;
    return duration.toInt();
}

} // namespace

PromptStore::PromptStore(QObject *parent)
    : QObject(parent)
{
    m_keygenLinger.setSingleShot(true);
    m_keygenLinger.setInterval(kKeygenLingerMs);
    connect(&m_keygenLinger, &QTimer::timeout, this, [this]() {
        if (m_keygen.isEmpty())
            return;
        m_keygenMode = KeygenMode::None;
        m_keygen.clear();
        emit keygenChanged();
    });

    m_ambientTimer.setSingleShot(true);
    connect(&m_ambientTimer, &QTimer::timeout, this, [this]() {
        if (!m_ambient.isEmpty())
            clearAmbient();
    });
}

void PromptStore::setChinese(bool zh)
{
    if (m_chinese == zh)
        return;
    m_chinese = zh;

    if (!m_authorization.isEmpty()) {
        m_authorization.insert(QStringLiteral("title"), loc("需要授权", "Authorization required"));
        if (!m_authHasCustomDesc) {
            m_authorization.insert(
                QStringLiteral("summary"),
                loc("有一项操作待你在设备上授权", "An action is waiting for your authorization"));
        }
        const QString context = m_authorization.value(QStringLiteral("context")).toString();
        if (!context.isEmpty()) {
            m_authorization.insert(
                QStringLiteral("actions"),
                QVariantList{action(QStringLiteral("decline"), loc("拒绝", "DECLINE"), false)});
        }
        emit authorizationChanged();
    }

    if (!m_keygen.isEmpty()) {
        m_keygen.insert(QStringLiteral("title"), loc("生成设备密钥", "Generate device key"));
        if (m_keygenMode == KeygenMode::Open && !m_keygenHasCustomDesc) {
            m_keygen.insert(QStringLiteral("summary"),
                            loc("请到设备前按下按钮", "Press the button on the device"));
        } else if (m_keygenMode == KeygenMode::Resolved) {
            m_keygen.insert(
                QStringLiteral("summary"),
                m_keygenResolveReason == QLatin1String("timeout") ? loc("超时未按，已取消", "Timed out, cancelled")
                : m_keygenResolveReason == QLatin1String("error") ? loc("操作失败", "Operation failed")
                                                                  : loc("已结束", "Ended"));
        }
        emit keygenChanged();
    }

    if (!m_ambient.isEmpty() && m_ambientFactoryReset) {
        if (m_factoryResetState == QLatin1String("armed")) {
            m_ambient.insert(QStringLiteral("title"), loc("恢复出厂已就绪", "Factory reset ready"));
            m_ambient.insert(
                QStringLiteral("body"),
                loc("请拔掉设备电源后重新插上，下次上电将执行擦除并恢复出厂。请勿使用软件重启。",
                    "Unplug and reconnect power to erase and restore factory defaults. Do not use a software reboot."));
        } else if (m_factoryResetState == QLatin1String("failed")) {
            m_ambient.insert(QStringLiteral("title"), loc("恢复出厂失败", "Factory reset failed"));
            if (!m_factoryResetHasCustomReason) {
                m_ambient.insert(QStringLiteral("body"),
                                 loc("未提供失败原因", "No failure reason provided"));
            }
        } else {
            m_ambient.insert(QStringLiteral("title"), loc("恢复出厂未确认", "Factory reset unconfirmed"));
            m_ambient.insert(
                QStringLiteral("body"),
                loc("未在时限内收到执行回执，复位可能仍会晚到生效；可稍后拔插电源观察，或重试。",
                    "No confirmation receipt arrived in time; the reset may still apply on next power cycle, or retry."));
        }
        emit ambientChanged();
    }
}

QString PromptStore::loc(const char *zh, const char *en) const
{
    return QString::fromUtf8(m_chinese ? zh : en);
}

void PromptStore::dismiss(const QString &id)
{
    if (m_ambient.isEmpty())
        return;
    // A timer or a scrim tap from the prompt that was just replaced must not
    // take down its successor.
    const QString current = m_ambient.value(QStringLiteral("id")).toString();
    if (!id.isEmpty() && current != id)
        return;
    clearAmbient();
}

void PromptStore::activate(const QString &actionId)
{
    if (actionId == QLatin1String("decline") && !m_authorization.isEmpty()) {
        rejectAuthorization();
        return;
    }
    // Every other action (done / approve / a dev preview's buttons) only
    // closes the ambient drawer: approving an armed request is the physical
    // button press, which has no local-HTTP path.
    if (!m_ambient.isEmpty())
        dismiss(m_ambient.value(QStringLiteral("id")).toString());
}

void PromptStore::rejectAuthorization()
{
    if (m_authorization.isEmpty())
        return;
    const QString context = m_authorization.value(QStringLiteral("context")).toString();
    if (context.isEmpty())
        return;
    // Keep the prompt up until the answer says the request is gone: a failed
    // reject must not leave it armed with nothing on screen to say so.
    m_rejectingContext = context;
    emit rejectWanted(context);
}

void PromptStore::eventReceived(const QString &type, const QString &data)
{
    const QJsonObject event = QJsonDocument::fromJson(data.toUtf8()).object();
    if (event.isEmpty())
        return;
    if (type == QLatin1String("notification"))
        applyNotification(event);
    else if (type == QLatin1String("factory-reset:result"))
        applyFactoryReset(event);
}

void PromptStore::applyNotification(const QJsonObject &event)
{
    const QString kind = event.value(QLatin1String("kind")).toString();
    if (kind == QLatin1String("generic"))
        applyGeneric(event);
    else if (kind == QLatin1String("keygen"))
        applyKeygen(event);
    else if (kind == QLatin1String("authorization"))
        applyAuthorization(event);
    // An unknown kind is a newer physical-presence op: it needs its own
    // wording rather than borrowing the keygen drawer's.
}

void PromptStore::applyGeneric(const QJsonObject &event)
{
    const QString notifId = event.value(QLatin1String("notifId")).toString();
    const bool open = event.value(QLatin1String("state")).toString() == QLatin1String("open");

    if (!open) {
        // Retraction pairs by notifId, so a toast that was replaced by a
        // newer one is not taken down by the older one's dismiss.
        if (!notifId.isEmpty() && notifId == m_ambientNotifId)
            clearAmbient();
        return;
    }

    const QJsonObject data = event.value(QLatin1String("data")).toObject();
    QVariantMap prompt = basePrompt(
        notifId.isEmpty() ? QStringLiteral("generic:%1").arg(++m_seq) : notifId,
        QStringLiteral("info"));
    prompt.insert(QStringLiteral("title"), data.value(QLatin1String("title")).toString());
    prompt.insert(QStringLiteral("body"), data.value(QLatin1String("content")).toString());
    prompt.insert(QStringLiteral("timeoutSec"), timeoutFromEvent(event));
    prompt.insert(QStringLiteral("mascot"), true);
    // The hub can attach actions, but the kiosk has no channel to report an
    // action back to the device, and a button that does nothing is worse than
    // no button (edge-front2's NotificationStore does the same).
    m_ambientFactoryReset = false;
    setAmbient(prompt, notifId);
}

void PromptStore::applyKeygen(const QJsonObject &event)
{
    m_keygenLinger.stop();
    const bool open = event.value(QLatin1String("state")).toString() == QLatin1String("open");
    const QJsonObject data = event.value(QLatin1String("data")).toObject();
    const QString notifId = event.value(QLatin1String("notifId")).toString();

    if (open) {
        QVariantMap prompt = basePrompt(
            notifId.isEmpty() ? QStringLiteral("sign.keygen") : notifId,
            QStringLiteral("alert"));
        prompt.insert(QStringLiteral("title"), loc("生成设备密钥", "Generate device key"));
        const QString description = data.value(QLatin1String("description")).toString();
        prompt.insert(QStringLiteral("summary"),
                      description.isEmpty() ? loc("请到设备前按下按钮", "Press the button on the device") : description);
        prompt.insert(QStringLiteral("summaryIcon"), QStringLiteral("touch"));
        prompt.insert(QStringLiteral("countdownTo"),
                      QVariant::fromValue<qint64>(
                          static_cast<qint64>(event.value(QLatin1String("expiresAt")).toDouble())));
        // Resolved by the physical button; hiding it locally would not cancel
        // the pending key generation.
        prompt.insert(QStringLiteral("dismissible"), false);
        m_keygenMode = KeygenMode::Open;
        m_keygenHasCustomDesc = !description.isEmpty();
        m_keygenResolveReason.clear();
        m_keygen = prompt;
        emit keygenChanged();
        return;
    }

    if (m_keygen.isEmpty())
        return;

    const QString reason = data.value(QLatin1String("reason")).toString();
    if (reason == QLatin1String("ok")) {
        m_keygenMode = KeygenMode::None;
        m_keygen.clear();
        emit keygenChanged();
        return;
    }

    // Timeout / error: show the outcome for a moment, then let it go.
    QVariantMap resolved = basePrompt(m_keygen.value(QStringLiteral("id")).toString(),
                                      QStringLiteral("alert"));
    resolved.insert(QStringLiteral("title"), loc("生成设备密钥", "Generate device key"));
    resolved.insert(QStringLiteral("summary"),
                    reason == QLatin1String("timeout") ? loc("超时未按，已取消", "Timed out, cancelled")
                    : reason == QLatin1String("error") ? loc("操作失败", "Operation failed")
                                                       : loc("已结束", "Ended"));
    resolved.insert(QStringLiteral("summaryIcon"), QStringLiteral("info"));
    resolved.insert(QStringLiteral("dismissible"), false);
    m_keygenMode = KeygenMode::Resolved;
    m_keygenResolveReason = reason;
    m_keygen = resolved;
    emit keygenChanged();
    m_keygenLinger.start();
}

void PromptStore::applyAuthorization(const QJsonObject &event)
{
    ++m_authorizationSeq;
    const bool open = event.value(QLatin1String("state")).toString() == QLatin1String("open");
    const QJsonObject data = event.value(QLatin1String("data")).toObject();
    const QString notifId = event.value(QLatin1String("notifId")).toString();
    const QString context = data.value(QLatin1String("context")).toString();

    if (open) {
        // One armed target at a time: an `open` replaces whatever was up,
        // which also clears a stale prompt left by a dropped frame.
        QVariantMap prompt = basePrompt(
            notifId.isEmpty() ? context : notifId, QStringLiteral("alert"));
        prompt.insert(QStringLiteral("title"), loc("需要授权", "Authorization required"));
        prompt.insert(QStringLiteral("sessionId"), data.value(QLatin1String("sessionId")).toString());
        prompt.insert(QStringLiteral("confirmationId"), data.value(QLatin1String("confirmationId")).toString());
        const QString description = data.value(QLatin1String("description")).toString();
        prompt.insert(QStringLiteral("summary"),
                      description.isEmpty() ? loc("有一项操作待你在设备上授权", "An action is waiting for your authorization") : description);
        prompt.insert(QStringLiteral("summaryIcon"), QStringLiteral("shield"));
        // Approving is the hardware-attested button press; declining is the
        // only local path, and without a context there is nothing to reject.
        if (!context.isEmpty()) {
            prompt.insert(QStringLiteral("actions"),
                          QVariantList{action(QStringLiteral("decline"), loc("拒绝", "DECLINE"), false)});
        }
        prompt.insert(QStringLiteral("dismissible"), false);
        prompt.insert(QStringLiteral("context"), context);
        m_authHasCustomDesc = !description.isEmpty();
        m_authorization = prompt;
        emit authorizationChanged();
        return;
    }

    if (m_authorization.isEmpty())
        return;

    // Pair by notifId, and fall back to the context: a prompt re-seeded from
    // /sign/authorize-status after a reconnect may be keyed differently from
    // the frame that resolves it.
    const QString shownId = m_authorization.value(QStringLiteral("id")).toString();
    const QString shownContext = m_authorization.value(QStringLiteral("context")).toString();
    const bool byId = !notifId.isEmpty() && notifId == shownId;
    const bool byContext = !context.isEmpty() && context == shownContext;
    if (!byId && !byContext)
        return;
    m_authorization.clear();
    m_rejectingContext.clear();
    emit authorizationChanged();
}

void PromptStore::applyFactoryReset(const QJsonObject &event)
{
    const QString state = event.value(QLatin1String("state")).toString();
    const QString triggeredAt = event.value(QLatin1String("triggeredAt")).toString();
    QVariantMap prompt = basePrompt(
        triggeredAt.isEmpty() ? QStringLiteral("factory-reset:%1").arg(++m_seq)
                              : QStringLiteral("factory-reset:") + triggeredAt,
        QStringLiteral("info"));
    prompt.insert(QStringLiteral("mascot"), true);
    prompt.insert(QStringLiteral("bodyMaxLines"), 3);

    if (state == QLatin1String("armed")) {
        prompt.insert(QStringLiteral("title"), loc("恢复出厂已就绪", "Factory reset ready"));
        prompt.insert(QStringLiteral("body"),
                      loc("请拔掉设备电源后重新插上，下次上电将执行擦除并恢复出厂。请勿使用软件重启。",
                         "Unplug and reconnect power to erase and restore factory defaults. Do not use a software reboot."));
        m_factoryResetHasCustomReason = false;
    } else if (state == QLatin1String("failed")) {
        const QString reason = event.value(QLatin1String("reason")).toString();
        prompt.insert(QStringLiteral("title"), loc("恢复出厂失败", "Factory reset failed"));
        prompt.insert(QStringLiteral("body"),
                      reason.isEmpty() ? loc("未提供失败原因", "No failure reason provided") : reason);
        m_factoryResetHasCustomReason = !reason.isEmpty();
    } else {
        // `unconfirmed` (and anything unknown): say "not confirmed", not
        // "failed" - the wipe may still land later.
        prompt.insert(QStringLiteral("title"), loc("恢复出厂未确认", "Factory reset unconfirmed"));
        prompt.insert(QStringLiteral("body"),
                      loc("未在时限内收到执行回执，复位可能仍会晚到生效；可稍后拔插电源观察，或重试。",
                         "No confirmation receipt arrived in time; the reset may still apply on next power cycle, or retry."));
        m_factoryResetHasCustomReason = false;
    }
    m_ambientFactoryReset = true;
    m_factoryResetState = state;
    setAmbient(prompt);
}

void PromptStore::eventsConnected()
{
    // Whatever happened while the stream was down was not replayed: drop the
    // stale slot and ask the device what is armed now.
    if (!m_authorization.isEmpty()) {
        m_authorization.clear();
        emit authorizationChanged();
    }
    ++m_authorizationSeq;
    m_authSnapshotSeq = m_authorizationSeq;
    emit snapshotWanted(authorizationPath());
}

void PromptStore::snapshotReceived(const QString &path, int statusCode, const QString &body)
{
    if (path == rejectPath()) {
        // 404 (`not_pending`) means it resolved elsewhere; the `resolved`
        // frame takes the drawer down in that case.
        if (statusCode >= 200 && statusCode < 300 && !m_authorization.isEmpty()
            && m_authorization.value(QStringLiteral("context")).toString() == m_rejectingContext) {
            m_authorization.clear();
            emit authorizationChanged();
        }
        m_rejectingContext.clear();
        return;
    }

    if (path != authorizationPath() || statusCode < 200 || statusCode >= 300)
        return;

    // An authorization event that arrived after the request is newer than
    // this answer; wait for the next snapshot instead.
    if (m_authorizationSeq != m_authSnapshotSeq)
        return;

    const QJsonObject root = QJsonDocument::fromJson(body.toUtf8()).object();
    const QJsonValue active = root.value(QLatin1String("active"));
    if (!active.isObject() || !m_authorization.isEmpty())
        return;

    const QJsonObject entry = active.toObject();
    const QString context = entry.value(QLatin1String("context")).toString();
    if (context.isEmpty())
        return;
    const QJsonObject meta = entry.value(QLatin1String("meta")).toObject();
    const QString confirmationId = meta.value(QLatin1String("confirmationId")).toString();

    QVariantMap prompt = basePrompt(
        confirmationId.isEmpty() ? context : confirmationId, QStringLiteral("alert"));
    prompt.insert(QStringLiteral("title"), loc("需要授权", "Authorization required"));
    prompt.insert(QStringLiteral("sessionId"), meta.value(QLatin1String("sessionId")).toString());
    prompt.insert(QStringLiteral("confirmationId"), confirmationId);
    const QString description = entry.value(QLatin1String("description")).toString();
    prompt.insert(QStringLiteral("summary"),
                  description.isEmpty() ? loc("有一项操作待你在设备上授权", "An action is waiting for your authorization") : description);
    prompt.insert(QStringLiteral("summaryIcon"), QStringLiteral("shield"));
    prompt.insert(QStringLiteral("actions"),
                  QVariantList{action(QStringLiteral("decline"), loc("拒绝", "DECLINE"), false)});
    prompt.insert(QStringLiteral("dismissible"), false);
    prompt.insert(QStringLiteral("context"), context);
    m_authHasCustomDesc = !description.isEmpty();
    m_authorization = prompt;
    emit authorizationChanged();
}

void PromptStore::showPreview(const QString &variant)
{
    QVariantMap prompt = basePrompt(QStringLiteral("preview:") + variant, QStringLiteral("info"));

    if (variant == QLatin1String("info1") || variant == QLatin1String("infoMany")
        || variant == QLatin1String("infoManyExpanded")) {
        // The canned copy of edge-front2's PromptPreviewPage, matching the
        // Figma 首页弹窗 / 首页弹窗2 frames.
        prompt.insert(QStringLiteral("title"), QStringLiteral("Perfect! End-to-end testing"));
        QStringList files{QStringLiteral("Picture07_10.jpep")};
        if (variant != QLatin1String("info1")) {
            files << QStringLiteral("Picture07_11.jpep") << QStringLiteral("Picture07_12.jpep");
        }
        prompt.insert(QStringLiteral("attachments"), files);
        prompt.insert(QStringLiteral("expanded"),
                      variant == QLatin1String("infoManyExpanded"));
        prompt.insert(QStringLiteral("mascot"), true);
        } else if (variant == QLatin1String("approval")
               || variant == QLatin1String("approvalTwo")) {
        prompt.insert(QStringLiteral("tone"), QStringLiteral("alert"));
        prompt.insert(QStringLiteral("title"), QStringLiteral("Weekly report production"));
        prompt.insert(QStringLiteral("summary"), QStringLiteral("Ready to send to 12 recipients"));
        prompt.insert(QStringLiteral("summaryIcon"), QStringLiteral("mail"));
        QVariantList actions{
            action(QStringLiteral("dismiss"), QStringLiteral("APPROVE"), true)};
        if (variant == QLatin1String("approvalTwo")) {
            actions.prepend(action(QStringLiteral("dismiss"), QStringLiteral("DECLINE"), false));
        }
        prompt.insert(QStringLiteral("actions"), actions);
    } else if (variant == QLatin1String("authorize")) {
        // Never arm the button or send a rejection for a preview.
        prompt.insert(QStringLiteral("authorizationPreview"), true);
        prompt.insert(QStringLiteral("tone"), QStringLiteral("alert"));
        prompt.insert(QStringLiteral("title"), loc("需要授权", "Authorization required"));
        prompt.insert(QStringLiteral("summary"),
                      loc("新建文件（不会覆盖已有文件）\n/demo/cleanup.js\n\n"
                          "这一步只保存文件，不会运行其中的代码。\n\n"
                          "如果之后运行这段代码，可能会删除文件，且可能无法恢复。请在运行前核对删除路径。",
                          "Create a new file\n/demo/cleanup.js\n\n"
                          "This step saves the file without running it.\n\n"
                          "If the code runs later, it could delete files that may be hard to recover. "
                          "Check the paths before running."));
        prompt.insert(QStringLiteral("summaryIcon"), QStringLiteral("shield"));
        prompt.insert(QStringLiteral("actions"),
                      QVariantList{action(QStringLiteral("decline"), loc("拒绝", "DECLINE"), false)});
        prompt.insert(QStringLiteral("dismissible"), false);
    } else if (variant == QLatin1String("keygen")) {
        prompt.insert(QStringLiteral("tone"), QStringLiteral("alert"));
        prompt.insert(QStringLiteral("title"), loc("生成设备密钥", "Generate device key"));
        prompt.insert(QStringLiteral("summary"), loc("请到设备前按下按钮", "Press the button on the device"));
        prompt.insert(QStringLiteral("summaryIcon"), QStringLiteral("touch"));
        prompt.insert(QStringLiteral("countdownTo"),
                      QVariant::fromValue<qint64>(QDateTime::currentMSecsSinceEpoch() + 30000));
        prompt.insert(QStringLiteral("dismissible"), false);
    } else if (variant == QLatin1String("factoryArmed")) {
        prompt.insert(QStringLiteral("title"), loc("恢复出厂已就绪", "Factory reset ready"));
        prompt.insert(QStringLiteral("body"),
                      loc("请拔掉设备电源后重新插上，下次上电将执行擦除并恢复出厂。请勿使用软件重启。",
                         "Unplug and reconnect power to erase and restore factory defaults. Do not use a software reboot."));
        prompt.insert(QStringLiteral("bodyMaxLines"), 3);
        prompt.insert(QStringLiteral("mascot"), true);
    } else {
        return;
    }
    m_ambientFactoryReset = (variant == QLatin1String("factoryArmed"));
    if (m_ambientFactoryReset) {
        m_factoryResetState = QStringLiteral("armed");
        m_factoryResetHasCustomReason = false;
    }
    setAmbient(prompt);
}

void PromptStore::setAmbient(const QVariantMap &prompt, const QString &notifId)
{
    m_ambientTimer.stop();
    const int timeoutSec = prompt.value(QStringLiteral("timeoutSec")).toInt();
    if (timeoutSec > 0)
        m_ambientTimer.start(timeoutSec * 1000);
    m_ambient = prompt;
    m_ambientNotifId = notifId;
    emit ambientChanged();
}

void PromptStore::clearAmbient()
{
    if (m_ambient.isEmpty())
        return;
    m_ambientTimer.stop();
    m_ambientFactoryReset = false;
    m_ambient.clear();
    m_ambientNotifId.clear();
    emit ambientChanged();
}
