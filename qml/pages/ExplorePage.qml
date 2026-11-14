// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import app.nectarlink

// Explore Page: Modrinth & CurseForge browser for mods, resource packs, shaders, and modpacks.
Item {
    id: page
    property bool active: true

    visible: active

    Flickable {
        anchors.fill: parent
        contentHeight: column.implicitHeight + Theme.contentPadding * 2
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: column
            readonly property real maxContentWidth: 1200
            width: Math.min(parent.width - Theme.contentPadding * 2, maxContentWidth)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.contentPadding
            spacing: Theme.gutter

            // Header
            Column {
                width: parent.width
                spacing: 4

                Txt {
                    role: "headline"
                    text: qsTr("Explore")
                }
                Txt {
                    role: "bodySmall"
                    muted: true
                    text: qsTr("Discover and install mods, resource packs, shader packs, and modpacks")
                }
            }

            // Search Bar Placeholder
            Card {
                width: parent.width
                padding: 16

                Row {
                    width: parent.width
                    spacing: 12

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20; height: 20
                        path: Icons.search
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "body"
                        muted: true
                        text: qsTr("Search Modrinth & CurseForge…")
                    }
                }
            }

            // Placeholder Card
            Card {
                width: parent.width
                padding: 32

                Column {
                    width: parent.width
                    spacing: 16

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 48; height: 48
                        path: Icons.sparkle
                        color: Theme.primary
                    }

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        role: "title"
                        text: qsTr("Content Catalog")
                    }

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        role: "bodySmall"
                        muted: true
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("Browse trending mods, performance enhancers, and shader packs directly from Modrinth.")
                    }
                }
            }
        }
    }
}
