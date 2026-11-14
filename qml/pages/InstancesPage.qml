// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import app.nectarlink

// Instances Page: Manage all Minecraft installations and versions.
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

            // Header Row
            Item {
                width: parent.width
                height: Math.max(headerCol.implicitHeight, headerActions.implicitHeight)

                Column {
                    id: headerCol
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Txt {
                        role: "headline"
                        text: qsTr("Instances")
                    }
                    Txt {
                        role: "bodySmall"
                        muted: true
                        text: qsTr("Manage your Minecraft installations, modpacks, and versions")
                    }
                }

                Row {
                    id: headerActions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Button {
                        variant: "tonal"
                        iconPath: Icons.folder
                        text: qsTr("Open Folder")
                    }

                    Button {
                        variant: "fill"
                        iconPath: Icons.plus
                        text: qsTr("Create Instance")
                    }
                }
            }

            // Instances Placeholder Card
            Card {
                width: parent.width
                padding: 32

                Column {
                    width: parent.width
                    spacing: 16

                    Icon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 48; height: 48
                        path: Icons.apps
                        color: Theme.primary
                    }

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        role: "title"
                        text: qsTr("Instances List")
                    }

                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        role: "bodySmall"
                        muted: true
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("Your Minecraft instances will appear here with version tags, mod counts, and playtime statistics.")
                    }
                }
            }
        }
    }
}
