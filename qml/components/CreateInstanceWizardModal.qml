// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Modrinth-style "Create instance" wizard modal dialog
Item {
    id: modal
    anchors.fill: parent
    visible: false
    z: 998

    signal customSetupRequested
    signal browseRequested(string query)
    signal uploadRequested
    signal importRequested
    signal cancelled

    function open() {
        searchInput.text = ""
        visible = true
    }

    function close() {
        visible = false
        cancelled()
    }

    // Backdrop Scrim matching container curvature
    Rectangle {
        id: scrim
        anchors.fill: parent
        topLeftRadius: Theme.graphite ? 0 : (Theme.fluent ? 8 : 18)
        color: Qt.rgba(0, 0, 0, 0.65)
        opacity: modal.visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        MouseArea {
            anchors.fill: parent
            onClicked: modal.close()
        }
    }

    // Modal Card (100% solid, fully opaque across all themes)
    Rectangle {
        id: dialogCard
        width: Math.min(parent.width - 32, 490)
        implicitHeight: dialogColumn.implicitHeight + 40
        height: implicitHeight
        anchors.centerIn: parent
        radius: Theme.radiusLg
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant

        // Catch clicks to prevent backdrop closing
        MouseArea {
            anchors.fill: parent
            onClicked: {}
        }

        // Top-right close button
        IconButton {
            id: closeBtn
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 16
            anchors.rightMargin: 16
            iconPath: Icons.close
            iconSize: 16
            z: 100
            onClicked: modal.close()
        }

        ColumnLayout {
            id: dialogColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            anchors.topMargin: 18
            anchors.bottomMargin: 22
            spacing: 16

            // Header Row
            RowLayout {
                Layout.fillWidth: true

                Txt {
                    Layout.fillWidth: true
                    role: "headline"
                    size: 19
                    text: qsTr("Create instance")
                }

                Item { width: 36 } // Spacer for pinned closeBtn
            }

            // Section 1: "Already know what you want to play?"
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Txt {
                    role: "label"
                    text: qsTr("Already know what you want to play?")
                    color: Theme.surfaceContentVariant
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 42
                    radius: Theme.radiusMd
                    color: Theme.surfaceContainerHighest
                    border.width: searchInput.activeFocus ? 2 : 1
                    border.color: searchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        Icon {
                            path: Icons.search
                            width: 16; height: 16
                            color: Theme.surfaceContentVariant
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            font.pixelSize: 13
                            color: Theme.surfaceContent
                            selectByMouse: true
                            verticalAlignment: TextInput.AlignVCenter
                            onAccepted: {
                                if (text.trim().length > 0) {
                                    var q = text.trim()
                                    modal.close()
                                    modal.browseRequested(q)
                                }
                            }

                            Text {
                                anchors.fill: parent
                                text: qsTr("Search mods, modpacks, and more...")
                                color: Theme.surfaceContentVariant
                                opacity: 0.6
                                font: parent.font
                                verticalAlignment: Text.AlignVCenter
                                visible: !parent.text && !parent.activeFocus
                            }
                        }
                    }
                }
            }

            // "or" Divider
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Divider { Layout.fillWidth: true }
                Txt {
                    role: "caption"
                    color: Theme.surfaceContentVariant
                    text: qsTr("or")
                }
                Divider { Layout.fillWidth: true }
            }

            // Section 2: "Choose instance type"
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                Txt {
                    role: "label"
                    text: qsTr("Choose instance type")
                    color: Theme.surfaceContentVariant
                }

                // 1. Custom Setup Option Card
                Rectangle {
                    id: customCard
                    Layout.fillWidth: true
                    height: 64
                    radius: Theme.radiusMd
                    color: customHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                    border.width: 1
                    border.color: customHover.containsMouse ? Theme.outline : Theme.outlineVariant

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14

                        Rectangle {
                            width: 38; height: 38
                            radius: Theme.radiusSm
                            color: Theme.surfaceContainerHighest

                            Icon {
                                anchors.centerIn: parent
                                path: Icons.cube
                                width: 20; height: 20
                                color: Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Txt {
                                role: "title"
                                size: 14
                                text: qsTr("Custom setup")
                            }

                            Txt {
                                role: "body"
                                size: 12
                                color: Theme.surfaceContentVariant
                                text: qsTr("Start from scratch by picking a loader and game version.")
                            }
                        }
                    }

                    MouseArea {
                        id: customHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            modal.close()
                            modal.customSetupRequested()
                        }
                    }
                }

                // 2. Start from Mod or Modpack Option Card
                Rectangle {
                    id: modpackCard
                    Layout.fillWidth: true
                    height: 64
                    radius: Theme.radiusMd
                    color: modpackHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                    border.width: 1
                    border.color: modpackHover.containsMouse ? Theme.outline : Theme.outlineVariant

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14

                        Rectangle {
                            width: 38; height: 38
                            radius: Theme.radiusSm
                            color: Theme.surfaceContainerHighest

                            Icon {
                                anchors.centerIn: parent
                                path: Icons.compass
                                width: 20; height: 20
                                color: Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Txt {
                                role: "title"
                                size: 14
                                text: qsTr("Start from a mod or modpack")
                            }

                            Txt {
                                role: "body"
                                size: 12
                                color: Theme.surfaceContentVariant
                                text: qsTr("Choose a project and we'll use its latest version.")
                            }
                        }
                    }

                    MouseArea {
                        id: modpackHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            modal.close()
                            modal.browseRequested("")
                        }
                    }
                }

                // 3. Upload Modpack (.mrpack) Option Card
                Rectangle {
                    id: uploadCard
                    Layout.fillWidth: true
                    height: 64
                    radius: Theme.radiusMd
                    color: uploadHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                    border.width: 1
                    border.color: uploadHover.containsMouse ? Theme.outline : Theme.outlineVariant

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14

                        Rectangle {
                            width: 38; height: 38
                            radius: Theme.radiusSm
                            color: Theme.surfaceContainerHighest

                            Icon {
                                anchors.centerIn: parent
                                path: Icons.upload
                                width: 20; height: 20
                                color: Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Txt {
                                role: "title"
                                size: 14
                                text: qsTr("Upload a modpack")
                            }

                            Txt {
                                role: "body"
                                size: 12
                                color: Theme.surfaceContentVariant
                                text: qsTr("Install a modpack from an .mrpack file on your device.")
                            }
                        }
                    }

                    MouseArea {
                        id: uploadHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            modal.close()
                            modal.uploadRequested()
                        }
                    }
                }

                // 4. Import Instance Option Card
                Rectangle {
                    id: importCard
                    Layout.fillWidth: true
                    height: 64
                    radius: Theme.radiusMd
                    color: importHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                    border.width: 1
                    border.color: importHover.containsMouse ? Theme.outline : Theme.outlineVariant

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 14

                        Rectangle {
                            width: 38; height: 38
                            radius: Theme.radiusSm
                            color: Theme.surfaceContainerHighest

                            Icon {
                                anchors.centerIn: parent
                                path: Icons.deck
                                width: 20; height: 20
                                color: Theme.primary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Txt {
                                role: "title"
                                size: 14
                                text: qsTr("Import instance")
                            }

                            Txt {
                                role: "body"
                                size: 12
                                color: Theme.surfaceContentVariant
                                text: qsTr("Import an instance from Prism, CurseForge, or similar.")
                            }
                        }
                    }

                    MouseArea {
                        id: importHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            modal.close()
                            modal.importRequested()
                        }
                    }
                }
            }
        }
    }
}
