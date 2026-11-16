// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Dedicated Modrinth-style Instance Detail Page
Item {
    id: detailPage
    property string instanceId: ""
    signal backRequested()
    signal editIconRequested(var instanceData)

    readonly property var currentInstance: {
        try {
            var list = JSON.parse(AppController.instancesJson)
            for (var i = 0; i < list.length; i++) {
                if (list[i].id === detailPage.instanceId) {
                    return list[i]
                }
            }
        } catch(e) {}
        return null
    }

    property int currentTab: 0 // 0: Content, 1: Files, 2: Screenshots, 3: Worlds, 4: Logs, 5: Settings
    property var installedMods: []
    property var screenshots: []
    property var worlds: []
    property string logContent: ""
    property string modSearchQuery: ""

    function reloadMods() {
        if (!detailPage.instanceId) return
        try {
            installedMods = JSON.parse(AppController.getInstanceMods(detailPage.instanceId))
        } catch(e) {
            installedMods = []
        }
    }

    function reloadScreenshots() {
        if (!detailPage.instanceId) return
        try {
            screenshots = JSON.parse(AppController.getInstanceScreenshots(detailPage.instanceId))
        } catch(e) {
            screenshots = []
        }
    }

    function reloadWorlds() {
        if (!detailPage.instanceId) return
        try {
            worlds = JSON.parse(AppController.getInstanceWorlds(detailPage.instanceId))
        } catch(e) {
            worlds = []
        }
    }

    function reloadLogs() {
        if (!detailPage.instanceId) return
        logContent = AppController.getInstanceLog(detailPage.instanceId)
    }

    onInstanceIdChanged: {
        if (instanceId.length > 0) {
            reloadMods()
            reloadScreenshots()
            reloadWorlds()
            reloadLogs()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.contentPadding
        spacing: 16

        // ========================================================
        // TOP NAV / BREADCRUMB
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                width: backRow.implicitWidth + 20
                height: 34
                radius: Theme.radiusSm
                color: backHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer

                RowLayout {
                    id: backRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        path: Icons.chevronDown
                        rotation: 90
                        width: 14; height: 14
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        role: "label"
                        text: qsTr("Library")
                        color: Theme.surfaceContent
                    }
                }

                MouseArea {
                    id: backHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: detailPage.backRequested()
                }
            }

            Txt {
                role: "caption"
                text: "/"
                color: Theme.surfaceContentVariant
            }

            Txt {
                role: "label"
                text: currentInstance ? currentInstance.name : ""
                color: Theme.surfaceContentVariant
                elide: Text.ElideRight
            }

            Item { Layout.fillWidth: true }
        }

        // ========================================================
        // INSTANCE HEADER CARD
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: headerRow.implicitHeight + 28
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant

            RowLayout {
                id: headerRow
                anchors.fill: parent
                anchors.margins: 14
                spacing: 16

                // 64x64 Rounded Squircle Icon
                Item {
                    width: 64; height: 64

                    RoundedImage {
                        anchors.fill: parent
                        radius: 14
                        cache: false
                        source: {
                            var rev = (typeof AppController !== "undefined" && AppController.instanceIconRevision) ? AppController.instanceIconRevision : 0
                            if (currentInstance && currentInstance.icon_path && currentInstance.icon_path.length > 0) {
                                return "file://" + currentInstance.icon_path + "?rev=" + rev
                            }
                            var sym = (currentInstance && currentInstance.icon_config && currentInstance.icon_config.symbol) ? currentInstance.icon_config.symbol : "grass-block"
                            return "qrc:/instance-icons/" + sym + ".png"
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.outlineVariant
                    }

                    // Hover edit icon shortcut
                    HoverHandler { id: iconHov }
                    Rectangle {
                        anchors.fill: parent
                        radius: 14
                        color: Qt.rgba(0,0,0,0.5)
                        visible: iconHov.hovered

                        Icon {
                            anchors.centerIn: parent
                            path: Icons.edit
                            width: 18; height: 18
                            color: "#ffffff"
                        }
                    }

                    TapHandler {
                        onTapped: {
                            if (currentInstance) detailPage.editIconRequested(currentInstance)
                        }
                    }
                }

                // Name & Metadata
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Txt {
                        role: "headline"
                        size: 20
                        text: (currentInstance && currentInstance.name) ? currentInstance.name : ""
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        spacing: 8

                        Chip {
                            text: currentInstance ? ((currentInstance.loader ? currentInstance.loader.toUpperCase() : "VANILLA") + (currentInstance.loader_version ? (" " + currentInstance.loader_version) : "")) : ""
                            selected: currentInstance && currentInstance.loader && currentInstance.loader.toLowerCase() === "fabric"
                        }

                        Chip {
                            text: (currentInstance && currentInstance.mc_version) ? currentInstance.mc_version : ""
                        }

                        Txt {
                            role: "caption"
                            muted: true
                            text: {
                                if (!currentInstance) return ""
                                var pt = currentInstance.playtime_secs || 0
                                if (pt === 0) return qsTr("Never played")
                                var h = Math.floor(pt / 3600)
                                var m = Math.floor((pt % 3600) / 60)
                                return h > 0 ? qsTr("%1h %2m played").arg(h).arg(m) : qsTr("%1m played").arg(m)
                            }
                        }
                    }
                }

                // Header Action Buttons
                RowLayout {
                    spacing: 8

                    Button {
                        variant: "fill"
                        iconPath: Icons.play
                        text: qsTr("Play")
                        onClicked: {
                            if (currentInstance) {
                                AppController.launchInstance(currentInstance.id)
                            }
                        }
                    }

                    IconButton {
                        iconPath: Icons.folder
                        label: qsTr("Open Folder")
                        tonal: true
                        onClicked: {
                            if (currentInstance) AppController.openInstanceFolder(currentInstance.id)
                        }
                    }

                    IconButton {
                        iconPath: Icons.settings
                        label: qsTr("Settings")
                        tonal: true
                        onClicked: detailPage.currentTab = 5
                    }

                    IconButton {
                        id: moreBtn
                        iconPath: Icons.moreVertical
                        label: qsTr("More Options")
                        tonal: true
                        onClicked: morePopup.open()

                        Popup {
                            id: morePopup
                            y: parent.height + 4
                            width: 180
                            padding: 6
                            background: Rectangle {
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: 1
                                border.color: Theme.outlineVariant
                            }

                            contentItem: ColumnLayout {
                                spacing: 2

                                Rectangle {
                                    Layout.fillWidth: true; height: 32; radius: 4
                                    color: dupHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                                        Icon { path: Icons.copy; width: 14; height: 14; color: Theme.surfaceContentVariant }
                                        Txt { role: "bodySmall"; text: qsTr("Duplicate") }
                                    }
                                    MouseArea {
                                        id: dupHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            morePopup.close()
                                            if (currentInstance) AppController.duplicateInstance(currentInstance.id)
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true; height: 32; radius: 4
                                    color: copyPathHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                                        Icon { path: Icons.link; width: 14; height: 14; color: Theme.surfaceContentVariant }
                                        Txt { role: "bodySmall"; text: qsTr("Copy Path") }
                                    }
                                    MouseArea {
                                        id: copyPathHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            morePopup.close()
                                            if (currentInstance && currentInstance.game_dir) AppController.copyToClipboard(currentInstance.game_dir)
                                        }
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                Rectangle {
                                    Layout.fillWidth: true; height: 32; radius: 4
                                    color: delHov.containsMouse ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.15) : "transparent"
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                                        Icon { path: Icons.trash; width: 14; height: 14; color: Theme.error }
                                        Txt { role: "bodySmall"; text: qsTr("Delete"); color: Theme.error }
                                    }
                                    MouseArea {
                                        id: delHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            morePopup.close()
                                            if (currentInstance) {
                                                AppController.deleteInstance(currentInstance.id)
                                                detailPage.backRequested()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ========================================================
        // TAB BAR (Modrinth-style)
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: [
                    { id: 0, label: qsTr("Content"), icon: Icons.deck },
                    { id: 1, label: qsTr("Files"), icon: Icons.folder },
                    { id: 2, label: qsTr("Screenshots"), icon: Icons.photos },
                    { id: 3, label: qsTr("Worlds"), icon: Icons.compass },
                    { id: 4, label: qsTr("Logs"), icon: Icons.messages },
                    { id: 5, label: qsTr("Settings"), icon: Icons.settings }
                ]

                Rectangle {
                    readonly property bool activeTab: detailPage.currentTab === modelData.id
                    height: 38
                    implicitWidth: tabRow.implicitWidth + 24
                    radius: Theme.radiusSm
                    color: activeTab ? Theme.primaryContainer : (tabMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                    border.width: 1
                    border.color: activeTab ? Theme.primary : "transparent"

                    Behavior on color { ColorAnimation { duration: 120 } }

                    RowLayout {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 8

                        Icon {
                            path: modelData.icon
                            width: 16; height: 16
                            color: activeTab ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                        }

                        Txt {
                            role: "label"
                            font.bold: activeTab
                            text: modelData.label
                            color: activeTab ? Theme.primaryContainerContent : Theme.surfaceContent
                        }
                    }

                    MouseArea {
                        id: tabMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            detailPage.currentTab = modelData.id
                            if (modelData.id === 0) reloadMods()
                            if (modelData.id === 1) {}
                            if (modelData.id === 2) reloadScreenshots()
                            if (modelData.id === 3) reloadWorlds()
                            if (modelData.id === 4) reloadLogs()
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }
        }

        // ========================================================
        // TAB VIEW CONTAINER
        // ========================================================
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: detailPage.currentTab

            // ----------------------------------------------------
            // TAB 0: CONTENT (MODS)
            // ----------------------------------------------------
            ColumnLayout {
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.fillWidth: true
                        height: 38
                        radius: Theme.radiusSm
                        color: Theme.surfaceContainerHighest
                        border.width: 1
                        border.color: Theme.outlineVariant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Icon { path: Icons.search; width: 14; height: 14; color: Theme.surfaceContentVariant }

                            TextInput {
                                id: modSearch
                                Layout.fillWidth: true
                                font.pixelSize: 13
                                color: Theme.surfaceContent
                                selectByMouse: true
                                verticalAlignment: TextInput.AlignVCenter
                                onTextChanged: detailPage.modSearchQuery = text

                                Text {
                                    anchors.fill: parent
                                    text: qsTr("Filter installed mods...")
                                    color: Theme.surfaceContentVariant
                                    opacity: 0.6
                                    font: parent.font
                                    verticalAlignment: Text.AlignVCenter
                                    visible: !parent.text && !parent.activeFocus
                                }
                            }
                        }
                    }

                    Button {
                        variant: "tonal"
                        iconPath: Icons.folder
                        text: qsTr("Open Mods Folder")
                        onClicked: {
                            if (currentInstance) AppController.openInstanceSubfolder(currentInstance.id, "mods")
                        }
                    }
                }

                // Mods List
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radiusMd
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outlineVariant
                    clip: true

                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 10

                        ListView {
                            id: modsList
                            model: {
                                var q = detailPage.modSearchQuery.trim().toLowerCase()
                                if (q.length === 0) return detailPage.installedMods
                                return detailPage.installedMods.filter(function(m) {
                                    return m.name.toLowerCase().indexOf(q) !== -1 || m.filename.toLowerCase().indexOf(q) !== -1
                                })
                            }
                            spacing: 6

                            delegate: Rectangle {
                                width: modsList.width
                                height: 48
                                radius: Theme.radiusSm
                                color: modRowHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outlineVariant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 12

                                    Icon {
                                        path: Icons.cube
                                        width: 18; height: 18
                                        color: modelData.enabled ? Theme.primary : Theme.surfaceContentVariant
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Txt {
                                            role: "body"
                                            font.bold: true
                                            text: modelData.name
                                            elide: Text.ElideRight
                                        }

                                        Txt {
                                            role: "caption"
                                            muted: true
                                            text: modelData.filename + (modelData.size_bytes ? (" • " + Math.round(modelData.size_bytes / 1024) + " KB") : "")
                                        }
                                    }

                                    Toggle {
                                        checked: modelData.enabled
                                        onToggled: {
                                            AppController.toggleInstanceMod(detailPage.instanceId, modelData.filename)
                                            detailPage.reloadMods()
                                        }
                                    }
                                }

                                HoverHandler { id: modRowHov }
                            }

                            // Empty state
                            Item {
                                anchors.centerIn: parent
                                width: parent.width
                                visible: modsList.count === 0
                                height: 180

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 10

                                    Icon {
                                        Layout.alignment: Qt.AlignHCenter
                                        path: Icons.deck
                                        width: 40; height: 40
                                        color: Theme.surfaceContentVariant
                                    }

                                    Txt {
                                        Layout.alignment: Qt.AlignHCenter
                                        role: "title"
                                        text: qsTr("No mods found")
                                    }

                                    Txt {
                                        Layout.alignment: Qt.AlignHCenter
                                        role: "bodySmall"
                                        muted: true
                                        text: qsTr("Drop .jar mod files into the mods folder to use them here.")
                                    }

                                    Button {
                                        Layout.alignment: Qt.AlignHCenter
                                        variant: "tonal"
                                        iconPath: Icons.folder
                                        text: qsTr("Open Mods Folder")
                                        onClicked: {
                                            if (currentInstance) AppController.openInstanceSubfolder(currentInstance.id, "mods")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ----------------------------------------------------
            // TAB 1: FILES & DIRECTORIES
            // ----------------------------------------------------
            ScrollView {
                clip: true

                ColumnLayout {
                    width: parent.width
                    spacing: 12

                    Txt {
                        role: "label"
                        text: qsTr("Quick Access Folders")
                        color: Theme.surfaceContentVariant
                    }

                    Repeater {
                        model: [
                            { name: qsTr("Resource Packs"), sub: "resourcepacks", desc: qsTr("Textures, sounds, and UI models"), icon: Icons.photos },
                            { name: qsTr("Shader Packs"), sub: "shaderpacks", desc: qsTr("OptiFine and Iris shader packs"), icon: Icons.star },
                            { name: qsTr("Mods Folder"), sub: "mods", desc: qsTr("Fabric, Forge, or NeoForge mod files"), icon: Icons.deck },
                            { name: qsTr("Screenshots"), sub: "screenshots", desc: qsTr("In-game captured screenshots"), icon: Icons.photos },
                            { name: qsTr("Saves (Worlds)"), sub: "saves", desc: qsTr("Singleplayer game worlds and save data"), icon: Icons.compass },
                            { name: qsTr("Configs"), sub: "config", desc: qsTr("Mod configurations and options"), icon: Icons.settings },
                            { name: qsTr("Logs"), sub: "logs", desc: qsTr("Game launcher output and crash reports"), icon: Icons.messages }
                        ]

                        Rectangle {
                            Layout.fillWidth: true
                            height: 56
                            radius: Theme.radiusMd
                            color: fileRowHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.outlineVariant

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 16
                                anchors.rightMargin: 16
                                spacing: 14

                                Rectangle {
                                    width: 36; height: 36
                                    radius: Theme.radiusSm
                                    color: Theme.surfaceContainerHigh

                                    Icon {
                                        anchors.centerIn: parent
                                        path: modelData.icon
                                        width: 18; height: 18
                                        color: Theme.primary
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Txt {
                                        role: "body"
                                        font.bold: true
                                        text: modelData.name
                                    }

                                    Txt {
                                        role: "caption"
                                        muted: true
                                        text: modelData.desc
                                    }
                                }

                                Button {
                                    variant: "tonal"
                                    iconPath: Icons.folder
                                    text: qsTr("Open")
                                    onClicked: {
                                        if (currentInstance) AppController.openInstanceSubfolder(currentInstance.id, modelData.sub)
                                    }
                                }
                            }

                            HoverHandler { id: fileRowHov }
                        }
                    }
                }
            }

            // ----------------------------------------------------
            // TAB 2: SCREENSHOTS
            // ----------------------------------------------------
            ColumnLayout {
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true

                    Txt {
                        role: "label"
                        text: qsTr("Screenshots (%1)").arg(detailPage.screenshots.length)
                        color: Theme.surfaceContentVariant
                    }

                    Item { Layout.fillWidth: true }

                    Button {
                        variant: "tonal"
                        iconPath: Icons.folder
                        text: qsTr("Open Screenshots Folder")
                        onClicked: {
                            if (currentInstance) AppController.openInstanceSubfolder(currentInstance.id, "screenshots")
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radiusMd
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outlineVariant
                    clip: true

                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 14

                        GridView {
                            id: scGrid
                            cellWidth: 220
                            cellHeight: 160
                            model: detailPage.screenshots

                            delegate: Rectangle {
                                width: 200
                                height: 145
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outlineVariant
                                clip: true

                                ColumnLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Image {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        source: modelData.path ? ("file://" + modelData.path) : ""
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 28
                                        color: Theme.surfaceContainerHighest

                                        Txt {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            verticalAlignment: Text.AlignVCenter
                                            role: "caption"
                                            text: modelData.filename || ""
                                            elide: Text.ElideMiddle
                                        }
                                    }
                                }
                            }

                            // Empty state
                            Item {
                                anchors.centerIn: parent
                                width: parent.width
                                visible: scGrid.count === 0
                                height: 180

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 10

                                    Icon {
                                        Layout.alignment: Qt.AlignHCenter
                                        path: Icons.photos
                                        width: 40; height: 40
                                        color: Theme.surfaceContentVariant
                                    }

                                    Txt {
                                        Layout.alignment: Qt.AlignHCenter
                                        role: "title"
                                        text: qsTr("No screenshots yet")
                                    }

                                    Txt {
                                        Layout.alignment: Qt.AlignHCenter
                                        role: "bodySmall"
                                        muted: true
                                        text: qsTr("Press F2 in-game to capture screenshots and they will appear here.")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ----------------------------------------------------
            // TAB 3: WORLDS
            // ----------------------------------------------------
            ColumnLayout {
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true

                    Txt {
                        role: "label"
                        text: qsTr("Singleplayer Worlds (%1)").arg(detailPage.worlds.length)
                        color: Theme.surfaceContentVariant
                    }

                    Item { Layout.fillWidth: true }

                    Button {
                        variant: "tonal"
                        iconPath: Icons.folder
                        text: qsTr("Open Saves Folder")
                        onClicked: {
                            if (currentInstance) AppController.openInstanceSubfolder(currentInstance.id, "saves")
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radiusMd
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outlineVariant
                    clip: true

                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 10

                        ListView {
                            id: worldsList
                            model: detailPage.worlds
                            spacing: 6

                            delegate: Rectangle {
                                width: worldsList.width
                                height: 50
                                radius: Theme.radiusSm
                                color: worldHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outlineVariant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 12

                                    Icon {
                                        path: Icons.compass
                                        width: 20; height: 20
                                        color: Theme.primary
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2

                                        Txt {
                                            role: "body"
                                            font.bold: true
                                            text: modelData.name
                                        }

                                        Txt {
                                            role: "caption"
                                            muted: true
                                            text: modelData.last_played_str
                                        }
                                    }

                                    IconButton {
                                        iconPath: Icons.folder
                                        label: qsTr("Open World Folder")
                                        tonal: true
                                        onClicked: {
                                            if (currentInstance) AppController.openInstanceSubfolder(currentInstance.id, "saves/" + modelData.folder_name)
                                        }
                                    }
                                }

                                HoverHandler { id: worldHov }
                            }

                            // Empty state
                            Item {
                                anchors.centerIn: parent
                                width: parent.width
                                visible: worldsList.count === 0
                                height: 180

                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 10

                                    Icon {
                                        Layout.alignment: Qt.AlignHCenter
                                        path: Icons.compass
                                        width: 40; height: 40
                                        color: Theme.surfaceContentVariant
                                    }

                                    Txt {
                                        Layout.alignment: Qt.AlignHCenter
                                        role: "title"
                                        text: qsTr("No worlds created yet")
                                    }

                                    Txt {
                                        Layout.alignment: Qt.AlignHCenter
                                        role: "bodySmall"
                                        muted: true
                                        text: qsTr("Create a singleplayer world in Minecraft to see it here.")
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ----------------------------------------------------
            // TAB 4: LOGS
            // ----------------------------------------------------
            ColumnLayout {
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Txt {
                        role: "label"
                        text: qsTr("Game Output & Crash Logs")
                        color: Theme.surfaceContentVariant
                    }

                    Item { Layout.fillWidth: true }

                    Button {
                        variant: "tonal"
                        iconPath: Icons.refresh
                        text: qsTr("Refresh")
                        onClicked: detailPage.reloadLogs()
                    }

                    Button {
                        variant: "tonal"
                        iconPath: Icons.copy
                        text: qsTr("Copy Logs")
                        onClicked: {
                            AppController.copyToClipboard(detailPage.logContent)
                            AppController.toast(qsTr("Logs copied to clipboard"))
                        }
                    }

                    Button {
                        variant: "tonal"
                        iconPath: Icons.folder
                        text: qsTr("Open Logs Folder")
                        onClicked: {
                            if (currentInstance) AppController.openInstanceSubfolder(currentInstance.id, "logs")
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Theme.radiusMd
                    color: Theme.dark ? "#101012" : "#F4F4F5"
                    border.width: 1
                    border.color: Theme.outlineVariant
                    clip: true

                    ScrollView {
                        anchors.fill: parent
                        anchors.margins: 14

                        TextArea {
                            readOnly: true
                            text: detailPage.logContent
                            font.family: "Monospace"
                            font.pixelSize: 12
                            color: Theme.surfaceContent
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                        }
                    }
                }
            }

            // ----------------------------------------------------
            // TAB 5: SETTINGS
            // ----------------------------------------------------
            ScrollView {
                clip: true

                ColumnLayout {
                    width: parent.width
                    spacing: 20

                    // General Instance Settings
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: genCol.implicitHeight + 32
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        ColumnLayout {
                            id: genCol
                            anchors.fill: parent
                            anchors.margins: 16
                            spacing: 14

                            Txt {
                                role: "title"
                                text: qsTr("Instance Configuration")
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Txt {
                                    role: "label"
                                    text: qsTr("Instance Name")
                                    color: Theme.surfaceContentVariant
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: Theme.radiusSm
                                    color: Theme.surfaceContainerHighest
                                    border.width: nameInput.activeFocus ? 2 : 1
                                    border.color: nameInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                    TextInput {
                                        id: nameInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        font.pixelSize: 13
                                        color: Theme.surfaceContent
                                        selectByMouse: true
                                        verticalAlignment: TextInput.AlignVCenter
                                        text: currentInstance ? currentInstance.name : ""
                                    }
                                }
                            }

                            // RAM Allocation Slider
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true

                                    Txt {
                                        role: "label"
                                        text: qsTr("Allocated RAM")
                                        color: Theme.surfaceContentVariant
                                    }

                                    Item { Layout.fillWidth: true }

                                    Txt {
                                        role: "bodySmall"
                                        font.bold: true
                                        text: qsTr("%1 MB (%2 GB)").arg(ramSlider.value).arg((ramSlider.value / 1024).toFixed(1))
                                        color: Theme.primary
                                    }
                                }

                                Slider {
                                    id: ramSlider
                                    Layout.fillWidth: true
                                    from: 1024
                                    to: 16384
                                    stepSize: 512
                                    value: (currentInstance && currentInstance.ram_mb) ? currentInstance.ram_mb : 4096
                                }
                            }

                            // Java Runtime Path
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Txt {
                                    role: "label"
                                    text: qsTr("Java Runtime Path (Optional)")
                                    color: Theme.surfaceContentVariant
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: Theme.radiusSm
                                    color: Theme.surfaceContainerHighest
                                    border.width: 1
                                    border.color: Theme.outlineVariant

                                    TextInput {
                                        id: javaInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        font.pixelSize: 13
                                        color: Theme.surfaceContent
                                        selectByMouse: true
                                        verticalAlignment: TextInput.AlignVCenter
                                        text: (currentInstance && currentInstance.java_path) ? currentInstance.java_path : ""

                                        Text {
                                            anchors.fill: parent
                                            text: qsTr("System default Java")
                                            color: Theme.surfaceContentVariant
                                            opacity: 0.5
                                            font: parent.font
                                            verticalAlignment: Text.AlignVCenter
                                            visible: !parent.text && !parent.activeFocus
                                        }
                                    }
                                }
                            }

                            // Custom JVM Arguments
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Txt {
                                    role: "label"
                                    text: qsTr("Custom JVM Arguments")
                                    color: Theme.surfaceContentVariant
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: Theme.radiusSm
                                    color: Theme.surfaceContainerHighest
                                    border.width: 1
                                    border.color: Theme.outlineVariant

                                    TextInput {
                                        id: jvmInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        font.pixelSize: 13
                                        color: Theme.surfaceContent
                                        selectByMouse: true
                                        verticalAlignment: TextInput.AlignVCenter
                                        text: (currentInstance && currentInstance.jvm_args) ? currentInstance.jvm_args : ""

                                        Text {
                                            anchors.fill: parent
                                            text: qsTr("-XX:+UseG1GC")
                                            color: Theme.surfaceContentVariant
                                            opacity: 0.5
                                            font: parent.font
                                            verticalAlignment: Text.AlignVCenter
                                            visible: !parent.text && !parent.activeFocus
                                        }
                                    }
                                }
                            }

                            Button {
                                variant: "fill"
                                text: qsTr("Save Settings")
                                iconPath: Icons.check
                                onClicked: {
                                    if (currentInstance) {
                                        AppController.updateInstanceSettings(
                                            currentInstance.id,
                                            nameInput.text,
                                            ramSlider.value,
                                            javaInput.text,
                                            jvmInput.text
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // Danger Zone
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: dangerCol.implicitHeight + 28
                        radius: Theme.radiusMd
                        color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.08)
                        border.width: 1
                        border.color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.3)

                        ColumnLayout {
                            id: dangerCol
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 8

                            Txt {
                                role: "title"
                                color: Theme.error
                                text: qsTr("Danger Zone")
                            }

                            Txt {
                                role: "bodySmall"
                                text: qsTr("Deleting this instance removes all installed mods, configs, screenshots, and save games permanently.")
                                color: Theme.surfaceContentVariant
                            }

                            Button {
                                variant: "tonal"
                                iconPath: Icons.trash
                                text: qsTr("Delete Instance")
                                onClicked: {
                                    if (currentInstance) {
                                        AppController.deleteInstance(currentInstance.id)
                                        detailPage.backRequested()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
