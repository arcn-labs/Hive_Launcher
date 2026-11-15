// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import app.nectar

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

                Item {
                    width: parent.width
                    height: Math.max(accountAvatarRow.implicitHeight, accountChipRow.implicitHeight)

                    Row {
                        id: accountAvatarRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 16

                        Avatar {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "ARC"
                            emphasized: true
                            width: 48; height: 48
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Txt {
                                role: "title"
                                text: "ARC"
                            }
                            Txt {
                                role: "bodySmall"
                                muted: true
                                text: qsTr("Microsoft Account • Active")
                            }
                        }
                    }

                    Row {
                        id: accountChipRow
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
