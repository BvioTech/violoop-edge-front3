import QtQuick

// Choreography controller for the Scheme 2+ wall-phone interaction with a real
// 3D detachable handset inside MascotScene.qml:
//   1. Docked (p = 0): the 3D handset rests straight on the left cradle at the
//      back-wall depth (z = -1.15 m, safely behind Vio's z = 0 plane so
//      wandering right never clips), with earpiece & mouthpiece facing INTO the
//      wall dock (-Z) and the smooth petroleum-ceramic back facing the viewer.
//   2. Pick-up (p: 0 -> 1, ~1.45 s):
//      - Vio crouches slightly and hops up-right toward the wall phone (floor
//        glow shrinks underneath); warm coral-peach base lamp lights on contact.
//      - Vio unhooks the 3D handset; the handset lifts smoothly forward off the
//        wall plane (z: -1.15 -> -0.92 m, giving subtle 3D perspective depth)
//        and performs ONE single unhurried 3D turn around its vertical axis
//        (yaw: 0 -> +102 deg) plus a gentle +11 deg tilt so its 3D ear/mouth
//        cushions face directly down-left toward Vio.
//      - The handset stays hovering calmly in place beside the wall phone
//        (gentle floating breath + subtle GPU cyan soundwave arcs) while Vio
//        hops back down to centre into steady-cyan listening pose.
//   3. Hang-up (p: 1 -> 0): exact reverse — Vio hops back up-right, turns the
//      3D handset cleanly back onto the cradle (pads facing into the phone),
//      turns off the lamp & soundwaves, and hops back down to centre.
Item {
    id: ctrl
    visible: false
    width: 0
    height: 0

    // Inputs wired by HomePage.qml
    property bool active: false          // true while HomePage is visible & fullscreen
    property bool animatePickupOnActivate: false
    property bool callActive: false      // bound to voiceCall.active (or preview flag)
    property string voicePhase: ""       // "" | connecting | listening | thinking | speaking | working
    property bool voiceStalled: false    // true when realtime:link reports stalled
    property real voiceInputLevel: 0.0   // 0..1 live microphone rms01 from realtime:level SSE
    property real voicePlaybackLevel: 0.0 // 0..1 live speaker playbackRms01 from realtime:level SSE
    property var scene: null             // MascotScene (View3D)
    property real stageWidth: 1240
    property real stageHeight: 1080
    // Horizontal off-screen slide offset applied together to the wall dock,
    // coiled cord, and 3D handset during fullscreen enter/exit transitions.
    property real slideOffsetX: 0.0

    // Wall-phone dock geometry on 1240 x 1080 (13:16 aspect ratio matching
    // wall-visortech-base.png).
    readonly property real dockWidth: 204
    readonly property real dockHeight: 251
    readonly property real dockX: Math.max(0, stageWidth - 96 - dockWidth)
    readonly property real dockY: 86
    readonly property real visualDockX: dockX + slideOffsetX

    // Left cradle centre and cord socket anchors on wall-visortech-base.png
    // (416 x 512 frame) plus 3D handset depth planes.
    // Sized at 0.74 of dockHeight (~186 px docked, ~193 px hovering) and given
    // a small sightline compensation (yaw -14 deg, tilt +2.5 deg) while docked
    // so the off-axis 35 deg perspective camera views the handset plumb and
    // centred squarely inside the 2D wall plate's upper & lower cradle pads.
    readonly property real dockedPivotU: 0.350
    readonly property real dockedPivotV: 0.500
    readonly property real handsetHeightRatio: 0.74
    readonly property real dockedWorldZ: -1.15
    readonly property real hoverWorldZ: -0.92
    readonly property real dockedYawDeg: -14.0
    readonly property real dockedTiltDeg: 2.5

    readonly property real baseSocketU: 0.54153
    readonly property real baseSocketV: 0.93265

    // Animation state (0 = docked, 1 = hovering off-hook & Vio back at centre)
    property real progress: 0
    property real velocity: 0
    property real hoverClockSec: 0
    property real waveGainSmooth: 0.0
    property bool seated: false

    // Outputs consumed by HomePage's layers, MascotScene, and WallPhoneCordItem
    property bool lampLit: false

    // Real 3D handset transform (bound to MascotScene's wallHandsetRig)
    property vector3d handsetPosition: Qt.vector3d(1.4, 1.7, dockedWorldZ)
    property real handsetScale: 0.9
    property real handsetYawDeg: 0.0
    property real handsetTiltDeg: 0.0

    // Live projected 2D endpoints for the GPU coiled cord and cyan soundwaves
    property real cordStartX: visualDockX + dockWidth * dockedPivotU
    property real cordStartY: dockY + dockHeight * 0.925
    readonly property real cordEndX: visualDockX + dockWidth * baseSocketU
    readonly property real cordEndY: dockY + dockHeight * baseSocketV
    property real cordAngleRad: 0.0

    property real waveAlpha: 0.0
    property real waveOriginX: visualDockX + dockWidth * dockedPivotU - 48
    property real waveOriginY: dockY + dockHeight * dockedPivotV + 12
    property real wavePhase: 0.0

    // Outputs for Vio's listening side optical ribbons and speaking floor glow.
    property real listeningPresence: 0.0
    property real smoothedVoiceLevel: 0.0
    property real speakingFloorPresence: 0.0
    property real smoothedPlaybackLevel: 0.0
    property real floorRipplePhase: 0.0

    property vector3d rigOffset: Qt.vector3d(0, 0, 0)
    property real rigTiltDeg: 0.0
    property real floorScale: 1.0

    signal seatedChangedByUser(bool nowSeated)

    // Ticks at display VSync ONLY while transitioning or while hovering
    // off-hook (for gentle float breath & soundwave arcs). Completely idle
    // (0% CPU) when docked.
    FrameAnimation {
        id: ticker
        running: ctrl.active && (ctrl.progress !== (ctrl.callActive ? 1 : 0) || ctrl.progress > 0)
        onTriggered: ctrl.step(frameTime)
    }

    // Recompute the 3D handset placement whenever the View3D resizes or
    // switches camera framing (home 220x220 -> fullscreen 1240x1080).
    Connections {
        target: ctrl.scene
        function onWidthChanged() { ctrl.evaluatePose() }
        function onHeightChanged() { ctrl.evaluatePose() }
        function onCameraDistanceChanged() { ctrl.evaluatePose() }
        function onCameraHeightChanged() { ctrl.evaluatePose() }
        function onCameraPitchChanged() { ctrl.evaluatePose() }
    }

    onActiveChanged: {
        const shouldAnimatePickup = animatePickupOnActivate
        animatePickupOnActivate = false
        if (!active)
            resetVisuals()
        else if (callActive && !shouldAnimatePickup)
            snapToConnected()
        else
            evaluatePose()
    }

    onCallActiveChanged: {
        if (!callActive && seated) {
            seated = false
            seatedChangedByUser(false)
        }
        if (active)
            evaluatePose()
    }

    onVoicePhaseChanged: {
        if (active && progress > 0.0001)
            evaluatePose()
    }

    onVoiceStalledChanged: {
        if (active && progress > 0.0001)
            evaluatePose()
    }

    onStageWidthChanged: evaluatePose()
    onStageHeightChanged: evaluatePose()
    onSlideOffsetXChanged: evaluatePose()

    function clamp(x, a, b) {
        return Math.min(b, Math.max(a, x))
    }

    function mix(a, b, t) {
        return a + (b - a) * t
    }

    // Quintic smootherstep for silky, zero-jerk 3D handset rotation and lift.
    function smoother(t) {
        return t * t * t * (t * (t * 6 - 15) + 10)
    }

    function smooth(t) {
        return t * t * (3 - 2 * t)
    }

    function interval(p, a, b) {
        return clamp((p - a) / (b - a), 0, 1)
    }

    // Resets only the local animation pose without breaking the declarative
    // `callActive` binding owned by HomePage / VoiceCallStore.
    function resetVisuals() {
        progress = 0
        velocity = 0
        hoverClockSec = 0
        if (seated) {
            seated = false
            seatedChangedByUser(false)
        }
        applyDocked()
    }

    function targetWaveGain() {
        if (voiceStalled || voicePhase === "connecting")
            return 0.28
        if (voicePhase === "speaking")
            return 0.30
        if (voicePhase === "working")
            return 0.22
        if (voicePhase === "thinking")
            return 0.40
        return 0.88
    }

    function targetWaveSpeed() {
        if (voiceStalled || voicePhase === "connecting" || voicePhase === "working")
            return 0.45
        if (voicePhase === "speaking")
            return 0.54
        if (voicePhase === "thinking")
            return 0.55
        return 0.78
    }

    function targetListeningPresence() {
        if (!callActive || progress < 0.96 || voiceStalled)
            return 0.0
        return (voicePhase === "listening" || voicePhase === "") ? 1.0 : 0.0
    }

    function targetSpeakingFloorPresence() {
        if (!callActive || progress < 0.96 || voiceStalled)
            return 0.0
        return voicePhase === "speaking" ? 1.0 : 0.0
    }

    function targetRigTiltDeg() {
        if (!callActive || progress < 0.999)
            return 0.0
        if (voiceStalled)
            return 0.0
        if (voicePhase === "speaking")
            return Math.sin(hoverClockSec * 3.1) * 2.2
        if (voicePhase === "listening" || voicePhase === "")
            return -2.2
        return 0.0
    }

    function snapToConnected() {
        progress = 1
        velocity = 0
        hoverClockSec = 0.25
        waveGainSmooth = targetWaveGain()
        listeningPresence = targetListeningPresence()
        smoothedVoiceLevel = clamp(voiceInputLevel, 0.0, 1.0)
        speakingFloorPresence = targetSpeakingFloorPresence()
        smoothedPlaybackLevel = clamp(voicePlaybackLevel, 0.0, 1.0)
        rigTiltDeg = targetRigTiltDeg()
        evaluatePose()
        if (!seated) {
            seated = true
            seatedChangedByUser(true)
        }
    }

    function updateHandset3D(screenX, screenY, worldZ, yawDeg, tiltDeg, cordTiltDeg) {
        handsetYawDeg = yawDeg
        handsetTiltDeg = tiltDeg
        // 3D Y-up counter-clockwise tilt (+cordTiltDeg) equals negative clockwise
        // angle in WallPhoneCordItem's 2D Y-down coordinates.
        cordAngleRad = -cordTiltDeg * Math.PI / 180.0

        const visualScreenX = screenX + slideOffsetX
        const dockCx = dockX + dockWidth * dockedPivotU
        const dockCy = dockY + dockHeight * dockedPivotV
        const dockedHeightPx = dockHeight * handsetHeightRatio

        if (scene && scene.width > 0 && scene.height > 0) {
            const pose = scene.computeWallHandsetPose(
                visualScreenX, screenY, worldZ,
                dockCx, dockCy, dockedHeightPx, dockedWorldZ,
                yawDeg, tiltDeg
            )
            if (pose) {
                handsetPosition = pose.position
                handsetScale = pose.scale
                if (isFinite(pose.socketScreen.x) && isFinite(pose.socketScreen.y)) {
                    cordStartX = pose.socketScreen.x
                    cordStartY = pose.socketScreen.y
                }
                if (isFinite(pose.waveScreen.x) && isFinite(pose.waveScreen.y)) {
                    waveOriginX = pose.waveScreen.x
                    waveOriginY = pose.waveScreen.y
                }
                return
            }
        }
        // Fallback before View3D has non-zero geometry.
        cordStartX = visualScreenX
        cordStartY = screenY + dockedHeightPx * 0.46
        waveOriginX = visualScreenX - 42
        waveOriginY = screenY + 10
    }

    function applyDocked() {
        lampLit = false
        waveGainSmooth = 0.0
        waveAlpha = 0.0
        wavePhase = 0.0
        listeningPresence = 0.0
        smoothedVoiceLevel = 0.0
        speakingFloorPresence = 0.0
        smoothedPlaybackLevel = 0.0
        floorRipplePhase = 0.0
        rigOffset = Qt.vector3d(0, 0, 0)
        rigTiltDeg = 0.0
        floorScale = 1.0
        const dockCx = dockX + dockWidth * dockedPivotU
        const dockCy = dockY + dockHeight * dockedPivotV
        updateHandset3D(dockCx, dockCy, dockedWorldZ, dockedYawDeg, dockedTiltDeg, 0.0)
    }

    function step(frameTimeSec) {
        const dtSec = Math.min(0.046, frameTimeSec > 0 ? frameTimeSec : 0.016)
        const dtMs = dtSec * 1000.0
        const target = callActive ? 1.0 : 0.0
        if (progress !== target) {
            const dir = target > 0.5 ? 1.0 : -1.0
            velocity += (dir - velocity) * (1.0 - Math.exp(-dtMs / 58.0))
            progress = clamp(progress + dtMs * velocity / 1450.0, 0.0, 1.0)
            if (progress === target)
                velocity = 0.0
        }
        if (progress > 0.45) {
            hoverClockSec += dtSec
            wavePhase = (wavePhase + dtSec * targetWaveSpeed()) % 1.0
            floorRipplePhase = (floorRipplePhase + dtSec / 2.1) % 1.0
        } else {
            hoverClockSec = 0
            wavePhase = 0
            floorRipplePhase = 0
        }
        const waveLerp = 1.0 - Math.exp(-dtMs / 110.0)
        waveGainSmooth += (targetWaveGain() - waveGainSmooth) * waveLerp
        if (waveGainSmooth < 0.002 && targetWaveGain() === 0.0)
            waveGainSmooth = 0.0

        const presenceTarget = targetListeningPresence()
        const presenceLerp = 1.0 - Math.exp(-dtMs / 140.0)
        listeningPresence += (presenceTarget - listeningPresence) * presenceLerp
        if (listeningPresence < 0.002 && presenceTarget === 0.0)
            listeningPresence = 0.0

        // Voice level envelope for the listening side ribbons (fast attack,
        // smooth release). Uses live microphone rms01 during a real session.
        const rawLevel = presenceTarget > 0.5
            ? (voicePhase === ""
               ? clamp(0.22 + 0.16 * Math.sin(hoverClockSec * 3.1) + 0.09 * Math.sin(hoverClockSec * 7.3), 0.0, 1.0)
               : clamp(voiceInputLevel, 0.0, 1.0))
            : 0.0
        const levelTauMs = rawLevel > smoothedVoiceLevel ? 45.0 : 155.0
        smoothedVoiceLevel += (rawLevel - smoothedVoiceLevel) * (1.0 - Math.exp(-dtMs / levelTauMs))
        if (smoothedVoiceLevel < 0.002 && rawLevel === 0.0)
            smoothedVoiceLevel = 0.0

        // Floor glow appears while Vio is speaking, pulsing with live speaker
        // playbackRms01 (or a gentle cadence fallback when telemetry is quiet).
        const speakFloorTarget = targetSpeakingFloorPresence()
        speakingFloorPresence += (speakFloorTarget - speakingFloorPresence) * presenceLerp
        if (speakingFloorPresence < 0.002 && speakFloorTarget === 0.0)
            speakingFloorPresence = 0.0

        const rawPlay = speakFloorTarget > 0.5
            ? (voicePlaybackLevel > 0.01
               ? clamp(voicePlaybackLevel, 0.0, 1.0)
               : clamp(0.20 + 0.14 * Math.sin(hoverClockSec * 4.2) + 0.08 * Math.sin(hoverClockSec * 8.7), 0.0, 1.0))
            : 0.0
        const playTauMs = rawPlay > smoothedPlaybackLevel ? 50.0 : 160.0
        smoothedPlaybackLevel += (rawPlay - smoothedPlaybackLevel) * (1.0 - Math.exp(-dtMs / playTauMs))
        if (smoothedPlaybackLevel < 0.002 && rawPlay === 0.0)
            smoothedPlaybackLevel = 0.0

        const tiltLerp = 1.0 - Math.exp(-dtMs / 160.0)
        rigTiltDeg += (targetRigTiltDeg() - rigTiltDeg) * tiltLerp
        if (Math.abs(rigTiltDeg) < 0.01 && targetRigTiltDeg() === 0.0)
            rigTiltDeg = 0.0

        evaluatePose()
    }

    function evaluatePose() {
        if (!active || stageWidth <= 0 || stageHeight <= 0) {
            applyDocked()
            return
        }
        if (progress <= 0.0001) {
            applyDocked()
            return
        }

        const p = progress
        const unit = stageHeight / 981.8
        const dockCx = dockX + dockWidth * dockedPivotU
        const dockCy = dockY + dockHeight * dockedPivotV

        // 1. Real 3D handset lift + single smooth quarter-turn (0 -> +102 deg)
        //    so earpiece & mouthpiece sweep continuously from facing INTO the
        //    wall dock (-Z) to facing LEFT toward Vio (-X, slightly angled
        //    toward the viewer to show the 3D recessed cushions & ports).
        const liftT = smoother(interval(p, 0.40, 0.78))
        const turnT = smoother(interval(p, 0.42, 0.82))
        const hoverBlend = smooth(interval(p, 0.72, 0.95))
        const hoverBob = Math.sin(hoverClockSec * 2.6) * 5.2 * hoverBlend
        const hoverSwayDeg = Math.sin(hoverClockSec * 1.8) * 1.4 * hoverBlend

        const targetHoverCx = dockCx - 54.0 * unit
        const targetHoverCy = dockCy - 8.0 * unit
        const recCx = mix(dockCx, targetHoverCx, liftT)
        const recCy = mix(dockCy, targetHoverCy, liftT) + hoverBob
        const recWorldZ = mix(dockedWorldZ, hoverWorldZ, liftT)
        const recYawDeg = mix(dockedYawDeg, 102.0, turnT)
        const recTiltDeg = mix(dockedTiltDeg, 11.0, liftT) + hoverSwayDeg
        const cordTiltDeg = 11.0 * liftT + hoverSwayDeg

        lampLit = p >= 0.38
        updateHandset3D(recCx, recCy, recWorldZ, recYawDeg, recTiltDeg, cordTiltDeg)

        // Subtle cyan soundwave arcs radiating down-left from the cushions:
        // full-strength while listening, softer while Vio is speaking, and
        // dimmed while connecting/thinking/working/stalled.
        waveAlpha = smooth(interval(p, 0.74, 0.98)) * waveGainSmooth

        // 2. Vio choreography: crouch -> hop up-right to unhook -> hop back
        //    down to centre while the 3D handset stays hovering in place.
        if (p >= 0.999) {
            floorScale = 1.0
            rigOffset = Qt.vector3d(0, 0, 0)
            if (callActive && !seated) {
                seated = true
                seatedChangedByUser(true)
            }
            return
        }

        let homeX = stageWidth * 0.5
        let homeY = stageHeight * (198.0 / 1080.0)
        if (scene && scene.loadState === "ready") {
            const pt = scene.crownScreenPoint(false)
            if (isFinite(pt.x) && isFinite(pt.y) && pt.y > 0 && pt.y < stageHeight) {
                homeX = pt.x
                homeY = pt.y
            }
        }

        const approach = smooth(interval(p, 0.08, 0.40))
        const returnT = smooth(interval(p, 0.54, 0.96))
        const crouch = Math.sin(Math.PI * interval(p, 0.0, 0.14))
        const arcOut = Math.sin(Math.PI * approach)
        const arcBack = Math.sin(Math.PI * returnT)
        const nudge = Math.sin(Math.PI * interval(p, 0.40, 0.48))

        const nearScale = 0.80
        const tapX = clamp(dockX + dockWidth * 0.14, stageWidth * 0.5, stageWidth - 260 * unit)
        const tapY = dockY + dockHeight * 0.95

        const scale = mix(mix(1.0, nearScale, approach), 1.0, returnT)
        const x = mix(mix(homeX, tapX, approach), homeX, returnT)
                  - crouch * 2.6 * unit - arcOut * 3.0 * unit
        const y = mix(mix(homeY, tapY, approach), homeY, returnT)
                  + crouch * 4.5 * unit
                  - arcOut * Math.min(20.0 * unit, Math.abs(homeY - tapY) * 0.14)
                  - arcBack * Math.min(14.0 * unit, Math.abs(homeY - tapY) * 0.14)
                  - nudge * 6.0 * unit

        floorScale = 1.0 - 0.56 * approach * (1.0 - returnT)
        if (scene)
            rigOffset = scene.computeRigOffset(x, y, scale)
    }
}
