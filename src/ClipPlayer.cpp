#include "ClipPlayer.h"

#include <QDebug>
#include <QList>
#include <QPair>
#include <QQuaternion>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQmlListReference>
#include <QUrl>
#include <QVariant>
#include <QVector3D>

#include <algorithm>

namespace {

// One glTF clip as RuntimeLoader generates it.
struct Clip
{
    QObject *timeline = nullptr;
    QObject *animation = nullptr; // may be null if the importer's layout changes
    QString name;
};

QList<Clip> findClips(QObject *sceneRoot)
{
    QList<Clip> clips;
    if (!sceneRoot)
        return clips;
    const auto objects = sceneRoot->findChildren<QObject *>();
    for (QObject *object : objects) {
        if (!object->inherits("QQuickTimeline"))
            continue;
        Clip clip;
        clip.timeline = object;
        // The generated QQuickTimelineAnimation is expected to be a
        // QObject child of its Timeline, but also look in the Timeline's
        // `animations` list in case it isn't parented that way.
        const auto children = object->findChildren<QObject *>();
        for (QObject *child : children) {
            if (child->inherits("QQuickTimelineAnimation")) {
                clip.animation = child;
                break;
            }
        }
        if (!clip.animation) {
            QQmlListReference list(object, "animations");
            if (list.isValid() && list.count() > 0)
                clip.animation = list.at(0);
        }
        clip.name = clip.animation ? clip.animation->objectName() : QString();
        if (clip.name.isEmpty())
            clip.name = QStringLiteral("clip %1").arg(clips.size());
        clips.append(clip);
    }
    return clips;
}

// Same threshold as MascotScene.qml's hideCollapsedNodes(): a node scaled
// down this far is the model's way of saying "hidden".
bool isCollapsed(const QVariant &scale)
{
    const QVector3D s = scale.value<QVector3D>();
    return qMax(qAbs(s.x()), qMax(qAbs(s.y()), qAbs(s.z()))) < 0.001f;
}

// How long (in timeline frames = ms) a hidden<->shown switch may take: far
// below one display frame, so no rendered frame lands inside it.
const qreal switchFrames = 0.01;

// Whether going from `from` to `to` on `property` is the model switching
// something on or off rather than moving it.
bool isSwitch(const QByteArray &property, const QVariant &from, const QVariant &to)
{
    return property == "scale" && isCollapsed(from) != isCollapsed(to);
}

// A property some keyframe group of a timeline animates.
struct Animated
{
    QObject *target;
    QByteArray property;
};

QList<Animated> animatedProperties(QObject *timeline)
{
    QList<Animated> result;
    const auto children = timeline->findChildren<QObject *>();
    for (QObject *group : children) {
        if (!group->inherits("QQuickKeyframeGroup"))
            continue;
        QObject *target = group->property("target").value<QObject *>();
        const QByteArray property = group->property("property").toString().toLatin1();
        if (target && !property.isEmpty())
            result.append({ target, property });
    }
    return result;
}

} // namespace

ClipPlayer::ClipPlayer(QObject *parent)
    : QObject(parent)
{
}

void ClipPlayer::attach(QObject *sceneRoot)
{
    detach();
    if (!sceneRoot)
        return;
    m_sceneRoot = sceneRoot;
    closeLoops();
    restoreHolds();
    const auto clips = findClips(sceneRoot);
    for (const Clip &clip : clips) {
        m_clipNames.append(clip.name);
        // Timeline frames are milliseconds: the importer lays a clip out
        // on 0..length and gives its animation that duration.
        m_clipDurations.append(qRound(clip.timeline->property("endFrame").toReal()
                                      - clip.timeline->property("startFrame").toReal()));
    }
    // Started before the clips are announced, so that whoever hears of
    // them can already stop() it (the home page, when hidden).
    if (!m_clipNames.isEmpty())
        play(m_clipNames.first());
    emit clipNamesChanged();
}

void ClipPlayer::detach()
{
    cancelFade();
    m_sceneRoot = nullptr;
    if (!m_clipNames.isEmpty()) {
        m_clipNames.clear();
        m_clipDurations.clear();
        emit clipNamesChanged();
    }
    if (!m_currentClip.isEmpty()) {
        m_currentClip.clear();
        emit currentClipChanged();
    }
    if (m_paused) {
        m_paused = false;
        emit pausedChanged();
    }
}

bool ClipPlayer::play(const QString &name, bool loop, int fadeMs)
{
    const auto clips = findClips(m_sceneRoot);
    const Clip *wanted = nullptr;
    for (const Clip &clip : clips) {
        if (clip.name == name) {
            wanted = &clip;
            break;
        }
    }
    if (!wanted) {
        qWarning() << "ClipPlayer: no clip named" << name;
        return false;
    }
    // Carry forward any in-progress fade back to rest (properties not animated
    // by the outgoing clip) before cancelFade() drops them, so a rapid clip
    // switch never leaves a property (e.g. VioLightCue) stranded mid-fade.
    QList<Faded> carriedOver;
    for (const Faded &f : std::as_const(m_faded)) {
        if (!f.target || f.animatedByNew)
            continue;
        carriedOver.append({ f.target, f.property, f.target->property(f.property), false, f.to });
    }
    cancelFade();

    // What is on screen now, for every property a playing clip animates.
    QList<Faded> faded;
    if (fadeMs > 0) {
        for (const Clip &clip : clips) {
            if (!clip.timeline->property("enabled").toBool())
                continue;
            for (const Animated &a : animatedProperties(clip.timeline))
                faded.append({ a.target, a.property, a.target->property(a.property), false, QVariant() });
        }
        for (const Faded &c : std::as_const(carriedOver)) {
            const bool alreadyCaptured = std::any_of(faded.cbegin(), faded.cend(), [&](const Faded &f) {
                return f.target == c.target && f.property == c.property;
            });
            if (!alreadyCaptured)
                faded.append(c);
        }
    }

    // Restore carried-over properties to their rest values before enabling the
    // new clip: if fadeMs <= 0 they snap cleanly to rest; if fadeMs > 0 and the
    // new clip doesn't animate them, reading f.target->property() below yields
    // the true rest target instead of the interrupted mid-fade value.
    for (const Faded &c : std::as_const(carriedOver)) {
        if (c.target)
            c.target->setProperty(c.property, c.to);
    }

    // Old clip(s) off first - see the header for why the order matters.
    for (const Clip &clip : clips) {
        if (clip.animation)
            clip.animation->setProperty("running", false);
        clip.timeline->setProperty("enabled", false);
    }
    // Rewind before enabling: a clip that has played before was left
    // wherever it was stopped, and both the first frame shown and the
    // fade's progress read this.
    wanted->timeline->setProperty("currentFrame", wanted->timeline->property("startFrame"));
    wanted->timeline->setProperty("enabled", true);
    if (wanted->animation) {
        // -1 is Animation.Infinite. An animation that ran through its one
        // loop stops on the clip's last frame, which the still enabled
        // timeline keeps showing.
        wanted->animation->setProperty("loops", loop ? -1 : 1);
        QMetaObject::invokeMethod(wanted->animation, "restart");
    }

    if (fadeMs > 0) {
        // Only properties the old clip animated are faded. One that just
        // the new clip animates was at rest before the switch and the new
        // clip takes it from there by itself.
        const auto animatedNow = animatedProperties(wanted->timeline);
        for (Faded &f : faded) {
            for (const Animated &a : animatedNow) {
                if (a.target == f.target && a.property == f.property) {
                    f.animatedByNew = true;
                    break;
                }
            }
            if (!f.animatedByNew)
                f.to = f.target->property(f.property);
        }
        // Drop what cannot or need not be blended.
        faded.removeIf([](const Faded &f) {
            const int type = f.from.userType();
            if (type != QMetaType::QVector3D && type != QMetaType::QQuaternion)
                return true;
            return !f.animatedByNew && (f.from == f.to || isSwitch(f.property, f.from, f.to));
        });
        if (!faded.isEmpty()) {
            m_faded = faded;
            m_fadeMs = fadeMs;
            m_fadeTimeline = wanted->timeline;
            connect(wanted->timeline, SIGNAL(currentFrameChanged()), this, SLOT(onFadeFrame()));
            onFadeFrame(); // frame 0: back to the captured pose before anything renders
        }
    }

    if (m_currentClip != name) {
        m_currentClip = name;
        emit currentClipChanged();
    }
    // The clip restarts running, whatever the previous one was doing.
    if (m_paused) {
        m_paused = false;
        emit pausedChanged();
    }
    return true;
}

void ClipPlayer::stop()
{
    cancelFade();
    const auto clips = findClips(m_sceneRoot);
    for (const Clip &clip : clips) {
        if (clip.animation)
            clip.animation->setProperty("running", false);
    }
    if (m_paused) {
        m_paused = false;
        emit pausedChanged();
    }
}

void ClipPlayer::onFadeFrame()
{
    if (!m_fadeTimeline) {
        cancelFade();
        return;
    }
    const qreal t = qBound(0.0, m_fadeTimeline->property("currentFrame").toReal() / m_fadeMs, 1.0);
    const float eased = float(t * t * (3 - 2 * t)); // smoothstep
    for (const Faded &f : std::as_const(m_faded)) {
        if (!f.target)
            continue;
        const QVariant to = f.animatedByNew ? f.target->property(f.property) : f.to;
        if (f.animatedByNew && (t >= 1 || isSwitch(f.property, f.from, to)))
            continue; // the clip's own value stands
        if (to.userType() == QMetaType::QQuaternion) {
            f.target->setProperty(f.property, QQuaternion::slerp(f.from.value<QQuaternion>(), to.value<QQuaternion>(), eased));
        } else {
            const QVector3D a = f.from.value<QVector3D>();
            f.target->setProperty(f.property, a + (to.value<QVector3D>() - a) * eased);
        }
    }
    if (t >= 1)
        cancelFade();
}

void ClipPlayer::cancelFade()
{
    if (m_fadeTimeline)
        disconnect(m_fadeTimeline, SIGNAL(currentFrameChanged()), this, SLOT(onFadeFrame()));
    m_fadeTimeline = nullptr;
    m_faded.clear();
}

int ClipPlayer::restoreHolds()
{
    QQmlEngine *engine = qmlEngine(m_sceneRoot.data());
    if (!engine) {
        qWarning() << "ClipPlayer: no QML engine for" << m_sceneRoot.data();
        return 0;
    }
    QQmlComponent keyframeComponent(engine);
    keyframeComponent.setData("import QtQuick.Timeline\nKeyframe {}", QUrl());

    struct Key
    {
        qreal frame;
        QObject *object;
    };

    int inserted = 0;
    const auto clips = findClips(m_sceneRoot);
    for (const Clip &clip : clips) {
        // Pass 1: every group's keys in frame order, and the smallest gap
        // between neighbours anywhere in the clip (= its sampling interval).
        QList<QPair<QObject *, QList<Key>>> groups;
        qreal interval = 0;
        const auto children = clip.timeline->findChildren<QObject *>();
        for (QObject *group : children) {
            if (!group->inherits("QQuickKeyframeGroup"))
                continue;
            QQmlListReference keyframes(group, "keyframes");
            if (!keyframes.isValid() || !keyframes.canAppend())
                continue;
            QList<Key> keys;
            for (qsizetype i = 0; i < keyframes.count(); ++i)
                keys.append({ keyframes.at(i)->property("frame").toReal(), keyframes.at(i) });
            std::sort(keys.begin(), keys.end(), [](const Key &a, const Key &b) { return a.frame < b.frame; });
            for (qsizetype i = 1; i < keys.size(); ++i) {
                const qreal gap = keys[i].frame - keys[i - 1].frame;
                if (gap > 0 && (interval == 0 || gap < interval))
                    interval = gap;
            }
            groups.append({ group, keys });
        }
        if (interval <= 0)
            continue;

        // Pass 2: a gap of two intervals or more means keys were dropped
        // there, i.e. the value held (1.5 rather than 2 to tolerate the
        // float jitter in real key times).
        for (const auto &entry : std::as_const(groups)) {
            QQmlListReference keyframes(entry.first, "keyframes");
            const QList<Key> &keys = entry.second;
            const bool isScale = entry.first->property("property").toString() == QLatin1String("scale");
            for (qsizetype i = 1; i < keys.size(); ++i) {
                // A scale segment with one end collapsed is the model
                // switching something on or off, not a motion - see the
                // header. It must not be interpolated at all, whether or
                // not keys were dropped in it.
                const bool isSwitch = isScale
                    && ::isSwitch("scale", keys[i - 1].object->property("value"), keys[i].object->property("value"));
                const qreal gap = keys[i].frame - keys[i - 1].frame;
                if (!isSwitch && gap < interval * 1.5)
                    continue;
                const qreal holdFor = isSwitch ? gap - qMin(gap / 2, switchFrames) : gap - interval;
                QObject *keyframe = keyframeComponent.create();
                if (!keyframe) {
                    qWarning() << "ClipPlayer: cannot create Keyframe:"
                               << keyframeComponent.errorString();
                    return inserted;
                }
                keyframe->setParent(entry.first);
                keyframe->setProperty("frame", keys[i - 1].frame + holdFor);
                keyframe->setProperty("value", keys[i - 1].object->property("value"));
                keyframes.append(keyframe);
                ++inserted;
            }
        }
    }

    qInfo() << "ClipPlayer: restored" << inserted << "held keyframe(s) in" << clips.size() << "clip(s)";
    return inserted;
}

int ClipPlayer::closeLoops()
{
    QQmlEngine *engine = qmlEngine(m_sceneRoot.data());
    if (!engine) {
        qWarning() << "ClipPlayer: no QML engine for" << m_sceneRoot.data();
        return 0;
    }

    // QQuickKeyframe has no public C++ header; instantiate it by its QML
    // name instead.
    QQmlComponent keyframeComponent(engine);
    keyframeComponent.setData("import QtQuick.Timeline\nKeyframe {}", QUrl());

    int patched = 0;
    const auto objects = m_sceneRoot->findChildren<QObject *>();
    for (QObject *timeline : objects) {
        if (!timeline->inherits("QQuickTimeline"))
            continue;
        const qreal startFrame = timeline->property("startFrame").toReal();

        const auto groups = timeline->findChildren<QObject *>();
        for (QObject *group : groups) {
            if (!group->inherits("QQuickKeyframeGroup"))
                continue;
            QQmlListReference keyframes(group, "keyframes");
            if (!keyframes.isValid() || !keyframes.canAppend() || keyframes.count() == 0)
                continue;

            QObject *first = nullptr;
            QObject *last = nullptr;
            for (qsizetype i = 0; i < keyframes.count(); ++i) {
                QObject *keyframe = keyframes.at(i);
                const qreal frame = keyframe->property("frame").toReal();
                if (!first || frame < first->property("frame").toReal())
                    first = keyframe;
                if (!last || frame > last->property("frame").toReal())
                    last = keyframe;
            }
            if (first->property("frame").toReal() <= startFrame)
                continue; // already keyed at the loop start

            QObject *keyframe = keyframeComponent.create();
            if (!keyframe) {
                qWarning() << "ClipPlayer: cannot create Keyframe:"
                           << keyframeComponent.errorString();
                return patched;
            }
            keyframe->setParent(group);
            keyframe->setProperty("frame", startFrame);
            keyframe->setProperty("value", last->property("value"));
            keyframes.append(keyframe);
            ++patched;
        }
    }

    qInfo() << "ClipPlayer: closed the loop on" << patched << "keyframe group(s)";
    return patched;
}

void ClipPlayer::setPaused(bool paused)
{
    if (paused == m_paused)
        return;
    // Only the clip that is playing: play() stops the others, and Qt
    // warns about pausing an animation that isn't running.
    bool found = false;
    const auto clips = findClips(m_sceneRoot);
    for (const Clip &clip : clips) {
        if (clip.animation && clip.animation->property("running").toBool()) {
            clip.animation->setProperty("paused", paused);
            found = true;
        }
    }
    if (!found) {
        qWarning() << "ClipPlayer: no running clip to" << (paused ? "pause" : "resume");
        return;
    }
    m_paused = paused;
    emit pausedChanged();
}
