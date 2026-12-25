// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import app.hive

// Settings: Two-pane categorized layout for Appearance, Minecraft & Java, General, and About.
Item {
    id: page
    property bool active: true
    property string currentSection: "appearance"
    property var managedJavas: []
    property var javaInstallingMap: ({})
    property var javaProgressMap: ({})
    property var javaStatusMap: ({})
    activeFocusOnTab: true

    function refreshManagedJavas() {
        try {
            managedJavas = JSON.parse(AppController.getManagedJavas() || "[]")
        } catch(e) {
            managedJavas = []
        }
    }

    function managedJavaFor(major) {
        for (var i = 0; i < managedJavas.length; i++) {
            if (managedJavas[i].major === major) return managedJavas[i]
        }
        return null
    }

    Component.onCompleted: refreshManagedJavas()

    Connections {
        target: AppController
        function onJavaInstallProgress(major, progress, status) {
            var pNext = Object.assign({}, page.javaProgressMap)
            pNext[major] = progress
            page.javaProgressMap = pNext
            var sNext = Object.assign({}, page.javaStatusMap)
            sNext[major] = status
            page.javaStatusMap = sNext
        }
        function onJavaInstallFinished(major, success, message) {
            var next = Object.assign({}, page.javaInstallingMap)
            delete next[major]
            page.javaInstallingMap = next
            var pNext = Object.assign({}, page.javaProgressMap)
            delete pNext[major]
            page.javaProgressMap = pNext
            var sNext = Object.assign({}, page.javaStatusMap)
            delete sNext[major]
            page.javaStatusMap = sNext
            page.refreshManagedJavas()
        }
    }

    TapHandler {
        onTapped: page.forceActiveFocus()
    }

    readonly property bool wideLayout: page.width >= 680

    readonly property var categories: [
        { id: "appearance", title: qsTr("Appearance"), icon: Icons.palette, subtitle: qsTr("Theme, mode & colors") },
        { id: "minecraft", title: qsTr("Minecraft"), icon: Icons.sparkle, subtitle: qsTr("Java runtime, RAM & flags") },
        { id: "general", title: qsTr("General"), icon: Icons.settings, subtitle: qsTr("Directories & launcher behavior") },
        { id: "about", title: qsTr("About Hive Launcher"), icon: Icons.info, subtitle: qsTr("Version & credits") }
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

        ScrollBar.vertical: ScrollBar {
            id: settingsFlickScroll
            width: 8
            rightPadding: 2
            policy: ScrollBar.AsNeeded
            minimumSize: height > 36 ? (36 / height) : 0.08
            contentItem: Rectangle {
                implicitWidth: 6
                implicitHeight: 36
                radius: 3
                color: settingsFlickScroll.pressed ? Theme.primary : (settingsFlickScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                Behavior on color { ColorAnimation { duration: 100 } }
            }
            background: Item {}
        }

        TapHandler {
            onTapped: page.forceActiveFocus()
        }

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
                        spacing: 12

                        // Maximum RAM
                        ListRow {
                            width: parent.width
                            iconPath: Icons.bolt
                            title: qsTr("Default Memory Allocation (RAM)")
                            description: qsTr("Allocated RAM for running Minecraft instances (%1 GB).").arg(((Preferences.allocatedRamMb || 6144) / 1024).toFixed(1))

                            Row {
                                spacing: 12

                                ValueSlider {
                                    id: settingsRamSlider
                                    width: 175
                                    anchors.verticalCenter: parent.verticalCenter
                                    from: 2048
                                    to: {
                                        var totalGb = AppController.deviceTotalRamGb > 0 ? AppController.deviceTotalRamGb : 16.0
                                        return Math.max(4096, Math.floor(totalGb * 2) * 512)
                                    }
                                    step: 512 // 0.5 GB step
                                    value: Math.max(from, Math.min(to, Preferences.allocatedRamMb || 6144))
                                    label: qsTr("Max RAM")
                                    valueText: qsTr("%1 GB").arg((value / 1024).toFixed(1))
                                    onMoved: (val) => {
                                        Preferences.allocatedRamMb = val
                                        if (!settingsRamInput.activeFocus) {
                                            settingsRamInput.text = (val / 1024).toFixed(1)
                                        }
                                    }
                                }

                                // Unified RAM badge & direct input: displays "6.0 / 11.3 GB"
                                Rectangle {
                                    id: settingsRamPill
                                    height: 32
                                    width: settingsRamPillRow.implicitWidth + 20
                                    radius: Theme.radiusSm
                                    color: settingsRamInput.activeFocus ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                    border.width: settingsRamInput.activeFocus ? 2 : 1
                                    border.color: settingsRamInput.activeFocus ? Theme.primary : Theme.cardBorder
                                    anchors.verticalCenter: parent.verticalCenter

                                    Row {
                                        id: settingsRamPillRow
                                        anchors.centerIn: parent
                                        spacing: 2

                                        TextInput {
                                            id: settingsRamInput
                                            text: ((Preferences.allocatedRamMb || 6144) / 1024).toFixed(1)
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
                                                    var maxAllowed = AppController.deviceTotalRamGb > 0 ? AppController.deviceTotalRamGb : 64.0
                                                    var clamped = Math.min(val, maxAllowed)
                                                    Preferences.allocatedRamMb = Math.round(clamped * 1024)
                                                }
                                            }
                                            onEditingFinished: {
                                                var val = parseFloat(text)
                                                if (!isNaN(val) && val >= 1.0) {
                                                    var maxAllowed = AppController.deviceTotalRamGb > 0 ? AppController.deviceTotalRamGb : 64.0
                                                    var clamped = Math.min(val, maxAllowed)
                                                    Preferences.allocatedRamMb = Math.round(clamped * 1024)
                                                }
                                                text = ((Preferences.allocatedRamMb || 6144) / 1024).toFixed(1)
                                            }
                                            onActiveFocusChanged: {
                                                if (!activeFocus) deselect()
                                            }
                                            Keys.onReturnPressed: page.forceActiveFocus()
                                            Keys.onEnterPressed: page.forceActiveFocus()
                                            Keys.onEscapePressed: page.forceActiveFocus()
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
                                            settingsRamInput.forceActiveFocus()
                                            settingsRamInput.selectAll()
                                        }
                                    }
                                }
                            }
                        }

                        Divider { width: parent.width }

                        // Managed Java Runtimes (Prism-style, isolated from system Java)
                        Column {
                            width: parent.width
                            spacing: 10

                            ListRow {
                                width: parent.width
                                iconPath: Icons.coffee
                                title: qsTr("Hive-Managed Java Runtimes")
                                description: qsTr("Download isolated Eclipse Temurin JREs so Hive never depends on system Java.")

                                Button {
                                    variant: "tonal"
                                    size: "sm"
                                    iconPath: Icons.folder
                                    text: qsTr("Open Folder")
                                    onClicked: AppController.openManagedJavaFolder()
                                }
                            }

                            Repeater {
                                model: [
                                    { major: 25, label: "Java 25 (Temurin)", hint: qsTr("Minecraft 26.x+") },
                                    { major: 21, label: "Java 21 (Temurin)", hint: qsTr("Minecraft 1.20.5 – 1.21.x") },
                                    { major: 17, label: "Java 17 (Temurin)", hint: qsTr("Minecraft 1.17 – 1.20.4") },
                                    { major: 8,  label: "Java 8 (Temurin)",  hint: qsTr("Minecraft 1.16.5 and older") }
                                ]

                                delegate: Rectangle {
                                    readonly property var installed: page.managedJavaFor(modelData.major)
                                    readonly property bool busy: !!page.javaInstallingMap[modelData.major]
                                    readonly property real dlProg: page.javaProgressMap[modelData.major] || 0
                                    readonly property string dlStatus: page.javaStatusMap[modelData.major] || qsTr("Downloading from Adoptium…")
                                    width: parent.width
                                    height: busy ? 68 : 54
                                    radius: Theme.radiusSm
                                    color: Theme.surfaceContainerHighest
                                    border.width: 1
                                    border.color: installed ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.45) : Theme.outlineVariant

                                    Row {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 12
                                        anchors.top: parent.top
                                        anchors.topMargin: busy ? 10 : 12
                                        spacing: 10

                                        Rectangle {
                                            width: 8; height: 8; radius: 4
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: installed ? "#22C55E" : (busy ? Theme.primary : Theme.outlineVariant)
                                        }

                                        Column {
                                            spacing: 1
                                            Txt {
                                                role: "bodySmall"
                                                font.bold: true
                                                text: modelData.label
                                                color: Theme.surfaceContent
                                            }
                                            Txt {
                                                role: "caption"
                                                color: Theme.surfaceContentVariant
                                                text: installed
                                                    ? (modelData.hint + " • " + qsTr("Installed"))
                                                    : (busy ? dlStatus : modelData.hint)
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: busy
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.bottom: parent.bottom
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        anchors.bottomMargin: 8
                                        height: 5
                                        radius: 2.5
                                        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.18)

                                        Rectangle {
                                            height: parent.height
                                            radius: 2.5
                                            width: Math.max(8, parent.width * Math.max(0, Math.min(1, dlProg)))
                                            color: Theme.primary
                                            Behavior on width { NumberAnimation { duration: 120 } }
                                        }
                                    }

                                    Row {
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 6

                                        Button {
                                            visible: !installed
                                            enabled: !busy
                                            variant: "fill"
                                            size: "sm"
                                            text: busy ? qsTr("Installing…") : qsTr("Download")
                                            onClicked: {
                                                var next = Object.assign({}, page.javaInstallingMap)
                                                next[modelData.major] = true
                                                page.javaInstallingMap = next
                                                AppController.installManagedJava(modelData.major)
                                            }
                                        }

                                        Button {
                                            visible: !!installed
                                            enabled: !busy
                                            variant: "tonal"
                                            size: "sm"
                                            text: qsTr("Remove")
                                            onClicked: AppController.removeManagedJava(modelData.major)
                                        }
                                    }
                                }
                            }
                        }

                        Divider { width: parent.width }

                        // Java Runtime
                        Column {
                            width: parent.width
                            spacing: 6

                            ListRow {
                                width: parent.width
                                iconPath: Icons.coffee
                                title: qsTr("Global Java Runtime Path")
                                description: Preferences.javaPath ? Preferences.javaPath : qsTr("System default Java (Auto-detected per MC version)")

                                Button {
                                    variant: "tonal"
                                    size: "sm"
                                    text: Preferences.javaPath ? qsTr("Reset to Default") : qsTr("Set Custom Path")
                                    onClicked: {
                                        if (Preferences.javaPath) {
                                            Preferences.javaPath = ""
                                        } else {
                                            javaGlobalInput.forceActiveFocus()
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: javaGlobalInput.activeFocus ? 2 : 1
                                border.color: javaGlobalInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                clip: true

                                TextInput {
                                    id: javaGlobalInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    clip: true
                                    font.pixelSize: 13
                                    color: Theme.surfaceContent
                                    selectByMouse: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: Preferences.javaPath || ""
                                    onTextChanged: Preferences.javaPath = text
                                    onActiveFocusChanged: {
                                        if (!activeFocus) deselect()
                                    }
                                    Keys.onReturnPressed: page.forceActiveFocus()
                                    Keys.onEnterPressed: page.forceActiveFocus()
                                    Keys.onEscapePressed: page.forceActiveFocus()

                                    Text {
                                        anchors.fill: parent
                                        text: qsTr("e.g. /usr/bin/java or C:\\Program Files\\Java\\jdk-21\\bin\\javaw.exe")
                                        color: Theme.surfaceContentVariant
                                        opacity: 0.5
                                        font: parent.font
                                        verticalAlignment: Text.AlignVCenter
                                        visible: !parent.text && !parent.activeFocus
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        Divider { width: parent.width }

                        // Window Resolution
                        ListRow {
                            width: parent.width
                            iconPath: Icons.window
                            title: qsTr("Default Game Window")
                            description: Preferences.forceFullscreen ? qsTr("Launch games in fullscreen") : qsTr("Launch resolution: %1×%2").arg(Preferences.gameWidth || 1920).arg(Preferences.gameHeight || 1080)

                            Segmented {
                                options: [
                                    { value: "720p", label: qsTr("720p") },
                                    { value: "1080p", label: qsTr("1080p") },
                                    { value: "1440p", label: qsTr("1440p") },
                                    { value: "fullscreen", label: qsTr("Fullscreen") }
                                ]
                                value: Preferences.forceFullscreen ? "fullscreen" : (Preferences.gameWidth === 2560 ? "1440p" : (Preferences.gameWidth === 1280 ? "720p" : "1080p"))
                                onPicked: (val) => {
                                    if (val === "fullscreen") {
                                        Preferences.forceFullscreen = true
                                    } else {
                                        Preferences.forceFullscreen = false
                                        if (val === "720p") { Preferences.gameWidth = 1280; Preferences.gameHeight = 720 }
                                        else if (val === "1440p") { Preferences.gameWidth = 2560; Preferences.gameHeight = 1440 }
                                        else { Preferences.gameWidth = 1920; Preferences.gameHeight = 1080 }
                                    }
                                }
                            }
                        }

                        Divider { width: parent.width }

                        // Global JVM Arguments & Presets
                        Column {
                            width: parent.width
                            spacing: 8

                            Item {
                                width: parent.width
                                height: 32

                                Row {
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        path: Icons.terminal
                                        width: 18; height: 18
                                        color: Theme.surfaceContent
                                    }

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "label"
                                        size: 14
                                        text: qsTr("Global JVM Arguments")
                                    }
                                }

                                Row {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "caption"
                                        color: Theme.surfaceContentVariant
                                        text: qsTr("Presets:")
                                    }

                                    Chip {
                                        text: qsTr("G1GC (Default)")
                                        interactive: true
                                        onClicked: {
                                            Preferences.jvmArgs = "-XX:+UseG1GC -XX:+ParallelRefProcEnabled"
                                            jvmGlobalInput.cursorPosition = 0
                                            jvmGlobalInput.deselect()
                                            page.forceActiveFocus()
                                        }
                                    }

                                    Chip {
                                        text: qsTr("Aikar's Flags")
                                        interactive: true
                                        onClicked: {
                                            Preferences.jvmArgs = "-XX:+UseG1GC -XX:+ParallelRefProcEnabled -XX:MaxGCPauseMillis=200 -XX:+UnlockExperimentalVMOptions -XX:+DisableExplicitGC -XX:+AlwaysPreTouch -XX:G1NewSizePercent=30 -XX:G1MaxNewSizePercent=40 -XX:G1ReservePercent=20 -XX:InitiatingHeapOccupancyPercent=15 -XX:SurvivorRatio=32"
                                            jvmGlobalInput.cursorPosition = 0
                                            jvmGlobalInput.deselect()
                                            page.forceActiveFocus()
                                        }
                                    }

                                    Chip {
                                        text: qsTr("ZGC (Low Latency)")
                                        interactive: true
                                        onClicked: {
                                            Preferences.jvmArgs = "-XX:+UseZGC -XX:+ZGenerational"
                                            jvmGlobalInput.cursorPosition = 0
                                            jvmGlobalInput.deselect()
                                            page.forceActiveFocus()
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 40
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: jvmGlobalInput.activeFocus ? 2 : 1
                                border.color: jvmGlobalInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                clip: true

                                TextInput {
                                    id: jvmGlobalInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    clip: true
                                    font.pixelSize: 12
                                    color: Theme.surfaceContent
                                    selectByMouse: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: Preferences.jvmArgs || "-XX:+UseG1GC -XX:+ParallelRefProcEnabled"
                                    onTextChanged: Preferences.jvmArgs = text
                                    onActiveFocusChanged: {
                                        if (!activeFocus) deselect()
                                    }
                                    Keys.onReturnPressed: page.forceActiveFocus()
                                    Keys.onEnterPressed: page.forceActiveFocus()
                                    Keys.onEscapePressed: page.forceActiveFocus()
                                }
                            }
                        }

                        Divider { width: parent.width }

                        // Launch Wrapper (gamemoderun / mangohud)
                        Column {
                            width: parent.width
                            spacing: 6

                            ListRow {
                                width: parent.width
                                iconPath: Icons.sparkle
                                title: qsTr("Game Launch Wrapper (Linux Performance)")
                                description: qsTr("Prefix command for gamemode, MangoHud, or discrete GPU (e.g. gamemoderun, mangohud, prime-run)")
                            }

                            Rectangle {
                                width: parent.width
                                height: 38
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: wrapGlobalInput.activeFocus ? 2 : 1
                                border.color: wrapGlobalInput.activeFocus ? Theme.primary : Theme.outlineVariant
                                clip: true

                                TextInput {
                                    id: wrapGlobalInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    clip: true
                                    font.pixelSize: 13
                                    color: Theme.surfaceContent
                                    selectByMouse: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: Preferences.wrapperCmd || ""
                                    onTextChanged: Preferences.wrapperCmd = text
                                    onActiveFocusChanged: {
                                        if (!activeFocus) deselect()
                                    }
                                    Keys.onReturnPressed: page.forceActiveFocus()
                                    Keys.onEnterPressed: page.forceActiveFocus()
                                    Keys.onEscapePressed: page.forceActiveFocus()

                                    Text {
                                        anchors.fill: parent
                                        text: qsTr("Leave empty or enter e.g. gamemoderun")
                                        color: Theme.surfaceContentVariant
                                        opacity: 0.5
                                        font: parent.font
                                        verticalAlignment: Text.AlignVCenter
                                        visible: !parent.text && !parent.activeFocus
                                        elide: Text.ElideRight
                                    }
                                }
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
                            description: qsTr("~/.local/share/hive/instances")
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
                            description: qsTr("Minimize Hive when Minecraft starts running.")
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
                                    text: "Hive Launcher"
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
                            text: qsTr("Hive is a high-performance native Minecraft launcher built with Rust, CXX-Qt, and Qt 6. Designed and customized by ARC (ItsARCn).")
                        }

                        Row {
                            spacing: 10
                            Button {
                                variant: "tonal"
                                size: "sm"
                                iconPath: Icons.globe
                                text: qsTr("GitHub Repository")
                                onClicked: Qt.openUrlExternally("https://github.com/itsARCn/Hive_Launcher_Launcher")
                            }
                        }
                    }
                }
            }
        }
    }
}
