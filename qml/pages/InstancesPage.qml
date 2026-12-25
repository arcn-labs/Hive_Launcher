// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.hive

// Instances Page: Full Modrinth-style instance library and management
Item {
    id: page
    property bool active: true
    property string searchQuery: ""
    property string selectedSort: "last_played" // "last_played", "name", "playtime", "created"
    property string selectedGroup: "all"       // "all", "favorites", "fabric", "vanilla", "neoforge", "forge"
    property string editingInstanceId: ""
    property string activeDetailInstanceId: ""

    function openCreateModal() {
        createWizardModal.open()
    }

    function openInstanceDetail(id, tabIndex) {
        page.activeDetailInstanceId = id
        if (detailPageView) {
            detailPageView.currentTab = (tabIndex !== undefined ? tabIndex : 0)
            if (detailPageView.currentTab === 4 && typeof detailPageView.openLogs === "function") {
                detailPageView.openLogs()
            }
        }
    }

    onActiveChanged: {
        // Close open instance detail when switching to another sidebar page
        if (!active && page.activeDetailInstanceId.length > 0) {
            page.activeDetailInstanceId = ""
        }
    }

    visible: active

    readonly property var rawInstances: {
        try {
            return JSON.parse(AppController.instancesJson)
        } catch(e) {
            return []
        }
    }

    readonly property var filteredInstances: {
        var list = rawInstances.slice()
        var q = searchQuery.trim().toLowerCase()

        // 1. Text filter
        if (q.length > 0) {
            list = list.filter(function(inst) {
                return (inst.name && inst.name.toLowerCase().indexOf(q) !== -1)
                    || (inst.mc_version && inst.mc_version.indexOf(q) !== -1)
                    || (inst.loader && inst.loader.toLowerCase().indexOf(q) !== -1)
            })
        }

        // 2. Group filter
        if (selectedGroup === "favorites") {
            list = list.filter(function(inst) { return !!inst.favorite })
        } else if (selectedGroup !== "all") {
            list = list.filter(function(inst) {
                return inst.loader && inst.loader.toLowerCase() === selectedGroup
            })
        }

        // 3. Sort
        list.sort(function(a, b) {
            // Favorites always pinned first
            if (a.favorite !== b.favorite) {
                return a.favorite ? -1 : 1
            }
            if (selectedSort === "name") {
                return (a.name || "").localeCompare(b.name || "")
            }
            if (selectedSort === "playtime") {
                return (b.playtime_secs || 0) - (a.playtime_secs || 0)
            }
            if (selectedSort === "created") {
                return (b.created_at || "").localeCompare(a.created_at || "")
            }
            // Default: last_played
            var lpA = a.last_played || ""
            var lpB = b.last_played || ""
            if (lpA !== lpB) return lpB.localeCompare(lpA)
            return (b.created_at || "").localeCompare(a.created_at || "")
        })

        return list
    }

    // ============================================================
    // MAIN LIBRARY VIEW (When not in detail view)
    // ============================================================
    Flickable {
        id: libraryFlickable
        anchors.fill: parent
        visible: page.activeDetailInstanceId.length === 0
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
            // LIBRARY TITLE & STATS
            // ========================================================
            RowLayout {
                width: parent.width
                spacing: 12

                Txt {
                    role: "headline"
                    size: 24
                    text: qsTr("Library")
                }

                Chip {
                    text: qsTr("%1 Instances").arg(page.rawInstances.length)
                }

                Item { Layout.fillWidth: true }
            }

            // ========================================================
            // MODRINTH-STYLE TOOLBAR: Search, Sort, Group, Add, New Instance
            // ========================================================
            RowLayout {
                width: parent.width
                spacing: 10

                // Search Field
                Rectangle {
                    Layout.preferredWidth: Math.min(240, column.width * 0.3)
                    Layout.fillWidth: column.width < 680
                    height: 38
                    radius: Theme.radiusSm
                    color: Theme.surfaceContainerHighest
                    border.width: searchInput.activeFocus ? 2 : 1
                    border.color: searchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Icon {
                            path: Icons.search
                            width: 15; height: 15
                            color: Theme.surfaceContentVariant
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            font.pixelSize: 13
                            color: Theme.surfaceContent
                            selectByMouse: true
                            verticalAlignment: TextInput.AlignVCenter
                            onTextChanged: page.searchQuery = text

                            Txt {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                visible: !searchInput.text && !searchInput.activeFocus
                                role: "bodySmall"
                                muted: true
                                text: qsTr("Search...")
                            }
                        }

                        IconButton {
                            visible: searchInput.text.length > 0
                            iconPath: Icons.close
                            iconSize: 12
                            label: qsTr("Clear")
                            onClicked: searchInput.text = ""
                        }
                    }
                }

                // Sort Dropdown: ⇅ Last played ⌄
                Dropdown {
                    id: sortDropdown
                    Layout.preferredWidth: 150
                    implicitHeight: 38
                    placeholder: qsTr("Sort by...")
                    currentValue: {
                        if (page.selectedSort === "name") return qsTr("Name")
                        if (page.selectedSort === "playtime") return qsTr("Playtime")
                        if (page.selectedSort === "created") return qsTr("Created")
                        return qsTr("Last played")
                    }
                    model: [
                        qsTr("Last played"),
                        qsTr("Name"),
                        qsTr("Playtime"),
                        qsTr("Created")
                    ]
                    onSelected: function(val) {
                        if (val === qsTr("Name")) page.selectedSort = "name"
                        else if (val === qsTr("Playtime")) page.selectedSort = "playtime"
                        else if (val === qsTr("Created")) page.selectedSort = "created"
                        else page.selectedSort = "last_played"
                    }
                }

                // Group Dropdown: ⊞ All instances ⌄
                Dropdown {
                    id: groupDropdown
                    Layout.preferredWidth: 150
                    implicitHeight: 38
                    placeholder: qsTr("Filter group...")
                    currentValue: {
                        if (page.selectedGroup === "favorites") return qsTr("Favorites")
                        if (page.selectedGroup === "fabric") return "Fabric"
                        if (page.selectedGroup === "vanilla") return "Vanilla"
                        if (page.selectedGroup === "neoforge") return "NeoForge"
                        if (page.selectedGroup === "forge") return "Forge"
                        return qsTr("All instances")
                    }
                    model: [
                        qsTr("All instances"),
                        qsTr("Favorites"),
                        "Fabric",
                        "Vanilla",
                        "NeoForge",
                        "Forge"
                    ]
                    onSelected: function(val) {
                        if (val === qsTr("Favorites")) page.selectedGroup = "favorites"
                        else if (val === "Fabric") page.selectedGroup = "fabric"
                        else if (val === "Vanilla") page.selectedGroup = "vanilla"
                        else if (val === "NeoForge") page.selectedGroup = "neoforge"
                        else if (val === "Forge") page.selectedGroup = "forge"
                        else page.selectedGroup = "all"
                    }
                }

                Item { Layout.fillWidth: true }

                // Open Root Folder Button
                IconButton {
                    iconPath: Icons.folder
                    label: qsTr("Open Instances Folder")
                    tonal: true
                    onClicked: AppController.openInstanceFolder("")
                }

                // Create Instance Button (Modrinth-style Primary Accent)
                Button {
                    variant: "fill"
                    iconPath: Icons.plus
                    text: qsTr("New instance")
                    onClicked: createWizardModal.open()
                }
            }

            // ========================================================
            // EMPTY STATE CARD (When 0 instances exist)
            // ========================================================
            Card {
                width: parent.width
                padding: 40
                visible: page.rawInstances.length === 0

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
                        onClicked: createWizardModal.open()
                    }
                }
            }

            // ========================================================
            // MODRINTH INSTANCES SQUIRCLE GRID
            // ========================================================
            Flow {
                width: parent.width
                spacing: 16
                visible: page.rawInstances.length > 0

                Repeater {
                    model: page.filteredInstances

                    Rectangle {
                        id: cardItem
                        readonly property bool isHovered: cardMouse.containsMouse || starHov.containsMouse || playBtnHov.containsMouse
                        width: 172
                        height: 232
                        radius: 18
                        color: cardItem.isHovered ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: cardItem.isHovered ? Theme.outline : Theme.outlineVariant

                        Behavior on color { ColorAnimation { duration: 120 } }
                        Behavior on border.color { ColorAnimation { duration: 120 } }

                        // Base Card Clicks (Left Click: Open Details, Right Click: Context Menu)
                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor

                            onClicked: function(mouse) {
                                if (mouse.button === Qt.RightButton) {
                                    contextMenu.instanceData = modelData
                                    contextMenu.showAt(page, cardMouse, mouse.x, mouse.y)
                                } else {
                                    page.activeDetailInstanceId = modelData.id
                                }
                            }
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 8

                            // 152x152 Top Squircle Icon Container
                            Item {
                                Layout.preferredWidth: 152
                                Layout.preferredHeight: 152
                                Layout.alignment: Qt.AlignHCenter

                                RoundedImage {
                                    id: cardIconImg
                                    anchors.fill: parent
                                    radius: 16
                                    cache: true
                                    source: {
                                        if (modelData.icon_path && modelData.icon_path.length > 0) {
                                            return "file://" + modelData.icon_path + "?rev=" + (modelData.icon_rev || 0)
                                        }
                                        var sym = (modelData.icon_config && modelData.icon_config.symbol) ? modelData.icon_config.symbol : "grass-block"
                                        return "qrc:/instance-icons/" + sym + ".png"
                                    }
                                }

                                // Border Overlay
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 16
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Theme.outlineVariant
                                }

                                // Favorite Star Badge (Top-Right)
                                Rectangle {
                                    id: starBadge
                                    z: 10
                                    width: 30; height: 30
                                    radius: 15
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 6
                                    color: modelData.favorite ? Qt.rgba(0, 0, 0, 0.65) : (starHov.containsMouse ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.35))
                                    visible: modelData.favorite || cardItem.isHovered

                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    scale: starHov.pressed ? 0.9 : (starHov.containsMouse ? 1.1 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: 100 } }

                                    Icon {
                                        anchors.centerIn: parent
                                        path: Icons.star
                                        width: 16; height: 16
                                        color: modelData.favorite ? "#F59E0B" : "#FFFFFF"
                                    }

                                    MouseArea {
                                        id: starHov
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(mouse) {
                                            mouse.accepted = true
                                            AppController.toggleInstanceFavorite(modelData.id)
                                        }
                                    }
                                }

                                // Floating Circular Green Play Button (Bottom-Right, On Hover)
                                Rectangle {
                                    id: floatingPlayBtn
                                    z: 10
                                    width: 40; height: 40
                                    radius: 20
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 8
                                    color: playBtnHov.containsMouse ? "#10E078" : "#00D26A"
                                    opacity: cardItem.isHovered ? 1.0 : 0.0
                                    scale: playBtnHov.pressed ? 0.92 : (playBtnHov.containsMouse ? 1.08 : (cardItem.isHovered ? 1.0 : 0.8))

                                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutBack } }
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    // Drop shadow
                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: -1
                                        radius: parent.radius + 1
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Qt.rgba(0, 0, 0, 0.35)
                                        z: -1
                                    }

                                    Icon {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: 1
                                        path: Icons.play
                                        width: 16; height: 16
                                        color: "#000000"
                                    }

                                    MouseArea {
                                        id: playBtnHov
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(mouse) {
                                            mouse.accepted = true
                                            AppController.launchInstance(modelData.id)
                                            page.openInstanceDetail(modelData.id, 4)
                                        }
                                    }
                                }
                            }

                            // Title & Subtitle
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Txt {
                                    Layout.fillWidth: true
                                    role: "body"
                                    font.bold: true
                                    size: 13
                                    text: modelData.name
                                    elide: Text.ElideRight
                                    color: Theme.surfaceContent
                                }

                                Txt {
                                    Layout.fillWidth: true
                                    role: "caption"
                                    size: 11
                                    color: Theme.surfaceContentVariant
                                    text: {
                                        var loaderStr = modelData.loader ? (modelData.loader.charAt(0).toUpperCase() + modelData.loader.slice(1).toLowerCase()) : "Vanilla"
                                        return loaderStr + " " + modelData.mc_version
                                    }
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ============================================================
    // DEDICATED INSTANCE DETAIL PAGE (When an instance is selected)
    // ============================================================
    InstanceDetailPage {
        id: detailPageView
        anchors.fill: parent
        visible: page.activeDetailInstanceId.length > 0
        instanceId: page.activeDetailInstanceId
        onBackRequested: page.activeDetailInstanceId = ""
        onEditIconRequested: function(inst) {
            page.editingInstanceId = inst.id
            var sym = (inst.icon_config && inst.icon_config.symbol) ? inst.icon_config.symbol : "grass-block"
            var rawBg = (inst.icon_config && inst.icon_config.background && inst.icon_config.background.type) ? inst.icon_config.background.type : "gradient"
            var bg = (rawBg === "color" || rawBg === "solid") ? "solid" : "gradient"
            var c1 = "#FF7E47"
            var c2 = "#631F00"
            if (inst.icon_config && inst.icon_config.background) {
                var b = inst.icon_config.background
                if (b.color) c1 = b.color
                if (b.top_color) c1 = b.top_color
                if (b.bottom_color) c2 = b.bottom_color
            }
            iconEditorModal.open(sym, bg, c1, c2)
        }
        onBrowseContentRequested: {
            if (typeof window !== "undefined") {
                if (typeof window.openExploreForInstance === "function") {
                    window.openExploreForInstance(detailPageView.instanceId)
                } else {
                    window.page = "explore"
                }
            }
        }
    }

    // ============================================================
    // RIGHT-CLICK INSTANCE CONTEXT MENU
    // ============================================================
    InstanceContextMenu {
        id: contextMenu
        parent: page
        onPlayRequested: function(id) {
            AppController.launchInstance(id)
            page.openInstanceDetail(id, 4)
        }
        onToggleFavoriteRequested: function(id) {
            AppController.toggleInstanceFavorite(id)
        }
        onViewInstanceRequested: function(id) {
            page.activeDetailInstanceId = id
        }
        onDuplicateRequested: function(id) {
            AppController.duplicateInstance(id)
        }
        onOpenFolderRequested: function(id) {
            AppController.openInstanceFolder(id)
        }
        onCopyPathRequested: function(path) {
            AppController.copyToClipboard(path)
        }
        onEditIconRequested: function(inst) {
            page.editingInstanceId = inst.id
            var sym = (inst.icon_config && inst.icon_config.symbol) ? inst.icon_config.symbol : "grass-block"
            var rawBg = (inst.icon_config && inst.icon_config.background && inst.icon_config.background.type) ? inst.icon_config.background.type : "gradient"
            var bg = (rawBg === "color" || rawBg === "solid") ? "solid" : "gradient"
            var c1 = "#FF7E47"
            var c2 = "#631F00"
            if (inst.icon_config && inst.icon_config.background) {
                var b = inst.icon_config.background
                if (b.color) c1 = b.color
                if (b.top_color) c1 = b.top_color
                if (b.bottom_color) c2 = b.bottom_color
            }
            iconEditorModal.open(sym, bg, c1, c2)
        }
        onDeleteRequested: function(id) {
            AppController.deleteInstance(id)
        }
    }

    // ============================================================
    // CREATE INSTANCE WIZARD MODAL (Modrinth-style)
    // ============================================================
    CreateInstanceWizardModal {
        id: createWizardModal
        onCustomSetupRequested: {
            createModal.open()
        }
        onBrowseRequested: function(q) {
            if (typeof window !== "undefined" && window.currentSection) {
                window.currentSection = "explore"
            }
        }
        onUploadRequested: {
            AppController.toast(qsTr("Select a .mrpack file to import"))
            AppController.openInstanceFolder("")
        }
        onImportRequested: {
            AppController.toast(qsTr("Prism/CurseForge instance import"))
            AppController.openInstanceFolder("")
        }
    }

    // Modal: Custom Setup Instance Modal
    CreateInstanceModal {
        id: createModal
        onCreated: function(id) {
            AppController.refreshInstances()
            page.activeDetailInstanceId = id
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
