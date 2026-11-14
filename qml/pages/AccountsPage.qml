// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import app.nectarlink

// Accounts Page: Manage Minecraft profiles (Microsoft and offline accounts).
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
                        text: qsTr("Accounts")
                    }
                    Txt {
                        role: "bodySmall"
                        muted: true
                        text: qsTr("Manage your Microsoft accounts and player skins")
                    }
                }

                Row {
                    id: headerActions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Button {
                        variant: "fill"
                        iconPath: Icons.plus
                        text: qsTr("Add Account")
                    }
                }
            }

            // Current Active Account Card
            Card {
                width: parent.width
                padding: 20

                Row {
                    width: parent.width
                    spacing: 16

                    Avatar {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "Player"
                        emphasized: true
                        width: 48; height: 48
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Txt {
                            role: "title"
                            text: qsTr("Default Player")
                        }
                        Txt {
                            role: "bodySmall"
                            muted: true
                            text: qsTr("Offline Account • Active")
                        }
                    }

                    Item {
                        width: 1; height: 1
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Chip {
                            text: qsTr("Active")
                            selected: true
                        }
                    }
                }
            }
        }
    }
}
