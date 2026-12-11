#include <QDebug>
#include <QFile>
#include <QFont>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QtQml>

#include "src/ClipPlayer.h"
#include "src/CommitmentStore.h"
#include "src/HomeFeedStore.h"
#include "src/HomeStore.h"
#include "src/JournalLog.h"
#include "src/LocaleStore.h"
#include "src/MascotDirector.h"
#include "src/MascotInputs.h"
#include "src/NavController.h"
#include "src/PerfRecorder.h"
#include "src/PromptStore.h"
#include "src/RestClient.h"
#include "src/ScreenOverlay.h"
#include "src/Screenshot.h"
#include "src/SseClient.h"
#include "src/StatusStore.h"
#include "src/StressStore.h"
#include "src/SystemStats.h"
#include "src/TaskSessionStore.h"
#include "src/TestVerdictStore.h"
#include "src/UnixSignalWatcher.h"
#include "src/UpgradeStore.h"
#include "src/ListeningWaveItem.h"
#include "src/VoiceCallStore.h"
#include "src/WallPhoneCordItem.h"

#include <signal.h>

int main(int argc, char *argv[])
{
    // Before QGuiApplication, so platform plugin warnings get a level too.
    installJournalLogHandler();

    QGuiApplication app(argc, argv);

    // The same family/fallback chain edge-front2's AppTheme asks for:
    // Noto Sans CJK SC for the CJK copy, DejaVu Sans for the geometric
    // glyphs Noto CJK lacks, Kannada for that script, emoji last. Left
    // alone, the wayland plugin's default is "Sans Serif" (Noto Sans) but
    // eglfs's is DejaVu, which is wider and would shift every page's
    // layout - so set the list explicitly, the way the Flutter app does.
    QFont font = app.font();
    font.setFamilies({
        QStringLiteral("Noto Sans CJK SC"),
        QStringLiteral("DejaVu Sans"),
        QStringLiteral("Noto Sans Kannada"),
        QStringLiteral("Noto Color Emoji"),
    });
    app.setFont(font);

    // Instantiated by qml/MascotScene.qml, one per loaded model.
    qmlRegisterType<ClipPlayer>("EdgeFrontQt.Core", 1, 0, "ClipPlayer");
    // Hardware-accelerated GPU scene-graph items for the wall-phone coiled
    // cord and the dual cyan listening ribbon waves behind Vio's helmet.
    qmlRegisterType<WallPhoneCordItem>("EdgeFrontQt.Core", 1, 0, "WallPhoneCordItem");
    qmlRegisterType<ListeningWaveItem>("EdgeFrontQt.Core", 1, 0, "ListeningWaveItem");
    // For MascotDirector's enums (Mascot.Working, Mascot.TouchLeft, ...);
    // the one instance is `mascot`, below.
    qmlRegisterUncreatableType<MascotDirector>("EdgeFrontQt.Core", 1, 0, "Mascot",
                                               QStringLiteral("use the `mascot` context property"));

    QQmlApplicationEngine engine;

    // The design tokens (colors / spacing / radii / type ramp, ported from
    // edge-front2) are one QML object created here and handed to QML as the
    // `theme` context property. Deliberately not a QML singleton: on the
    // device, qmlcachegen's compiled code resolved a same-module singleton
    // to its type, so every `Theme.colors.*` read was undefined while the
    // interpreted build (and the desktop smoke run) looked fine. Context
    // properties are resolved at run time and are how nav/statusStore
    // already reach QML.
    QQmlComponent tokensComponent(
        &engine, QUrl(QStringLiteral("qrc:/EdgeFrontQt/qml/DesignTokens.qml")));
    if (QObject *tokens = tokensComponent.create()) {
        tokens->setParent(&engine);
        engine.rootContext()->setContextProperty(QStringLiteral("theme"), tokens);
    } else {
        qWarning() << "main: cannot create the design tokens:"
                   << tokensComponent.errorString();
    }

    auto *rest = new RestClient(&engine);
    // violoop-edge-llm is a separate same-machine service (:8000, not
    // proxied by violoop-edge) - see CLAUDE.md's note in edge-front2 and
    // TestLlmModelPage.qml, the only consumer.
    const QByteArray llmBaseEnv = qgetenv("EDGE_LLM_API_BASE");
    auto *llmRest = new RestClient(&engine, QString::fromLocal8Bit(
        llmBaseEnv.isEmpty() ? "http://127.0.0.1:8000" : llmBaseEnv));
    auto *sse = new SseClient(&engine);
    auto *status = new StatusStore(rest, &engine);
    auto *home = new HomeStore(rest, &engine);
    auto *locale = new LocaleStore(2000, &engine);
    auto *testVerdicts = new TestVerdictStore(rest, &engine);
    auto *upgrade = new UpgradeStore(rest, sse, &engine);
    // Global prompt drawers (toast / factory-reset receipt / button prompts),
    // fed from the same event stream and REST client below.
    auto *prompts = new PromptStore(&engine);
    // Dedicated RestClient for stress & aging factory tests so /stress/* and
    // /aging/* replies stay isolated from shared polling endpoints.
    auto *stressRest = new RestClient(&engine);
    auto *stress = new StressStore(2000, &engine);
    // Full-duplex realtime voice session controller bound to the 3D wall phone
    // on HomePage (`/audio/realtime/{start,stop,status}` + SSE `realtime:*`).
    auto *voiceCall = new VoiceCallStore(3000, 4000, &engine);
    // Live Agent task sessions & execution plans (`/task-sessions/active` +
    // SSE `plan.*` / `task_session.*`), driving both HomePage's Agent status
    // cards and MascotInputs' Working condition.
    auto *taskSessionStore = new TaskSessionStore(5000, &engine);
    // Read-only proactive ledger / to-do store (`/todo/status` gate +
    // `/todo/list` while CommitmentPage is open), isolated on its own RestClient.
    auto *todoRest = new RestClient(&engine);
    auto *commitments = new CommitmentStore(10000, 5000, &engine);
    // Live homepage feed (PC-synced proactive offer + TabTab drafts + helper
    // notices + recent chats), isolated on its own RestClient.
    auto *homeFeedRest = new RestClient(&engine);
    auto *homeFeed = new HomeFeedStore(30000, &engine);
    auto *nav = new NavController(QStringLiteral("HomePage.qml"), &engine);
    auto *screenOverlay = new ScreenOverlay(&engine);
    auto *systemStats = new SystemStats(&engine);
    auto *perfRecorder = new PerfRecorder(systemStats, &engine);
    // Decides which clip the home page's mascot plays, see
    // MascotDirector.h. The manifest says what the built-in model's
    // clips are for.
    QFile manifestFile(QStringLiteral(":/EdgeFrontQt/assets/away/actions.json"));
    QJsonObject manifest;
    if (manifestFile.open(QIODevice::ReadOnly))
        manifest = QJsonDocument::fromJson(manifestFile.readAll()).object();
    if (manifest.isEmpty())
        qWarning() << "main: cannot read the mascot's action manifest" << manifestFile.fileName();
    auto *mascot = new MascotDirector(manifest, &engine);
    // What the backend knows, turned into the director's conditions, see
    // MascotInputs.h.
    auto *mascotInputs = new MascotInputs(mascot, 5000, &engine);
    QObject::connect(status, &StatusStore::connectivityChanged, mascotInputs,
                     [mascotInputs, status]() { mascotInputs->connectivityProbed(status->connectivityOk()); });
    QObject::connect(sse, &SseClient::connected, mascotInputs, &MascotInputs::eventsConnected);
    QObject::connect(sse, &SseClient::eventReceived, mascotInputs, &MascotInputs::eventReceived);
    QObject::connect(mascotInputs, &MascotInputs::snapshotWanted, rest, &RestClient::get);
    QObject::connect(rest, &RestClient::requestSucceeded, mascotInputs, &MascotInputs::snapshotReceived);
    QObject::connect(rest, &RestClient::requestFailed, mascotInputs,
                     [mascotInputs](const QString &path) { mascotInputs->snapshotReceived(path, 0, QString()); });
    QObject::connect(sse, &SseClient::connected, locale, &LocaleStore::eventsConnected);
    QObject::connect(sse, &SseClient::eventReceived, locale, &LocaleStore::eventReceived);
    QObject::connect(locale, &LocaleStore::snapshotWanted, rest, &RestClient::get);
    QObject::connect(rest, &RestClient::requestSucceeded, locale, &LocaleStore::snapshotReceived);
    QObject::connect(rest, &RestClient::requestFailed, locale,
                     [locale](const QString &path) { locale->snapshotReceived(path, 0, QString()); });
    prompts->setChinese(locale->isZh());
    voiceCall->setChinese(locale->isZh());
    QObject::connect(locale, &LocaleStore::languageChanged, prompts,
                     [prompts, voiceCall, locale]() {
                         prompts->setChinese(locale->isZh());
                         voiceCall->setChinese(locale->isZh());
                     });
    QObject::connect(stress, &StressStore::getRequested, stressRest, &RestClient::get);
    QObject::connect(stress, &StressStore::postRequested, stressRest, &RestClient::postJson);
    QObject::connect(stressRest, &RestClient::requestSucceeded, stress, &StressStore::responseReceived);
    QObject::connect(stressRest, &RestClient::requestFailed, stress, &StressStore::requestFailed);
    QObject::connect(sse, &SseClient::eventReceived, prompts, &PromptStore::eventReceived);
    QObject::connect(sse, &SseClient::connected, prompts, &PromptStore::eventsConnected);
    QObject::connect(prompts, &PromptStore::snapshotWanted, rest, &RestClient::get);
    QObject::connect(rest, &RestClient::requestSucceeded, prompts, &PromptStore::snapshotReceived);
    QObject::connect(rest, &RestClient::requestFailed, prompts,
                     [prompts](const QString &path) { prompts->snapshotReceived(path, 0, QString()); });
    // Declining an armed authorization request is the one prompt action with
    // a local-HTTP path; approving is the physical button press.
    QObject::connect(prompts, &PromptStore::rejectWanted, rest, [rest](const QString &context) {
        const QJsonObject body{{QStringLiteral("context"), context}};
        rest->postJson(PromptStore::rejectPath(),
                       QString::fromUtf8(QJsonDocument(body).toJson(QJsonDocument::Compact)));
    });
    // Wire the 3D wall phone's realtime voice lifecycle to the shared SSE
    // stream and a dedicated RestClient so /audio/realtime/status replies are
    // never cross-delivered from MascotInputs' independent status polls.
    auto *voiceRest = new RestClient(&engine);
    QObject::connect(sse, &SseClient::connected, voiceCall, &VoiceCallStore::eventsConnected);
    QObject::connect(sse, &SseClient::eventReceived, voiceCall, &VoiceCallStore::eventReceived);
    QObject::connect(voiceCall, &VoiceCallStore::startRequested, voiceRest, [voiceRest]() {
        voiceRest->postJson(VoiceCallStore::startPath(), QStringLiteral("{}"));
    });
    QObject::connect(voiceCall, &VoiceCallStore::stopRequested, voiceRest, [voiceRest](const QString &runId) {
        voiceRest->postJson(VoiceCallStore::stopPathFor(runId), QStringLiteral("{}"));
    });
    QObject::connect(voiceCall, &VoiceCallStore::statusRequested, voiceRest, [voiceRest]() {
        voiceRest->get(VoiceCallStore::statusPath());
    });
    QObject::connect(voiceRest, &RestClient::requestSucceeded, voiceCall, &VoiceCallStore::responseReceived);
    QObject::connect(voiceRest, &RestClient::requestFailed, voiceCall, &VoiceCallStore::requestFailed);
    QObject::connect(sse, &SseClient::connected, taskSessionStore, &TaskSessionStore::eventsConnected);
    QObject::connect(sse, &SseClient::eventReceived, taskSessionStore, &TaskSessionStore::eventReceived);
    QObject::connect(taskSessionStore, &TaskSessionStore::snapshotWanted, rest, &RestClient::get);
    QObject::connect(rest, &RestClient::requestSucceeded, taskSessionStore, &TaskSessionStore::snapshotReceived);
    QObject::connect(rest, &RestClient::requestFailed, taskSessionStore,
                     [taskSessionStore](const QString &path) { taskSessionStore->snapshotReceived(path, 0, QString()); });
    QObject::connect(taskSessionStore, &TaskSessionStore::sessionsChanged, mascotInputs,
                     [mascotInputs, taskSessionStore]() {
                         mascotInputs->setActiveTaskSession(taskSessionStore->primarySessionId());
                     });
    QObject::connect(commitments, &CommitmentStore::getRequested, todoRest, &RestClient::get);
    QObject::connect(todoRest, &RestClient::requestSucceeded, commitments, &CommitmentStore::responseReceived);
    QObject::connect(todoRest, &RestClient::requestFailed, commitments, &CommitmentStore::requestFailed);
    QObject::connect(sse, &SseClient::connected, homeFeed, &HomeFeedStore::eventsConnected);
    QObject::connect(sse, &SseClient::eventReceived, homeFeed, &HomeFeedStore::eventReceived);
    QObject::connect(homeFeed, &HomeFeedStore::getRequested, homeFeedRest, &RestClient::get);
    QObject::connect(homeFeed, &HomeFeedStore::postRequested, homeFeedRest, &RestClient::postJson);
    QObject::connect(homeFeedRest, &RestClient::requestSucceeded, homeFeed, &HomeFeedStore::responseReceived);
    QObject::connect(homeFeedRest, &RestClient::requestFailed, homeFeed, &HomeFeedStore::requestFailed);
    QObject::connect(homeFeed, &HomeFeedStore::feedChanged, commitments,
                     [commitments, taskSessionStore, homeFeed]() {
                         commitments->setAccountId(homeFeed->accountId());
                         taskSessionStore->setAccountId(homeFeed->accountId());
                     });
    // For looking at a conversation phase without starting a voice
    // session, e.g. EDGE_KIOSK_MASCOT_CONVERSATION=listening (the
    // backend's names, see MascotInputs.h). Unset in normal use.
    const QByteArray conversation = qgetenv("EDGE_KIOSK_MASCOT_CONVERSATION");
    if (!conversation.isEmpty())
        mascotInputs->pinConversation(QString::fromLocal8Bit(conversation));
    // SIGUSR1 saves a picture of the window, SIGUSR2 starts or stops the
    // away page's performance recording - see UnixSignalWatcher.h.
    auto *signalWatcher = new UnixSignalWatcher(&engine);
    QObject::connect(signalWatcher, &UnixSignalWatcher::received, perfRecorder, [perfRecorder](int signalNumber) {
        if (signalNumber == SIGUSR1)
            saveScreenshot();
        else if (signalNumber == SIGUSR2)
            perfRecorder->toggle();
    });
    // For unattended runs (burn-in): record from the start, so that a
    // restart of the service does not silently end the recording.
    if (qEnvironmentVariableIntValue("EDGE_KIOSK_RECORD_PERF"))
        perfRecorder->start();

    engine.rootContext()->setContextProperty("nav", nav);
    engine.rootContext()->setContextProperty("screenOverlay", screenOverlay);
    engine.rootContext()->setContextProperty("restClient", rest);
    engine.rootContext()->setContextProperty("llmRestClient", llmRest);
    engine.rootContext()->setContextProperty("sseClient", sse);
    engine.rootContext()->setContextProperty("statusStore", status);
    engine.rootContext()->setContextProperty("homeStore", home);
    engine.rootContext()->setContextProperty("localeStore", locale);
    engine.rootContext()->setContextProperty("testVerdictStore", testVerdicts);
    engine.rootContext()->setContextProperty("upgradeStore", upgrade);
    engine.rootContext()->setContextProperty("promptStore", prompts);
    engine.rootContext()->setContextProperty("stressStore", stress);
    engine.rootContext()->setContextProperty("voiceCall", voiceCall);
    engine.rootContext()->setContextProperty("taskSessionStore", taskSessionStore);
    engine.rootContext()->setContextProperty("commitmentStore", commitments);
    engine.rootContext()->setContextProperty("homeFeedStore", homeFeed);
    engine.rootContext()->setContextProperty("systemStats", systemStats);
    engine.rootContext()->setContextProperty("perfRecorder", perfRecorder);
    engine.rootContext()->setContextProperty("mascot", mascot);

    // Reactive bilingual UI strings, exposed as the `i18n` context property
    // (same non-singleton pattern as `theme`, instantiated after `localeStore`
    // is registered so its `localeStore.isZh` binding resolves immediately).
    QQmlComponent i18nComponent(
        &engine, QUrl(QStringLiteral("qrc:/EdgeFrontQt/qml/L10n.qml")));
    if (QObject *i18n = i18nComponent.create()) {
        i18n->setParent(&engine);
        engine.rootContext()->setContextProperty(QStringLiteral("i18n"), i18n);
    } else {
        qWarning() << "main: cannot create L10n strings:"
                   << i18nComponent.errorString();
    }

    const QByteArray openPage = qgetenv("EDGE_KIOSK_OPEN_PAGE");
    const QByteArray previewPrompt = qgetenv("EDGE_KIOSK_PREVIEW_PROMPT");
    const bool initialMascotFullscreen =
        qEnvironmentVariableIntValue("EDGE_KIOSK_MASCOT_FULLSCREEN") != 0;
    const bool initialWallCallActive =
        qEnvironmentVariableIntValue("EDGE_KIOSK_WALL_CALL") != 0;
    // For unattended screenshot checks of the expanded full-screen mascot
    // view and its wall-phone call state (mirrors EDGE_KIOSK_OPEN_PAGE /
    // EDGE_KIOSK_PREVIEW_PROMPT).
    engine.rootContext()->setContextProperty("initialMascotFullscreen", initialMascotFullscreen);
    engine.rootContext()->setContextProperty("initialWallCallActive", initialWallCallActive);
    engine.rootContext()->setContextProperty(
        "bootGateBypass",
        !openPage.isEmpty() || !previewPrompt.isEmpty()
            || initialMascotFullscreen || initialWallCallActive);
    // The mascot model is a file beside the executable, not a resource
    // inside it: it is proprietary and has to stay out of this GPL binary
    // (see CMakeLists.txt). qml/MascotScene.qml loads it from this URL.
    const QString mascotModelPath =
        QCoreApplication::applicationDirPath() + QStringLiteral("/assets/away/VIO_DesktopPet.glb");
    if (!QFile::exists(mascotModelPath))
        qWarning() << "main: the mascot model is missing:" << mascotModelPath;
    engine.rootContext()->setContextProperty("mascotModelUrl", QUrl::fromLocalFile(mascotModelPath));

    // Home carousel artwork: proprietary, so files beside the executable
    // rather than resources in the GPL binary - same rule as the model.
    const QString homeArtDir =
        QCoreApplication::applicationDirPath() + QStringLiteral("/assets/home/");
    const QString cardTaskPath = homeArtDir + QStringLiteral("card_task.png");
    const QString cardCasePath = homeArtDir + QStringLiteral("card_case.png");
    for (const QString &path : {cardTaskPath, cardCasePath}) {
        if (!QFile::exists(path))
            qWarning() << "main: home artwork is missing:" << path;
    }
    engine.rootContext()->setContextProperty("homeCardTaskUrl", QUrl::fromLocalFile(cardTaskPath));
    engine.rootContext()->setContextProperty("homeCardCaseUrl", QUrl::fromLocalFile(cardCasePath));

    // Global prompt artwork (the 首页弹窗 / 需要审批的弹窗 hero art and the
    // mascot that peeks under a bare prompt): proprietary, so beside the
    // executable like the rest of the design assets.
    const QString promptArtDir =
        QCoreApplication::applicationDirPath() + QStringLiteral("/assets/prompt/");
    const QString promptInfoHeroPath = promptArtDir + QStringLiteral("notif_hero.png");
    const QString promptAlertHeroPath = promptArtDir + QStringLiteral("notif_approve_hero.png");
    const QString promptMascotPath = promptArtDir + QStringLiteral("robot.png");
    for (const QString &path : {promptInfoHeroPath, promptAlertHeroPath, promptMascotPath}) {
        if (!QFile::exists(path))
            qWarning() << "main: prompt artwork is missing:" << path;
    }
    engine.rootContext()->setContextProperty("promptInfoHeroUrl",
                                             QUrl::fromLocalFile(promptInfoHeroPath));
    engine.rootContext()->setContextProperty("promptAlertHeroUrl",
                                             QUrl::fromLocalFile(promptAlertHeroPath));
    engine.rootContext()->setContextProperty("promptMascotUrl",
                                             QUrl::fromLocalFile(promptMascotPath));

    // Full-screen wall-phone call assets (base plate image, home shortcut icon,
    // and 3D detachable receiver glTF): proprietary design assets kept beside the executable.
    const QString callArtDir =
        QCoreApplication::applicationDirPath() + QStringLiteral("/assets/call/");
    const QString callWallBasePath = callArtDir + QStringLiteral("wall-visortech-base.png");
    const QString callWallShortcutPath = callArtDir + QStringLiteral("wall-phone-shortcut.png");
    const QString callWallShortcutActivePath = callArtDir + QStringLiteral("wall-phone-shortcut-active.png");
    const QString callWallReceiverModelPath =
        callArtDir + QStringLiteral("wall-phone-receiver.glb");
    for (const QString &path : {callWallBasePath, callWallShortcutPath, callWallShortcutActivePath, callWallReceiverModelPath}) {
        if (!QFile::exists(path))
            qWarning() << "main: call asset is missing:" << path;
    }
    engine.rootContext()->setContextProperty("callWallBaseUrl",
                                             QUrl::fromLocalFile(callWallBasePath));
    engine.rootContext()->setContextProperty("callWallShortcutUrl",
                                             QUrl::fromLocalFile(callWallShortcutPath));
    engine.rootContext()->setContextProperty("callWallShortcutActiveUrl",
                                             QUrl::fromLocalFile(callWallShortcutActivePath));
    engine.rootContext()->setContextProperty("callWallReceiverModelUrl",
                                             QUrl::fromLocalFile(callWallReceiverModelPath));

    QObject::connect(
        &engine, &QQmlApplicationEngine::objectCreationFailed,
        &app, []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);
    engine.load(QUrl(QStringLiteral("qrc:/EdgeFrontQt/qml/AppShell.qml")));

    // For unattended runs: open a page on top of the home page right at
    // startup, e.g. EDGE_KIOSK_OPEN_PAGE=TestDisplayPage.qml, so the run
    // needs nobody to tap its way there - also not after the service has
    // restarted the app. Unset in normal use.
    if (!openPage.isEmpty())
        nav->push(QString::fromLocal8Bit(openPage));

    // Same idea for the prompt drawer: EDGE_KIOSK_PREVIEW_PROMPT=info1 (or
    // infoMany / approval / approvalTwo / authorize / keygen / factoryArmed)
    // raises a dev preview at startup, so an unattended run can screenshot
    // it.
    if (!previewPrompt.isEmpty())
        prompts->showPreview(QString::fromLocal8Bit(previewPrompt));

    // App-lifetime singletons started once here, same pattern as
    // ../edge-front2/lib/app.dart: one SSE connection and one status
    // poller for the whole process, not re-created per page.
    sse->start();
    status->start();
    home->start();
    homeFeed->start();
    commitments->startStatus();

    return app.exec();
}
