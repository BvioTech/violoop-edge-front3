#include <QJsonDocument>
#include <QJsonObject>
#include <QSignalSpy>
#include <QTest>

#include "../src/MascotDirector.h"

// MascotDirector as a black box: conditions, cues and stage reports go
// in, the sequence of directives comes out. Clips are 250 ms long - short,
// so that the director's own timing can be waited for, but not shorter
// than its cross-fade, below which it stops taking lengths at face value.
class TestMascotDirector : public QObject
{
    Q_OBJECT

private:
    static constexpr int clipMs = 250;

    static QJsonObject manifest()
    {
        return QJsonDocument::fromJson(R"({
            "once": ["welcome", "done", "touch.l", "touch.m1", "touch.m2", "touch.r", "touch.ul"],
            "idle": { "base": "rest", "interludes": ["play", "nap"] },
            "work": ["type", "read", "code"],
            "conditions": { "offline": "offline", "error": "error", "waiting_user": "wait", "thinking": "code" },
            "cues": { "welcome": ["welcome"], "done": ["done"], "touch_left": ["touch.l"],
                      "touch_middle": ["touch.m1", "touch.m2"], "touch_right": ["touch.r"],
                      "touch_upper_left": ["touch.ul"] }
        })").object();
    }

    static QStringList allClips()
    {
        return { "rest", "play", "nap", "type", "read", "code", "offline", "error", "wait",
                 "welcome", "done", "touch.l", "touch.m1", "touch.m2", "touch.r", "touch.ul" };
    }

    // A director with a spy on its directives.
    struct Fixture
    {
        MascotDirector director { manifest() };
        QSignalSpy spy { &director, &MascotDirector::directive };

        Fixture()
        {
            // Always the first of the interludes on offer.
            director.setPicker([](int) { return 0; });
        }
        void attach(const QStringList &clips = allClips(), int ms = clipMs)
        {
            QVariantList durations;
            for (qsizetype i = 0; i < clips.size(); ++i)
                durations.append(ms);
            director.stageAttached(clips, durations);
        }
        // The clips asked for so far, "!" appended to those played once.
        QStringList played() const
        {
            QStringList result;
            for (const QList<QVariant> &call : spy)
                result.append(call.at(0).toString() + (call.at(1).toBool() ? "" : "!"));
            return result;
        }
    };

private slots:
    void idlesWhenNothingIsSet()
    {
        Fixture f;
        f.attach();
        QCOMPARE(f.played(), QStringList({ "rest" }));
        QCOMPARE(f.spy.first().at(2).toInt(), MascotDirector::fadeMs);
    }

    void idleAlternatesRestAndInterludes()
    {
        Fixture f;
        f.attach();
        // The picker always takes the first choice, and the interlude
        // that played last is not among the choices.
        // (The list keeps growing, so only its start can be compared.)
        QTRY_COMPARE(f.played().mid(0, 6), QStringList({ "rest", "play", "rest", "nap", "rest", "play" }));
    }

    void highestConditionWins()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working, "goal-1");
        f.director.set(MascotDirector::Offline);
        f.director.set(MascotDirector::Error);       // below Offline: no change
        f.director.clear(MascotDirector::Offline);
        f.director.clear(MascotDirector::Error);
        f.director.clear(MascotDirector::Working);
        QCOMPARE(f.played(), QStringList({ "rest", "type", "offline", "error", "type", "rest" }));
    }

    void conditionsDoNotRunOnTheClock()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working, "goal-1");
        QTest::qWait(clipMs * 3);
        QCOMPARE(f.played(), QStringList({ "rest", "type" }));
    }

    void goalKeepsItsWorkClip()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working, "goal-1");
        f.director.set(MascotDirector::WaitingUser);
        f.director.clear(MascotDirector::WaitingUser);
        f.director.clear(MascotDirector::Working);
        f.director.set(MascotDirector::Working, "goal-1");   // same goal again
        f.director.set(MascotDirector::Working, "goal-2");   // the next one
        QCOMPARE(f.played(), QStringList({ "rest", "type", "wait", "type", "rest", "type", "read" }));
    }

    void doneEndsTheGoalAndPlaysInFull()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working, "goal-1");
        f.director.clear(MascotDirector::Working);
        f.director.cue(MascotDirector::Done);
        // Arrives while the confetti is still falling: has to wait.
        f.director.set(MascotDirector::Working, "goal-1");
        QCOMPARE(f.played(), QStringList({ "rest", "type", "rest", "done!" }));
        // Then it is a new goal, even under the old name.
        QTRY_COMPARE(f.played(), QStringList({ "rest", "type", "rest", "done!", "read" }));
    }

    void noCelebratingWhileOffline()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Offline);
        f.director.cue(MascotDirector::Done);
        QCOMPARE(f.played(), QStringList({ "rest", "offline" }));
    }

    void touchesOnlyWhileIdle()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working);
        f.director.cue(MascotDirector::TouchLeft);
        QCOMPARE(f.played(), QStringList({ "rest", "type" }));
    }

    void touchPlaysInFullThenIdles()
    {
        Fixture f;
        f.attach();
        f.director.cue(MascotDirector::TouchLeft);
        f.director.cue(MascotDirector::TouchRight);   // ignored: one is playing
        QCOMPARE(f.played(), QStringList({ "rest", "touch.l!" }));
        QTRY_COMPARE(f.played().mid(0, 3), QStringList({ "rest", "touch.l!", "rest" }));
    }

    void eachZoneHasItsOwnClip()
    {
        Fixture f;
        f.attach();
        f.director.cue(MascotDirector::TouchUpperLeft);
        QCOMPARE(f.played(), QStringList({ "rest", "touch.ul!" }));
        QTRY_COMPARE(f.played().mid(0, 3), QStringList({ "rest", "touch.ul!", "rest" }));
        // No clip for this zone in the manifest: nothing happens.
        QVERIFY(!f.director.cue(MascotDirector::TouchLowerMiddle));
    }

    void middleTouchesTakeTurns()
    {
        Fixture f;
        f.attach();
        f.director.cue(MascotDirector::TouchMiddle);
        QTRY_COMPARE(f.played().mid(0, 3), QStringList({ "rest", "touch.m1!", "rest" }));
        f.director.cue(MascotDirector::TouchMiddle);
        QCOMPARE(f.played().last(), QString("touch.m2!"));
    }

    void conditionCutsWelcomeShort()
    {
        Fixture f;
        f.attach();
        f.director.cue(MascotDirector::Welcome);
        f.director.set(MascotDirector::Working);
        QCOMPARE(f.played(), QStringList({ "rest", "welcome!", "type" }));
    }

    void conversationPhases()
    {
        Fixture f;
        QSignalSpy lamp(&f.director, &MascotDirector::steadyLampChanged);
        f.attach();
        f.director.set(MascotDirector::Error);
        f.director.set(MascotDirector::Conversation, "preparing");
        QVERIFY(f.director.steadyLamp());
        f.director.set(MascotDirector::Conversation, "listening");
        QVERIFY(f.director.steadyLamp());
        f.director.set(MascotDirector::Conversation, "thinking");
        QVERIFY(!f.director.steadyLamp());
        f.director.set(MascotDirector::Conversation, "working");
        QVERIFY(!f.director.steadyLamp());
        f.director.set(MascotDirector::Conversation, "speaking");
        QCOMPARE(f.played(), QStringList({ "rest", "error", "wait", "code", "type", "rest" }));
        // Speaking loops resting cleanly without restarting or nodding.
        QTest::qWait(clipMs * 2);
        QCOMPARE(f.played().size(), 6);
        // The next turn returns cleanly from listening to speaking.
        f.director.set(MascotDirector::Conversation, "listening");
        f.director.set(MascotDirector::Conversation, "speaking");
        QCOMPARE(f.played().mid(6), QStringList({ "wait", "rest" }));
        // Cut short by the end of the conversation.
        f.director.clear(MascotDirector::Conversation);
        QCOMPARE(f.played().last(), QString("error"));
        QTest::qWait(clipMs * 2);
        QCOMPARE(f.played().last(), QString("error"));
        QCOMPARE(lamp.size(), 4);
    }

    void thinkingUsesTheGoalsWorkClip()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working, "goal-1");
        f.director.set(MascotDirector::Working, "goal-2");
        f.director.set(MascotDirector::Conversation, "listening");
        f.director.set(MascotDirector::Conversation, "thinking");
        f.director.clear(MascotDirector::Conversation);   // the same clip: carries on
        QCOMPARE(f.played(), QStringList({ "rest", "type", "read", "wait", "read" }));
    }

    void workingWithoutAGoalUsesTheNextGoalsClip()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working, "goal-1");
        f.director.clear(MascotDirector::Working);
        f.director.set(MascotDirector::Conversation, "working");
        // Tool execution turns into a goal: nothing changes.
        f.director.set(MascotDirector::Working, "goal-2");
        f.director.clear(MascotDirector::Conversation);
        QCOMPARE(f.played(), QStringList({ "rest", "type", "rest", "read" }));
    }

    void doneWhileAnotherGoalRuns()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Working, "goal-1");
        f.director.set(MascotDirector::Working, "goal-2");
        QVERIFY(f.director.cue(MascotDirector::Done));
        // goal-2 keeps its clip.
        QTRY_COMPARE(f.played(), QStringList({ "rest", "type", "read", "done!", "read" }));
    }

    void droppedCuesSaySo()
    {
        Fixture f;
        QVERIFY(!f.director.cue(MascotDirector::Done));   // nobody watching
        f.attach();
        QVERIFY(f.director.cue(MascotDirector::TouchLeft));
        QVERIFY(!f.director.cue(MascotDirector::Done));   // the touch plays in full
        f.director.set(MascotDirector::Offline);
        QTRY_COMPARE(f.played().last(), QString("offline"));
        QVERIFY(!f.director.cue(MascotDirector::Done));
    }

    void noTouchesInAConversation()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Conversation, "preparing");
        f.director.cue(MascotDirector::TouchLeft);
        f.director.set(MascotDirector::Working, "goal-1");
        f.director.cue(MascotDirector::Done);
        QCOMPARE(f.played(), QStringList({ "rest", "wait" }));
    }

    void steadyLampGoesWithTheStage()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Conversation, "listening");
        QVERIFY(f.director.steadyLamp());
        f.director.stageDetached();
        QVERIFY(!f.director.steadyLamp());
        f.attach();
        QVERIFY(f.director.steadyLamp());
    }

    void localCallYieldsToLiveConversation()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::LocalCall);
        QCOMPARE(f.played().last(), QString("wait"));
        QVERIFY(f.director.steadyLamp());

        // Goal-completion celebrations still play over the local wall-phone
        // toggle, release the steady cyan lamp while reacting, and restore it
        // when returning to the listening pose afterwards.
        QVERIFY(f.director.cue(MascotDirector::Done));
        QVERIFY(!f.director.steadyLamp());
        QTRY_COMPARE(f.played().last(), QString("wait"));
        QVERIFY(f.director.steadyLamp());

        // Backend alerts (e.g. approval prompt) outrank the local wall-phone
        // toggle and restore the warm lamp signal.
        f.director.set(MascotDirector::WaitingUser, "req-1");
        QCOMPARE(f.played().last(), QString("wait"));
        QVERIFY(!f.director.steadyLamp());
        f.director.clear(MascotDirector::WaitingUser);
        QVERIFY(f.director.steadyLamp());

        // Live backend Conversation also outranks LocalCall and survives when
        // LocalCall is cleared.
        f.director.set(MascotDirector::Conversation, "thinking");
        QCOMPARE(f.played().last(), QString("code"));
        QVERIFY(!f.director.steadyLamp());
        f.director.clear(MascotDirector::LocalCall);
        QCOMPARE(f.played().last(), QString("code"));
        f.director.clear(MascotDirector::Conversation);
        QCOMPARE(f.played().last(), QString("rest"));
    }

    void dedicatedVoiceClipsAndFallback()
    {
        const QJsonObject voiceManifest = QJsonDocument::fromJson(R"({
            "once": ["welcome", "done"],
            "idle": { "base": "rest" },
            "work": ["type"],
            "conditions": {
                "offline": "offline",
                "error": "error",
                "waiting_user": "wait",
                "thinking": "code",
                "listening": "listening",
                "speaking": "speaking"
            },
            "cues": { "done": ["done"] }
        })").object();

        // Model with dedicated listening & speaking clips: plays them directly
        // without overriding the lamp (listening natively uses the cyan lamp).
        {
            MascotDirector director(voiceManifest);
            QSignalSpy spy(&director, &MascotDirector::directive);
            const QStringList clips = { "rest", "type", "wait", "code", "listening", "speaking", "done" };
            QVariantList durations(clips.size(), clipMs);
            director.stageAttached(clips, durations);

            director.set(MascotDirector::Conversation, "preparing");
            QCOMPARE(spy.last().at(0).toString(), QString("listening"));
            QVERIFY(!director.steadyLamp());

            const qsizetype countBeforeListen = spy.size();
            director.set(MascotDirector::Conversation, "listening");
            QCOMPARE(spy.size(), countBeforeListen); // carries straight across
            QVERIFY(!director.steadyLamp());

            director.set(MascotDirector::Conversation, "speaking");
            QCOMPARE(spy.last().at(0).toString(), QString("speaking"));
            QVERIFY(!director.steadyLamp());

            director.clear(MascotDirector::Conversation);
            director.set(MascotDirector::LocalCall);
            QCOMPARE(spy.last().at(0).toString(), QString("listening"));
            QVERIFY(!director.steadyLamp());

            director.set(MascotDirector::WaitingUser, "req-1");
            QCOMPARE(spy.last().at(0).toString(), QString("wait"));
            QVERIFY(!director.steadyLamp());
            director.clear(MascotDirector::WaitingUser);
            QCOMPARE(spy.last().at(0).toString(), QString("listening"));
            QVERIFY(!director.steadyLamp());
        }

        // Same manifest against a legacy model lacking listening/speaking clips:
        // falls back to waiting_user (with steady cyan lamp) and resting clip.
        {
            MascotDirector director(voiceManifest);
            QSignalSpy spy(&director, &MascotDirector::directive);
            const QStringList legacyClips = { "rest", "type", "wait", "code" };
            QVariantList durations(legacyClips.size(), clipMs);
            director.stageAttached(legacyClips, durations);

            director.set(MascotDirector::Conversation, "listening");
            QCOMPARE(spy.last().at(0).toString(), QString("wait"));
            QVERIFY(director.steadyLamp());

            director.set(MascotDirector::Conversation, "speaking");
            QCOMPARE(spy.last().at(0).toString(), QString("rest"));
            QVERIFY(!director.steadyLamp());

            director.clear(MascotDirector::Conversation);
            director.set(MascotDirector::LocalCall);
            QCOMPARE(spy.last().at(0).toString(), QString("wait"));
            QVERIFY(director.steadyLamp());
        }
    }

    void manualLoopsWhateverWasPicked()
    {
        Fixture f;
        f.attach();
        f.director.set(MascotDirector::Offline);
        f.director.set(MascotDirector::Manual, "done");
        f.director.set(MascotDirector::Manual, "nap");
        f.director.clear(MascotDirector::Manual);
        QCOMPARE(f.played(), QStringList({ "rest", "offline", "done", "nap", "offline" }));
    }

    void tracksConditionsWithoutAStage()
    {
        Fixture f;
        f.director.set(MascotDirector::Offline);
        f.director.cue(MascotDirector::Done);   // nobody watching: dropped
        QVERIFY(f.spy.isEmpty());
        f.attach();
        QCOMPARE(f.played(), QStringList({ "offline" }));

        f.director.stageDetached();
        f.director.clear(MascotDirector::Offline);
        QCOMPARE(f.spy.size(), 1);
        f.attach();
        QCOMPARE(f.played(), QStringList({ "offline", "rest" }));
    }

    void detachedStageStopsTheClock()
    {
        Fixture f;
        f.attach();
        f.director.stageDetached();
        QTest::qWait(clipMs * 3);
        QCOMPARE(f.played(), QStringList({ "rest" }));
    }

    void posesAreNotTimedByTheirLength()
    {
        // Clips of length 0: an idle round lasts poseRoundMs instead, a
        // reaction as long as the cross-fade.
        Fixture f;
        f.attach(allClips(), 0);
        QTest::qWait(MascotDirector::fadeMs * 2);
        QCOMPARE(f.played(), QStringList({ "rest" }));
        f.director.cue(MascotDirector::TouchLeft);
        QTRY_COMPARE(f.played(), QStringList({ "rest", "touch.l!", "rest" }));
    }

    void modelWithOtherClips()
    {
        // Nothing the manifest names: the first clip is the resting one,
        // it just loops, conditions fall back on it (without restarting
        // it) and cues do nothing.
        Fixture f;
        f.attach({ "walk", "run" });
        f.director.set(MascotDirector::Offline);
        f.director.clear(MascotDirector::Offline);
        f.director.cue(MascotDirector::TouchLeft);
        f.director.set(MascotDirector::Manual, "run");
        QTest::qWait(clipMs * 3);
        QCOMPARE(f.played(), QStringList({ "walk", "run" }));
    }

    void modelWithoutClips()
    {
        Fixture f;
        f.attach({});
        f.director.set(MascotDirector::Offline);
        f.director.cue(MascotDirector::Welcome);
        QVERIFY(f.spy.isEmpty());
    }
};

QTEST_GUILESS_MAIN(TestMascotDirector)
#include "test_mascot_director.moc"
