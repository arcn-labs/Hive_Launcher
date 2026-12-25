// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.hive

// Dedicated Instance Detail Page
Item {
    id: detailPage
    property string instanceId: ""
    activeFocusOnTab: true

    TapHandler {
        onTapped: detailPage.forceActiveFocus()
    }

    signal backRequested()
    signal editIconRequested(var instanceData)
    signal browseContentRequested()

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
    property var worlds: []

    readonly property int modCount: (contentPanel && contentPanel.categoryCounts) ? contentPanel.categoryCounts.mod : 0
    readonly property int allocatedRam: (currentInstance && currentInstance.ram_mb) ? currentInstance.ram_mb : 4096
    readonly property string playtimeText: {
        if (!currentInstance) return ""
        var pt = currentInstance.playtime_secs || 0
        if (pt === 0) return qsTr("Never played")
        var h = Math.floor(pt / 3600)
        var m = Math.floor((pt % 3600) / 60)
        return h > 0 ? qsTr("%1h %2m played").arg(h).arg(m) : qsTr("%1m played").arg(m)
    }

    readonly property string authorText: {
        if (!currentInstance) return ""
        if (currentInstance.author && currentInstance.author.trim().length > 0) {
            return qsTr("by %1").arg(currentInstance.author.trim())
        }
        return qsTr("by You")
    }

    readonly property string loaderNameOnly: {
        if (!currentInstance || !currentInstance.loader) return "Vanilla"
        var ldr = currentInstance.loader.toLowerCase()
        if (ldr === "fabric") return "Fabric"
        if (ldr === "neoforge" || ldr === "neo") return "NeoForge"
        if (ldr === "forge") return "Forge"
        if (ldr === "quilt") return "Quilt"
        if (ldr === "vanilla") return "Vanilla"
        return ldr.charAt(0).toUpperCase() + ldr.slice(1)
    }

    readonly property string mcVersionOnly: {
        if (!currentInstance || !currentInstance.mc_version) return ""
        return currentInstance.mc_version
    }

    function reloadScreenshots() {
        if (screenshotsPanel) screenshotsPanel.reload()
    }

    function openLogs() {
        detailPage.currentTab = 4
        if (logTerminal) {
            logTerminal.selectedLog = "Live Log"
            logTerminal.autoFollow = true
            logTerminal.reloadAll()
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

    onInstanceIdChanged: {
        if (instanceId.length > 0) {
            reloadScreenshots()
            reloadWorlds()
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
            visible: !(detailPage.currentTab === 4 && logTerminal.expanded)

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
            clip: true
            visible: !(detailPage.currentTab === 4 && logTerminal.expanded)

            // Subtle accent wash gradient
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.07) }
                    GradientStop { position: 0.45; color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.02) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            RowLayout {
                id: headerRow
                anchors.fill: parent
                anchors.margins: 14
                spacing: 16

                // 1. 64x64 Rounded Squircle Icon
                Item {
                    width: 64; height: 64

                    RoundedImage {
                        anchors.fill: parent
                        radius: 14
                        cache: true
                        source: {
                            if (currentInstance && currentInstance.icon_path && currentInstance.icon_path.length > 0) {
                                return "file://" + currentInstance.icon_path + "?rev=" + (currentInstance.icon_rev || 0)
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

                // 2. Name & Creator Subtitle
                ColumnLayout {
                    spacing: 4
                    Layout.alignment: Qt.AlignVCenter

                    Txt {
                        role: "headline"
                        size: 20
                        text: (currentInstance && currentInstance.name) ? currentInstance.name : ""
                        elide: Text.ElideRight
                    }

                    Txt {
                        role: "bodySmall"
                        color: Theme.surfaceContentVariant
                        text: detailPage.authorText
                    }
                }

                // Flexible Spacer Left
                Item { Layout.fillWidth: true }

                // 3. Middle Quick Stat Badges (Loader, Version, Playtime)
                RowLayout {
                    spacing: 8
                    Layout.alignment: Qt.AlignVCenter

                    // Loader pill (e.g. "Fabric", "Vanilla", "NeoForge")
                    Rectangle {
                        height: 32
                        implicitWidth: ldrRow.implicitWidth + 20
                        radius: Theme.radiusSm
                        color: ldrHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outlineVariant

                        RowLayout {
                            id: ldrRow
                            anchors.centerIn: parent
                            spacing: 6

                            Icon {
                                path: Icons.modBlocks
                                width: 14; height: 14
                                color: Theme.primary
                            }

                            Txt {
                                role: "caption"
                                font.bold: true
                                text: detailPage.loaderNameOnly
                                color: Theme.surfaceContent
                            }
                        }

                        MouseArea {
                            id: ldrHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: detailPage.currentTab = 5
                        }
                    }

                    // Minecraft Version pill (e.g. "1.20.1" / "26.3")
                    Rectangle {
                        height: 32
                        implicitWidth: verRow.implicitWidth + 20
                        radius: Theme.radiusSm
                        color: verHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outlineVariant

                        RowLayout {
                            id: verRow
                            anchors.centerIn: parent
                            spacing: 6

                            Icon {
                                path: Icons.tag
                                width: 14; height: 14
                                color: Theme.primary
                            }

                            Txt {
                                role: "caption"
                                font.bold: true
                                text: detailPage.mcVersionOnly
                                color: Theme.surfaceContent
                            }
                        }

                        MouseArea {
                            id: verHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: detailPage.currentTab = 5
                        }
                    }

                    // Playtime pill
                    Rectangle {
                        height: 32
                        implicitWidth: playRow.implicitWidth + 20
                        radius: Theme.radiusSm
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outlineVariant

                        RowLayout {
                            id: playRow
                            anchors.centerIn: parent
                            spacing: 6

                            Rectangle {
                                width: 7; height: 7; radius: 3.5
                                readonly property bool thisRunning: !!currentInstance && AppController.runningInstanceId === currentInstance.id
                                color: thisRunning ? "#22C55E" : (AppController.isLaunching ? Theme.primary : Theme.outline)
                                SequentialAnimation on opacity {
                                    running: AppController.isLaunching || (!!currentInstance && AppController.runningInstanceId === currentInstance.id)
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.3; duration: 600 }
                                    NumberAnimation { to: 1.0; duration: 600 }
                                }
                            }

                            Txt {
                                role: "caption"
                                font.bold: true
                                readonly property bool thisRunning: !!currentInstance && AppController.runningInstanceId === currentInstance.id
                                text: thisRunning ? qsTr("Running") : (AppController.isLaunching ? qsTr("Launching…") : detailPage.playtimeText)
                                color: thisRunning ? "#22C55E" : (AppController.isLaunching ? Theme.primary : Theme.surfaceContentVariant)
                            }
                        }
                    }
                }

                // Flexible Spacer Right
                Item { Layout.fillWidth: true }

                // 4. Header Action Buttons
                RowLayout {
                    spacing: 8

                    Button {
                        id: instPlayBtn
                        readonly property bool thisRunning: !!currentInstance && AppController.runningInstanceId === currentInstance.id
                        readonly property bool isStarting: AppController.isLaunching
                        variant: "fill"
                        iconPath: thisRunning
                            ? (hovered ? Icons.close : Icons.check)
                            : (isStarting ? Icons.close : Icons.play)
                        text: thisRunning
                            ? (hovered ? qsTr("Stop") : qsTr("Playing"))
                            : (isStarting ? qsTr("Kill") : qsTr("Play"))
                        enabled: true
                        onClicked: {
                            if (currentInstance) {
                                if (thisRunning || isStarting) {
                                    AppController.stopInstance(currentInstance.id)
                                } else {
                                    AppController.launchInstance(currentInstance.id)
                                    detailPage.openLogs()
                                }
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
                        id: moreBtn
                        iconPath: Icons.moreVertical
                        label: qsTr("More Options")
                        tonal: true
                        onClicked: morePopup.open()

                        Popup {
                            id: morePopup
                            y: parent.height + 6
                            x: -width + parent.width
                            width: 190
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
                                        Txt { role: "bodySmall"; text: qsTr("Duplicate Instance") }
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
                                    color: iconEditHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                                    RowLayout {
                                        anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                                        Icon { path: Icons.edit; width: 14; height: 14; color: Theme.surfaceContentVariant }
                                        Txt { role: "bodySmall"; text: qsTr("Change Icon") }
                                    }
                                    MouseArea {
                                        id: iconEditHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            morePopup.close()
                                            if (currentInstance) detailPage.editIconRequested(currentInstance)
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
                                        Txt { role: "bodySmall"; text: qsTr("Delete Instance"); color: Theme.error }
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

        // Live Launch Progress Bar (Visible while launching / downloading assets)
        Rectangle {
            Layout.fillWidth: true
            visible: AppController.isLaunching
            implicitHeight: launchProgCol.implicitHeight + 20
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant

            ColumnLayout {
                id: launchProgCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Txt {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        font.bold: true
                        elide: Text.ElideRight
                        text: AppController.launchStatus.length > 0 ? AppController.launchStatus : qsTr("Preparing launch…")
                        color: Theme.surfaceContent
                    }

                    Txt {
                        role: "bodySmall"
                        font.bold: true
                        text: Math.round(Math.max(0, Math.min(1, AppController.launchProgress)) * 100) + "%"
                        color: Theme.primary
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 6
                    radius: 3
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)

                    Rectangle {
                        height: parent.height
                        radius: 3
                        width: Math.max(8, parent.width * Math.max(0, Math.min(1, AppController.launchProgress)))
                        color: Theme.primary
                        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }
                }

                Txt {
                    Layout.fillWidth: true
                    visible: AppController.launchStatus.indexOf("First launch") !== -1
                    role: "caption"
                    wrapMode: Text.WordWrap
                    color: Theme.surfaceContentVariant
                    text: qsTr("First launch downloads Minecraft assets once and caches them for faster future launches.")
                }
            }
        }

        // ========================================================
        // TAB BAR
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: !(detailPage.currentTab === 4 && logTerminal.expanded)

            Repeater {
                model: [
                    { id: 0, label: qsTr("Content"), icon: Icons.deck },
                    { id: 1, label: qsTr("Files"), icon: Icons.folder },
                    { id: 2, label: qsTr("Screenshots"), icon: Icons.photos },
                    { id: 3, label: qsTr("Worlds"), icon: Icons.compass },
                    { id: 4, label: qsTr("Logs"), icon: Icons.terminal },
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
                            if (modelData.id === 0) contentPanel.reload()
                            if (modelData.id === 1) fileBrowser.reload()
                            if (modelData.id === 2) reloadScreenshots()
                            if (modelData.id === 3) reloadWorlds()
                            if (modelData.id === 4) logTerminal.reloadAll()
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
            // TAB 0: UNIFIED CONTENT CONTROL PANEL
            // ----------------------------------------------------
            InstanceContentPanel {
                id: contentPanel
                instanceId: detailPage.instanceId
                onBrowseRequested: detailPage.browseContentRequested()
            }

            // ----------------------------------------------------
            // TAB 1: IN-APP FILE BROWSER
            // ----------------------------------------------------
            InstanceFileBrowser {
                id: fileBrowser
                instanceId: detailPage.instanceId
            }

            // ----------------------------------------------------
            // TAB 2: SCREENSHOTS
            // ----------------------------------------------------
            InstanceScreenshotsPanel {
                id: screenshotsPanel
                instanceId: detailPage.instanceId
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
                        id: worldsScroll
                        anchors.fill: parent
                        anchors.margins: 10
                        clip: true

                        ScrollBar.vertical: ScrollBar {
                            id: worldsVScroll
                            parent: worldsScroll
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right
                            anchors.rightMargin: 2
                            anchors.topMargin: 2
                            anchors.bottomMargin: 2
                            z: 10
                            width: 8
                            policy: ScrollBar.AsNeeded
                            minimumSize: height > 36 ? (36 / height) : 0.08
                            contentItem: Rectangle {
                                implicitWidth: 6
                                implicitHeight: 36
                                radius: 3
                                color: worldsVScroll.pressed ? Theme.primary : (worldsVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                            background: Item {}
                        }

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
            // TAB 4: LIVE LOG TERMINAL
            // ----------------------------------------------------
            InstanceLogTerminal {
                id: logTerminal
                instanceId: detailPage.instanceId
                instanceName: (currentInstance && currentInstance.name) ? currentInstance.name : ""
                onLaunchRequested: {
                    if (currentInstance) {
                        AppController.launchInstance(currentInstance.id)
                        logTerminal.reloadAll()
                    }
                }
            }

            // ----------------------------------------------------
            // TAB 5: SETTINGS
            // ----------------------------------------------------
            ScrollView {
                id: settingsScroll
                clip: true

                ScrollBar.vertical: ScrollBar {
                    id: settingsVScroll
                    parent: settingsScroll
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    anchors.topMargin: 2
                    anchors.bottomMargin: 2
                    z: 10
                    width: 8
                    policy: ScrollBar.AsNeeded
                    minimumSize: height > 36 ? (36 / height) : 0.08
                    contentItem: Rectangle {
                        implicitWidth: 6
                        implicitHeight: 36
                        radius: 3
                        color: settingsVScroll.pressed ? Theme.primary : (settingsVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }
                    background: Item {}
                }

                TapHandler {
                    onTapped: detailPage.forceActiveFocus()
                }

                ColumnLayout {
                    width: parent.width
                    spacing: 18

                    // 1. GENERAL CONFIGURATION CARD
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
                            anchors.margins: 18
                            spacing: 14

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Icon {
                                    path: Icons.settings
                                    width: 18; height: 18
                                    color: Theme.primary
                                }
                                Txt {
                                    role: "title"
                                    size: 16
                                    text: qsTr("General Configuration")
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 14

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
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
                                        clip: true

                                        TextInput {
                                            id: nameInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            clip: true
                                            font.pixelSize: 13
                                            color: Theme.surfaceContent
                                            selectByMouse: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            text: currentInstance ? currentInstance.name : ""
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: detailPage.forceActiveFocus()
                                            Keys.onEnterPressed: detailPage.forceActiveFocus()
                                            Keys.onEscapePressed: detailPage.forceActiveFocus()
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1
                                    spacing: 4

                                    Txt {
                                        role: "label"
                                        text: qsTr("Modpack Author / Creator")
                                        color: Theme.surfaceContentVariant
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 40
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        border.width: authorInput.activeFocus ? 2 : 1
                                        border.color: authorInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                        clip: true

                                        TextInput {
                                            id: authorInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            clip: true
                                            font.pixelSize: 13
                                            color: Theme.surfaceContent
                                            selectByMouse: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            text: (currentInstance && currentInstance.author) ? currentInstance.author : ""
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: detailPage.forceActiveFocus()
                                            Keys.onEnterPressed: detailPage.forceActiveFocus()
                                            Keys.onEscapePressed: detailPage.forceActiveFocus()

                                            Text {
                                                anchors.fill: parent
                                                text: qsTr("You (Default)")
                                                color: Theme.surfaceContentVariant
                                                opacity: 0.5
                                                font: parent.font
                                                verticalAlignment: Text.AlignVCenter
                                                visible: !parent.text && !parent.activeFocus
                                            }
                                        }
                                    }
                                }
                            }

                            // Quick actions: Edit Icon, Open Folder, Copy Path
                            RowLayout {
                                spacing: 8
                                Layout.topMargin: 4

                                Button {
                                    variant: "tonal"
                                    iconPath: Icons.palette
                                    text: qsTr("Change Icon")
                                    onClicked: {
                                        if (currentInstance) detailPage.editIconRequested(currentInstance)
                                    }
                                }

                                Button {
                                    variant: "tonal"
                                    iconPath: Icons.folder
                                    text: qsTr("Open Folder")
                                    onClicked: {
                                        if (currentInstance) AppController.openInstanceFolder(currentInstance.id)
                                    }
                                }

                                Button {
                                    variant: "tonal"
                                    iconPath: Icons.copy
                                    text: qsTr("Copy Path")
                                    onClicked: {
                                        if (currentInstance) {
                                            var path = currentInstance.game_dir || ""
                                            AppController.copyToClipboard(path)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 2. JAVA & MEMORY CARD (WITH OVERRIDE SWITCH)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: javaCol.implicitHeight + 32
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        ColumnLayout {
                            id: javaCol
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 14

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Icon {
                                    path: Icons.bolt
                                    width: 18; height: 18
                                    color: Theme.primary
                                }

                                ColumnLayout {
                                    spacing: 2
                                    Txt {
                                        role: "title"
                                        size: 16
                                        text: qsTr("Java Runtime & Memory Allocation")
                                    }
                                    Txt {
                                        role: "caption"
                                        color: Theme.surfaceContentVariant
                                        text: qsTr("RAM and JVM configuration for this instance.")
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                RowLayout {
                                    spacing: 8
                                    Txt {
                                        role: "label"
                                        text: qsTr("Override Global")
                                        color: overrideJavaToggle.checked ? Theme.primary : Theme.surfaceContentVariant
                                    }
                                    Toggle {
                                        id: overrideJavaToggle
                                        checked: currentInstance ? !!currentInstance.override_java_memory : false
                                    }
                                }
                            }

                            // INHERIT BANNER (When Override is OFF)
                            Rectangle {
                                Layout.fillWidth: true
                                visible: !overrideJavaToggle.checked
                                height: 44
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: 1
                                border.color: Theme.outlineVariant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8

                                    Icon {
                                        path: Icons.info
                                        width: 16; height: 16
                                        color: Theme.primary
                                    }

                                    Txt {
                                        role: "bodySmall"
                                        text: qsTr("Using Global Defaults: %1 GB RAM • %2").arg(((Preferences.allocatedRamMb || 6144) / 1024).toFixed(1)).arg(Preferences.javaPath ? Preferences.javaPath : qsTr("Auto-detected Java"))
                                        color: Theme.surfaceContent
                                    }

                                    Item { Layout.fillWidth: true }

                                    Button {
                                        variant: "tonal"
                                        size: "sm"
                                        text: qsTr("Customize")
                                        onClicked: overrideJavaToggle.checked = true
                                    }
                                }
                            }

                            // ACTIVE OVERRIDE FIELDS (When Override is ON)
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 14
                                visible: overrideJavaToggle.checked

                                // Memory Slider
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    RowLayout {
                                        Layout.fillWidth: true

                                        Txt {
                                            role: "label"
                                            text: qsTr("Custom Allocated RAM")
                                            color: Theme.surfaceContentVariant
                                        }

                                        Item { Layout.fillWidth: true }

                                        // Unified RAM badge & direct input: displays "6.0 / 11.3 GB"
                                        Rectangle {
                                            id: instRamPill
                                            height: 30
                                            width: instRamPillRow.implicitWidth + 18
                                            radius: Theme.radiusSm
                                            color: instRamNumInput.activeFocus ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                            border.width: instRamNumInput.activeFocus ? 2 : 1
                                            border.color: instRamNumInput.activeFocus ? Theme.primary : Theme.cardBorder

                                            Row {
                                                id: instRamPillRow
                                                anchors.centerIn: parent
                                                spacing: 2

                                                TextInput {
                                                    id: instRamNumInput
                                                    text: (ramSlider.value / 1024).toFixed(1)
                                                    font.pixelSize: 13
                                                    font.bold: true
                                                    color: Theme.primary
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    horizontalAlignment: TextInput.AlignRight
                                                    selectByMouse: true
                                                    clip: true
                                                    width: Math.max(26, contentWidth + 2)
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    validator: DoubleValidator {
                                                        bottom: 1.0
                                                        top: AppController.deviceTotalRamGb > 0 ? AppController.deviceTotalRamGb : 64.0
                                                        decimals: 2
                                                        notation: DoubleValidator.StandardNotation
                                                    }
                                                    onTextEdited: {
                                                        var clean = text.replace(/[^0-9.]/g, "")
                                                        if (clean !== text) text = clean
                                                        var val = parseFloat(text)
                                                        if (!isNaN(val) && val >= 1.0) {
                                                            var maxMb = AppController.deviceTotalRamMb > 0 ? AppController.deviceTotalRamMb : 65536
                                                            ramSlider.value = Math.max(1024, Math.min(maxMb, Math.round(val * 1024)))
                                                        }
                                                    }
                                                    onEditingFinished: {
                                                        text = (ramSlider.value / 1024).toFixed(1)
                                                    }
                                                    onActiveFocusChanged: {
                                                        if (!activeFocus) deselect()
                                                    }
                                                    Keys.onReturnPressed: detailPage.forceActiveFocus()
                                                    Keys.onEnterPressed: detailPage.forceActiveFocus()
                                                    Keys.onEscapePressed: detailPage.forceActiveFocus()
                                                }

                                                Txt {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: " / " + (AppController.deviceTotalRamGb > 0 ? AppController.deviceTotalRamGb.toFixed(1) + " GB" : "16.0 GB")
                                                    role: "caption"
                                                    weight: 600
                                                    color: Theme.surfaceContentVariant
                                                }
                                            }

                                            HoverHandler { cursorShape: Qt.IBeamCursor }
                                            TapHandler {
                                                onTapped: {
                                                    instRamNumInput.forceActiveFocus()
                                                    instRamNumInput.selectAll()
                                                }
                                            }
                                        }
                                    }

                                    Slider {
                                        id: ramSlider
                                        Layout.fillWidth: true
                                        from: 1024
                                        to: Math.max(8192, Math.min(65536, (AppController.deviceTotalRamMb || 16384)))
                                        stepSize: 512
                                        value: (currentInstance && currentInstance.ram_mb) ? currentInstance.ram_mb : (Preferences.allocatedRamMb || 6144)
                                        onMoved: {
                                            if (!instRamNumInput.activeFocus) {
                                                instRamNumInput.text = (value / 1024).toFixed(1)
                                            }
                                        }
                                    }
                                }

                                // Custom Java Runtime Path
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Txt {
                                        role: "label"
                                        text: qsTr("Custom Java Binary Path (Optional)")
                                        color: Theme.surfaceContentVariant
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 40
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        border.width: javaInput.activeFocus ? 2 : 1
                                        border.color: javaInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                        clip: true

                                        TextInput {
                                            id: javaInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            clip: true
                                            font.pixelSize: 13
                                            color: Theme.surfaceContent
                                            selectByMouse: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            text: (currentInstance && currentInstance.java_path) ? currentInstance.java_path : ""
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: detailPage.forceActiveFocus()
                                            Keys.onEnterPressed: detailPage.forceActiveFocus()
                                            Keys.onEscapePressed: detailPage.forceActiveFocus()

                                            Text {
                                                anchors.fill: parent
                                                text: qsTr("Leave empty to use global auto-detected Java")
                                                color: Theme.surfaceContentVariant
                                                opacity: 0.5
                                                font: parent.font
                                                verticalAlignment: Text.AlignVCenter
                                                visible: !parent.text && !parent.activeFocus
                                            }
                                        }
                                    }
                                }

                                // Custom JVM Arguments & Presets
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    RowLayout {
                                        Layout.fillWidth: true

                                        Txt {
                                            role: "label"
                                            text: qsTr("Custom JVM Arguments")
                                            color: Theme.surfaceContentVariant
                                        }

                                        Item { Layout.fillWidth: true }

                                        RowLayout {
                                            spacing: 6

                                            Txt {
                                                role: "caption"
                                                color: Theme.surfaceContentVariant
                                                text: qsTr("Presets:")
                                            }

                                            Chip {
                                                text: qsTr("G1GC")
                                                interactive: true
                                                onClicked: {
                                                    jvmInput.text = "-XX:+UseG1GC -XX:+ParallelRefProcEnabled"
                                                    jvmInput.cursorPosition = 0
                                                    jvmInput.deselect()
                                                    detailPage.forceActiveFocus()
                                                }
                                            }

                                            Chip {
                                                text: qsTr("Aikar's Flags")
                                                interactive: true
                                                onClicked: {
                                                    jvmInput.text = "-XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1ReservePercent=20 -XX:InitiatingHeapOccupancyPercent=15 -XX:SurvivorRatio=32"
                                                    jvmInput.cursorPosition = 0
                                                    jvmInput.deselect()
                                                    detailPage.forceActiveFocus()
                                                }
                                            }

                                            Chip {
                                                text: qsTr("ZGC")
                                                interactive: true
                                                onClicked: {
                                                    jvmInput.text = "-XX:+UseZGC -XX:+ZGenerational"
                                                    jvmInput.cursorPosition = 0
                                                    jvmInput.deselect()
                                                    detailPage.forceActiveFocus()
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 42
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        border.width: jvmInput.activeFocus ? 2 : 1
                                        border.color: jvmInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                        clip: true

                                        TextInput {
                                            id: jvmInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            clip: true
                                            font.pixelSize: 12
                                            color: Theme.surfaceContent
                                            selectByMouse: true
                                            verticalAlignment: TextInput.AlignVCenter
                                            text: (currentInstance && currentInstance.jvm_args) ? currentInstance.jvm_args : (Preferences.jvmArgs || "-XX:+UseG1GC -XX:+ParallelRefProcEnabled")
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: detailPage.forceActiveFocus()
                                            Keys.onEnterPressed: detailPage.forceActiveFocus()
                                            Keys.onEscapePressed: detailPage.forceActiveFocus()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 3. GAME WINDOW & DISPLAY (WITH OVERRIDE SWITCH)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: winCol.implicitHeight + 32
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        ColumnLayout {
                            id: winCol
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 14

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Icon {
                                    path: Icons.window
                                    width: 18; height: 18
                                    color: Theme.primary
                                }

                                ColumnLayout {
                                    spacing: 2
                                    Txt {
                                        role: "title"
                                        size: 16
                                        text: qsTr("Game Window & Resolution")
                                    }
                                    Txt {
                                        role: "caption"
                                        color: Theme.surfaceContentVariant
                                        text: qsTr("Resolution and display mode for this instance.")
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                RowLayout {
                                    spacing: 8
                                    Txt {
                                        role: "label"
                                        text: qsTr("Override Global")
                                        color: overrideWindowToggle.checked ? Theme.primary : Theme.surfaceContentVariant
                                    }
                                    Toggle {
                                        id: overrideWindowToggle
                                        checked: currentInstance ? !!currentInstance.override_window : false
                                    }
                                }
                            }

                            // INHERIT BANNER
                            Rectangle {
                                Layout.fillWidth: true
                                visible: !overrideWindowToggle.checked
                                height: 44
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: 1
                                border.color: Theme.outlineVariant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8

                                    Icon {
                                        path: Icons.info
                                        width: 16; height: 16
                                        color: Theme.primary
                                    }

                                    Txt {
                                        role: "bodySmall"
                                        text: qsTr("Using Global Window: %1").arg(Preferences.forceFullscreen ? qsTr("Fullscreen") : qsTr("%1×%2").arg(Preferences.gameWidth || 1920).arg(Preferences.gameHeight || 1080))
                                        color: Theme.surfaceContent
                                    }

                                    Item { Layout.fillWidth: true }

                                    Button {
                                        variant: "tonal"
                                        size: "sm"
                                        text: qsTr("Customize")
                                        onClicked: overrideWindowToggle.checked = true
                                    }
                                }
                            }

                            // ACTIVE OVERRIDE FIELDS
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 14
                                visible: overrideWindowToggle.checked

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Txt {
                                        role: "label"
                                        text: qsTr("Start in Fullscreen")
                                        color: Theme.surfaceContent
                                    }

                                    Item { Layout.fillWidth: true }

                                    Toggle {
                                        id: fsToggle
                                        checked: currentInstance ? !!currentInstance.force_fullscreen : (Preferences.forceFullscreen || false)
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    visible: !fsToggle.checked

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Txt {
                                            role: "label"
                                            text: qsTr("Window Dimensions (Width × Height)")
                                            color: Theme.surfaceContentVariant
                                        }

                                        Item { Layout.fillWidth: true }

                                        RowLayout {
                                            spacing: 6
                                            Chip {
                                                text: qsTr("720p")
                                                interactive: true
                                                onClicked: { winWidthInput.text = "1280"; winHeightInput.text = "720"; }
                                            }
                                            Chip {
                                                text: qsTr("1080p")
                                                interactive: true
                                                onClicked: { winWidthInput.text = "1920"; winHeightInput.text = "1080"; }
                                            }
                                            Chip {
                                                text: qsTr("1440p")
                                                interactive: true
                                                onClicked: { winWidthInput.text = "2560"; winHeightInput.text = "1440"; }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 12

                                        Rectangle {
                                            Layout.fillWidth: true; height: 38
                                            radius: Theme.radiusSm
                                            color: Theme.surfaceContainerHighest
                                            border.width: winWidthInput.activeFocus ? 2 : 1
                                            border.color: winWidthInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                            clip: true

                                            TextInput {
                                                id: winWidthInput
                                                anchors.fill: parent; anchors.margins: 8
                                                clip: true
                                                font.pixelSize: 13; color: Theme.surfaceContent
                                                selectByMouse: true
                                                text: (currentInstance && currentInstance.game_width) ? currentInstance.game_width.toString() : (Preferences.gameWidth || 1920).toString()
                                                onActiveFocusChanged: {
                                                    if (!activeFocus) deselect()
                                                }
                                                Keys.onReturnPressed: detailPage.forceActiveFocus()
                                                Keys.onEnterPressed: detailPage.forceActiveFocus()
                                                Keys.onEscapePressed: detailPage.forceActiveFocus()
                                            }
                                        }

                                        Txt { text: "×"; font.bold: true; color: Theme.surfaceContentVariant }

                                        Rectangle {
                                            Layout.fillWidth: true; height: 38
                                            radius: Theme.radiusSm
                                            color: Theme.surfaceContainerHighest
                                            border.width: winHeightInput.activeFocus ? 2 : 1
                                            border.color: winHeightInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                            clip: true

                                            TextInput {
                                                id: winHeightInput
                                                anchors.fill: parent; anchors.margins: 8
                                                clip: true
                                                font.pixelSize: 13; color: Theme.surfaceContent
                                                selectByMouse: true
                                                text: (currentInstance && currentInstance.game_height) ? currentInstance.game_height.toString() : (Preferences.gameHeight || 1080).toString()
                                                onActiveFocusChanged: {
                                                    if (!activeFocus) deselect()
                                                }
                                                Keys.onReturnPressed: detailPage.forceActiveFocus()
                                                Keys.onEnterPressed: detailPage.forceActiveFocus()
                                                Keys.onEscapePressed: detailPage.forceActiveFocus()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 4. COMMANDS & WRAPPERS CARD (WITH OVERRIDE SWITCH)
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: hooksCol.implicitHeight + 32
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        ColumnLayout {
                            id: hooksCol
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 14

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Icon {
                                    path: Icons.terminal
                                    width: 18; height: 18
                                    color: Theme.primary
                                }

                                ColumnLayout {
                                    spacing: 2
                                    Txt {
                                        role: "title"
                                        size: 16
                                        text: qsTr("Launch Commands & Wrappers")
                                    }
                                    Txt {
                                        role: "caption"
                                        color: Theme.surfaceContentVariant
                                        text: qsTr("Gamemode, MangoHud, pre-launch and post-exit scripts.")
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                RowLayout {
                                    spacing: 8
                                    Txt {
                                        role: "label"
                                        text: qsTr("Override Global")
                                        color: overrideHooksToggle.checked ? Theme.primary : Theme.surfaceContentVariant
                                    }
                                    Toggle {
                                        id: overrideHooksToggle
                                        checked: currentInstance ? !!currentInstance.override_hooks : false
                                    }
                                }
                            }

                            // INHERIT BANNER
                            Rectangle {
                                Layout.fillWidth: true
                                visible: !overrideHooksToggle.checked
                                height: 44
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: 1
                                border.color: Theme.outlineVariant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8

                                    Icon {
                                        path: Icons.info
                                        width: 16; height: 16
                                        color: Theme.primary
                                    }

                                    Txt {
                                        role: "bodySmall"
                                        text: Preferences.wrapperCmd ? qsTr("Using Global Wrapper: %1").arg(Preferences.wrapperCmd) : qsTr("No global wrapper configured.")
                                        color: Theme.surfaceContent
                                    }

                                    Item { Layout.fillWidth: true }

                                    Button {
                                        variant: "tonal"
                                        size: "sm"
                                        text: qsTr("Customize")
                                        onClicked: overrideHooksToggle.checked = true
                                    }
                                }
                            }

                            // ACTIVE OVERRIDE FIELDS
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 12
                                visible: overrideHooksToggle.checked

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Txt { role: "label"; text: qsTr("Wrapper Command (e.g. gamemoderun, mangohud)"); color: Theme.surfaceContentVariant }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 38
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        border.width: wrapperInput.activeFocus ? 2 : 1
                                        border.color: wrapperInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                        clip: true

                                        TextInput {
                                            id: wrapperInput
                                            anchors.fill: parent; anchors.margins: 8
                                            clip: true
                                            font.pixelSize: 13; color: Theme.surfaceContent
                                            selectByMouse: true
                                            text: (currentInstance && currentInstance.wrapper_cmd) ? currentInstance.wrapper_cmd : (Preferences.wrapperCmd || "")
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: detailPage.forceActiveFocus()
                                            Keys.onEnterPressed: detailPage.forceActiveFocus()
                                            Keys.onEscapePressed: detailPage.forceActiveFocus()
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Txt { role: "label"; text: qsTr("Pre-Launch Command (Runs before game starts)"); color: Theme.surfaceContentVariant }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 38
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        border.width: preLaunchInput.activeFocus ? 2 : 1
                                        border.color: preLaunchInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                        clip: true

                                        TextInput {
                                            id: preLaunchInput
                                            anchors.fill: parent; anchors.margins: 8
                                            clip: true
                                            font.pixelSize: 13; color: Theme.surfaceContent
                                            selectByMouse: true
                                            text: (currentInstance && currentInstance.pre_launch_cmd) ? currentInstance.pre_launch_cmd : ""
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: detailPage.forceActiveFocus()
                                            Keys.onEnterPressed: detailPage.forceActiveFocus()
                                            Keys.onEscapePressed: detailPage.forceActiveFocus()
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 4
                                    Txt { role: "label"; text: qsTr("Post-Exit Command (Runs after game closes)"); color: Theme.surfaceContentVariant }
                                    Rectangle {
                                        Layout.fillWidth: true; height: 38
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        border.width: postExitInput.activeFocus ? 2 : 1
                                        border.color: postExitInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                        clip: true

                                        TextInput {
                                            id: postExitInput
                                            anchors.fill: parent; anchors.margins: 8
                                            clip: true
                                            font.pixelSize: 13; color: Theme.surfaceContent
                                            selectByMouse: true
                                            text: (currentInstance && currentInstance.post_exit_cmd) ? currentInstance.post_exit_cmd : ""
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: detailPage.forceActiveFocus()
                                            Keys.onEnterPressed: detailPage.forceActiveFocus()
                                            Keys.onEscapePressed: detailPage.forceActiveFocus()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 5. SAVE & RESET ACTION BAR
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 60
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outlineVariant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 10
                            anchors.bottomMargin: 10
                            spacing: 12

                            RowLayout {
                                spacing: 8
                                Layout.alignment: Qt.AlignVCenter

                                Icon {
                                    path: Icons.sparkle
                                    width: 16; height: 16
                                    color: Theme.primary
                                }

                                Txt {
                                    role: "label"
                                    text: qsTr("Instance Configuration")
                                    font.bold: true
                                    color: Theme.surfaceContent
                                }

                                Txt {
                                    role: "caption"
                                    text: qsTr("• Save to apply custom settings")
                                    color: Theme.surfaceContentVariant
                                }
                            }

                            Item { Layout.fillWidth: true }

                            Button {
                                variant: "tonal"
                                iconPath: Icons.refresh
                                text: qsTr("Reset Overrides to Global Defaults")
                                Layout.alignment: Qt.AlignVCenter
                                onClicked: {
                                    overrideJavaToggle.checked = false
                                    overrideWindowToggle.checked = false
                                    overrideHooksToggle.checked = false
                                    ramSlider.value = Preferences.allocatedRamMb || 6144
                                    javaInput.text = ""
                                    jvmInput.text = Preferences.jvmArgs || "-XX:+UseG1GC -XX:+ParallelRefProcEnabled"
                                    fsToggle.checked = Preferences.forceFullscreen || false
                                    winWidthInput.text = (Preferences.gameWidth || 1920).toString()
                                    winHeightInput.text = (Preferences.gameHeight || 1080).toString()
                                    wrapperInput.text = ""
                                    preLaunchInput.text = ""
                                    postExitInput.text = ""
                                }
                            }

                            Button {
                                variant: "fill"
                                text: qsTr("Save Settings")
                                iconPath: Icons.check
                                Layout.alignment: Qt.AlignVCenter
                                onClicked: {
                                    if (currentInstance) {
                                        AppController.updateInstanceSettingsFull(
                                            currentInstance.id,
                                            nameInput.text,
                                            authorInput.text,
                                            overrideJavaToggle.checked,
                                            ramSlider.value,
                                            javaInput.text,
                                            jvmInput.text,
                                            overrideWindowToggle.checked,
                                            fsToggle.checked,
                                            parseInt(winWidthInput.text) || 1920,
                                            parseInt(winHeightInput.text) || 1080,
                                            overrideHooksToggle.checked,
                                            wrapperInput.text,
                                            preLaunchInput.text,
                                            postExitInput.text
                                        )
                                    }
                                }
                            }
                        }
                    }

                    // 6. DANGER ZONE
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
                            anchors.margins: 16
                            spacing: 10

                            Txt {
                                role: "title"
                                color: Theme.error
                                text: qsTr("Danger Zone")
                            }

                            Txt {
                                role: "bodySmall"
                                text: qsTr("Permanently delete or duplicate this instance. Deleted instances cannot be recovered.")
                                color: Theme.surfaceContentVariant
                            }

                            RowLayout {
                                spacing: 8

                                Button {
                                    variant: "tonal"
                                    iconPath: Icons.copy
                                    text: qsTr("Duplicate Instance")
                                    onClicked: {
                                        if (currentInstance) {
                                            AppController.duplicateInstance(currentInstance.id)
                                        }
                                    }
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
}
