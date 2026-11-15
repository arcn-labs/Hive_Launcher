// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Shapes
import app.nectar

// Minimize, maximize/restore and close buttons.
// Supports "modern" (Modrinth-style floating circular discs with coral-pink close)
// and "classic" (Windows 11 edge-to-edge tall rectangles).
Row {
    id: buttons
    required property NativeWindow window
    readonly property bool maximized: window.visibility === Window.Maximized
    readonly property bool isModern: Preferences.windowControlsStyle !== "classic"

    visible: Qt.platform.os !== "osx"
    width: visible ? implicitWidth : 0
    height: Theme.topBarHeight
    spacing: isModern ? 4 : 0
    z: 1000

    CaptionButton {
        id: minimize
        glyph: "\ue921"
        iconPath: "M 1 5 L 9 5"
        label: qsTr("Minimize")
        onActivated: buttons.window.showMinimized()
        Component.onCompleted: buttons.window.addCaptionHole(minimize)
    }
    CaptionButton {
        id: maximize
        glyph: buttons.maximized ? "\ue923" : "\ue922"
        iconPath: buttons.maximized
                  ? "M 1 3 L 7 3 L 7 9 L 1 9 Z M 3 3 L 3 1 L 9 1 L 9 7 L 7 7"
                  : "M 1 1 L 9 1 L 9 9 L 1 9 Z"
        label: buttons.maximized ? qsTr("Restore") : qsTr("Maximize")
        // Mouse input for this button goes through Windows (Snap Layouts) on Windows in classic mode.
        nativeInput: Qt.platform.os === "windows" && !buttons.isModern
        nativeHovered: buttons.window.maximizeHovered
        nativePressed: buttons.window.maximizePressed
        onActivated: buttons.window.toggleMaximized()
        Component.onCompleted: {
            buttons.window.maximizeButton = maximize
            buttons.window.addCaptionHole(maximize)
        }
    }
    CaptionButton {
        id: close
        glyph: "\ue8bb"
        iconPath: "M 1 1 L 9 9 M 9 1 L 1 9"
        label: qsTr("Close")
        danger: true
        onActivated: {
            if (typeof buttons.window.saveWindowState === "function")
                buttons.window.saveWindowState()
            buttons.window.close()
            Qt.quit()
        }
        Component.onCompleted: buttons.window.addCaptionHole(close)
    }

    component CaptionButton: Item {
        id: button
        property string glyph
        property string iconPath
        property string label
        property bool danger: false
        property bool nativeInput: false
        property bool nativeHovered: false
        property bool nativePressed: false
        readonly property bool hovered: nativeInput ? nativeHovered : hover.hovered
        readonly property bool pressed: nativeInput ? nativePressed : tap.pressed
        signal activated

        width: buttons.isModern ? 34 : 46
        height: buttons.height
        activeFocusOnTab: true

        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: button.activated()
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                button.activated()
                event.accepted = true
            }
        }

        readonly property color dangerColor: buttons.isModern
            ? (button.pressed ? "#E04860" : "#FF5875")
            : (button.pressed ? Qt.lighter("#C42B1C", 1.15) : "#C42B1C")

        readonly property color iconColor: {
            if (button.danger && (button.hovered || button.pressed)) {
                return buttons.isModern ? "#111116" : "#FFFFFF"
            }
            return Theme.surfaceContent
        }

        // Circular disc (Modern) or rectangular fill (Classic)
        Rectangle {
            id: disc
            anchors.centerIn: parent
            width: buttons.isModern ? 30 : parent.width
            height: buttons.isModern ? 30 : parent.height
            radius: buttons.isModern ? 15 : 0

            color: button.danger && (button.hovered || button.pressed)
                   ? button.dangerColor
                   : Theme.surfaceContent
            opacity: {
                if (button.danger && (button.hovered || button.pressed)) {
                    return 1.0
                }
                if (buttons.isModern) {
                    return button.pressed ? 0.18 : (button.hovered ? 0.10 : 0)
                }
                return button.pressed ? 0.12 : (button.hovered ? 0.07 : 0)
            }
            Behavior on opacity { NumberAnimation { duration: Theme.fadeFast } }
            Behavior on color { ColorAnimation { duration: Theme.fadeFast } }
        }

        // Text glyph for Classic Windows
        Text {
            anchors.centerIn: parent
            visible: Qt.platform.os === "windows" && !buttons.isModern
            text: button.glyph
            font.family: Theme.captionIconFont
            font.pixelSize: 10
            color: button.iconColor
            opacity: buttons.window.active || button.hovered ? 1 : 0.45
        }

        // Crisp vector shape (Modern style on all platforms, or Classic on Linux/macOS)
        Shape {
            anchors.centerIn: parent
            visible: buttons.isModern || Qt.platform.os !== "windows"
            width: 10
            height: 10
            opacity: buttons.window.active || button.hovered ? (buttons.isModern && !button.hovered ? 0.80 : 1.0) : 0.45
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: button.iconColor
                strokeWidth: buttons.isModern ? 1.4 : 1.25
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: button.iconPath }
            }
        }

        // Focus ring
        Rectangle {
            anchors.centerIn: parent
            width: buttons.isModern ? 32 : parent.width - 4
            height: buttons.isModern ? 32 : parent.height - 4
            radius: buttons.isModern ? 16 : 0
            color: "transparent"
            border.width: 2
            border.color: Theme.primary
            visible: Theme.focusVisible(button)
        }

        HoverHandler { id: hover; enabled: !button.nativeInput; cursorShape: Qt.PointingHandCursor }
        TapHandler { id: tap; enabled: !button.nativeInput; onTapped: button.activated() }
    }
}
