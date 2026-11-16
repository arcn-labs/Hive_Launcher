// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import app.nectar

// A circular-square (squircle) device or player avatar badge.
Rectangle {
    id: avatar
    property string name
    property string iconPath
    property string imageSource: ""
    property bool emphasized: false
    // A color of its own (a contact's), in Bloom; Graphite stays ink on paper.
    property real hue: -1
    readonly property bool tinted: hue >= 0 && !Theme.graphite

    implicitWidth: 36
    implicitHeight: 36
    radius: Theme.graphite ? Theme.radiusSm : Math.max(Theme.radiusSm, Math.round(width * 0.22))
    color: Theme.graphite ? "transparent"
         : tinted ? Qt.hsla(hue, 0.42, Theme.dark ? 0.28 : 0.86, 1)
         : (emphasized ? Theme.primaryContainer : Theme.surfaceContainerHighest)
    border.width: 1
    border.color: Theme.graphite ? Theme.outlineVariant : (Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08))

    readonly property color ink: Theme.graphite ? Theme.surfaceContent
                               : tinted ? Qt.hsla(hue, 0.55, Theme.dark ? 0.85 : 0.25, 1)
                               : (emphasized ? Theme.primaryContainerContent : Theme.surfaceContentVariant)

    RoundedImage {
        id: skinImage
        visible: avatar.imageSource.length > 0 && status === Image.Ready
        anchors.fill: parent
        anchors.margins: 1
        source: avatar.imageSource
        radius: Math.max(2, avatar.radius - 1)
        fillMode: Image.PreserveAspectCrop
    }

    Icon {
        visible: avatar.iconPath.length > 0 && (avatar.imageSource.length === 0 || skinImage.status !== Image.Ready)
        anchors.centerIn: parent
        width: avatar.width * 0.5; height: width
        path: avatar.iconPath
        color: avatar.ink
    }
    Txt {
        visible: avatar.iconPath.length === 0 && (avatar.imageSource.length === 0 || skinImage.status !== Image.Ready)
        anchors.centerIn: parent
        text: avatar.name.length > 0 ? avatar.name.charAt(0).toUpperCase() : ""
        role: "label"
        weight: 700
        color: avatar.ink
    }
}
