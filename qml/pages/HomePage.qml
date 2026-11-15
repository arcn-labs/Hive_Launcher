// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Dialogs
import QtQuick.Shapes
import app.nectar

// Home: The modern Nectar Minecraft Launcher dashboard.
Item {
    id: page
    property bool active: true
    signal pairRequested
    signal showMeRequested(string target)
    signal restartWalkthroughRequested

    visible: active

    readonly property string activeInstance: (typeof AppController !== "undefined" && AppController.activeInstanceName && AppController.activeInstanceName.length > 0)
        ? AppController.activeInstanceName : "1.21.4 Fabric"
    readonly property string activeStatus: (typeof AppController !== "undefined" && AppController.launchStatus && AppController.launchStatus.length > 0)
        ? AppController.launchStatus : qsTr("Ready to play • Last played 2 hours ago • 48h total")
    readonly property bool launching: typeof AppController !== "undefined" && AppController.isLaunching

    Flickable {
        id: flickable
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

            // ========================================================
            // HERO LAUNCH CARD
            // ========================================================
            Card {
                id: heroCard
                width: parent.width
                padding: 24
                clip: true
                height: heroContentCol.implicitHeight + padding * 2

                // Full-bleed Hive honeycomb backdrop
                HiveBackdrop {
                    anchors.fill: parent
                    anchors.margins: -heroCard.padding
                    visible: Theme.hive
                    corner: heroCard.radius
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
                    id: heroContentCol
                    width: parent.width
                    spacing: 16

                    // Tags row
                    Row {
                        spacing: 8
                        Chip {
                            text: qsTr("FABRIC 0.16.9")
                            iconPath: Icons.sparkle
                            selected: true
                        }
                        Chip {
                            text: qsTr("MINECRAFT 1.21.4")
                        }
                        Chip {
                            text: qsTr("34 Mods Active")
                        }
                    }

                    // Main info row
                    Item {
                        width: parent.width
                        height: Math.max(heroInfoCol.implicitHeight, heroControlsRow.implicitHeight)

                        Column {
                            id: heroInfoCol
                            anchors.left: parent.left
                            anchors.right: heroControlsRow.left
                            anchors.rightMargin: 20
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Txt {
                                width: parent.width
                                role: "displaySmall"
                                text: page.activeInstance
                                elide: Text.ElideRight
                            }

                            Row {
                                spacing: 8
                                StatusDot {
                                    anchors.verticalCenter: parent.verticalCenter
                                    online: true
                                }
                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "bodySmall"
                                    muted: true
                                    text: page.activeStatus
                                }
                            }
                        }

                        Row {
                            id: heroControlsRow
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10

                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconPath: Icons.folder
                                label: qsTr("Open Folder")
                                tonal: true
                            }

                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconPath: Icons.terminal
                                label: qsTr("View Logs")
                                tonal: true
                            }

                            IconButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconPath: Icons.settings
                                label: qsTr("Instance Settings")
                                tonal: true
                                onClicked: AppController.currentPage = "settings"
                            }

                            // Big PLAY button
                            Button {
                                anchors.verticalCenter: parent.verticalCenter
                                variant: "fill"
                                size: "md"
                                iconPath: page.launching ? Icons.refresh : Icons.play
                                text: page.launching ? qsTr("LAUNCHING…") : qsTr("PLAY")
                                enabled: !page.launching
                                onClicked: {
                                    if (typeof AppController !== "undefined" && AppController.launchGame) {
                                        AppController.launchGame()
                                    } else if (typeof AppController !== "undefined" && AppController.launch_game) {
                                        AppController.launch_game()
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ========================================================
            // BENTO QUICK STATS (RAM, Java, Instances)
            // ========================================================
            Grid {
                width: parent.width
                columns: parent.width >= 900 ? 3 : (parent.width >= 600 ? 2 : 1)
                spacing: Theme.gutter

                // RAM Allocation
                Card {
                    width: parent.columns === 3
                        ? (parent.width - Theme.gutter * 2) / 3
                        : (parent.columns === 2 ? (parent.width - Theme.gutter) / 2 : parent.width)
                    padding: 16

                    Column {
                        width: parent.width
                        spacing: 10

                        Item {
                            width: parent.width
                            height: 24

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16
                                    path: Icons.bolt
                                    color: Theme.primary
                                }
                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "title"
                                    text: qsTr("Memory (RAM)")
                                }
                            }

                            Txt {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                role: "caption"
                                text: qsTr("%1 GB / 16 GB").arg(homeRamSlider.value)
                            }
                        }

                        ValueSlider {
                            id: homeRamSlider
                            width: parent.width
                            from: 2
                            to: 16
                            step: 1
                            value: Math.max(2, Math.min(16, Math.round(Preferences.allocatedRamMb / 1024)))
                            label: qsTr("Allocated RAM")
                            valueText: qsTr("%1 GB").arg(value)
                            onMoved: (v) => {
                                Preferences.allocatedRamMb = v * 1024
                            }
                        }
                    }
                }

                // Java Runtime
                Card {
                    width: parent.columns === 3
                        ? (parent.width - Theme.gutter * 2) / 3
                        : (parent.columns === 2 ? (parent.width - Theme.gutter) / 2 : parent.width)
                    padding: 16

                    Column {
                        width: parent.width
                        spacing: 8

                        Item {
                            width: parent.width
                            height: 24

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16
                                    path: Icons.coffee
                                    color: Theme.primary
                                }
                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "title"
                                    text: qsTr("Java Runtime")
                                }
                            }

                            StatusDot {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                online: true
                            }
                        }

                        Divider { width: parent.width }

                        Txt {
                            role: "bodySmall"
                            text: "Eclipse Temurin 21.0.5 64-Bit"
                        }
                    }
                }

                // Quick Instance Switcher
                Card {
                    width: parent.columns === 3
                        ? (parent.width - Theme.gutter * 2) / 3
                        : (parent.columns === 2 ? parent.width : parent.width)
                    padding: 16

                    Column {
                        width: parent.width
                        spacing: 8

                        Item {
                            width: parent.width
                            height: 24

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16
                                    path: Icons.apps
                                    color: Theme.primary
                                }
                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "title"
                                    text: qsTr("Quick Switch")
                                }
                            }

                            Txt {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                role: "caption"
                                muted: true
                                text: qsTr("3 Total")
                            }
                        }

                        Divider { width: parent.width }

                        Row {
                            spacing: 6
                            Chip {
                                text: "1.21.4"
                                selected: true
                                interactive: true
                            }
                            Chip {
                                text: "1.20.1"
                                selected: false
                                interactive: true
                            }
                            Chip {
                                text: "1.8.9"
                                selected: false
                                interactive: true
                            }
                        }
                    }
                }
            }
        }
    }
}
