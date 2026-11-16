// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Create Instance Modal Dialog
Item {
    id: modal
    anchors.fill: parent
    visible: false
    z: 999

    property string instanceName: "Fabric 1.21.4"
    property string selectedVersion: "1.21.4"
    property string selectedLoader: "fabric" // "vanilla", "fabric", "neoforge", "forge"
    property string selectedLoaderVersion: ""
    property string iconSymbol: "fabric"
    property string iconBgType: "gradient"
    property string iconColor1: "#C084FC"
    property string iconColor2: "#3B0764"
    property bool userTypedName: false

    signal created(string id)
    signal cancelled

    function open() {
        AppController.fetchMcVersions()
        selectedLoader = "fabric"
        selectedVersion = "1.21.4"
        selectedLoaderVersion = ""
        userTypedName = false
        instanceName = "Fabric 1.21.4"
        iconSymbol = "fabric"
        iconBgType = "gradient"
        iconColor1 = "#C084FC"
        iconColor2 = "#3B0764"
        AppController.fetchFabricLoaders(selectedVersion)
        visible = true
    }

    function close() {
        visible = false
        cancelled()
    }

    readonly property var availableVersions: {
        try {
            var list = JSON.parse(AppController.availableMcVersionsJson)
            if (list && list.length > 0) return list
        } catch(e) {}
        return ["1.21.4", "1.21.3", "1.21.1", "1.20.6", "1.20.4", "1.20.1", "1.19.4", "1.19.2", "1.18.2", "1.16.5", "1.12.2", "1.8.9"]
    }

    readonly property var availableLoaders: {
        try {
            var list = JSON.parse(AppController.availableFabricLoadersJson)
            if (list && list.length > 0) return list
        } catch(e) {}
        return ["0.16.9", "0.16.8", "0.16.7", "0.15.11"]
    }

    function updateAutoName() {
        if (!userTypedName) {
            var loaderName = selectedLoader === "vanilla" ? "Vanilla" : (selectedLoader === "fabric" ? "Fabric" : (selectedLoader === "neoforge" ? "NeoForge" : "Forge"))
            instanceName = loaderName + " " + selectedVersion
        }
    }

    // Scrim / Backdrop
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.65)
        opacity: modal.visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        MouseArea {
            anchors.fill: parent
            onClicked: modal.close()
        }
    }

    // Modal Dialog Card
    Card {
        id: dialogCard
        width: Math.min(parent.width - 32, 520)
        anchors.centerIn: parent
        padding: 24
        clip: false

        // Background click-catcher: absorbs clicks on empty dialog space so backdrop never triggers
        MouseArea {
            anchors.fill: parent
            onClicked: {} // Absorb click
        }

        // Close Button pinned to top-right corner of card
        Rectangle {
            id: closeBtn
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 16
            anchors.rightMargin: 16
            width: 32; height: 32
            radius: Theme.pill(height)
            color: closeHover.hovered ? Theme.surfaceContainerHighest : "transparent"
            z: 100
            Behavior on color { ColorAnimation { duration: 120 } }

            Icon {
                anchors.centerIn: parent
                path: Icons.close
                width: 16; height: 16
                color: closeHover.hovered ? Theme.surfaceContent : Theme.surfaceContentVariant
            }

            HoverHandler { id: closeHover }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: modal.close()
            }
        }

        ColumnLayout {
            width: parent.width
            spacing: 16

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Icon {
                    path: Icons.plus
                    width: 22; height: 22
                    color: Theme.primary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Txt {
                        role: "title"
                        text: qsTr("Create New Instance")
                    }
                    Txt {
                        role: "caption"
                        muted: true
                        text: qsTr("Configure game version, mod loader, and custom icon")
                    }
                }

                Item { width: 32 } // Spacer for pinned close button
            }

            Divider { Layout.fillWidth: true }

            // Instance Name Input & Clickable Icon Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                // Clickable Icon Preview Tile
                Rectangle {
                    width: 58; height: 58
                    radius: Theme.radiusMd
                    clip: true
                    color: modal.iconBgType === "solid" ? modal.iconColor1 : "transparent"

                    gradient: modal.iconBgType === "gradient" ? iconGrad : null

                    Gradient {
                        id: iconGrad
                        GradientStop { position: 0.0; color: modal.iconColor1 }
                        GradientStop { position: 1.0; color: modal.iconColor2 }
                    }

                    Image {
                        anchors.fill: parent
                        source: "qrc:/instance-icons/" + modal.iconSymbol + ".png"
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }

                    border.width: 1
                    border.color: Theme.outlineVariant

                    HoverHandler { id: iconHover }

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusMd
                        color: Qt.rgba(0, 0, 0, 0.45)
                        visible: iconHover.hovered

                        Icon {
                            anchors.centerIn: parent
                            path: Icons.settings
                            width: 20; height: 20
                            color: "#ffffff"
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: iconEditor.open(modal.iconSymbol, modal.iconBgType, modal.iconColor1, modal.iconColor2)
                    }
                }

                // Name Input Field
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Txt {
                        role: "label"
                        text: qsTr("Instance Name")
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 42
                        radius: Theme.radiusSm
                        color: Theme.surfaceContainerHighest
                        border.width: nameInput.activeFocus ? 2 : 1
                        border.color: nameInput.activeFocus ? Theme.primary : Theme.outlineVariant

                        TextInput {
                            id: nameInput
                            anchors.fill: parent
                            anchors.margins: 10
                            font.pixelSize: 14
                            color: Theme.surfaceContent
                            selectByMouse: true
                            verticalAlignment: TextInput.AlignVCenter
                            text: modal.instanceName
                            onTextEdited: {
                                modal.userTypedName = true
                                modal.instanceName = text
                            }
                        }
                    }
                }
            }

            // Minecraft Version Dropdown
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                z: 20

                Txt {
                    role: "label"
                    text: qsTr("Minecraft Version")
                }

                Dropdown {
                    id: versionDropdown
                    Layout.fillWidth: true
                    model: modal.availableVersions
                    currentValue: modal.selectedVersion
                    onSelected: function(val) {
                        modal.selectedVersion = val
                        modal.updateAutoName()
                        if (modal.selectedLoader === "fabric") {
                            AppController.fetchFabricLoaders(modal.selectedVersion)
                        }
                    }
                }
            }

            // Mod Loader Selector (Sleek, not overly wide)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                z: 10

                Txt {
                    role: "label"
                    text: qsTr("Mod Loader")
                }

                Segmented {
                    Layout.alignment: Qt.AlignLeft
                    value: modal.selectedLoader
                    options: [
                        { value: "fabric", label: "Fabric" },
                        { value: "vanilla", label: "Vanilla" },
                        { value: "neoforge", label: "NeoForge" },
                        { value: "forge", label: "Forge" }
                    ]
                    onPicked: function(val) {
                        modal.selectedLoader = val
                        modal.updateAutoName()

                        if (val === "fabric") {
                            modal.iconSymbol = "fabric"
                            modal.iconBgType = "gradient"
                            modal.iconColor1 = "#C084FC"
                            modal.iconColor2 = "#3B0764"
                            AppController.fetchFabricLoaders(modal.selectedVersion)
                        } else if (val === "neoforge") {
                            modal.iconSymbol = "neoforge"
                            modal.iconBgType = "gradient"
                            modal.iconColor1 = "#FB923C"
                            modal.iconColor2 = "#431407"
                        } else if (val === "forge") {
                            modal.iconSymbol = "forge"
                            modal.iconBgType = "gradient"
                            modal.iconColor1 = "#60A5FA"
                            modal.iconColor2 = "#1E293B"
                        } else if (val === "vanilla") {
                            modal.iconSymbol = "grass-block"
                            modal.iconBgType = "gradient"
                            modal.iconColor1 = "#34D399"
                            modal.iconColor2 = "#064E3B"
                        }
                    }
                }
            }

            // Loader Version Dropdown (Fabric)
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: modal.selectedLoader === "fabric"
                z: 5

                Txt {
                    role: "label"
                    text: qsTr("Fabric Loader Version")
                }

                Dropdown {
                    id: loaderDropdown
                    Layout.fillWidth: true
                    model: modal.availableLoaders
                    currentValue: modal.selectedLoaderVersion.length > 0
                        ? modal.selectedLoaderVersion
                        : (modal.availableLoaders.length > 0 ? modal.availableLoaders[0] : "")
                    onSelected: function(val) {
                        modal.selectedLoaderVersion = val
                    }
                }
            }

            Divider { Layout.fillWidth: true }

            // Footer Actions
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Button {
                    variant: "tonal"
                    iconPath: Icons.settings
                    text: qsTr("Customize Icon")
                    onClicked: iconEditor.open(modal.iconSymbol, modal.iconBgType, modal.iconColor1, modal.iconColor2)
                }

                Item { Layout.fillWidth: true }

                Button {
                    variant: "text"
                    text: qsTr("Cancel")
                    onClicked: modal.close()
                }

                Button {
                    variant: "fill"
                    iconPath: Icons.check
                    text: qsTr("Create Instance")
                    enabled: modal.instanceName.trim().length > 0
                    onClicked: {
                        var loaderVer = modal.selectedLoaderVersion
                        if (loaderVer.length === 0 && modal.availableLoaders.length > 0) {
                            loaderVer = modal.availableLoaders[0]
                        }
                        var id = AppController.createInstance(
                            modal.instanceName.trim(),
                            modal.selectedVersion,
                            modal.selectedLoader,
                            loaderVer,
                            modal.iconSymbol,
                            modal.iconBgType,
                            modal.iconColor1,
                            modal.iconColor2
                        )
                        modal.visible = false
                        if (id && id.length > 0) {
                            modal.created(id)
                        }
                    }
                }
            }
        }
    }

    // Embedded Icon Editor Modal
    IconEditorModal {
        id: iconEditor
        onApplied: function(sym, bg, c1, c2) {
            modal.iconSymbol = sym
            modal.iconBgType = bg
            modal.iconColor1 = c1
            modal.iconColor2 = c2
        }
    }
}
