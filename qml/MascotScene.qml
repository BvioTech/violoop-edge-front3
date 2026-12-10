import QtQuick
import QtQuick3D
import QtQuick3D.AssetUtils
import EdgeFrontQt.Core

// The home page's 3D scene: the mascot model, loaded at run time from a
// glTF file by Quick3D's RuntimeLoader, with the designer's camera,
// lights, probes and glass shader around it. HomePage.qml puts the
// gestures and the controls on top; this file is what stays the same
// wherever the model is shown.
//
// RuntimeLoader is the approach qt3d-spike spent several real-hardware
// rounds validating (see ../demos/qt3d-spike/docs/findings.md and
// ../demos/qt3d-spike/runtime_loader.qml, which this View3D/camera setup
// mirrors).
//
// RuntimeLoader auto-plays whatever animation is baked into the glTF: its
// generated QtQuickTimeline TimelineAnimation defaults to `running: true`
// and `loops: Animation.Infinite` (confirmed by reading
// qtquick3d/src/assetutils/qssgqmlutilities.cpp), so no Timer/loop wiring
// is needed to keep it playing. What it does NOT do is close the loop:
// glTF keyframes rarely start at t=0, and the timeline fills that gap by
// blending in from the rest pose on every wrap-around (a twitch once per
// cycle). ClipPlayer (src/ClipPlayer.h) patches the generated timelines
// once the model has loaded - see that header.
//
// Asset: assets/away/VIO_DesktopPet.glb, the designer's mascot model
// (tracked via git-lfs, see ../.gitattributes). It is a file beside the
// executable, not a resource inside it - see CMakeLists.txt. Unlike the CesiumMan placeholder it
// replaced (one walk cycle), it carries 27 clips named by event
// ("idle.default", "welcome", "listening", "speaking", "touch.left", ...). RuntimeLoader only ever
// shows the first one by itself; `clips` switches between them. Which
// event plays which clip is not wired up - see
// ../docs/user-model-spec.md.
View3D {
    id: scene
    camera: mainCamera

    // The camera: 35 degrees of vertical field of view, at
    // (0, 1.10, 5.10), pitched -5.7 degrees, the model facing it
    // squarely. Those are the designer's numbers (qt/VioPreview.qml in
    // their 2026-11-13 package) and the defaults here. HomePage.qml's
    // 220 px mascot slot overrides them (closer, lower) so the model fills
    // the slot instead of sitting in the middle of a full-screen view -
    // the same numbers would otherwise shrink it to a thumbnail.
    //
    // Their later previews (2026-11-15, 2026-11-17) move it in to
    // (0, 1.04, 3.85), backing off to 4.11 for the "working" clip, and
    // shift the picture down a little. Not followed: the character
    // covering that much more of the screen costs a quarter of the frame
    // rate (dev1, 2026-11-17: idle.default 39 fps against 56).
    property real cameraDistance: 5.10
    property real cameraHeight: 1.10
    property real cameraPitch: -5.7
    readonly property vector3d cameraPosition: Qt.vector3d(0, cameraHeight, cameraDistance)

    // The home slot sits on the page's near-black background, not on its
    // own full-screen black field: draw the view with transparency there so
    // the 220 px rectangle does not read as a slightly different square.
    property bool transparentBackground: false

    // The floor is scaled for the full-screen composition; in the home's
    // 220 px slot it would cover most of the view with its own dark glow and
    // read as a square. The slot turns it off and keeps just the character.
    property bool showFloor: true
    // Scales the floor footprint while keeping it anchored on the ground
    // (used when Vio hops up toward the wall phone and returns).
    property real floorScale: 1.0
    // Fades the floor glow smoothly during the home <-> fullscreen hero zoom.
    property real floorOpacity: 1.0
    // Voice-reactive listening floor halo & expanding ripple uniforms.
    property real voicePresence: 0.0
    property real voiceLevel: 0.0
    property real voicePulse: 0.0
    // World-space offset & gentle Z-roll applied to the character and its
    // scoped lights together so Vio can move toward the back wall or lean
    // attentively during voice calls without altering light attenuation or
    // lifting the floor off the ground.
    property vector3d rigOffset: Qt.vector3d(0, 0, 0)
    property real rigTiltDeg: 0.0
    // Top of Vio's helmet cap in bind-pose meters (calibrated against the
    // 1240 x 1080 fullscreen camera and wall-call contact screenshot).
    readonly property vector3d restCrownLocal: Qt.vector3d(0, 1.54, 0)

    // Real 3D detachable wall-phone handset (exported from design-source
    // wall-phone.blend, unit height = 1.0 m; at yaw = 0 pads face -Z into the
    // wall dock, smooth ceramic spine faces +Z toward viewer).
    property url wallHandsetModelSource: callWallReceiverModelUrl
    property bool showWallHandset: false
    property vector3d wallHandsetPosition: Qt.vector3d(1.4, 1.7, -1.15)
    property real wallHandsetScale: 0.9
    property real wallHandsetYaw: 0.0
    property real wallHandsetTilt: 0.0
    property Model wallHandsetModel: null
    // Exact local-space anchors from assets/call/wall-phone-receiver.glb:
    //  - wallHandsetSocketLocal: centre of "Flush handset port" on the bottom
    //  - wallHandsetWaveLocal: midpoint just in front of the ear/mouth cushions
    readonly property vector3d wallHandsetSocketLocal: Qt.vector3d(0.0275, -0.4596, -0.0204)
    readonly property vector3d wallHandsetWaveLocal: Qt.vector3d(-0.025, 0.0, -0.22)

    // Projects a 2D pixel (screenX, screenY) onto the world plane z = worldZ
    // along the active PerspectiveCamera ray, returning { point, rayDist, tanHalf }.
    function screenToWorldOnZPlane(screenX, screenY, worldZ) {
        const th = scene.cameraPitch * Math.PI / 180.0
        const fy = Math.sin(th)
        const fz = -Math.cos(th)
        const uy = Math.cos(th)
        const uz = Math.sin(th)
        const tanHalf = Math.tan((mainCamera.fieldOfView * 0.5) * Math.PI / 180.0)

        const rx = ((screenX - scene.width * 0.5) / (scene.height * 0.5)) * tanHalf
        const ry = ((scene.height * 0.5 - screenY) / (scene.height * 0.5)) * tanHalf

        const dx = rx
        const dy = fy + ry * uy
        const dz = fz + ry * uz
        if (Math.abs(dz) < 1e-5)
            return null

        const t = (worldZ - scene.cameraDistance) / dz
        return {
            point: Qt.vector3d(t * dx, scene.cameraHeight + t * dy, worldZ),
            rayDist: t,
            tanHalf: tanHalf
        }
    }

    // Computes the 3D handset's rigid world transform (fixed physical size
    // calibrated at the docked cradle center on dockedWorldZ so lifting forward
    // in Z enlarges it purely via real 3D perspective) and synchronously
    // projects its bottom cord socket and cushion-front wave origin into 2D
    // View3D pixels with zero frame lag.
    function computeWallHandsetPose(screenX, screenY, worldZ, dockScreenX, dockScreenY, dockedHeightPx, dockedWorldZ, yawDeg, tiltDeg) {
        if (scene.width <= 0 || scene.height <= 0)
            return null

        const cur = scene.screenToWorldOnZPlane(screenX, screenY, worldZ)
        const dockRef = scene.screenToWorldOnZPlane(dockScreenX, dockScreenY, dockedWorldZ)
        if (!cur || !dockRef || dockRef.rayDist <= 0.1)
            return null

        const physicalHeight = (dockedHeightPx / scene.height) * (2.0 * dockRef.rayDist * dockRef.tanHalf)
        const pos = cur.point
        const yawRad = yawDeg * Math.PI / 180.0
        const tiltRad = tiltDeg * Math.PI / 180.0
        const cy = Math.cos(yawRad)
        const sy = Math.sin(yawRad)
        const cz = Math.cos(tiltRad)
        const sz = Math.sin(tiltRad)

        function projectLocal(v) {
            // Matches nested Node hierarchy: R_z(tilt) * R_y(yaw) * (scale * v) + pos
            const x1 = v.x * cy + v.z * sy
            const y1 = v.y
            const z1 = -v.x * sy + v.z * cy
            const x2 = x1 * cz - y1 * sz
            const y2 = x1 * sz + y1 * cz
            const worldPt = Qt.vector3d(
                pos.x + physicalHeight * x2,
                pos.y + physicalHeight * y2,
                pos.z + physicalHeight * z1
            )
            const mapped = scene.mapFrom3DScene(worldPt)
            return Qt.point(mapped.x, mapped.y)
        }

        return {
            position: pos,
            scale: physicalHeight,
            socketScreen: projectLocal(scene.wallHandsetSocketLocal),
            waveScreen: projectLocal(scene.wallHandsetWaveLocal)
        }
    }

    function findFirstModel(node) {
        if (node instanceof Model)
            return node
        for (let i = 0; i < node.children.length; ++i) {
            const found = scene.findFirstModel(node.children[i])
            if (found)
                return found
        }
        return null
    }

    // Projects Vio's live helmet crown (including animated root + helmet
    // bone translations and rotations) into View3D 2D coordinates.
    function crownWorldPoint(includeRigOffset) {
        if (scene.helmetBone && scene.crownCalibrated) {
            const scenePt = scene.helmetBone.mapPositionToScene(scene.crownInHelmet)
            if (includeRigOffset)
                return scenePt
            return Qt.vector3d(
                scenePt.x - scene.rigOffset.x,
                scenePt.y - scene.rigOffset.y,
                scenePt.z - scene.rigOffset.z
            )
        }
        const rootOff = scene.motionRoot ? scene.motionRoot.position : Qt.vector3d(0, 0, 0)
        const rigOff = includeRigOffset ? scene.rigOffset : Qt.vector3d(0, 0, 0)
        return Qt.vector3d(
            rigOff.x + rootOff.x + scene.restCrownLocal.x,
            rigOff.y + rootOff.y + scene.restCrownLocal.y,
            rigOff.z + rootOff.z + scene.restCrownLocal.z
        )
    }

    function crownScreenPoint(includeRigOffset) {
        const mapped = scene.mapFrom3DScene(scene.crownWorldPoint(includeRigOffset))
        return Qt.point(mapped.x, mapped.y)
    }

    // Computes the 3D rigOffset that places Vio's live helmet crown at
    // (targetX, targetY) in View3D pixels with visual perspective scale
    // `targetScale` (<= 1.0) while keeping mascotRig.scale == (1, 1, 1).
    function computeRigOffset(targetX, targetY, targetScale) {
        if (scene.width <= 0 || scene.height <= 0 || targetScale <= 0.05)
            return Qt.vector3d(0, 0, 0)
        const p0 = scene.crownWorldPoint(false)
        const p0x = p0.x
        const p0y = p0.y
        const p0z = p0.z

        const th = scene.cameraPitch * Math.PI / 180.0
        const fy = Math.sin(th)
        const fz = -Math.cos(th)
        const uy = Math.cos(th)
        const uz = Math.sin(th)
        const tanHalf = Math.tan((mainCamera.fieldOfView * 0.5) * Math.PI / 180.0)

        const vy = p0y - scene.cameraHeight
        const vz = p0z - scene.cameraDistance
        const d0 = vy * fy + vz * fz
        if (d0 <= 0.1)
            return Qt.vector3d(0, 0, 0)

        const d1 = d0 / targetScale
        const mPerPx = (2.0 * d1 * tanHalf) / scene.height
        const ndx = targetX - scene.width * 0.5
        const ndy = scene.height * 0.5 - targetY

        const p1x = ndx * mPerPx
        const p1y = scene.cameraHeight + d1 * fy + ndy * mPerPx * uy
        const p1z = scene.cameraDistance + d1 * fz + ndy * mPerPx * uz
        return Qt.vector3d(p1x - p0x, p1y - p0y, p1z - p0z)
    }

    // The model to show. A property so that a different file can be put
    // in without editing the loader (the user-supplied-model feature in
    // ../docs/user-model-spec.md will need that).
    // The built-in one is the file main.cpp found beside the executable.
    property url modelSource: mascotModelUrl

    // "loading" until the model is on screen, then "ready"; "error" if the
    // file could not be loaded.
    //
    // RuntimeLoader parses the file on the GUI thread, inside the
    // assignment to its `source` (about 1.5s for this model on dev1, plus
    // 0.2s here patching its timelines and another 0.2s for the first
    // frame to upload the meshes). Nothing can be drawn during that, so
    // the scene first lets one frame reach the screen (loadStarted,
    // below) - in which whoever uses the scene can show a loading notice -
    // and only then hands the loader its source. Without that the app
    // comes up with nothing to see for two seconds.
    property string loadState: "loading"
    property bool loadStarted: false
    onModelSourceChanged: loadState = "loading"

    // Frames left in which to wait for the freshly loaded model to have
    // been drawn.
    property int framesToWait: 0
    Connections {
        target: scene.Window.window
        // Only frames the scene is part of count: while it is hidden the
        // window's frames are some other page's, and say nothing about
        // whether the model was drawn. A scene that starts out hidden
        // does not even load its model until it is first shown.
        enabled: scene.visible && (!scene.loadStarted || scene.framesToWait > 0)
        function onFrameSwapped() {
            if (!scene.loadStarted) {
                scene.loadStarted = true
                return
            }
            scene.framesToWait = scene.modelDrawn() ? 0 : scene.framesToWait - 1
            // Don't stay "loading" forever for a model that has no
            // meshes to draw.
            if (scene.framesToWait === 0 && scene.loadState === "loading")
                scene.loadState = "ready"
        }
    }

    // Whether the model has been through a frame, i.e. is on screen. A
    // mesh only gets its bounds once it has been drawn, until then they
    // read as empty - so the first mesh with bounds says so. (Not
    // loader.bounds: for this model that reads the same before and after
    // the first frame.)
    function modelDrawn() {
        function visit(node) {
            if (node instanceof Model && !node.bounds.minimum.fuzzyEquals(node.bounds.maximum))
                return true
            for (let i = 0; i < node.children.length; ++i) {
                if (visit(node.children[i]))
                    return true
            }
            return false
        }
        return visit(loader)
    }

    // Stops drawing nodes that the model has scaled down to nothing.
    // glTF can't animate visibility, so this model hides whatever a clip
    // doesn't use by parking it at scale 1e-5 - the props, and all but
    // one of its lamp meshes at any one time. Quick3D still pushes all of
    // that through the GPU every frame (measured on dev1 with the model's
    // first, heavier version, where that was 229k of 382k triangles:
    // default view, rendered offscreen and uncapped, 34 fps with them, 47
    // without). So `visible` follows the scale for every
    // node that has meshes under it, switching back on the moment a clip
    // scales the node up again.
    function hideCollapsedNodes() {
        const lamps = []
        let steady = null
        function visit(node) {
            let hasMesh = node instanceof Model
            for (let i = 0; i < node.children.length; ++i)
                hasMesh = visit(node.children[i]) || hasMesh
            if (hasMesh && node !== loader) {
                const lamp = scene.lampKind(node)
                const update = function() {
                    const s = node.scale
                    // (Only with a cyan lamp to show instead.)
                    node.visible = !(lamp && scene.steadyLamp && scene.steadyLampHolder)
                        && Math.max(Math.abs(s.x), Math.abs(s.y), Math.abs(s.z)) > 0.001
                }
                node.scaleChanged.connect(update)
                update()
                if (lamp) {
                    lamps.push(update)
                    if (lamp === "cool4")
                        steady = node
                }
            }
            return hasMesh
        }
        visit(loader)
        lampUpdates = lamps
        steadyLampHolder = steady
        console.log("MascotScene: lamps -", lamps.length, "banks, steady cyan", steady)
        applySteadyLamp()
    }

    // The lamp band. The model has one mesh per colour and brightness
    // step (cyan 1 and 4, warm 2 to 8, grey 0), each under a holder node
    // of its own, and its clips scale up the holder of the one to show -
    // which hideCollapsedNodes() turns into visibility. The holders are
    // marked by their position, as in the designer's qt/VioModel.qml: z
    // is 0.000312, x says which one it is.
    //
    // steadyLamp overrides the clip: the lamp is steady cyan (step 4)
    // whatever the clip says, and lightPower/warmth - the lights, the
    // face, the glass - read as the normal state. Kept as a fallback for
    // models without a dedicated "listening" clip, where "waiting_user"
    // stands in for listening in a voice conversation and its warm
    // breathing lamp means "your approval is needed" (set by the home
    // page from MascotDirector::steadyLamp).
    //
    // The clip keeps scaling the holders all the while, so for the
    // override the cyan mesh is taken out of its holder and put next to
    // it (the holder's own offset is the marker, a fraction of a
    // millimetre), and all holders are hidden.
    property bool steadyLamp: false
    property var lampUpdates: []
    property Node steadyLampHolder: null
    property Node steadyLampMesh: null
    onSteadyLampChanged: applySteadyLamp()

    // "" for a node that is not a lamp holder, else e.g. "cool4",
    // "warm6", "off0".
    function lampKind(node) {
        if (node instanceof Model || Math.abs(node.z - 0.000312) > 0.000001
                || node.children.length === 0 || !(node.children[0] instanceof Model))
            return ""
        if (node.x > 0.001)
            return "off0"
        return (node.x < 0 ? "warm" : "cool") + (Math.round(Math.abs(node.x) / 0.00005) - 1)
    }

    function applySteadyLamp() {
        for (let i = 0; i < lampUpdates.length; ++i)
            lampUpdates[i]()
        if (steadyLamp && steadyLampHolder && !steadyLampMesh) {
            steadyLampMesh = steadyLampHolder.children[0]
            steadyLampMesh.parent = steadyLampHolder.parent
        } else if (!steadyLamp && steadyLampMesh) {
            steadyLampMesh.parent = steadyLampHolder
            steadyLampMesh = null
        }
    }

    // What the lights and the glass need from the loaded model (see the
    // lights below): the meshes the lights are scoped to, the visor
    // glass, and the node whose position the clips animate to say how
    // bright and how warm the model's own lamps currently are.
    //
    // bodyModel is the multi-material skinned shell ("VIO" in the file),
    // displayModel the inner face with the normal map ("Display"),
    // glassModel the transparent visor over it ("Window"),
    // notebookModel and accessoryModel the two silver props of the
    // "working" clip's desk (the laptop "Notebook"; the two monitors and
    // the mug, one mesh), told apart from everything else by their silver
    // material (metalness 0.52, roughness 0.32),
    // lightCue the empty node "VioLightCue", position (power, warmth, _),
    // motionRoot the root bone ("base"), whose position is where the
    // clips have moved the character to - what the floor's shadow
    // follows.
    // A warmth of -1 is not a colour but the cue's way of saying
    // "offline" (the "offline" clip: grey lamp, grey eyes) - `offline`
    // below, with its own branch wherever the warmth is used.
    // Looked up by glTF node name, falling back on what the nodes look
    // like - which is what actually finds them: RuntimeLoader (Qt
    // 6.8.5-violoop3) does not carry node names over. For the cue that is
    // its z, which the model keeps at 12.125 as a marker; the root bone
    // is two levels above another such marker, an empty node at z 12.176
    // under the helmet bone. Any of them can stay null: a light without a
    // scope lights everything, without the cue the lights sit at the
    // model's normal state, and without the root bone the shadow stays
    // in the middle.
    property Model bodyModel: null
    property Model glassModel: null
    property Model displayModel: null
    property Model notebookModel: null
    property Model accessoryModel: null
    property Node lightCue: null
    property Node motionRoot: null
    property Node helmetBone: null
    property vector3d crownInHelmet: Qt.vector3d(0, 0, 0)
    property bool crownCalibrated: false
    readonly property real lightPower: lightCue && !steadyLamp ? lightCue.x : 0.5
    readonly property real warmth: lightCue && !steadyLamp ? lightCue.y : 0
    readonly property bool offline: warmth < -0.5
    readonly property color spill: offline ? Qt.rgba(0.10, 0.11, 0.12, 1)
                                           : Qt.rgba(0.04 + 0.96 * warmth, 0.84 - 0.58 * warmth, 0.94 - 0.91 * warmth, 1)

    function findRig() {
        let body = null, display = null, cue = null
        let bodyGuess = null, displayGuess = null, cueGuess = null, glass = null
        let notebook = null, accessory = null, root = null, helmet = null
        function visit(node) {
            if (node.objectName === "VioLightCue")
                cue = node
            if (node instanceof Model) {
                if (node.objectName === "VIO")
                    body = node
                else if (node.objectName === "Display")
                    display = node
                if (node.skin) {
                    const n = node.materials.length
                    if (n > 1 && (!bodyGuess || n > bodyGuess.materials.length))
                        bodyGuess = node
                    else if (n === 1 && !displayGuess && node.materials[0].normalMap)
                        displayGuess = node
                    // roughness: the code windows are skinned, blended
                    // single-material meshes too, but matte.
                    else if (n === 1 && !glass && node.materials[0] instanceof PrincipledMaterial
                             && node.materials[0].alphaMode === PrincipledMaterial.Blend
                             && node.materials[0].roughness < 0.5)
                        glass = node
                } else {
                    for (let i = 0; i < node.materials.length; ++i) {
                        const m = node.materials[i]
                        if (!(m instanceof PrincipledMaterial) || Math.abs(m.metalness - 0.52) > 0.001
                                || Math.abs(m.roughness - 0.32) > 0.001)
                            continue
                        // The silver reflects the face's probe.
                        m.lightProbe = faceProbe
                        if (!notebook)
                            notebook = node
                        else if (notebook !== node)
                            accessory = node
                    }
                }
            } else if (!cueGuess && node.children.length === 0 && Math.abs(node.z - 12.125) < 0.001) {
                cueGuess = node
            } else if (!root && node.children.length === 0 && Math.abs(node.z - 12.176) < 0.0002
                       && node.parent && node.parent.parent) {
                // (The eyes carry markers of their own at 12.177 and
                // 12.178.)
                helmet = node.parent
                root = node.parent.parent
            }
            for (let i = 0; i < node.children.length; ++i)
                visit(node.children[i])
        }
        visit(loader)
        bodyModel = body || bodyGuess
        displayModel = display || displayGuess
        lightCue = cue || cueGuess
        glassModel = glass
        notebookModel = notebook
        accessoryModel = accessory
        motionRoot = root
        helmetBone = helmet
        crownCalibrated = false
        if (helmetBone) {
            const rootOff = motionRoot ? motionRoot.position : Qt.vector3d(0, 0, 0)
            const restSceneCrown = Qt.vector3d(
                rigOffset.x + rootOff.x + restCrownLocal.x,
                rigOffset.y + rootOff.y + restCrownLocal.y,
                rigOffset.z + rootOff.z + restCrownLocal.z
            )
            const localCrown = helmetBone.mapPositionFromScene(restSceneCrown)
            if (isFinite(localCrown.x) && isFinite(localCrown.y) && isFinite(localCrown.z)) {
                crownInHelmet = localCrown
                crownCalibrated = true
            }
        }

        // The designer's treatment of the face and the visor, as in their
        // qt/VioModel.qml. The face reflects its own small probe and its
        // glow turns with the lamps' warmth; the visor's PBR material is
        // replaced by the glass shader (the material the file carries is
        // the fallback for viewers without it).
        if (displayModel) {
            const face = displayModel.materials[0]
            face.lightProbe = faceProbe
            face.emissiveFactor = Qt.binding(function() {
                if (scene.offline)
                    return Qt.vector3d(0.24, 0.24, 0.24)
                return Qt.vector3d(1, 1 - 0.74 * scene.warmth, 1 - 0.84 * scene.warmth)
            })
        }
        if (glassModel)
            glassModel.materials = [glassMaterial]
        console.log("MascotScene: light rig - body", bodyModel, body ? "(by name)" : "(guessed)",
                    "display", displayModel, display ? "(by name)" : "(guessed)",
                    "cue", lightCue, cue ? "(by name)" : "(guessed)", "power", lightPower, "warmth", warmth,
                    "glass", glassModel, "notebook", notebookModel, "accessories", accessoryModel,
                    "root bone", motionRoot)
    }

    // The loaded model's animation clips: clips.clipNames,
    // clips.currentClip, clips.play(name, loop, fadeMs) - see
    // src/ClipPlayer.h.
    readonly property ClipPlayer clips: ClipPlayer {}

    function playClip(clip, loop, fadeMs) {
        // When leaving a clip whose warm lamp was masked by steadyLamp
        // (e.g. `waiting_user` during connecting/listening), or entering
        // dedicated cyan-lamp voice clips (`listening`/`speaking`) directly
        // from a warm/offline clip, seed lightCue to steady cyan before
        // ClipPlayer captures its fade start pose so the face and floor match
        // the instant cyan lamp switch with no lingering orange/grey tint.
        if (lightCue && (steadyLamp || clip === "listening" || clip === "speaking"))
            lightCue.position = Qt.vector3d(0.5, 0.0, lightCue.position.z)
        clips.play(clip, loop, fadeMs)
    }

    environment: SceneEnvironment {
        clearColor: "#000000"
        backgroundMode: scene.transparentBackground
                        ? SceneEnvironment.Transparent : SceneEnvironment.Color
        antialiasingMode: SceneEnvironment.MSAA
        antialiasingQuality: SceneEnvironment.High
        // What the dark metal shell, the glossy hands and the props
        // are lit by - see the lights below.
        lightProbe: Texture {
            source: Qt.resolvedUrl("../assets/away/visor-studio.hdr")
            mappingMode: Texture.LightProbe
        }
    }

    // The face's own probe, for its soft highlight (set on the face
    // material in findRig()).
    Texture {
        id: faceProbe
        source: Qt.resolvedUrl("../assets/away/display-studio.hdr")
        mappingMode: Texture.LightProbe
    }

    // The visor glass: one transparent draw over the face that
    // computes its reflection of a studio panorama per pixel
    // (assets/away/canopy.frag, the designer's shader, unchanged), with
    // the lamps' light picked up along its lower edge; it turns grey by
    // itself when signalWarmth says offline.
    CustomMaterial {
        id: glassMaterial
        property real signalPower: scene.lightPower
        property real signalWarmth: scene.warmth
        property TextureInput reflectionMap: TextureInput {
            texture: Texture {
                source: Qt.resolvedUrl("../assets/away/optical-studio.hdr")
                tilingModeHorizontal: Texture.Repeat
                tilingModeVertical: Texture.ClampToEdge
                generateMipmaps: false
            }
        }
        shadingMode: CustomMaterial.Shaded
        sourceBlend: CustomMaterial.SrcAlpha
        destinationBlend: CustomMaterial.OneMinusSrcAlpha
        cullMode: Material.BackFaceCulling
        depthDrawMode: Material.NeverDepthDraw
        fragmentShader: Qt.resolvedUrl("../assets/away/canopy.frag")
    }

    PerspectiveCamera {
        id: mainCamera
        position: scene.cameraPosition
        eulerRotation.x: scene.cameraPitch
        fieldOfView: 35
        // Default clipNear (10) clips away meter-scale glTF content at
        // this camera distance - same fix runtime_loader.qml needed, see
        // that file's comment.
        clipNear: 0.01
        clipFar: 50
    }

    // The floor: a dark, finely grained ground that fades into the black
    // around it, with the character's soft shadow and the light of its
    // lamps on it (assets/away/ground.frag, the designer's shader,
    // unchanged) - cyan normally, orange-red when the lamps are warm,
    // none offline. It is all computed in the shader, one blended
    // rectangle of 5.6 by 5.6 meters, with no shadow map behind it: the
    // shadow is drawn where motionRoot says the character is, wider and
    // fainter the higher it floats.
    Model {
        visible: scene.showFloor
        source: "#Rectangle"
        y: -0.009
        eulerRotation.x: -90
        scale: Qt.vector3d(0.056 * scene.floorScale, 0.056 * scene.floorScale, 0.056 * scene.floorScale)
        materials: CustomMaterial {
            property vector3d petOffset: scene.motionRoot ? scene.motionRoot.position : Qt.vector3d(0, 0, 0)
            property real signalPower: scene.lightPower
            property real signalWarmth: scene.warmth
            property real floorOpacity: scene.floorOpacity
            property real voicePresence: scene.voicePresence
            property real voiceLevel: scene.voiceLevel
            property real voicePulse: scene.voicePulse
            shadingMode: CustomMaterial.Unshaded
            sourceBlend: CustomMaterial.SrcAlpha
            destinationBlend: CustomMaterial.OneMinusSrcAlpha
            cullMode: Material.BackFaceCulling
            depthDrawMode: Material.NeverDepthDraw
            vertexShader: Qt.resolvedUrl("../assets/away/ground.vert")
            fragmentShader: Qt.resolvedUrl("../assets/away/ground.frag")
        }
    }

    // The designer's light rig for this model, values as given in
    // "VIO灯光参数与设备接入说明" (2026-11-17): three directional and
    // three point lights, each scoped to either the shell or the face
    // (scene.bodyModel / scene.displayModel), positions in meters, plus
    // two directional lights for the desk of the "working" clip. Two of
    // the point lights follow the model's own lamps in brightness and
    // color (scene.lightPower / scene.spill).
    //
    // The rest of that rig is above: the environment's light probe,
    // the face's own probe and the glass shader. Everything outside
    // the scoped meshes (the other props, lamps) is lit by the
    // environment probe alone, and the dark metal shell and the hands
    // show little without it (on dev1: near black).
    //
    // Group the character and its scoped lights together so translating
    // `mascotRig` toward the back wall moves Vio without shifting its local
    // point-light shading or lifting the floor off the ground.
    Node {
        id: mascotRig
        position: scene.rigOffset
        eulerRotation.z: scene.rigTiltDeg

        // The laptop of the "working" clip. Off unless the model has one: a
        // light without a scope would light everything.
        DirectionalLight {
            scope: scene.notebookModel
            visible: scene.notebookModel !== null
            eulerRotation: Qt.vector3d(-24, -18, 0)
            color: "#e9edf5"
            brightness: 2.80
        }

        // That clip's monitors and mug.
        DirectionalLight {
            scope: scene.accessoryModel
            visible: scene.accessoryModel !== null
            eulerRotation: Qt.vector3d(-27, -25, 0)
            color: "#e9edf5"
            brightness: 1.10
        }

        // Face key.
        DirectionalLight {
            scope: scene.displayModel
            eulerRotation: Qt.vector3d(-26, 49, 0)
            color: "#e6e5f3"
            brightness: 2.75
            ambientColor: "#0a0c12"
        }

        // Rim on the shell and the round hands.
        DirectionalLight {
            scope: scene.bodyModel
            eulerRotation: Qt.vector3d(-36, -125, 0)
            color: "#b7cfea"
            brightness: 0.30
        }

        // Face fill from the front.
        DirectionalLight {
            scope: scene.displayModel
            eulerRotation: Qt.vector3d(-20, -12, 0)
            color: "#e8e9f1"
            brightness: 0.38
        }

        // Lamp light coming back off the floor.
        PointLight {
            scope: scene.bodyModel
            position: Qt.vector3d(-0.44, 0.09, 0.76)
            color: scene.spill
            brightness: 0.30 + 2.15 * scene.lightPower
            constantFade: 1
            linearFade: 0
            quadraticFade: 12
        }

        // Fill on the round hands and the shell.
        PointLight {
            scope: scene.bodyModel
            position: Qt.vector3d(0.67, 0.41, 1.17)
            color: "#80abc9"
            brightness: 0.87
            constantFade: 1
            linearFade: 0
            quadraticFade: 6.5
        }

        // Lamp light coming back inside the visor.
        PointLight {
            scope: scene.displayModel
            position: Qt.vector3d(-0.27, 0.68, 0.91)
            color: scene.spill
            brightness: 0.12 + 0.82 * scene.lightPower
            constantFade: 1
            quadraticFade: 10
        }

        RuntimeLoader {
            id: loader
            source: scene.loadStarted ? scene.modelSource : ""
            onStatusChanged: {
                scene.bodyModel = null
                scene.displayModel = null
                scene.glassModel = null
                scene.notebookModel = null
                scene.accessoryModel = null
                scene.lightCue = null
                scene.motionRoot = null
                scene.helmetBone = null
                scene.crownCalibrated = false
                scene.lampUpdates = []
                scene.steadyLampHolder = null
                scene.steadyLampMesh = null
                scene.clips.detach()
                if (status === RuntimeLoader.Success) {
                    scene.findRig()
                    scene.clips.attach(loader)
                    scene.hideCollapsedNodes()
                    scene.framesToWait = 600
                } else if (status === RuntimeLoader.Error) {
                    scene.loadState = "error"
                    console.error("MascotScene: RuntimeLoader failed to load", source, "-", errorString)
                }
            }
        }
    }

    // Real 3D detachable wall-phone handset inside the same View3D so it shares
    // the studio IBL probe, perspective camera, and hardware depth buffer with
    // Vio (zero clipping when Vio wanders right, true single-axis 3D turn).
    // Always kept at full opaque PBR shading (opacity 1.0) and revealed by
    // sliding smoothly from off-screen right so glTF Opaque materials never
    // pop or flash between transparent and opaque render passes.
    Node {
        id: wallHandsetRig
        visible: scene.showWallHandset

        // Dedicated studio lights scoped strictly to the handset mesh (mirrors
        // wall-phone.blend's key, softbox fill, and right rim reflectors) with
        // a subtle petrol-teal ambient lift so the ceramic body matches the
        // wall dock's luminous teal finish instead of darkening in shadow.
        DirectionalLight {
            scope: scene.wallHandsetModel
            visible: wallHandsetRig.visible && scene.wallHandsetModel !== null
            eulerRotation: Qt.vector3d(-26, -30, 0)
            color: "#e2f5fa"
            ambientColor: "#14343e"
            brightness: 2.05
        }

        DirectionalLight {
            scope: scene.wallHandsetModel
            visible: wallHandsetRig.visible && scene.wallHandsetModel !== null
            eulerRotation: Qt.vector3d(-14, 38, 0)
            color: "#b4e2ee"
            brightness: 1.15
        }

        // Nested pivot splits screen-plane Z tilt (outer) from local vertical
        // Y turn (inner), guaranteeing zero Euler-order ambiguity.
        Node {
            id: wallHandsetPivot
            position: scene.wallHandsetPosition
            scale: Qt.vector3d(scene.wallHandsetScale, scene.wallHandsetScale, scene.wallHandsetScale)
            eulerRotation.z: scene.wallHandsetTilt

            Node {
                id: wallHandsetSpin
                eulerRotation.y: scene.wallHandsetYaw

                RuntimeLoader {
                    id: wallHandsetLoader
                    source: scene.loadStarted ? scene.wallHandsetModelSource : ""
                    onStatusChanged: {
                        scene.wallHandsetModel = null
                        if (status === RuntimeLoader.Success) {
                            scene.wallHandsetModel = scene.findFirstModel(wallHandsetLoader)
                            console.log("MascotScene: 3D wall handset ready -", scene.wallHandsetModel)
                        } else if (status === RuntimeLoader.Error) {
                            console.error("MascotScene: failed to load 3D wall handset", source, "-", errorString)
                        }
                    }
                }
            }
        }
    }
}
