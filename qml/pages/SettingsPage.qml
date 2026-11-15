// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Dialogs
import app.nectar

// Settings: Two-pane categorized layout for Appearance, Minecraft & Java, General, and About.
Item {
    id: page
    property bool active: true
    property string currentSection: "appearance"

    readonly property bool wideLayout: page.width >= 680

    readonly property var categories: [
        { id: "appearance", title: qsTr("Appearance"), icon: Icons.palette, subtitle: qsTr("Theme, mode & colors") },
        { id: "minecraft", title: qsTr("Minecraft"), icon: Icons.sparkle, subtitle: qsTr("Java runtime, RAM & flags") },
        { id: "general", title: qsTr("General"), icon: Icons.settings, subtitle: qsTr("Directories & launcher behavior") },
        { id: "about", title: qsTr("About Nectar"), icon: Icons.info, subtitle: qsTr("Version & credits") }
    ]

    readonly property var activeCategoryObj: {
        for (let i = 0; i < categories.length; i++) {
            if (categories[i].id === page.currentSection)
                return categories[i]
        }
        return categories[0]
    }

    onCurrentSectionChanged: {
        contentFlickable.contentY = 0
        if (!Theme.reduceMotion) {
            column.opacity = 0.35
            sectionTranslate.y = 5
            Qt.callLater(() => sectionAnim.restart())
        } else {
            column.opacity = 1.0
            sectionTranslate.y = 0
        }
    }

    // ---- Left Category Rail (Wide layout) ----
    Flickable {
        id: categoryRail
        visible: page.wideLayout
        x: Theme.contentPadding
        y: Theme.contentPadding
        width: 232
        height: parent.height - Theme.contentPadding * 2
        contentHeight: railCol.height
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: railCol
            width: parent.width
            spacing: 4
            property string hoveredCategoryId: ""

            Repeater {
                model: page.categories
                delegate: Rectangle {
                    id: navItem
                    required property var modelData
                    readonly property bool selected: page.currentSection === modelData.id
                    readonly property bool isHovered: railCol.hoveredCategoryId === modelData.id && navMouse.containsMouse
                    readonly property color fg: selected && !Theme.fluent
                        ? (Theme.graphite ? Theme.surface : Theme.secondaryContainerContent)
                        : Theme.surfaceContent
                    width: railCol.width
                    height: 42
                    radius: Theme.radiusMd
                    activeFocusOnTab: true
                    color: Theme.fluent
                        ? (navMouse.pressed ? Theme.subtleFillTertiary : (selected || isHovered ? Theme.subtleFillSecondary : "transparent"))
                        : selected
                        ? (Theme.graphite ? Theme.surfaceContent : Theme.secondaryContainer)
                        : (isHovered ? Qt.rgba(Theme.surfaceContent.r, Theme.surfaceContent.g, Theme.surfaceContent.b, Theme.dark ? 0.06 : 0.04) : "transparent")

                    Behavior on color { enabled: !Theme.reduceMotion; ColorAnimation { duration: Theme.fadeFast } }

                    // Fluent: the accent pill of the selected item, as in WinUI's NavigationView.
                    Rectangle {
                        visible: Theme.fluent && navItem.selected
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: navMouse.pressed ? 10 : 16
                        radius: 1.5
                        color: Theme.primary
                    }
                    border.width: Theme.focusVisible(navItem) ? 2 : (Theme.graphite && selected ? 1 : 0)
                    border.color: Theme.focusVisible(navItem) ? Theme.primary : Theme.outlineVariant

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18
                            path: navItem.modelData.icon
                            color: navItem.fg
                            Behavior on color { enabled: !Theme.reduceMotion; ColorAnimation { duration: Theme.fadeFast } }
                        }
                        Txt {
                            width: parent.width - 30
                            anchors.verticalCenter: parent.verticalCenter
                            role: "label"
                            size: 13
                            text: navItem.modelData.title
                            color: navItem.fg
                            elide: Text.ElideRight
                            Behavior on color { enabled: !Theme.reduceMotion; ColorAnimation { duration: Theme.fadeFast } }
                        }
                    }

                    MouseArea {
                        id: navMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: {
                            if (containsMouse)
                                railCol.hoveredCategoryId = navItem.modelData.id
                            else if (railCol.hoveredCategoryId === navItem.modelData.id)
                                railCol.hoveredCategoryId = ""
                        }
                        onClicked: page.currentSection = navItem.modelData.id
                    }
                }
            }
        }
    }

    Rectangle {
        visible: page.wideLayout
        x: categoryRail.x + categoryRail.width + 16
        y: Theme.contentPadding
        width: 1
        height: parent.height - Theme.contentPadding * 2
        color: Theme.outlineVariant
        opacity: 0.6
    }

    // ---- Compact Tab Bar (Narrow layout) ----
    Flickable {
        id: compactCategoryBar
        visible: !page.wideLayout
        x: Theme.contentPadding
        y: 12
        width: parent.width - Theme.contentPadding * 2
        height: 38
        contentWidth: compactRow.width
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Row {
            id: compactRow
            height: parent.height
            spacing: 6
            Repeater {
                model: page.categories
                delegate: Rectangle {
                    id: compactTab
                    required property var modelData
                    readonly property bool selected: page.currentSection === modelData.id
                    readonly property color fg: selected
                        ? (Theme.graphite ? Theme.surface : Theme.secondaryContainerContent)
                        : Theme.surfaceContent
                    height: 34
                    width: compactTabRow.implicitWidth + 22
                    anchors.verticalCenter: parent.verticalCenter
                    radius: Theme.pill(height)
                    color: selected
                        ? (Theme.graphite ? Theme.surfaceContent : Theme.secondaryContainer)
                        : Theme.surfaceContainerHigh
                    border.width: Theme.graphite ? 1 : 0
                    border.color: Theme.outlineVariant
                    Row {
                        id: compactTabRow
                        anchors.centerIn: parent
                        spacing: 6
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 15; height: 15
                            path: compactTab.modelData.icon
                            color: compactTab.fg
                        }
                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            role: "label"
                            size: 12
                            text: compactTab.modelData.title
                            color: compactTab.fg
                        }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: page.currentSection = compactTab.modelData.id }
                }
            }
        }
    }

    // ---- Right Content Pane ----
    Flickable {
        id: contentFlickable
        x: page.wideLayout ? (categoryRail.x + categoryRail.width + 33) : 0
        y: page.wideLayout ? 0 : (compactCategoryBar.y + compactCategoryBar.height + 8)
        width: parent.width - x
        height: parent.height - y
        contentHeight: column.implicitHeight + Theme.contentPadding * 2
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: column
            width: Math.min(680, contentFlickable.width - Theme.contentPadding * 2)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.contentPadding
            spacing: Theme.gutter
            transform: Translate { id: sectionTranslate; y: 0 }

            ParallelAnimation {
                id: sectionAnim
                NumberAnimation {
                    target: column
                    property: "opacity"
                    from: 0.45
                    to: 1.0
                    duration: 120
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: sectionTranslate
                    property: "y"
                    from: 5
                    to: 0
                    duration: 135
                    easing.type: Easing.OutCubic
                }
            }

            // Section Header
            Item {
                width: parent.width
                height: 36
                Txt {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.activeCategoryObj.title
                    role: "headline"
                }
            }

            // ================================================================
            // 1. APPEARANCE SETTINGS
            // ================================================================
            Column {
                visible: page.currentSection === "appearance"
                width: parent.width
                spacing: Theme.gutter

                Card {
                    width: parent.width
                    padding: 16

                    Column {
                        width: parent.width

                        // Theme Selector
                        ListRow {
                            width: parent.width
                            iconPath: Icons.palette
                            title: qsTr("Theme")
                            Segmented {
                                options: [
                                    { value: "bloom", label: qsTr("Bloom") },
                                    { value: "glass", label: qsTr("Glass") },
                                    { value: "hive", label: qsTr("Hive") },
                                    { value: "graphite", label: qsTr("Graphite") }
                                ]
                                value: Preferences.theme
                                onPicked: (value) => Preferences.theme = value
                            }
                        }

                        Divider { width: parent.width }

                        // Mode Selector (System, Light, Dark)
                        ListRow {
                            width: parent.width
                            iconPath: Icons.moon
                            title: qsTr("Mode")
                            Segmented {
                                options: [
                                    { value: "system", label: qsTr("System") },
                                    { value: "light", label: qsTr("Light") },
                                    { value: "dark", label: qsTr("Dark") }
                                ]
                                value: Preferences.colorMode
                                onPicked: (value) => Preferences.colorMode = value
                            }
                        }

                        // Color Palettes (Bloom & Glass)
                        Divider { width: parent.width; visible: !Theme.graphite && !Theme.hive }
                        ListRow {
                            id: colorRow
                            width: parent.width
                            visible: !Theme.graphite && !Theme.hive
                            iconPath: Icons.colorSwatch
                            title: qsTr("Color")

                            Row {
                                id: swatchesRow
                                spacing: 8

                                // Wallpaper swatch
                                Rectangle {
                                    id: wallpaperSwatch
                                    readonly property bool selected: Preferences.seed === "wallpaper"
                                    readonly property var wallpaperPalette: Theme.wallpaperSeed
                                        ? Theme.wallpaperSeed[Theme.dark ? "dark" : "light"]
                                        : null
                                    width: 28; height: 28; radius: 14
                                    activeFocusOnTab: true
                                    color: wallpaperPalette ? wallpaperPalette.primary : (Tokens.data.themes.bloom.seeds["honey"] ? Tokens.data.themes.bloom.seeds["honey"][Theme.dark ? "dark" : "light"].primary : Theme.surfaceContainerHighest)
                                    border.width: selected || Theme.focusVisible(wallpaperSwatch) ? 2 : 0
                                    border.color: Theme.focusVisible(wallpaperSwatch) ? Theme.primary : Theme.surfaceContent

                                    Icon {
                                        anchors.centerIn: parent
                                        width: 14; height: 14
                                        stroke: 2
                                        path: Icons.photo
                                        color: wallpaperSwatch.wallpaperPalette ? wallpaperSwatch.wallpaperPalette.onPrimary : Theme.surfaceContent
                                    }
                                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                                    TapHandler {
                                        onTapped: {
                                            Preferences.seed = "wallpaper"
                                            if (typeof AppController !== "undefined" && AppController.refreshWallpaperColors)
                                                AppController.refreshWallpaperColors()
                                        }
                                    }
                                }

                                // Preset seeds (Black, Honey, Lavender, Ocean, Sage)
                                Repeater {
                                    model: Object.keys(Tokens.data.themes.bloom.seeds)
                                    delegate: Rectangle {
                                        id: swatch
                                        required property string modelData
                                        readonly property bool selected: Preferences.seed === modelData
                                        width: 28; height: 28; radius: 14
                                        activeFocusOnTab: true
                                        color: Tokens.data.themes.bloom.seeds[modelData].seed
                                        border.width: selected || Theme.focusVisible(swatch) ? 2 : 0
                                        border.color: Theme.focusVisible(swatch) ? Theme.primary : Theme.surfaceContent

                                        Icon {
                                            anchors.centerIn: parent
                                            width: 14; height: 14
                                            stroke: 2
                                            path: Icons.check
                                            color: "white"
                                            visible: swatch.selected
                                        }
                                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: Preferences.seed = swatch.modelData }
                                    }
                                }
                            }
                        }

                        // Hive comb motion toggle
                        Divider { width: parent.width; visible: Theme.hive }
                        ListRow {
                            width: parent.width
                            visible: Theme.hive
                            iconPath: Icons.sparkle
                            title: qsTr("Honeycomb Motion")
                            description: qsTr("Gently animates and breathes the honeycomb cells in the background.")
                            Toggle {
                                checked: Preferences.combMotion
                                onToggled: (on) => Preferences.combMotion = on
                            }
                        }

                        // Window Controls Style
                        Divider { width: parent.width }
                        ListRow {
                            width: parent.width
                            iconPath: Icons.desktop
                            title: qsTr("Window Controls")
                            description: qsTr("Choose between modern circular buttons or classic titlebar buttons.")
                            Segmented {
                                options: [
                                    { value: "modern", label: qsTr("Modern") },
                                    { value: "classic", label: qsTr("Classic") }
                                ]
                                value: Preferences.windowControlsStyle
                                onPicked: (value) => Preferences.windowControlsStyle = value
                            }
                        }
                    }
                }
            }

            // ================================================================
            // 2. MINECRAFT SETTINGS
            // ================================================================
            Column {
                visible: page.currentSection === "minecraft"
                width: parent.width
                spacing: Theme.gutter

                Card {
                    width: parent.width
                    padding: 16

                    Column {
                        width: parent.width

                        // Java Runtime
                        ListRow {
                            width: parent.width
                            iconPath: Icons.coffee
                            title: qsTr("Java Runtime")
                            description: qsTr("Eclipse Temurin 21.0.5 64-Bit (Auto-detected)")
                            Button {
                                variant: "tonal"
                                size: "sm"
                                text: qsTr("Change")
                            }
                        }

                        Divider { width: parent.width }

                        // Maximum RAM
                        ListRow {
                            width: parent.width
                            iconPath: Icons.bolt
                            title: qsTr("Maximum Memory (RAM)")
                            description: qsTr("Allocated RAM for running Minecraft instances (%1 GB).").arg(settingsRamSlider.value)

                            ValueSlider {
                                id: settingsRamSlider
                                width: 220
                                from: 2
                                to: 16
                                step: 1
                                value: Math.max(2, Math.min(16, Math.round(Preferences.allocatedRamMb / 1024)))
                                label: qsTr("Max RAM")
                                valueText: qsTr("%1 GB").arg(value)
                                onMoved: (v) => {
                                    Preferences.allocatedRamMb = v * 1024
                                }
                            }
                        }

                        Divider { width: parent.width }

                        // Window Resolution
                        ListRow {
                            width: parent.width
                            iconPath: Icons.window
                            title: qsTr("Game Window Resolution")
                            description: qsTr("Launch resolution for Minecraft windows.")
                            Segmented {
                                options: [
                                    { value: "native", label: qsTr("1080p") },
                                    { value: "1440p", label: qsTr("1440p") },
                                    { value: "fullscreen", label: qsTr("Fullscreen") }
                                ]
                                value: "native"
                            }
                        }
                    }
                }
            }

            // ================================================================
            // 3. GENERAL SETTINGS
            // ================================================================
            Column {
                visible: page.currentSection === "general"
                width: parent.width
                spacing: Theme.gutter

                Card {
                    width: parent.width
                    padding: 16

                    Column {
                        width: parent.width

                        // Instances Directory
                        ListRow {
                            width: parent.width
                            iconPath: Icons.folder
                            title: qsTr("Instances Directory")
                            description: qsTr("~/.local/share/nectar/instances")
                            Button {
                                variant: "tonal"
                                size: "sm"
                                text: qsTr("Browse")
                            }
                        }

                        Divider { width: parent.width }

                        // Discord Presence
                        ListRow {
                            width: parent.width
                            iconPath: Icons.sparkle
                            title: qsTr("Discord Rich Presence")
                            description: qsTr("Display current Minecraft version and instance on your Discord profile.")
                            Toggle {
                                checked: Preferences.discordRpc
                                onToggled: (on) => {
                                    Preferences.discordRpc = on
                                }
                            }
                        }

                        Divider { width: parent.width }

                        // Close launcher on launch
                        ListRow {
                            width: parent.width
                            iconPath: Icons.play
                            title: qsTr("Hide on game launch")
                            description: qsTr("Minimize Nectar when Minecraft starts running.")
                            Toggle {
                                checked: Preferences.hideOnLaunch
                                onToggled: (on) => {
                                    Preferences.hideOnLaunch = on
                                }
                            }
                        }
                    }
                }
            }

            // ================================================================
            // 4. ABOUT SECTION
            // ================================================================
            Column {
                visible: page.currentSection === "about"
                width: parent.width
                spacing: Theme.gutter

                Card {
                    width: parent.width
                    padding: 24

                    Column {
                        width: parent.width
                        spacing: 16

                        Row {
                            spacing: 16
                            Rectangle {
                                width: 48; height: 48; radius: Theme.radiusMd
                                color: Theme.primary
                                Icon {
                                    anchors.centerIn: parent
                                    width: 28; height: 28
                                    path: Icons.mark
                                    color: Theme.primaryContent
                                }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Txt {
                                    role: "headline"
                                    text: "Nectar"
                                }
                                Txt {
                                    role: "bodySmall"
                                    muted: true
                                    text: qsTr("Modern Minecraft Launcher • v0.1.0")
                                }
                            }
                        }

                        Divider { width: parent.width }

                        Txt {
                            width: parent.width
                            role: "body"
                            muted: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Nectar is a high-performance native Minecraft launcher built with Rust, CXX-Qt, and Qt 6. Designed and customized by ARC (ItsARCn).")
                        }

                        Row {
                            spacing: 10
                            Button {
                                variant: "tonal"
                                size: "sm"
                                iconPath: Icons.globe
                                text: qsTr("GitHub Repository")
                                onClicked: Qt.openUrlExternally("https://github.com/ItsARCn/Nectar")
                            }
                        }
                    }
                }
            }
        }
    }
}
