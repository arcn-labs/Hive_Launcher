// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick3D

// Native 60fps GPU Minecraft 3D Skin + Cape + Elytra viewer built with QtQuick3D.
// Uses crisp nearest-neighbor per-face textures exported by `src/auth/skins.rs`.
Item {
    id: viewer
    property var parts: ({})
    property bool showElytra: false
    property real yaw: 24
    property real pitch: -10
    property real idlePhase: 0

    readonly property bool isSlim: parts && parts.slim === "1"
    readonly property bool isModern: parts && parts.modern === "1"
    readonly property bool hasCape: parts && parts.has_cape === "1"
    readonly property real armW: isSlim ? 3 : 4
    readonly property real armX: 4 + armW * 0.5

    // Subtle idle breathing sway (60fps GPU!)
    NumberAnimation on idlePhase {
        from: 0
        to: Math.PI * 2
        duration: 3600
        loops: Animation.Infinite
        running: viewer.visible
    }

    component Face: Model {
        property string imgUrl: ""
        property real fw: 1
        property real fh: 1
        property bool isOverlay: false
        visible: imgUrl.length > 0
        source: "#Rectangle"
        scale: Qt.vector3d(fw / 100.0, fh / 100.0, 1)
        materials: DefaultMaterial {
            lighting: DefaultMaterial.FragmentLighting
            cullMode: isOverlay ? DefaultMaterial.NoCulling : DefaultMaterial.BackFaceCulling
            diffuseMap: Texture {
                source: imgUrl
                minFilter: Texture.Nearest
                magFilter: Texture.Nearest
                mipFilter: Texture.None
            }
            opacity: 1.0
            diffuseColor: "#FFFFFF"
        }
    }

    // Reusable crisp textured cube built from 6 #Rectangle faces (Minecraft pixel art!)
    component PixelBox: Node {
        property real w: 8
        property real h: 8
        property real d: 8
        property real inflate: 0
        property string prefix: ""
        property bool isOverlay: false

        readonly property real bw: w + inflate * 2
        readonly property real bh: h + inflate * 2
        readonly property real bd: d + inflate * 2

        // Helper to bind crisp nearest-neighbor Texture cleanly on every change
        function faceUrl(suffix) {
            if (!viewer.parts || !prefix) return ""
            return viewer.parts[prefix + "_" + suffix] || ""
        }

        // Direct reactive bindings so QtQuick3D updates every face texture immediately when `viewer.parts` changes!
        // Front (+Z)
        Face { isOverlay: parent.isOverlay; imgUrl: (viewer.parts && viewer.parts[parent.prefix + "_front"])  ? viewer.parts[parent.prefix + "_front"]  : ""; fw: bw; fh: bh; position: Qt.vector3d(0, 0, bd * 0.5) }
        // Back (-Z)
        Face { isOverlay: parent.isOverlay; imgUrl: (viewer.parts && viewer.parts[parent.prefix + "_back"])   ? viewer.parts[parent.prefix + "_back"]   : ""; fw: bw; fh: bh; position: Qt.vector3d(0, 0, -bd * 0.5); eulerRotation: Qt.vector3d(0, 180, 0) }
        // Right (-X)
        Face { isOverlay: parent.isOverlay; imgUrl: (viewer.parts && viewer.parts[parent.prefix + "_right"])  ? viewer.parts[parent.prefix + "_right"]  : ""; fw: bd; fh: bh; position: Qt.vector3d(-bw * 0.5, 0, 0); eulerRotation: Qt.vector3d(0, -90, 0) }
        // Left (+X)
        Face { isOverlay: parent.isOverlay; imgUrl: (viewer.parts && viewer.parts[parent.prefix + "_left"])   ? viewer.parts[parent.prefix + "_left"]   : ""; fw: bd; fh: bh; position: Qt.vector3d(bw * 0.5, 0, 0); eulerRotation: Qt.vector3d(0, 90, 0) }
        // Top (+Y)
        Face { isOverlay: parent.isOverlay; imgUrl: (viewer.parts && viewer.parts[parent.prefix + "_top"])    ? viewer.parts[parent.prefix + "_top"]    : ""; fw: bw; fh: bd; position: Qt.vector3d(0, bh * 0.5, 0); eulerRotation: Qt.vector3d(-90, 0, 0) }
        // Bottom (-Y)
        Face { isOverlay: parent.isOverlay; imgUrl: (viewer.parts && viewer.parts[parent.prefix + "_bottom"]) ? viewer.parts[parent.prefix + "_bottom"] : ""; fw: bw; fh: bd; position: Qt.vector3d(0, -bh * 0.5, 0); eulerRotation: Qt.vector3d(90, 0, 0) }
    }

    View3D {
        anchors.fill: parent
        environment: SceneEnvironment {
            backgroundMode: SceneEnvironment.Transparent
            antialiasingMode: SceneEnvironment.MSAA
            antialiasingQuality: SceneEnvironment.Medium
            lightProbe: null
        }

        PerspectiveCamera {
            position: Qt.vector3d(0, 1, 56)
            eulerRotation: Qt.vector3d(0, 0, 0)
            fieldOfView: 40
        }

        DirectionalLight {
            eulerRotation: Qt.vector3d(-25, -28, 0)
            brightness: 1.05
            ambientColor: Qt.rgba(0.72, 0.72, 0.76, 1.0)
        }

        DirectionalLight {
            eulerRotation: Qt.vector3d(18, 155, 0)
            brightness: 0.45
        }

        // Orbitable Character Root:
        // Outer node tilts X (pitch), inner node spins Y (yaw) -> character ALWAYS stands 100% upright!
        Node {
            id: pitchRoot
            eulerRotation: Qt.vector3d(viewer.pitch, 0, 0)

            Node {
                id: characterRoot
                eulerRotation: Qt.vector3d(0, viewer.yaw, 0)
                position: Qt.vector3d(0, Math.sin(viewer.idlePhase) * 0.22, 0)

            // Head + Hat overlay
            Node {
                position: Qt.vector3d(0, 12, 0)
                PixelBox { w: 8; h: 8; d: 8; prefix: "head" }
                PixelBox { w: 8; h: 8; d: 8; inflate: 0.45; prefix: "hat"; isOverlay: true }
            }

            // Torso + Jacket overlay
            Node {
                position: Qt.vector3d(0, 2, 0)
                PixelBox { w: 8; h: 12; d: 4; prefix: "body" }
                PixelBox { visible: viewer.isModern; w: 8; h: 12; d: 4; inflate: 0.25; prefix: "jacket"; isOverlay: true }
            }

            // Right Arm (-X) + subtle idle sway
            Node {
                position: Qt.vector3d(-viewer.armX, 8, 0)
                eulerRotation: Qt.vector3d(Math.sin(viewer.idlePhase) * 2.6, 0, -Math.abs(Math.sin(viewer.idlePhase * 0.5)) * 1.4 - 1.2)
                Node {
                    position: Qt.vector3d(0, -6, 0)
                    PixelBox { w: viewer.armW; h: 12; d: 4; prefix: "rarm" }
                    PixelBox { visible: viewer.isModern; w: viewer.armW; h: 12; d: 4; inflate: 0.25; prefix: "rsleeve"; isOverlay: true }
                }
            }

            // Left Arm (+X) + subtle idle sway
            Node {
                position: Qt.vector3d(viewer.armX, 8, 0)
                eulerRotation: Qt.vector3d(-Math.sin(viewer.idlePhase) * 2.6, 0, Math.abs(Math.sin(viewer.idlePhase * 0.5)) * 1.4 + 1.2)
                Node {
                    position: Qt.vector3d(0, -6, 0)
                    PixelBox { w: viewer.armW; h: 12; d: 4; prefix: "larm" }
                    PixelBox { visible: viewer.isModern; w: viewer.armW; h: 12; d: 4; inflate: 0.25; prefix: "lsleeve"; isOverlay: true }
                }
            }

            // Right Leg (-X)
            Node {
                position: Qt.vector3d(-2, -10, 0)
                PixelBox { w: 4; h: 12; d: 4; prefix: "rleg" }
                PixelBox { visible: viewer.isModern; w: 4; h: 12; d: 4; inflate: 0.25; prefix: "rpants"; isOverlay: true }
            }

            // Left Leg (+X)
            Node {
                position: Qt.vector3d(2, -10, 0)
                PixelBox { w: 4; h: 12; d: 4; prefix: "lleg" }
                PixelBox { visible: viewer.isModern; w: 4; h: 12; d: 4; inflate: 0.25; prefix: "lpants"; isOverlay: true }
            }

            // Back Cape (TRUE 3D 10x16x1 BOX with all 6 faces matching Minecraft template!)
            Node {
                visible: viewer.hasCape && !viewer.showElytra
                position: Qt.vector3d(0, 7.6, -2.2)
                eulerRotation: Qt.vector3d(10 + Math.sin(viewer.idlePhase) * 2.0, 0, 0)

                PixelBox {
                    w: 10; h: 16; d: 1
                    prefix: "cape"
                    position: Qt.vector3d(0, -8, -0.6)
                }
            }

            // Elytra Wings (exact port of reference/skinview3d/src/model.ts ElytraObject)
            // leftWing pivot: x = +5, rotX = 15°, rotZ = +15°
            // rightWing pivot: x = -5, rotX = 15°, rotZ = -15°, scale.x = -1
            Node {
                visible: viewer.hasCape && viewer.showElytra
                position: Qt.vector3d(0, 7.6, -2.3)

                // Left Wing (+X)
                Node {
                    position: Qt.vector3d(5, 0, 0)
                    eulerRotation: Qt.vector3d(15, 0, 15 + Math.sin(viewer.idlePhase) * 1.4)
                    Model {
                        source: "#Rectangle"
                        position: Qt.vector3d(-5, -10, -1)
                        eulerRotation: Qt.vector3d(0, 180, 0)
                        scale: Qt.vector3d(10 / 100.0, 20 / 100.0, 1)
                        materials: DefaultMaterial {
                            cullMode: DefaultMaterial.NoCulling
                            diffuseMap: Texture {
                                source: (viewer.parts && viewer.parts.elytra) ? viewer.parts.elytra : ((viewer.parts && viewer.parts.cape_back) ? viewer.parts.cape_back : "")
                                minFilter: Texture.Nearest
                                magFilter: Texture.Nearest
                                mipFilter: Texture.None
                            }
                        }
                    }
                }

                // Right Wing (-X, mirrored)
                Node {
                    position: Qt.vector3d(-5, 0, 0)
                    eulerRotation: Qt.vector3d(15, 0, -15 - Math.sin(viewer.idlePhase) * 1.4)
                    Model {
                        source: "#Rectangle"
                        position: Qt.vector3d(5, -10, -1)
                        eulerRotation: Qt.vector3d(0, 180, 0)
                        scale: Qt.vector3d(-10 / 100.0, 20 / 100.0, 1)
                        materials: DefaultMaterial {
                            cullMode: DefaultMaterial.NoCulling
                            diffuseMap: Texture {
                                source: (viewer.parts && viewer.parts.elytra) ? viewer.parts.elytra : ((viewer.parts && viewer.parts.cape_back) ? viewer.parts.cape_back : "")
                                minFilter: Texture.Nearest
                                magFilter: Texture.Nearest
                                mipFilter: Texture.None
                            }
                        }
                    }
                }
            }
        }
        }
    }

    // Smooth 60fps Drag-to-Rotate Orbit Handler
    MouseArea {
        anchors.fill: parent
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property real startX: 0
        property real startY: 0
        property real startYaw: 0
        property real startPitch: 0
        onPressed: function(mouse) {
            startX = mouse.x
            startY = mouse.y
            startYaw = viewer.yaw
            startPitch = viewer.pitch
        }
        onPositionChanged: function(mouse) {
            if (!pressed) return
            viewer.yaw = startYaw + (mouse.x - startX) * 0.85
            viewer.pitch = Math.max(-55, Math.min(55, startPitch + (mouse.y - startY) * 0.55))
        }
    }
}
