// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import app.nectar

// Nectar First-Run Setup & Onboarding Wizard
// Steps:
// 0. Welcome to Nectar
// 1. Customize Theme & Appearance
// 2. Choose Your Account (Online / Offline)
// 3. Instances Directory (Default / Custom)
// 4. Game & Memory Settings
// 5. Ready to Play!
FocusScope {
    id: wizard
    focus: true

    property bool active: true
    signal completed()
    signal openGuideRequested()

    readonly property int totalSteps: 6
    property int step: Math.max(0, Math.min(totalSteps - 1, Preferences.walkthroughStep))

    onStepChanged: {
        if (Preferences.walkthroughStep !== step)
            Preferences.walkthroughStep = step
        if (bodyFlick)
            bodyFlick.contentY = 0
    }

    readonly property var stepTitles: [
        qsTr("Welcome to Nectar"),
        qsTr("Customize Appearance"),
        qsTr("Choose Your Account"),
        qsTr("Instances Directory"),
        qsTr("Game & Memory Settings"),
        qsTr("Ready to Play!")
    ]

    readonly property var stepSubtitles: [
        qsTr("The modern, fast, and customizable Minecraft launcher. Let's get everything set up in a few quick steps."),
        qsTr("Choose how Nectar looks and feels on your desktop with dynamic Material You themes."),
        qsTr("Sign in with your official Microsoft account or create an offline profile to jump right in."),
        qsTr("Choose where your Minecraft instances, modpacks, and game data will be stored."),
        qsTr("Allocate memory and fine-tune your Minecraft launch preferences."),
        qsTr("Everything is ready! You can always change any of these settings later.")
    ]

    FolderDialog {
        id: instanceFolderPicker
        title: qsTr("Select Instances Directory")
        currentFolder: Preferences.gameDirectory.length > 0 ? ("file://" + Preferences.gameDirectory) : ""
        onAccepted: {
            var urlStr = selectedFolder.toString()
            var cleanPath = urlStr
            if (cleanPath.startsWith("file:///")) {
                cleanPath = Qt.platform.os === "windows" ? cleanPath.substring(8) : cleanPath.substring(7)
            } else if (cleanPath.startsWith("file://")) {
                cleanPath = cleanPath.substring(7)
            }
            Preferences.gameDirectory = cleanPath
        }
    }

    function goNext() {
        if (step === 2) {
            // If on account step and offline username typed but not yet saved, save it
            if (offlineUsernameInput.text.trim().length > 0 && AppController.activeAccountName.length === 0) {
                AppController.addOfflineAccount(offlineUsernameInput.text.trim())
            }
        }
        if (step < totalSteps - 1) {
            step = step + 1
        } else {
            finishWizard()
        }
    }

    function goBack() {
        if (step > 0)
            step = step - 1
    }

    function finishWizard() {
        Preferences.walkthroughCompleted = true
        wizard.completed()
    }

    // Main layout
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 36
        anchors.rightMargin: 36
        anchors.bottomMargin: 28
        anchors.topMargin: 52
        spacing: 20

        // Top bar: Step indicators & Skip button
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Step Indicator Dots
            Row {
                spacing: 8
                Layout.alignment: Qt.AlignVCenter
                Repeater {
                    model: wizard.totalSteps
                    Rectangle {
                        width: index === wizard.step ? 24 : 8
                        height: 8
                        radius: 4
                        color: index <= wizard.step ? Theme.primary : Theme.surfaceContainerHighest
                        Behavior on width { NumberAnimation { duration: Theme.fadeFast; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: Theme.fadeFast } }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Skip Setup Button
            Button {
                variant: "text"
                size: "sm"
                text: qsTr("Skip Setup")
                visible: wizard.step < wizard.totalSteps - 1
                onClicked: wizard.finishWizard()
            }
        }

        // Header: Title & Subtitle with smooth fade animation
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            Txt {
                Layout.fillWidth: true
                text: wizard.stepTitles[wizard.step]
                role: "headline"
                size: 24
                weight: 700
            }

            Txt {
                Layout.fillWidth: true
                text: wizard.stepSubtitles[wizard.step]
                role: "body"
                color: Theme.surfaceContentVariant
                wrapMode: Text.WordWrap
            }
        }

        // Scrollable Body Content
        Flickable {
            id: bodyFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: currentItem ? currentItem.implicitHeight + 20 : 400
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Behavior on contentHeight {
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }

            readonly property Item currentItem: {
                switch (wizard.step) {
                    case 0: return step0Layout
                    case 1: return step1Layout
                    case 2: return step2Layout
                    case 3: return step3Layout
                    case 4: return step4Layout
                    case 5: return step5Layout
                    default: return step0Layout
                }
            }

            // Animated Horizontal Sliding Carousel Track
            Item {
                id: slidesTrack
                width: bodyFlick.width * wizard.totalSteps
                height: bodyFlick.contentHeight
                x: -wizard.step * bodyFlick.width

                Behavior on x {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                }

                // ============================================================
                // STEP 0: WELCOME
                // ============================================================
                Item {
                    id: step0Wrapper
                    x: 0 * bodyFlick.width
                    width: bodyFlick.width
                    height: step0Layout.implicitHeight
                    opacity: wizard.step === 0 ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    ColumnLayout {
                        id: step0Layout
                        width: parent.width
                        spacing: 20

                        Card {
                            Layout.fillWidth: true
                            padding: 24

                            ColumnLayout {
                                width: parent.width
                                spacing: 16

                                RowLayout {
                                    spacing: 16
                                    Rectangle {
                                        width: 56; height: 56
                                        radius: 16
                                        color: Theme.primaryContainer
                                        Icon {
                                            anchors.centerIn: parent
                                            width: 32; height: 32
                                            path: Icons.sparkle
                                            color: Theme.primaryContainerContent
                                        }
                                    }
                                    ColumnLayout {
                                        spacing: 4
                                        Txt {
                                            text: qsTr("Welcome to Nectar")
                                            role: "title"
                                            size: 18
                                        }
                                        Txt {
                                            text: qsTr("Next-gen Minecraft launcher built with Rust & Qt Quick")
                                            role: "caption"
                                            color: Theme.surfaceContentVariant
                                        }
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                ColumnLayout {
                                    spacing: 12
                                    RowLayout {
                                        spacing: 12
                                        Icon { path: Icons.palette; width: 18; height: 18; color: Theme.primary }
                                        Txt { text: qsTr("Dynamic wallpaper-based colors and glass themes"); role: "body" }
                                    }
                                    RowLayout {
                                        spacing: 12
                                        Icon { path: Icons.person; width: 18; height: 18; color: Theme.primary }
                                        Txt { text: qsTr("Support for official Microsoft & Offline player accounts"); role: "body" }
                                    }
                                    RowLayout {
                                        spacing: 12
                                        Icon { path: Icons.bolt; width: 18; height: 18; color: Theme.primary }
                                        Txt { text: qsTr("CurseForge & Modrinth support with optimized Java launching"); role: "body" }
                                    }
                                }
                            }
                        }
                    }
                }

                // ============================================================
                // STEP 1: APPEARANCE & THEME
                // ============================================================
                Item {
                    id: step1Wrapper
                    x: 1 * bodyFlick.width
                    width: bodyFlick.width
                    height: step1Layout.implicitHeight
                    opacity: wizard.step === 1 ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    ColumnLayout {
                        id: step1Layout
                        width: parent.width
                        spacing: 16

                        Card {
                            Layout.fillWidth: true
                            padding: 20

                            ColumnLayout {
                                width: parent.width
                                spacing: 14

                                // Theme Selector
                                ListRow {
                                    Layout.fillWidth: true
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
                                        onPicked: (val) => Preferences.theme = val
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                // Mode Selector
                                ListRow {
                                    Layout.fillWidth: true
                                    iconPath: Icons.moon
                                    title: qsTr("Color Mode")
                                    Segmented {
                                        options: [
                                            { value: "system", label: qsTr("System") },
                                            { value: "light", label: qsTr("Light") },
                                            { value: "dark", label: qsTr("Dark") }
                                        ]
                                        value: Preferences.colorMode
                                        onPicked: (val) => Preferences.colorMode = val
                                    }
                                }

                                Divider {
                                    Layout.fillWidth: true
                                    visible: accentColorRow.visible || hiveMotionRow.visible || graphiteOledRow.visible
                                }

                                // Accent Color / Seed Selector (Bloom & Glass only)
                                ListRow {
                                    id: accentColorRow
                                    Layout.fillWidth: true
                                    visible: Preferences.theme !== "hive" && Preferences.theme !== "graphite"
                                    iconPath: Icons.sparkle
                                    title: qsTr("Accent Color")
                                    description: qsTr("Dynamic desktop wallpaper palette or preset accent color.")
                                    Row {
                                        spacing: 8

                                        // Wallpaper swatch
                                        Rectangle {
                                            id: wallpaperSwatch
                                            readonly property bool selected: Preferences.seed === "wallpaper"
                                            readonly property var wallpaperPalette: Theme.wallpaperSeed
                                                ? Theme.wallpaperSeed[Theme.dark ? "dark" : "light"]
                                                : null
                                            width: 28; height: 28; radius: 14
                                            color: wallpaperPalette ? wallpaperPalette.primary : (Tokens.data.themes.bloom.seeds["honey"] ? Tokens.data.themes.bloom.seeds["honey"][Theme.dark ? "dark" : "light"].primary : Theme.surfaceContainerHighest)
                                            border.width: selected ? 2 : 0
                                            border.color: Theme.primary

                                            Icon {
                                                anchors.centerIn: parent
                                                width: 14; height: 14
                                                path: Icons.sparkle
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

                                        // Preset seeds
                                        Repeater {
                                            model: Object.keys(Tokens.data.themes.bloom.seeds)
                                            delegate: Rectangle {
                                                id: swatch
                                                required property string modelData
                                                readonly property bool selected: Preferences.seed === modelData
                                                width: 28; height: 28; radius: 14
                                                color: Tokens.data.themes.bloom.seeds[modelData].seed
                                                border.width: selected ? 2 : 0
                                                border.color: Theme.primary

                                                Icon {
                                                    anchors.centerIn: parent
                                                    width: 14; height: 14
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

                                // Hive Honeycomb Motion Row (Hive only)
                                ListRow {
                                    id: hiveMotionRow
                                    Layout.fillWidth: true
                                    visible: Preferences.theme === "hive"
                                    iconPath: Icons.bolt
                                    title: qsTr("Honeycomb Motion")
                                    description: qsTr("Gently animates and breathes the honeycomb cells in the background.")
                                    Toggle {
                                        checked: Preferences.combMotion
                                        onToggled: (on) => Preferences.combMotion = on
                                    }
                                }

                                // Graphite OLED Row (Monochrome high contrast)
                                ListRow {
                                    id: graphiteOledRow
                                    Layout.fillWidth: true
                                    visible: Preferences.theme === "graphite"
                                    iconPath: Icons.moon
                                    title: qsTr("Pure Black (OLED)")
                                    description: qsTr("Pitch-black #000000 surfaces for OLED and AMOLED screens.")
                                    Segmented {
                                        options: [
                                            { value: "standard", label: qsTr("Standard") },
                                            { value: "oled", label: qsTr("OLED") }
                                        ]
                                        value: Preferences.amoled ? "oled" : "standard"
                                        onPicked: (val) => Preferences.amoled = (val === "oled")
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                // Window Controls Style
                                ListRow {
                                    Layout.fillWidth: true
                                    iconPath: Icons.desktop
                                    title: qsTr("Window Controls")
                                    description: qsTr("Modrinth-style circular buttons or classic titlebar.")
                                    Segmented {
                                        options: [
                                            { value: "modern", label: qsTr("Modern") },
                                            { value: "classic", label: qsTr("Classic") }
                                        ]
                                        value: Preferences.windowControlsStyle
                                        onPicked: (val) => Preferences.windowControlsStyle = val
                                    }
                                }
                            }
                        }
                    }
                }

                // ============================================================
                // STEP 2: CHOOSE ACCOUNT
                // ============================================================
                Item {
                    id: step2Wrapper
                    x: 2 * bodyFlick.width
                    width: bodyFlick.width
                    height: step2Layout.implicitHeight
                    opacity: wizard.step === 2 ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    ColumnLayout {
                        id: step2Layout
                        width: parent.width
                        spacing: 16

                        property string accountMode: "offline" // "offline" or "online"

                        Card {
                            Layout.fillWidth: true
                            padding: 20

                            ColumnLayout {
                                width: parent.width
                                spacing: 16

                                // Account Mode Picker - compact width matching its content
                                Segmented {
                                    Layout.alignment: Qt.AlignLeft
                                    options: [
                                        { value: "offline", label: qsTr("Offline Profile") },
                                        { value: "online", label: qsTr("Microsoft (Online)") }
                                    ]
                                    value: step2Layout.accountMode
                                    onPicked: (val) => step2Layout.accountMode = val
                                }

                                Divider { Layout.fillWidth: true }

                                // Offline Account Form
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 14
                                    visible: step2Layout.accountMode === "offline"

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Txt {
                                            text: qsTr("Player Username")
                                            role: "label"
                                            weight: 600
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 12

                                            Avatar {
                                                id: offlineAvatar
                                                width: 42; height: 42
                                                name: offlineUsernameInput.text.trim().length > 0 ? offlineUsernameInput.text.trim() : "Player"
                                                imageSource: offlineUsernameInput.text.trim().length > 0
                                                    ? "https://minotar.net/helm/" + offlineUsernameInput.text.trim() + "/64.png"
                                                    : ""
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                height: 42
                                                radius: Theme.radiusSm
                                                color: Theme.surfaceContainerHighest
                                                border.width: offlineUsernameInput.activeFocus ? 2 : 1
                                                border.color: offlineUsernameInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                                TextInput {
                                                    id: offlineUsernameInput
                                                    anchors.fill: parent
                                                    anchors.margins: 10
                                                    font.pixelSize: 14
                                                    color: Theme.surfaceContent
                                                    text: AppController.activeAccountName.length > 0 ? AppController.activeAccountName : "Steve"
                                                    selectByMouse: true
                                                    verticalAlignment: TextInput.AlignVCenter
                                                }
                                            }
                                        }
                                    }

                                    Txt {
                                        text: qsTr("Offline accounts let you play local worlds and offline servers without signing into Microsoft.")
                                        role: "caption"
                                        color: Theme.surfaceContentVariant
                                    }

                                    Button {
                                        variant: "tonal"
                                        text: qsTr("Save Profile")
                                        iconPath: Icons.check
                                        onClicked: {
                                            if (offlineUsernameInput.text.trim().length > 0) {
                                                AppController.addOfflineAccount(offlineUsernameInput.text.trim())
                                            }
                                        }
                                    }
                                }

                                // Microsoft Account Form
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 14
                                    visible: step2Layout.accountMode === "online"

                                    RowLayout {
                                        spacing: 16
                                        Rectangle {
                                            width: 48; height: 48
                                            radius: 12
                                            color: Theme.primaryContainer
                                            Icon {
                                                anchors.centerIn: parent
                                                width: 24; height: 24
                                                path: Icons.lock
                                                color: Theme.primaryContainerContent
                                            }
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Txt { text: qsTr("Official Microsoft Account"); role: "title" }
                                            Txt {
                                                text: qsTr("Sign in with Microsoft OAuth to access official multiplayer servers and your skins.")
                                                role: "caption"
                                                color: Theme.surfaceContentVariant
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }

                                    Button {
                                        visible: !AppController.deviceAuthPending
                                        variant: "fill"
                                        text: qsTr("Sign In with Microsoft")
                                        iconPath: Icons.openExternal
                                        onClicked: {
                                            var url = AppController.loginMicrosoft()
                                            if (url && url.length > 0) {
                                                Qt.openUrlExternally(url)
                                            }
                                        }
                                    }

                                    // Device Code Display
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 12
                                        visible: AppController.deviceAuthPending && AppController.deviceAuthUserCode.length > 0

                                        Txt {
                                            text: qsTr("Enter this code in your browser at microsoft.com/link:")
                                            role: "label"
                                            color: Theme.surfaceContentVariant
                                        }

                                        CodeDigits {
                                            code: AppController.deviceAuthUserCode
                                        }

                                        RowLayout {
                                            spacing: 10
                                            Button {
                                                id: copyCodeBtn
                                                variant: "tonal"
                                                text: copyTimer.running ? qsTr("Copied!") : qsTr("Copy Code")
                                                iconPath: copyTimer.running ? Icons.check : Icons.copy
                                                onClicked: {
                                                    AppController.copyToClipboard(AppController.deviceAuthUserCode)
                                                    copyTimer.restart()
                                                    AppController.toast(qsTr("Code copied to clipboard!"))
                                                }
                                                Timer {
                                                    id: copyTimer
                                                    interval: 2000
                                                }
                                            }
                                            Button {
                                                variant: "tonal"
                                                text: qsTr("Open Browser")
                                                iconPath: Icons.openExternal
                                                onClicked: Qt.openUrlExternally(AppController.deviceAuthUrl.length > 0 ? AppController.deviceAuthUrl : "https://microsoft.com/link")
                                            }
                                            Button {
                                                variant: "text"
                                                text: qsTr("Cancel")
                                                onClicked: AppController.cancelMicrosoftLogin()
                                            }
                                        }
                                    }

                                    // Live auth status indicator
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 44
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        visible: AppController.authStatus.length > 0 && AppController.authStatus !== "idle"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10

                                            Icon {
                                                path: Icons.sparkle
                                                width: 16; height: 16
                                                color: Theme.primary
                                            }

                                            Txt {
                                                Layout.fillWidth: true
                                                text: AppController.authStatus
                                                role: "label"
                                                size: 13
                                                color: Theme.surfaceContent
                                            }
                                        }
                                    }

                                    // Connected account badge if logged in
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 52
                                        radius: Theme.radiusSm
                                        color: Theme.primaryContainer
                                        visible: AppController.activeAccountKind === "microsoft" && AppController.activeAccountName.length > 0

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 12

                                            Avatar {
                                                width: 32; height: 32
                                                name: AppController.activeAccountName
                                                imageSource: AppController.activeAccountAvatar
                                            }

                                            ColumnLayout {
                                                spacing: 2
                                                Txt {
                                                    text: AppController.activeAccountName
                                                    role: "label"
                                                    weight: 700
                                                    color: Theme.primaryContainerContent
                                                }
                                                Txt {
                                                    text: qsTr("Connected via Microsoft OAuth")
                                                    role: "caption"
                                                    color: Theme.primaryContainerContent
                                                }
                                            }

                                            Item { Layout.fillWidth: true }

                                            Icon {
                                                path: Icons.check
                                                width: 20; height: 20
                                                color: Theme.primaryContainerContent
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ============================================================
                // STEP 3: INSTANCES DIRECTORY
                // ============================================================
                Item {
                    id: step3Wrapper
                    x: 3 * bodyFlick.width
                    width: bodyFlick.width
                    height: step3Layout.implicitHeight
                    opacity: wizard.step === 3 ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    ColumnLayout {
                        id: step3Layout
                        width: parent.width
                        spacing: 16

                        property string dirMode: (Preferences.gameDirectory.length > 0 && Preferences.gameDirectory !== Preferences.defaultGameDirectory) ? "custom" : "default"

                        Card {
                            Layout.fillWidth: true
                            padding: 20

                            ColumnLayout {
                                width: parent.width
                                spacing: 16

                                // Choice: Default vs Custom location
                                Segmented {
                                    Layout.alignment: Qt.AlignLeft
                                    options: [
                                        { value: "default", label: qsTr("Default Location") },
                                        { value: "custom", label: qsTr("Custom Location") }
                                    ]
                                    value: step3Layout.dirMode
                                    onPicked: (val) => {
                                        step3Layout.dirMode = val
                                        if (val === "default") {
                                            Preferences.gameDirectory = Preferences.defaultGameDirectory
                                        }
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                // Default Location View
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 14
                                    visible: step3Layout.dirMode === "default"

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 16

                                        Rectangle {
                                            width: 56; height: 56
                                            radius: 16
                                            color: Theme.primaryContainer
                                            Icon {
                                                anchors.centerIn: parent
                                                width: 32; height: 32
                                                path: Icons.folder
                                                color: Theme.primaryContainerContent
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Txt {
                                                text: qsTr("Recommended Standard Location")
                                                role: "title"
                                                size: 16
                                                weight: 600
                                            }

                                            Txt {
                                                text: qsTr("Instances, worlds, modpacks, and shaders will be kept in your standard application directory.")
                                                role: "caption"
                                                color: Theme.surfaceContentVariant
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }

                                    // Path display card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 46
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        border.width: 1
                                        border.color: Theme.cardBorder

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10

                                            Icon {
                                                path: Icons.folder
                                                width: 18; height: 18
                                                color: Theme.primary
                                            }

                                            Txt {
                                                Layout.fillWidth: true
                                                text: Preferences.defaultGameDirectory
                                                role: "body"
                                                weight: 600
                                                color: Theme.surfaceContent
                                                elide: Text.ElideMiddle
                                            }
                                        }
                                    }
                                }

                                // Custom Location View
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 14
                                    visible: step3Layout.dirMode === "custom"

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 16

                                        Rectangle {
                                            width: 56; height: 56
                                            radius: 16
                                            color: Theme.secondaryContainer
                                            Icon {
                                                anchors.centerIn: parent
                                                width: 32; height: 32
                                                path: Icons.folder
                                                color: Theme.secondaryContainerContent
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 4

                                            Txt {
                                                text: qsTr("Choose Custom Folder")
                                                role: "title"
                                                size: 16
                                                weight: 600
                                            }

                                            Txt {
                                                text: qsTr("Select an existing directory or another drive (e.g. dedicated games SSD) for storage.")
                                                role: "caption"
                                                color: Theme.surfaceContentVariant
                                                wrapMode: Text.WordWrap
                                            }
                                        }
                                    }

                                    // Path input field + Browse button
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 10

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 44
                                            radius: Theme.radiusSm
                                            color: Theme.surfaceContainerHighest
                                            border.width: customDirInput.activeFocus ? 2 : 1
                                            border.color: customDirInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 10
                                                spacing: 10

                                                Icon {
                                                    path: Icons.folder
                                                    width: 18; height: 18
                                                    color: customDirInput.activeFocus ? Theme.primary : Theme.surfaceContentVariant
                                                }

                                                TextInput {
                                                    id: customDirInput
                                                    Layout.fillWidth: true
                                                    text: Preferences.gameDirectory
                                                    font.pixelSize: 13
                                                    color: Theme.surfaceContent
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    selectByMouse: true
                                                    onTextEdited: {
                                                        Preferences.gameDirectory = text.trim()
                                                    }
                                                }
                                            }
                                        }

                                        Button {
                                            variant: "tonal"
                                            text: qsTr("Browse...")
                                            iconPath: Icons.folder
                                            onClicked: instanceFolderPicker.open()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ============================================================
                // STEP 4: GAME SETTINGS & RAM
                // ============================================================
                Item {
                    id: step4Wrapper
                    x: 4 * bodyFlick.width
                    width: bodyFlick.width
                    height: step4Layout.implicitHeight
                    opacity: wizard.step === 4 ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    ColumnLayout {
                        id: step4Layout
                        width: parent.width
                        spacing: 16

                        Card {
                            Layout.fillWidth: true
                            padding: 20

                            ColumnLayout {
                                width: parent.width
                                spacing: 14

                                // RAM Allocation Row
                                ListRow {
                                    Layout.fillWidth: true
                                    iconPath: Icons.bolt
                                    title: qsTr("Maximum Memory (RAM)")
                                    description: qsTr("Memory allocated for Minecraft launch and modpack performance.")

                                    RowLayout {
                                        spacing: 12

                                        ValueSlider {
                                            id: wizardRamSlider
                                            width: 175
                                            from: 2048
                                            to: {
                                                var totalGb = AppController.deviceTotalRamGb > 0 ? AppController.deviceTotalRamGb : 16.0
                                                return Math.max(4096, Math.floor(totalGb * 2) * 512)
                                            }
                                            step: 512 // 0.5 GB step
                                            value: Math.max(from, Math.min(to, Preferences.allocatedRamMb))
                                            onMoved: (val) => {
                                                Preferences.allocatedRamMb = val
                                                if (!ramNumInput.activeFocus) {
                                                    ramNumInput.text = (val / 1024).toFixed(1)
                                                }
                                            }
                                        }

                                        // Unified RAM badge & direct input: displays "6.0 / 11.3 GB"
                                        Rectangle {
                                            id: ramPill
                                            height: 32
                                            width: ramPillRow.implicitWidth + 20
                                            radius: Theme.radiusSm
                                            color: ramNumInput.activeFocus ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                                            border.width: ramNumInput.activeFocus ? 2 : 1
                                            border.color: ramNumInput.activeFocus ? Theme.primary : Theme.cardBorder

                                            RowLayout {
                                                id: ramPillRow
                                                anchors.centerIn: parent
                                                spacing: 2

                                                TextInput {
                                                    id: ramNumInput
                                                    text: (Preferences.allocatedRamMb / 1024).toFixed(1)
                                                    font.pixelSize: 13
                                                    font.bold: true
                                                    color: Theme.primary
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    horizontalAlignment: TextInput.AlignRight
                                                    selectByMouse: true
                                                    Layout.preferredWidth: Math.max(26, contentWidth + 2)
                                                    Layout.alignment: Qt.AlignVCenter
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
                                                        text = (Preferences.allocatedRamMb / 1024).toFixed(1)
                                                    }
                                                    Keys.onReturnPressed: {
                                                        ramNumInput.focus = false
                                                    }
                                                }

                                                Txt {
                                                    text: " / " + (AppController.deviceTotalRamGb > 0 ? AppController.deviceTotalRamGb.toFixed(1) + " GB" : "16.0 GB")
                                                    role: "caption"
                                                    weight: 600
                                                    color: Theme.surfaceContentVariant
                                                }
                                            }

                                            HoverHandler { cursorShape: Qt.IBeamCursor }
                                            TapHandler {
                                                onTapped: {
                                                    ramNumInput.forceActiveFocus()
                                                    ramNumInput.selectAll()
                                                }
                                            }
                                        }
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                // Discord RPC Toggle
                                ListRow {
                                    Layout.fillWidth: true
                                    iconPath: Icons.sparkle
                                    title: qsTr("Discord Rich Presence")
                                    description: qsTr("Show your current Minecraft status and instance details on Discord.")
                                    Toggle {
                                        checked: Preferences.discordRpc
                                        onToggled: (on) => Preferences.discordRpc = on
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                // Hide on Launch Toggle
                                ListRow {
                                    Layout.fillWidth: true
                                    iconPath: Icons.mirror
                                    title: qsTr("Hide Launcher on Game Start")
                                    description: qsTr("Minimizes or hides Nectar when Minecraft is running to save background memory.")
                                    Toggle {
                                        checked: Preferences.hideOnLaunch
                                        onToggled: (on) => Preferences.hideOnLaunch = on
                                    }
                                }
                            }
                        }
                    }
                }

                // ============================================================
                // STEP 5: READY TO PLAY!
                // ============================================================
                Item {
                    id: step5Wrapper
                    x: 5 * bodyFlick.width
                    width: bodyFlick.width
                    height: step5Layout.implicitHeight
                    opacity: wizard.step === 5 ? 1.0 : 0.0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    ColumnLayout {
                        id: step5Layout
                        width: parent.width
                        spacing: 16

                        Card {
                            Layout.fillWidth: true
                            padding: 24

                            ColumnLayout {
                                width: parent.width
                                spacing: 16

                                RowLayout {
                                    spacing: 16
                                    Rectangle {
                                        width: 56; height: 56
                                        radius: 28
                                        color: Theme.primary
                                        Icon {
                                            anchors.centerIn: parent
                                            width: 28; height: 28
                                            path: Icons.check
                                            color: "white"
                                        }
                                    }
                                    ColumnLayout {
                                        spacing: 4
                                        Txt {
                                            text: qsTr("Setup Complete!")
                                            role: "title"
                                            size: 20
                                            weight: 700
                                        }
                                        Txt {
                                            text: qsTr("Nectar is configured and ready for your Minecraft adventures.")
                                            role: "caption"
                                            color: Theme.surfaceContentVariant
                                        }
                                    }
                                }

                                Divider { Layout.fillWidth: true }

                                // Summary cards (Account, Instances Location, RAM)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 10

                                    // Account Card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 64
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10
                                            Avatar {
                                                width: 36; height: 36
                                                name: AppController.activeAccountName.length > 0 ? AppController.activeAccountName : "Steve"
                                                imageSource: AppController.activeAccountAvatar.length > 0
                                                    ? AppController.activeAccountAvatar
                                                    : "https://minotar.net/helm/" + (AppController.activeAccountName.length > 0 ? AppController.activeAccountName : "Steve") + "/64.png"
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Txt {
                                                    text: AppController.activeAccountName.length > 0 ? AppController.activeAccountName : "Steve"
                                                    role: "label"
                                                    weight: 600
                                                    elide: Text.ElideRight
                                                }
                                                Txt {
                                                    text: AppController.activeAccountKind === "microsoft" ? qsTr("Microsoft Account") : qsTr("Offline Profile")
                                                    role: "caption"
                                                    color: Theme.surfaceContentVariant
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }

                                    // Instances Location Card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 64
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10
                                            Icon { path: Icons.folder; width: 22; height: 22; color: Theme.primary }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Txt {
                                                    text: qsTr("Instances")
                                                    role: "label"
                                                    weight: 600
                                                }
                                                Txt {
                                                    Layout.fillWidth: true
                                                    text: Preferences.gameDirectory.length > 0 ? Preferences.gameDirectory : Preferences.defaultGameDirectory
                                                    role: "caption"
                                                    color: Theme.surfaceContentVariant
                                                    elide: Text.ElideMiddle
                                                }
                                            }
                                        }
                                    }

                                    // Memory Card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 64
                                        radius: Theme.radiusSm
                                        color: Theme.surfaceContainerHighest
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.margins: 10
                                            spacing: 10
                                            Icon { path: Icons.bolt; width: 22; height: 22; color: Theme.primary }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Txt {
                                                    text: qsTr("%1 GB RAM").arg((Preferences.allocatedRamMb / 1024).toFixed(Preferences.allocatedRamMb % 1024 === 0 ? 0 : 1))
                                                    role: "label"
                                                    weight: 600
                                                }
                                                Txt {
                                                    text: qsTr("Allocated of %1").arg(AppController.deviceTotalRamDisplay)
                                                    role: "caption"
                                                    color: Theme.surfaceContentVariant
                                                    elide: Text.ElideRight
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

        // Bottom Navigation Bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Button {
                text: qsTr("Back")
                iconPath: Icons.back
                variant: "tonal"
                size: "md"
                visible: wizard.step > 0
                onClicked: wizard.goBack()
            }

            Item { Layout.fillWidth: true }

            Button {
                text: wizard.step === wizard.totalSteps - 1
                    ? qsTr("Launch Nectar")
                    : (wizard.step === 0 ? qsTr("Get Started") : qsTr("Next"))
                iconPath: wizard.step === wizard.totalSteps - 1 ? Icons.play : Icons.chevronRight
                variant: "fill"
                size: "md"
                onClicked: wizard.goNext()
            }
        }
    }
}
