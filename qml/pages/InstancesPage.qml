// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Instances Page: Full Minecraft instance management with custom icons.
Item {
    id: page
    property bool active: true
    property string searchQuery: ""
    property string editingInstanceId: ""

    function openCreateModal() {
        createModal.open()
    }

    visible: active

    readonly property var instances: {
        try {
            return JSON.parse(AppController.instancesJson)
        } catch(e) {
            return []
        }
    }

    readonly property var filteredInstances: {
        var query = searchQuery.trim().toLowerCase()
        if (query.length === 0) return instances
        return instances.filter(function(inst) {
            return (inst.name && inst.name.toLowerCase().indexOf(query) !== -1)
                || (inst.mc_version && inst.mc_version.indexOf(query) !== -1)
                || (inst.loader && inst.loader.toLowerCase().indexOf(query) !== -1)
        })
    }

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

            // ========================================================
            // PAGE HEADER
            // ========================================================
            Item {
                width: parent.width
                height: Math.max(headerCol.implicitHeight, headerActions.implicitHeight)

                Column {
                    id: headerCol
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Row {
                        spacing: 10
                        Txt {
                            role: "headline"
                            text: qsTr("Instances")
                        }
                        Chip {
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("%1 Instances").arg(page.instances.length)
                        }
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
                        onClicked: AppController.openInstanceFolder("")
                    }

                    Button {
                        variant: "fill"
                        iconPath: Icons.plus
                        text: qsTr("Create Instance")
                        onClicked: createModal.open()
                    }
                }
            }

            // ========================================================
            // SEARCH & FILTER BAR (When instances exist)
            // ========================================================
            Rectangle {
                width: parent.width
                height: 44
                radius: Theme.radiusMd
                color: Theme.surfaceContainerHighest
                border.width: searchInput.activeFocus ? 2 : 1
                border.color: searchInput.activeFocus ? Theme.primary : Theme.outlineVariant
                visible: page.instances.length > 0

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 10

                    Icon {
                        path: Icons.search
                        width: 18; height: 18
                        color: Theme.surfaceContentVariant
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        font.pixelSize: 14
                        color: Theme.surfaceContent
                        selectByMouse: true
                        verticalAlignment: TextInput.AlignVCenter
                        onTextChanged: page.searchQuery = text

                        Txt {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: !searchInput.text && !searchInput.activeFocus
                            role: "body"
                            muted: true
                            text: qsTr("Search instances by name, version, or loader...")
                        }
                    }

                    IconButton {
                        visible: searchInput.text.length > 0
                        iconPath: Icons.close
                        label: qsTr("Clear")
                        onClicked: searchInput.text = ""
                    }
                }
            }

            // ========================================================
            // EMPTY STATE CARD (When 0 instances exist)
            // ========================================================
            Card {
                width: parent.width
                padding: 40
                visible: page.instances.length === 0

                Column {
                    width: parent.width
                    spacing: 20

                    // 3D Crafting Table Hero
                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 96; height: 96
                        source: "qrc:/instance-icons/crafting-table.png"
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6
                        Txt {
                            anchors.horizontalCenter: parent.horizontalCenter
                            role: "headline"
                            text: qsTr("No Minecraft Instances Yet")
                        }
                        Txt {
                            anchors.horizontalCenter: parent.horizontalCenter
                            role: "body"
                            muted: true
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("Create your first Minecraft instance to start playing.")
                        }
                    }

                    Button {
                        anchors.horizontalCenter: parent.horizontalCenter
                        variant: "fill"
                        iconPath: Icons.plus
                        text: qsTr("Create Instance")
                        onClicked: createModal.open()
                    }
                }
            }

            // ========================================================
            // INSTANCES GRID (When instances exist)
            // ========================================================
            Grid {
                width: parent.width
                columns: parent.width >= 960 ? 3 : (parent.width >= 620 ? 2 : 1)
                spacing: Theme.gutter
                visible: page.instances.length > 0

                Repeater {
                    model: page.filteredInstances

                    Card {
                        id: instCard
                        width: parent.columns === 3
                            ? (parent.width - Theme.gutter * 2) / 3
                            : (parent.columns === 2 ? (parent.width - Theme.gutter) / 2 : parent.width)
                        padding: 18
                        clip: true

                        ColumnLayout {
                            width: parent.width
                            spacing: 14

                            // Top Info Row: Custom Icon + Name & Tags
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14

                                // 60x60 Custom Generated Icon
                                Item {
                                    width: 60; height: 60

                                    // Rendered Icon with Rounded Corners
                                    RoundedImage {
                                        anchors.fill: parent
                                        radius: Theme.radiusMd
                                        source: modelData.icon_path && modelData.icon_path.length > 0
                                            ? "file://" + modelData.icon_path
                                            : "qrc:/instance-icons/" + (modelData.icon_config ? modelData.icon_config.symbol : "grass-block") + ".png"
                                    }

                                    // Subtle border over the image
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: Theme.radiusMd
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Theme.outlineVariant
                                    }

                                    // Hover overlay to quickly edit icon
                                    HoverHandler { id: cardIconHover }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: Theme.radiusMd
                                        color: Qt.rgba(0, 0, 0, 0.45)
                                        visible: cardIconHover.hovered

                                        Icon {
                                            anchors.centerIn: parent
                                            path: Icons.settings
                                            width: 20; height: 20
                                            color: "#ffffff"
                                        }
                                    }

                                    TapHandler {
                                        onTapped: {
                                            page.editingInstanceId = modelData.id
                                            var sym = (modelData.icon_config && modelData.icon_config.symbol) ? modelData.icon_config.symbol : "grass-block"
                                            var rawBg = (modelData.icon_config && modelData.icon_config.background && modelData.icon_config.background.type) ? modelData.icon_config.background.type : "gradient"
                                            var bg = (rawBg === "color" || rawBg === "solid") ? "solid" : "gradient"
                                            var c1 = "#FF7E47"
                                            var c2 = "#631F00"
                                            if (modelData.icon_config && modelData.icon_config.background) {
                                                var b = modelData.icon_config.background
                                                if (b.color) c1 = b.color
                                                if (b.top_color) c1 = b.top_color
                                                if (b.bottom_color) c2 = b.bottom_color
                                            }
                                            iconEditorModal.open(sym, bg, c1, c2)
                                        }
                                    }
                                }

                                // Instance Title & Badges
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Txt {
                                        Layout.fillWidth: true
                                        role: "title"
                                        text: modelData.name
                                        elide: Text.ElideRight
                                    }

                                    Row {
                                        spacing: 6
                                        Chip {
                                            text: modelData.loader ? modelData.loader.toUpperCase() : "VANILLA"
                                            selected: modelData.loader && modelData.loader.toLowerCase() === "fabric"
                                        }
                                        Chip {
                                            text: modelData.mc_version
                                        }
                                    }
                                }
                            }

                            // Playtime & Last Played
                            RowLayout {
                                Layout.fillWidth: true

                                Txt {
                                    role: "caption"
                                    muted: true
                                    text: {
                                        var pt = modelData.playtime_secs || 0
                                        if (pt === 0) return qsTr("Never played")
                                        var h = Math.floor(pt / 3600)
                                        var m = Math.floor((pt % 3600) / 60)
                                        return h > 0 ? qsTr("%1h %2m played").arg(h).arg(m) : qsTr("%1m played").arg(m)
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Txt {
                                    role: "caption"
                                    muted: true
                                    text: modelData.last_played ? qsTr("Played recently") : ""
                                }
                            }

                            Divider { Layout.fillWidth: true }

                            // Action Buttons
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Button {
                                    variant: "fill"
                                    iconPath: Icons.play
                                    text: qsTr("PLAY")
                                    onClicked: {
                                        AppController.selectInstance(modelData.id)
                                        AppController.launchGame()
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                IconButton {
                                    iconPath: Icons.folder
                                    label: qsTr("Open Folder")
                                    tonal: true
                                    onClicked: AppController.openInstanceFolder(modelData.id)
                                }

                                IconButton {
                                    iconPath: Icons.close
                                    label: qsTr("Delete Instance")
                                    tonal: true
                                    onClicked: AppController.deleteInstance(modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Modal: Create Instance
    CreateInstanceModal {
        id: createModal
        onCreated: function(id) {
            AppController.refreshInstances()
        }
    }

    // Modal: Edit Instance Icon
    IconEditorModal {
        id: iconEditorModal
        onApplied: function(sym, bg, c1, c2) {
            if (page.editingInstanceId.length > 0) {
                AppController.updateInstanceIcon(page.editingInstanceId, sym, bg, c1, c2)
                page.editingInstanceId = ""
            }
        }
    }
}
