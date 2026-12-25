// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import app.hive

// Home: Modern Cinematic Bento Dashboard.
// Features a dynamic Hero Stage with active instance status, title, version/loader pills,
// primary Play Now button and more-actions menu, a "Your Instances" horizontal shelf
// with instant active switching and View All shortcut, plus Quick Actions and Recent Activity bento cards.
Item {
    id: page
    property bool active: true
    signal pairRequested
    signal showMeRequested(string target)
    signal restartWalkthroughRequested

    visible: active

    readonly property bool launching: typeof AppController !== "undefined" && AppController.isLaunching

    // Parse all installed instances from AppController
    readonly property var rawInstances: {
        try {
            return JSON.parse(AppController.instancesJson || "[]")
        } catch(e) {
            return []
        }
    }

    // Selected instance tracking: user selection -> active instance -> most recent
    property string selectedInstanceId: ""

    readonly property var currentInstance: {
        if (!rawInstances || rawInstances.length === 0) return null

        // 1. User manually clicked an instance
        if (selectedInstanceId.length > 0) {
            for (var i = 0; i < rawInstances.length; i++) {
                if (rawInstances[i].id === selectedInstanceId) return rawInstances[i]
            }
        }

        // 2. Fallback to AppController.activeInstanceId
        if (AppController.activeInstanceId && AppController.activeInstanceId.length > 0) {
            for (var j = 0; j < rawInstances.length; j++) {
                if (rawInstances[j].id === AppController.activeInstanceId) return rawInstances[j]
            }
        }

        // 3. Fallback: Sort by last_played descending or created_at
        var sorted = rawInstances.slice().sort(function(a, b) {
            var lpA = a.last_played || ""
            var lpB = b.last_played || ""
            if (lpA !== lpB) return lpB.localeCompare(lpA)
            return (b.created_at || "").localeCompare(a.created_at || "")
        })
        return sorted[0]
    }

    // Latest played instance for the Recent Activity card
    readonly property var latestPlayedInstance: {
        if (!rawInstances || rawInstances.length === 0) return null
        var sorted = rawInstances.slice().sort(function(a, b) {
            var lpA = a.last_played || ""
            var lpB = b.last_played || ""
            if (lpA !== lpB) return lpB.localeCompare(lpA)
            return (b.created_at || "").localeCompare(a.created_at || "")
        })
        return sorted[0]
    }

    // Dynamic count of mods for the current hero instance
    readonly property int currentModsCount: {
        if (!currentInstance || !currentInstance.id || currentInstance.loader === "vanilla") return 0
        try {
            var modsJson = AppController.getInstanceMods(currentInstance.id)
            var list = JSON.parse(modsJson)
            return Array.isArray(list) ? list.length : 0
        } catch(e) {
            return 0
        }
    }

    // Dynamic list of worlds for the current instance
    readonly property var currentWorlds: {
        if (!currentInstance || !currentInstance.id) return []
        try {
            var rawWorlds = AppController.getInstanceWorlds(currentInstance.id)
            var parsed = JSON.parse(rawWorlds || "[]")
            return Array.isArray(parsed) ? parsed : []
        } catch(e) {
            return []
        }
    }

    readonly property var latestWorld: (currentWorlds && currentWorlds.length > 0) ? currentWorlds[0] : null

    // Format playtime nicely
    function formatPlaytime(secs) {
        if (!secs || secs <= 0) return qsTr("Never played")
        var hrs = Math.floor(secs / 3600)
        var mins = Math.floor((secs % 3600) / 60)
        if (hrs > 0) {
            return qsTr("%1 hrs played").arg(hrs)
        }
        return qsTr("%1 mins played").arg(Math.max(1, mins))
    }

    // Format relative last played
    function formatLastPlayed(inst) {
        if (!inst || !inst.last_played) return qsTr("Never played")
        return qsTr("Played %1").arg(formatPlaytime(inst.playtime_secs))
    }

    // -------------------------------------------------------------
    // Cinematic Hero Banner Stage with Smooth Crossfade & Corner Masking
    // -------------------------------------------------------------
    Item {
        id: bannerLayer
        anchors.fill: parent
        clip: true
        z: 0

        // Corner mask: ensures the banner respects MainWindow's top-left curved corner
        layer.enabled: true
        layer.smooth: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: bannerCornerMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        Rectangle {
            id: bannerCornerMask
            anchors.fill: parent
            topLeftRadius: Theme.graphite ? 0 : (Theme.fluent ? 8 : 18)
            visible: false
            layer.enabled: true
            layer.smooth: true
        }

        // Active Banner URL
        readonly property string bannerUrl: {
            var b = (typeof Preferences !== "undefined" && Preferences.homepageWallpaper && Preferences.homepageWallpaper.length > 0)
                ? Preferences.homepageWallpaper
                : "cherry_rainbow.jpg"
            if (b.indexOf("/") !== -1 || b.indexOf(":") !== -1) return b
            return "qrc:/wallpapers/" + b
        }

        property bool showingA: true

        onBannerUrlChanged: {
            if (showingA) {
                bannerImgB.source = bannerUrl
                fadeToB.restart()
                showingA = false
            } else {
                bannerImgA.source = bannerUrl
                fadeToA.restart()
                showingA = true
            }
        }

        // Crossfade Dual-Buffer Image A
        Image {
            id: bannerImgA
            anchors.fill: parent
            source: bannerLayer.bannerUrl
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: true
            opacity: 1.0
            scale: 1.0
            transformOrigin: Item.Center
        }

        // Crossfade Dual-Buffer Image B
        Image {
            id: bannerImgB
            anchors.fill: parent
            source: ""
            fillMode: Image.PreserveAspectCrop
            smooth: true
            asynchronous: true
            opacity: 0.0
            scale: 1.0
            transformOrigin: Item.Center
        }

        // Smooth cinematic crossfade animations
        ParallelAnimation {
            id: fadeToB
            NumberAnimation { target: bannerImgB; property: "opacity"; from: 0.0; to: 1.0; duration: 420; easing.type: Easing.InOutQuad }
            NumberAnimation { target: bannerImgA; property: "opacity"; to: 0.0; duration: 420; easing.type: Easing.InOutQuad }
            NumberAnimation { target: bannerImgB; property: "scale"; from: 1.03; to: 1.0; duration: 550; easing.type: Easing.OutCubic }
        }

        ParallelAnimation {
            id: fadeToA
            NumberAnimation { target: bannerImgA; property: "opacity"; from: 0.0; to: 1.0; duration: 420; easing.type: Easing.InOutQuad }
            NumberAnimation { target: bannerImgB; property: "opacity"; to: 0.0; duration: 420; easing.type: Easing.InOutQuad }
            NumberAnimation { target: bannerImgA; property: "scale"; from: 1.03; to: 1.0; duration: 550; easing.type: Easing.OutCubic }
        }

        // Dark scrim overlay for title & metadata readability across any shader image
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, Theme.dark ? 0.32 : 0.15)
        }

        // Subtle bottom vignette ensuring the banner artwork remains visible all the way down
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.50; color: "transparent" }
                GradientStop {
                    position: 1.0
                    color: Qt.rgba(0, 0, 0, Theme.dark ? 0.35 : 0.15)
                }
            }
        }
    }

    // -------------------------------------------------------------
    // Main Content Layout (Fixed, non-slidable, no scrollbars)
    // -------------------------------------------------------------
    Item {
        id: homeContent
        anchors.fill: parent
        z: 1
        clip: true

        Column {
            id: contentCol
            readonly property real maxContentWidth: 1080
            width: Math.min(parent.width - Theme.contentPadding * 2, maxContentWidth)
            anchors.horizontalCenter: parent.horizontalCenter
            y: 44
            spacing: 36

            // ========================================================
            // 1. HERO STAGE (Top Cinematic Section)
            // ========================================================
            Item {
                id: heroStage
                width: parent.width
                implicitHeight: heroContentCol.implicitHeight + 10

                Column {
                    id: heroContentCol
                    width: parent.width
                    spacing: 16

                    // Top Hero Bar: Status Pill (Left) & Banner Button (Right)
                    Item {
                        width: parent.width
                        implicitHeight: Math.max(statusPill.implicitHeight, bannerBtn.implicitHeight)

                        // Status Pill: "● Ready to play"
                        Rectangle {
                            id: statusPill
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: statusRow.implicitWidth + 24
                            implicitHeight: 30
                            radius: 15
                            color: Theme.dark ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(255, 255, 255, 0.75)
                            border.width: 1
                            border.color: Theme.dark ? Qt.rgba(255, 255, 255, 0.14) : Qt.rgba(0, 0, 0, 0.08)

                            Row {
                                id: statusRow
                                anchors.centerIn: parent
                                spacing: 8

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 8; height: 8; radius: 4
                                    color: "#22C55E"
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "caption"
                                    font.bold: true
                                    text: qsTr("Ready to play")
                                }
                            }
                        }

                        // Banner Switcher Button (Right)
                        Rectangle {
                            id: bannerBtn
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: bannerBtnRow.implicitWidth + 22
                            implicitHeight: 30
                            radius: 15
                            color: bannerMouseArea.containsMouse
                                ? (Theme.dark ? Qt.rgba(255, 255, 255, 0.20) : Qt.rgba(0, 0, 0, 0.12))
                                : (Theme.dark ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(255, 255, 255, 0.75))
                            border.width: 1
                            border.color: Theme.dark ? Qt.rgba(255, 255, 255, 0.14) : Qt.rgba(0, 0, 0, 0.08)

                            Row {
                                id: bannerBtnRow
                                anchors.centerIn: parent
                                spacing: 7

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14
                                    path: Icons.photo
                                    color: Theme.surfaceContent
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "caption"
                                    font.bold: true
                                    text: qsTr("Banner")
                                }
                            }

                            MouseArea {
                                id: bannerMouseArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    bannerDialog.open()
                                }
                            }
                        }
                    }

                    // Instance Title (Large, Bold Headline)
                    Txt {
                        width: parent.width
                        role: "headline"
                        font.pixelSize: 42
                        font.bold: true
                        text: currentInstance ? currentInstance.name : qsTr("No Instance Selected")
                        elide: Text.ElideRight
                    }

                    // Tagline / Subtitle
                    Txt {
                        width: parent.width
                        role: "bodyMedium"
                        font.pixelSize: 15
                        muted: true
                        text: {
                            if (!currentInstance) return qsTr("Create your first instance to start playing.")
                            if (currentInstance.author && currentInstance.author.length > 0) {
                                return qsTr("By %1 • %2").arg(currentInstance.author).arg(formatPlaytime(currentInstance.playtime_secs))
                            }
                            return qsTr("Build. Progress. Sky's the limit.")
                        }
                        elide: Text.ElideRight
                    }

                    // Metadata Chips Row (Cube Version, Tag Loader, Mods)
                    Row {
                        spacing: 10
                        visible: !!currentInstance

                        // Version Pill
                        Rectangle {
                            implicitWidth: versionPillRow.implicitWidth + 24
                            implicitHeight: 32
                            radius: 16
                            color: Theme.dark ? Qt.rgba(0, 0, 0, 0.62) : Qt.rgba(255, 255, 255, 0.88)
                            border.width: 1
                            border.color: Theme.dark ? Qt.rgba(255, 255, 255, 0.18) : Qt.rgba(0, 0, 0, 0.12)

                            Row {
                                id: versionPillRow
                                anchors.centerIn: parent
                                spacing: 7

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14
                                    path: Icons.cube
                                    color: Theme.surfaceContent
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "caption"
                                    font.bold: true
                                    text: currentInstance ? (currentInstance.mc_version || "1.21.4") : ""
                                    color: Theme.surfaceContent
                                }
                            }
                        }

                        // Loader Pill
                        Rectangle {
                            implicitWidth: loaderPillRow.implicitWidth + 24
                            implicitHeight: 32
                            radius: 16
                            color: Theme.dark ? Qt.rgba(0, 0, 0, 0.62) : Qt.rgba(255, 255, 255, 0.88)
                            border.width: 1
                            border.color: Theme.dark ? Qt.rgba(255, 255, 255, 0.18) : Qt.rgba(0, 0, 0, 0.12)

                            Row {
                                id: loaderPillRow
                                anchors.centerIn: parent
                                spacing: 7

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14
                                    path: Icons.sparkle
                                    color: Theme.primary
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "caption"
                                    font.bold: true
                                    text: currentInstance ? (currentInstance.loader ? (currentInstance.loader.charAt(0).toUpperCase() + currentInstance.loader.slice(1)) : "Vanilla") : ""
                                    color: Theme.surfaceContent
                                }
                            }
                        }

                        // Optional Mods Pill (if modded)
                        Rectangle {
                            visible: currentModsCount > 0
                            implicitWidth: modsPillRow.implicitWidth + 24
                            implicitHeight: 32
                            radius: 16
                            color: Theme.dark ? Qt.rgba(0, 0, 0, 0.62) : Qt.rgba(255, 255, 255, 0.88)
                            border.width: 1
                            border.color: Theme.dark ? Qt.rgba(255, 255, 255, 0.18) : Qt.rgba(0, 0, 0, 0.12)

                            Row {
                                id: modsPillRow
                                anchors.centerIn: parent
                                spacing: 7

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14; height: 14
                                    path: Icons.apps
                                    color: Theme.surfaceContent
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "caption"
                                    font.bold: true
                                    text: qsTr("%1 Mods").arg(currentModsCount)
                                    color: Theme.surfaceContent
                                }
                            }
                        }
                    }

                    // Button Row: "▶ Play Now" + "..." More Actions
                    Row {
                        spacing: 14
                        visible: !!currentInstance

                        // Primary "Play Now" Pill Button
                        Rectangle {
                            id: playBtn
                            implicitWidth: playBtnRow.implicitWidth + 44
                            implicitHeight: 48
                            radius: 24
                            color: playMouse.pressed
                                ? Qt.darker(Theme.primary, 1.15)
                                : (playMouse.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary)
                            Behavior on color { ColorAnimation { duration: 130 } }

                            // Glow effect under button in Hive/Bloom
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -3
                                radius: parent.radius + 3
                                color: Theme.glow
                                visible: Theme.hive || Theme.ambientBlurActive
                                opacity: playMouse.containsMouse ? 0.8 : 0.4
                                z: -1
                            }

                            MouseArea {
                                id: playMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: !!currentInstance
                                onClicked: {
                                    if (currentInstance && currentInstance.id) {
                                        if (AppController.runningInstanceId === currentInstance.id || page.launching) {
                                            AppController.stopInstance(currentInstance.id)
                                        } else {
                                            AppController.selectInstance(currentInstance.id)
                                            AppController.launchInstance(currentInstance.id)
                                            if (typeof window !== "undefined" && typeof window.openInstanceLogs === "function") {
                                                window.openInstanceLogs(currentInstance.id)
                                            }
                                        }
                                    }
                                }
                            }

                            Row {
                                id: playBtnRow
                                anchors.centerIn: parent
                                spacing: 10

                                readonly property bool thisRunning: !!currentInstance && AppController.runningInstanceId === currentInstance.id

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16; height: 16
                                    path: parent.thisRunning
                                        ? (playMouse.containsMouse ? Icons.close : Icons.check)
                                        : (page.launching ? Icons.close : Icons.play)
                                    color: Theme.primaryContent
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "label"
                                    font.pixelSize: 15
                                    font.bold: true
                                    text: parent.thisRunning
                                        ? (playMouse.containsMouse ? qsTr("Stop") : qsTr("Playing"))
                                        : (page.launching ? qsTr("Kill") : qsTr("Play Now"))
                                    color: Theme.primaryContent
                                }
                            }
                        }

                        // More Actions "..." Button
                        Rectangle {
                            id: moreBtn
                            width: 48; height: 48
                            radius: 24
                            color: moreMouse.pressed
                                ? Theme.surfaceContainerHighest
                                : (moreMouse.containsMouse ? Theme.surfaceContainerHigh : Theme.surfaceContainerLow)
                            border.width: 1
                            border.color: Theme.cardBorder
                            Behavior on color { ColorAnimation { duration: 130 } }

                            MouseArea {
                                id: moreMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (currentInstance) {
                                        contextMenu.instanceData = currentInstance
                                        contextMenu.showAt(page, moreBtn, 0, moreBtn.height + 4)
                                    }
                                }
                            }

                            Icon {
                                anchors.centerIn: parent
                                width: 18; height: 18
                                path: Icons.more
                                color: Theme.surfaceContent
                            }
                        }
                    }

                    // Empty State Action (If 0 instances exist)
                    Button {
                        visible: !currentInstance
                        variant: "fill"
                        size: "md"
                        iconPath: Icons.plus
                        text: qsTr("Create First Instance")
                        onClicked: createWizardModal.open()
                    }

                    // Live Launch Progress Bar + First-Launch Notice
                    Column {
                        visible: page.launching
                        width: Math.min(460, parent.width)
                        spacing: 6

                        RowLayout {
                            width: parent.width
                            spacing: 8
                            Txt {
                                Layout.fillWidth: true
                                role: "caption"
                                font.bold: true
                                elide: Text.ElideRight
                                text: AppController.launchStatus.length > 0 ? AppController.launchStatus : qsTr("Preparing launch…")
                                color: Theme.surfaceContent
                            }
                            Txt {
                                role: "caption"
                                font.bold: true
                                text: Math.round(Math.max(0, Math.min(1, AppController.launchProgress)) * 100) + "%"
                                color: Theme.primary
                            }
                        }

                        Rectangle {
                            width: parent.width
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
                            visible: AppController.launchStatus.indexOf("First launch") !== -1
                            width: parent.width
                            role: "caption"
                            wrapMode: Text.WordWrap
                            color: Theme.surfaceContentVariant
                            text: qsTr("First launch downloads Minecraft assets once and caches them for faster future launches.")
                        }
                    }
                }
            }

            // ========================================================
            // 2. MIDDLE SHELF: "YOUR INSTANCES"
            // ========================================================
            Column {
                width: parent.width
                spacing: 14
                visible: rawInstances.length > 0

                // Header Row: "⊞ Your Instances" ... "View All →"
                Item {
                    width: parent.width
                    height: 28

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18
                            path: Icons.apps
                            color: Theme.primary
                        }

                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            role: "title"
                            font.bold: true
                            text: qsTr("Your Instances")
                        }
                    }

                    // "View All →" Link
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: viewAllRow.implicitWidth + 18
                        implicitHeight: 30
                        radius: 15
                        color: viewAllMouse.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }

                        MouseArea {
                            id: viewAllMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (typeof window !== "undefined") {
                                    window.page = "instances"
                                } else {
                                    AppController.currentPage = "instances"
                                }
                            }
                        }

                        Row {
                            id: viewAllRow
                            anchors.centerIn: parent
                            spacing: 5

                            Txt {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "caption"
                                font.bold: true
                                text: qsTr("View All")
                                color: viewAllMouse.containsMouse ? Theme.primary : Theme.surfaceContentVariant
                            }

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14; height: 14
                                path: Icons.chevronRight
                                color: viewAllMouse.containsMouse ? Theme.primary : Theme.surfaceContentVariant
                            }
                        }
                    }
                }

                // Horizontal Carousel / Deck of Instances
                Flickable {
                    id: instancesFlick
                    width: parent.width
                    height: 88
                    contentWidth: instancesRow.implicitWidth
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true

                    Row {
                        id: instancesRow
                        spacing: 16

                        Repeater {
                            model: rawInstances
                            delegate: Rectangle {
                                id: instCard
                                readonly property bool isCurrent: currentInstance && currentInstance.id === modelData.id
                                property bool hovered: cardMouse.containsMouse

                                width: 250
                                height: 80
                                radius: 18
                                color: isCurrent
                                    ? (Theme.glass ? Qt.rgba(Theme.surfaceContainerHighest.r, Theme.surfaceContainerHighest.g, Theme.surfaceContainerHighest.b, 0.50) : Theme.surfaceContainerHighest)
                                    : (hovered
                                        ? (Theme.glass ? Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.35) : Theme.surfaceContainerHigh)
                                        : (Theme.glass ? Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, 0.22) : Theme.surfaceContainerLow))
                                border.width: isCurrent ? 1.5 : 1
                                border.color: isCurrent ? Theme.primary : (hovered ? Theme.outline : Theme.cardBorder)
                                Behavior on color { ColorAnimation { duration: 150 } }
                                Behavior on border.color { ColorAnimation { duration: 150 } }

                                // Soft neon glow halo for active instance
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: -2
                                    radius: parent.radius + 2
                                    color: Theme.glow
                                    visible: instCard.isCurrent && (Theme.hive || Theme.ambientBlurActive)
                                    opacity: 0.6
                                    z: -1
                                }

                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.selectedInstanceId = modelData.id
                                    }
                                }

                                Item {
                                    anchors.fill: parent
                                    anchors.margins: 12

                                    // Thumbnail / Icon (Left)
                                    RoundedImage {
                                        id: cardThumb
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 56; height: 56
                                        radius: 14
                                        source: {
                                            if (modelData.icon_path && modelData.icon_path.length > 0) {
                                                return "file://" + modelData.icon_path + "?rev=" + (modelData.icon_rev || 0)
                                            }
                                            var sym = (modelData.icon_config && modelData.icon_config.symbol) ? modelData.icon_config.symbol : "grass-block"
                                            return "qrc:/instance-icons/" + sym + ".png"
                                        }
                                    }

                                    // Instance Details (Center)
                                    Column {
                                        anchors.left: cardThumb.right
                                        anchors.leftMargin: 12
                                        anchors.right: cardRightItem.left
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 4

                                        Txt {
                                            width: parent.width
                                            role: "label"
                                            font.pixelSize: 14
                                            font.bold: true
                                            text: modelData.name || ""
                                            elide: Text.ElideRight
                                        }

                                        Row {
                                            spacing: 4
                                            width: parent.width

                                            Icon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 12; height: 12
                                                path: Icons.cube
                                                color: Theme.surfaceContentVariant
                                            }

                                            Txt {
                                                anchors.verticalCenter: parent.verticalCenter
                                                role: "caption"
                                                font.pixelSize: 12
                                                muted: true
                                                text: (modelData.mc_version || "") + " • " + (modelData.loader ? modelData.loader.toUpperCase() : "VANILLA")
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    // Right Item: Green Active Dot OR Three Dots Menu
                                    Item {
                                        id: cardRightItem
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 20; height: 20

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: 8; height: 8; radius: 4
                                            color: "#22C55E"
                                            visible: instCard.isCurrent
                                        }

                                        Icon {
                                            anchors.centerIn: parent
                                            width: 14; height: 14
                                            path: Icons.moreVertical
                                            color: Theme.surfaceContentVariant
                                            visible: !instCard.isCurrent
                                        }
                                    }
                                }
                            }
                        }

                        // "+ New Instance" Card
                        Rectangle {
                            id: newCard
                            width: 150
                            height: 80
                            radius: 18
                            color: newMouse.containsMouse
                                ? (Theme.glass ? Qt.rgba(Theme.surfaceContainerHigh.r, Theme.surfaceContainerHigh.g, Theme.surfaceContainerHigh.b, 0.35) : Theme.surfaceContainerHigh)
                                : (Theme.glass ? Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, 0.18) : Theme.surfaceContainerLow)
                            border.width: 1
                            border.color: newMouse.containsMouse ? Theme.primary : Theme.outlineVariant
                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            MouseArea {
                                id: newMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: createWizardModal.open()
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 5

                                Icon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 20; height: 20
                                    path: Icons.plus
                                    color: newMouse.containsMouse ? Theme.primary : Theme.surfaceContentVariant
                                }

                                Txt {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    role: "caption"
                                    font.bold: true
                                    text: qsTr("New Instance")
                                    color: newMouse.containsMouse ? Theme.primary : Theme.surfaceContentVariant
                                }
                            }
                        }
                    }
                }
            }

            // ========================================================
            // 3. BOTTOM ROW: QUICK ACTIONS & RECENT ACTIVITY
            // ========================================================
            Row {
                id: bottomRow
                width: parent.width
                spacing: 20

                readonly property real cardW: width >= 650 ? (width - spacing) / 2 : width

                // Left Bento Card: "Quick Actions"
                Card {
                    width: bottomRow.cardW
                    padding: 22
                    radius: 20

                    Column {
                        width: parent.width
                        spacing: 18

                        // Header (No divider, clean modern bento)
                        Item {
                            width: parent.width
                            height: 24

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 17; height: 17
                                    path: Icons.bolt
                                    color: Theme.primary
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "title"
                                    font.bold: true
                                    font.pixelSize: 16
                                    text: qsTr("Quick Actions")
                                }
                            }

                            Icon {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14; height: 14
                                path: Icons.chevronRight
                                color: Theme.surfaceContentVariant
                            }
                        }

                        // Action Buttons: Full rounded pill buttons
                        Row {
                            spacing: 10
                            width: parent.width

                            // Explore Modpacks Pill
                            Rectangle {
                                id: explorePill
                                implicitWidth: expRow.implicitWidth + 28
                                height: 44
                                radius: 22
                                color: expMouse.pressed
                                    ? Theme.surfaceContainerHighest
                                    : (expMouse.containsMouse ? Theme.surfaceContainerHigh : (Theme.glass ? Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, 0.45) : Theme.surfaceContainerLow))
                                border.width: 1
                                border.color: expMouse.containsMouse ? Theme.primary : Theme.cardBorder
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                MouseArea {
                                    id: expMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (typeof window !== "undefined") {
                                            window.page = "explore"
                                        } else {
                                            AppController.currentPage = "explore"
                                        }
                                    }
                                }

                                Row {
                                    id: expRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 15; height: 15
                                        path: Icons.sparkle
                                        color: Theme.primary
                                    }

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "label"
                                        font.bold: true
                                        font.pixelSize: 13
                                        text: qsTr("Explore Modpacks")
                                        color: Theme.surfaceContent
                                    }
                                }
                            }

                            // Open Folder Pill
                            Rectangle {
                                id: folderPill
                                implicitWidth: folderRow.implicitWidth + 28
                                height: 44
                                radius: 22
                                opacity: currentInstance ? 1.0 : 0.4
                                color: folderMouse.pressed
                                    ? Theme.surfaceContainerHighest
                                    : (folderMouse.containsMouse ? Theme.surfaceContainerHigh : (Theme.glass ? Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, 0.45) : Theme.surfaceContainerLow))
                                border.width: 1
                                border.color: folderMouse.containsMouse && currentInstance ? Theme.primary : Theme.cardBorder
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                MouseArea {
                                    id: folderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: currentInstance ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    enabled: !!currentInstance
                                    onClicked: {
                                        if (currentInstance && currentInstance.id) {
                                            AppController.openInstanceFolder(currentInstance.id)
                                        }
                                    }
                                }

                                Row {
                                    id: folderRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 15; height: 15
                                        path: Icons.folder
                                        color: Theme.surfaceContentVariant
                                    }

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "label"
                                        font.bold: true
                                        font.pixelSize: 13
                                        text: qsTr("Open Folder")
                                        color: Theme.surfaceContent
                                    }
                                }
                            }

                            // Settings Pill
                            Rectangle {
                                id: settingsPill
                                implicitWidth: settingsRow.implicitWidth + 28
                                height: 44
                                radius: 22
                                opacity: currentInstance ? 1.0 : 0.4
                                color: settingsMouse.pressed
                                    ? Theme.surfaceContainerHighest
                                    : (settingsMouse.containsMouse ? Theme.surfaceContainerHigh : (Theme.glass ? Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, 0.45) : Theme.surfaceContainerLow))
                                border.width: 1
                                border.color: settingsMouse.containsMouse && currentInstance ? Theme.primary : Theme.cardBorder
                                Behavior on color { ColorAnimation { duration: 120 } }
                                Behavior on border.color { ColorAnimation { duration: 120 } }

                                MouseArea {
                                    id: settingsMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: currentInstance ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    enabled: !!currentInstance
                                    onClicked: {
                                        if (currentInstance && currentInstance.id) {
                                            AppController.selectInstance(currentInstance.id)
                                            AppController.currentPage = "instances"
                                        }
                                    }
                                }

                                Row {
                                    id: settingsRow
                                    anchors.centerIn: parent
                                    spacing: 8

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 15; height: 15
                                        path: Icons.settings
                                        color: Theme.surfaceContentVariant
                                    }

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "label"
                                        font.bold: true
                                        font.pixelSize: 13
                                        text: qsTr("Settings")
                                        color: Theme.surfaceContent
                                    }
                                }
                            }
                        }
                    }
                }

                // Right Bento Card: "Continue World"
                Card {
                    width: bottomRow.cardW
                    padding: 22
                    radius: 20

                    Column {
                        width: parent.width
                        spacing: 18

                        // Header (No divider, clean modern bento)
                        Item {
                            width: parent.width
                            height: 24

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 17; height: 17
                                    path: Icons.compass
                                    color: Theme.primary
                                }

                                Txt {
                                    anchors.verticalCenter: parent.verticalCenter
                                    role: "title"
                                    font.bold: true
                                    font.pixelSize: 16
                                    text: qsTr("Continue World")
                                }
                            }

                            // View All Worlds shortcut
                            Rectangle {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: worldsMoreRow.implicitWidth + 12
                                height: 24
                                radius: 12
                                visible: currentWorlds.length > 1
                                color: worldsMoreMouse.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                                MouseArea {
                                    id: worldsMoreMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (currentInstance && currentInstance.id) {
                                            AppController.selectInstance(currentInstance.id)
                                            AppController.currentPage = "instances"
                                        }
                                    }
                                }

                                Row {
                                    id: worldsMoreRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "caption"
                                        font.bold: true
                                        text: qsTr("%1 worlds").arg(currentWorlds.length)
                                        color: worldsMoreMouse.containsMouse ? Theme.primary : Theme.surfaceContentVariant
                                    }

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 12; height: 12
                                        path: Icons.chevronRight
                                        color: worldsMoreMouse.containsMouse ? Theme.primary : Theme.surfaceContentVariant
                                    }
                                }
                            }
                        }

                        // World Content Row (aligned symmetrically with Quick Actions)
                        Item {
                            width: parent.width
                            height: 44

                            // Left: World Icon / Squircle
                            Rectangle {
                                id: worldIconBox
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 44; height: 44
                                radius: 12
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.cardBorder

                                Image {
                                    anchors.centerIn: parent
                                    width: 26; height: 26
                                    source: "qrc:/instance-icons/grass-block.png"
                                    smooth: true
                                }
                            }

                            // Center: World Details
                            Column {
                                anchors.left: worldIconBox.right
                                anchors.leftMargin: 12
                                anchors.right: continueWorldBtn.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 3

                                Txt {
                                    width: parent.width
                                    role: "label"
                                    font.pixelSize: 14
                                    font.bold: true
                                    text: latestWorld ? latestWorld.name : qsTr("New Adventure")
                                    elide: Text.ElideRight
                                }

                                Txt {
                                    width: parent.width
                                    role: "caption"
                                    font.pixelSize: 12
                                    muted: true
                                    text: latestWorld ? (latestWorld.last_played_str || qsTr("Singleplayer World")) : qsTr("Launch to create your first world")
                                    elide: Text.ElideRight
                                }
                            }

                            // Right: Play / Launch Pill Button
                            Rectangle {
                                id: continueWorldBtn
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: contBtnRow.implicitWidth + 24
                                height: 38
                                radius: 19
                                color: contBtnMouse.pressed
                                    ? Qt.darker(Theme.primary, 1.15)
                                    : (contBtnMouse.containsMouse ? Qt.lighter(Theme.primary, 1.1) : Theme.primary)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                MouseArea {
                                    id: contBtnMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    enabled: !page.launching && !!currentInstance
                                    onClicked: {
                                        if (currentInstance && currentInstance.id) {
                                            AppController.selectInstance(currentInstance.id)
                                            AppController.launchInstance(currentInstance.id)
                                            if (typeof window !== "undefined" && typeof window.openInstanceLogs === "function") {
                                                window.openInstanceLogs(currentInstance.id)
                                            }
                                        }
                                    }
                                }

                                Row {
                                    id: contBtnRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 13; height: 13
                                        path: page.launching ? Icons.refresh : Icons.play
                                        color: Theme.primaryContent
                                    }

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "caption"
                                        font.bold: true
                                        text: page.launching ? qsTr("Starting…") : (latestWorld ? qsTr("Play World") : qsTr("Launch"))
                                        color: Theme.primaryContent
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ============================================================
    // CONTEXT MENU: INSTANCE MORE ACTIONS ("...")
    // ============================================================
    InstanceContextMenu {
        id: contextMenu
        onPlayRequested: function(id) {
            AppController.selectInstance(id)
            AppController.launchInstance(id)
            if (typeof window !== "undefined" && typeof window.openInstanceLogs === "function") {
                window.openInstanceLogs(id)
            }
        }
        onOpenFolderRequested: function(id) {
            AppController.openInstanceFolder(id)
        }
        onDuplicateRequested: function(id) {
            AppController.duplicateInstance(id)
        }
        onViewInstanceRequested: function(id) {
            AppController.selectInstance(id)
            AppController.currentPage = "instances"
        }
    }

    // ============================================================
    // MODALS: CREATE INSTANCE WIZARDS
    // ============================================================
    CreateInstanceWizardModal {
        id: createWizardModal
        onCustomSetupRequested: {
            createModal.open()
        }
        onBrowseRequested: function(q) {
            if (typeof window !== "undefined") {
                window.page = "explore"
            }
        }
    }

    CreateInstanceModal {
        id: createModal
        onCreated: function(id) {
            AppController.refreshInstances()
            page.selectedInstanceId = id
        }
    }

    // ============================================================
    // MODAL: BANNER PICKER DIALOG
    // ============================================================
    Item {
        id: bannerDialog
        anchors.fill: parent
        z: 1000
        visible: false

        function open() { visible = true }
        function close() { visible = false }

        readonly property bool shouldAutoOpen: typeof window !== "undefined" && window.page === "home-banner"
        onShouldAutoOpenChanged: if (shouldAutoOpen) open()

        Component.onCompleted: {
            if (shouldAutoOpen) open()
        }

        readonly property var bannersList: {
            try {
                return JSON.parse(AppController.wallpapersJson || "[]")
            } catch(e) {
                return []
            }
        }

        readonly property string activeBanner: {
            return (typeof Preferences !== "undefined" && Preferences.homepageWallpaper)
                ? Preferences.homepageWallpaper
                : "cherry_rainbow.jpg"
        }

        // Scrim
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.65)
            opacity: bannerDialog.visible ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            MouseArea {
                anchors.fill: parent
                onClicked: bannerDialog.close()
            }
        }

        // Dialog Card
        Rectangle {
            id: dialogCard
            width: Math.min(parent.width - 48, 860)
            height: Math.min(parent.height - 60, 620)
            anchors.centerIn: parent
            radius: Theme.graphite ? 0 : (Theme.fluent ? 8 : 18)
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.cardBorder

            MouseArea {
                anchors.fill: parent
                // Absorb click events from closing scrim
            }

            Column {
                anchors.fill: parent
                anchors.margins: 24
                spacing: 16

                // Header Row
                RowLayout {
                    width: parent.width

                    Column {
                        Layout.fillWidth: true
                        spacing: 4

                        Txt {
                            role: "title"
                            font.pixelSize: 20
                            font.bold: true
                            text: qsTr("Choose Banner")
                        }

                        Txt {
                            role: "bodySmall"
                            muted: true
                            text: qsTr("Select an authentic Minecraft shader banner for your home stage")
                        }
                    }

                    IconButton {
                        iconPath: Icons.close
                        iconSize: 16
                        onClicked: bannerDialog.close()
                    }
                }

                // Grid View of Banners (with custom thin scrollbar)
                GridView {
                    id: bannerGrid
                    width: parent.width
                    height: parent.height - 76
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    cellWidth: Math.floor((width - 8) / (width > 600 ? 3 : 2))
                    cellHeight: 164
                    model: bannerDialog.bannersList

                    ScrollBar.vertical: ScrollBar {
                        id: bannerVScroll
                        width: 8
                        rightPadding: 2
                        policy: ScrollBar.AsNeeded
                        minimumSize: height > 36 ? (36 / height) : 0.08
                        contentItem: Rectangle {
                            implicitWidth: 6
                            implicitHeight: 36
                            radius: 3
                            color: bannerVScroll.pressed ? Theme.primary : (bannerVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }
                        background: Item {}
                    }

                    delegate: Item {
                        width: bannerGrid.cellWidth
                        height: bannerGrid.cellHeight

                        readonly property bool isSelected: bannerDialog.activeBanner === modelData.file

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 6
                            radius: 12
                            color: isSelected ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.15) : Theme.surfaceContainerHigh
                            border.width: isSelected ? 2 : (itemMouse.containsMouse ? 1 : 0)
                            border.color: isSelected ? Theme.primary : Theme.cardBorder

                            // Banner thumbnail preview
                            RoundedImage {
                                id: thumbImg
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: 4
                                height: parent.height - 40
                                radius: 8
                                source: modelData.source
                                fillMode: Image.PreserveAspectCrop
                            }

                            // Title bar at bottom
                            RowLayout {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.margins: 8
                                height: 30

                                Txt {
                                    Layout.fillWidth: true
                                    role: "caption"
                                    font.bold: isSelected
                                    text: modelData.name
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    visible: isSelected
                                    width: 18; height: 18; radius: 9
                                    color: Theme.primary

                                    Icon {
                                        anchors.centerIn: parent
                                        width: 12; height: 12
                                        path: Icons.check
                                        color: Theme.primaryContent
                                    }
                                }
                            }

                            MouseArea {
                                id: itemMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (typeof Preferences !== "undefined") {
                                        Preferences.homepageWallpaper = modelData.file
                                    }
                                    bannerDialog.close()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
