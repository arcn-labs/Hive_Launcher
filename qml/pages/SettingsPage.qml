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

    // ---- Left Category Rail (Wide layout) ----
    Rectangle {
        id: categoryRail
        visible: page.wideLayout
        x: Theme.contentPadding
        y: Theme.contentPadding
        width: 220
        height: parent.height - Theme.contentPadding * 2
        color: "transparent"

        Column {
            width: parent.width
            spacing: 4

            Repeater {
                model: page.categories
                delegate: Rectangle {
                    id: categoryItem
                    required property var modelData
                    readonly property bool selected: page.currentSection === modelData.id
                    width: categoryRail.width
                    height: 44
                    radius: Theme.radiusMd
                    color: selected ? Theme.primaryContainer : (hoverHandler.hovered ? Theme.surfaceContainerHighest : "transparent")

                    Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18; height: 18
                            path: categoryItem.modelData.icon
                            color: categoryItem.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                        }

                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            role: "title"
                            size: 14
                            text: categoryItem.modelData.title
                            color: categoryItem.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                        }
                    }

                    HoverHandler { id: hoverHandler; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: page.currentSection = categoryItem.modelData.id }
                }
            }
        }
    }

    // ---- Compact Tab Bar (Narrow layout) ----
    Item {
        id: compactCategoryBar
        visible: !page.wideLayout
        x: Theme.contentPadding
        y: Theme.contentPadding
        width: parent.width - Theme.contentPadding * 2
        height: 38

        Flickable {
            anchors.fill: parent
            contentWidth: compactTabsRow.width
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            Row {
                id: compactTabsRow
                spacing: 8
                Repeater {
                    model: page.categories
                    delegate: Chip {
                        required property var modelData
                        text: modelData.title
                        iconPath: modelData.icon
                        selected: page.currentSection === modelData.id
                        interactive: true
                        onClicked: page.currentSection = modelData.id
                    }
                }
            }
        }
    }

    // ---- Right Content Pane ----
    Flickable {
        id: contentFlickable
        x: page.wideLayout ? (categoryRail.x + categoryRail.width + 24) : 0
        y: page.wideLayout ? 0 : (compactCategoryBar.y + compactCategoryBar.height + 12)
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
                            stackBelow: true
                            iconPath: Icons.colorSwatch
                            title: qsTr("Color")

                            Column {
                                id: colorControl
                                width: Math.max(swatchesRow.implicitWidth, phonePillsRow.implicitWidth)
                                spacing: 8

                                Row {
                                    id: swatchesRow
                                    anchors.right: colorRow.stackTrailing ? undefined : parent.right
                                    spacing: 8

                                    // Wallpaper swatch
                                    Rectangle {
                                        id: wallpaperSwatch
                                        readonly property bool selected: Preferences.seed === "wallpaper"
                                        readonly property var wallpaperPalette: Theme.wallpaperSeed
                                            ? Theme.wallpaperSeed[Theme.dark ? "dark" : "light"]
                                            : (Tokens.data.themes.bloom.seeds["honey"] ? Tokens.data.themes.bloom.seeds["honey"][Theme.dark ? "dark" : "light"] : null)
                                        width: 28; height: 28; radius: 14
                                        activeFocusOnTab: true
                                        color: wallpaperPalette ? wallpaperPalette.primary : Theme.surfaceContainerHighest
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
                                        TapHandler { onTapped: Preferences.seed = "wallpaper" }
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

                                Row {
                                    id: phonePillsRow
                                    anchors.right: colorRow.stackTrailing ? undefined : parent.right
                                    spacing: 8

                                    // Media artwork pill
                                    Rectangle {
                                        id: artworkSeedPill
                                        readonly property bool selected: Preferences.seed === "artwork"
                                        height: 28
                                        width: artworkSeedRow.implicitWidth + 18
                                        radius: 14
                                        color: selected ? Theme.primaryContainer : (artworkHover.hovered ? Theme.surfaceContainerHigh : "transparent")
                                        border.width: 1
                                        border.color: selected ? Theme.primary : Theme.cardBorder

                                        Row {
                                            id: artworkSeedRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Icon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 13; height: 13
                                                path: Icons.music
                                                color: artworkSeedPill.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                                            }
                                            Txt {
                                                anchors.verticalCenter: parent.verticalCenter
                                                role: "caption"
                                                weight: artworkSeedPill.selected ? 600 : 400
                                                text: qsTr("Media artwork")
                                                color: artworkSeedPill.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                                            }
                                        }
                                        HoverHandler { id: artworkHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: Preferences.seed = "artwork" }
                                    }

                                    // Wallpaper colors pill
                                    Rectangle {
                                        id: wallpaperColorsPill
                                        readonly property bool selected: Preferences.seed === "wallpaper"
                                        height: 28
                                        width: wallpaperColorsRow.implicitWidth + 18
                                        radius: 14
                                        color: selected ? Theme.primaryContainer : (wallHover.hovered ? Theme.surfaceContainerHigh : "transparent")
                                        border.width: 1
                                        border.color: selected ? Theme.primary : Theme.cardBorder

                                        Row {
                                            id: wallpaperColorsRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Icon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 13; height: 13
                                                path: Icons.sparkle
                                                color: wallpaperColorsPill.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                                            }
                                            Txt {
                                                anchors.verticalCenter: parent.verticalCenter
                                                role: "caption"
                                                weight: wallpaperColorsPill.selected ? 600 : 400
                                                text: qsTr("My phone's colors")
                                                color: wallpaperColorsPill.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                                            }
                                        }
                                        HoverHandler { id: wallHover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: Preferences.seed = "wallpaper" }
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
                            description: qsTr("Allocated RAM for running Minecraft instances.")

                            ValueSlider {
                                width: 220
                                from: 2
                                to: 16
                                step: 1
                                value: 6
                                label: qsTr("Max RAM")
                                valueText: qsTr("%1 GB").arg(value)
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
                                checked: true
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
                                checked: false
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
