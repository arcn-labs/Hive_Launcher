// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Dedicated Instance Detail Page
Item {
    id: detailPage
    property string instanceId: ""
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
                                color: AppController.isLaunching ? Theme.primary : Theme.outline
                                SequentialAnimation on opacity {
                                    running: AppController.isLaunching
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.3; duration: 600 }
                                    NumberAnimation { to: 1.0; duration: 600 }
                                }
                            }

                            Txt {
                                role: "caption"
                                font.bold: true
                                text: AppController.isLaunching ? qsTr("Launching…") : detailPage.playtimeText
                                color: AppController.isLaunching ? Theme.primary : Theme.surfaceContentVariant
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
                        variant: "fill"
                        iconPath: AppController.isLaunching ? "" : Icons.play
                        text: AppController.isLaunching ? qsTr("Launching…") : qsTr("Play")
                        enabled: !AppController.isLaunching
                        onClicked: {
                            if (currentInstance) {
                                AppController.launchInstance(currentInstance.id)
                                logTerminal.reloadAll()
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
