// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import QtQuick.Shapes
import app.nectarlink

// Home Page: Dashboard and active Minecraft instance launch view.
Item {
    id: page
    property bool active: true
    signal pairRequested
    signal showMeRequested(string target)
    signal restartWalkthroughRequested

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

            // Page Header
            Column {
                width: parent.width
                spacing: 4

                Txt {
                    role: "headline"
                    text: qsTr("Home")
                }
                Txt {
                    role: "bodySmall"
                    muted: true
                    text: qsTr("Welcome to Nectar Minecraft Launcher")
                }
            }

            // Hero Launch Card Placeholder
            Card {
                width: parent.width
                padding: 24

                // Hive theme living honeycomb
                HiveBackdrop {
                    anchors.fill: parent
                    visible: Theme.hive
                    corner: parent.radius
                    ownClock: false
                    growIn: false
                    time: Theme.combTime
                    animate: !Theme.reduceMotion && !AppController.powerSaver
                    cell: 14
                    lineColor: Theme.dark ? Qt.rgba(1.0, 0.73, 0.37, 0.16) : Qt.rgba(0.54, 0.32, 0.0, 0.10)
                    glowColor: Theme.dark ? Qt.rgba(1.0, 0.62, 0.18, 0.45) : Qt.rgba(1.0, 0.72, 0.37, 0.50)
                    origin: Qt.point(width * 0.85, height * 0.5)
                }

                Column {
                    width: parent.width
                    spacing: 16

                    Row {
                        spacing: 8
                        Chip {
                            text: qsTr("Minecraft 1.21.4")
                            iconPath: Icons.sparkle
                            selected: true
                        }
                        Chip {
                            text: qsTr("Fabric 0.16.9")
                        }
                        Chip {
                            text: qsTr("Ready")
                        }
                    }

                    Item {
                        width: parent.width
                        height: Math.max(instanceInfoCol.implicitHeight, launchBtnRow.implicitHeight)

                        Column {
                            id: instanceInfoCol
                            anchors.left: parent.left
                            anchors.right: launchBtnRow.left
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Txt {
                                role: "title"
                                text: AppController.active_instance_name.length > 0 ? AppController.active_instance_name : qsTr("Default 1.21.4")
                            }
                            Txt {
                                role: "bodySmall"
                                muted: true
                                text: AppController.launch_status.length > 0 ? AppController.launch_status : qsTr("Last played: Never • 0h played")
                            }
                        }

                        Row {
                            id: launchBtnRow
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            IconButton {
                                iconPath: Icons.folder
                                label: qsTr("Open Folder")
                                tonal: true
                            }

                            IconButton {
                                iconPath: Icons.settings
                                label: qsTr("Settings")
                                tonal: true
                                onClicked: AppController.currentPage = "settings"
                            }

                            Button {
                                variant: "fill"
                                iconPath: Icons.play
                                text: AppController.is_launching ? qsTr("LAUNCHING…") : qsTr("PLAY")
                                enabled: !AppController.is_launching
                                onClicked: AppController.launch_game()
                            }
                        }
                    }
                }
            }

            // Quick Info Card
            Card {
                width: parent.width
                padding: 20

                Row {
                    width: parent.width
                    spacing: 16

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32; height: 32
                        path: Icons.sparkle
                        color: Theme.primary
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        width: parent.width - 50

                        Txt {
                            role: "title"
                            text: qsTr("Dashboard Overview")
                        }
                        Txt {
                            role: "bodySmall"
                            muted: true
                            text: qsTr("This is your home dashboard. Upcoming content: recent instances carousel, memory monitor, and Minecraft news.")
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }
                    }
                }
            }
        }
    }
}
