// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import app.hive

// The main window: navigation rail, title bar and pages. Before any device
// is paired it shows the welcome (pairing) screen instead.
NativeWindow {
    id: window
    visible: true

    onCloseRequested: {
        window.saveWindowState()
        Qt.quit()
    }

    readonly property bool showWalkthrough: AppController.status === "ready" && !Preferences.walkthroughCompleted
    readonly property bool welcome: AppController.status !== "ready" || showWalkthrough
    property string page: AppController.currentPage.length > 0 ? AppController.currentPage : "home"
    property string pendingSettingsSection: ""
    property bool pendingCreateInstance: false
    property string pendingExploreInstanceId: ""
    property string pendingOpenInstanceId: ""
    property int pendingOpenInstanceTab: 0

    function openCreateInstance() {
        window.page = "instances"
        if (pageLoader.item && typeof pageLoader.item.openCreateModal === "function") {
            pageLoader.item.openCreateModal()
        } else {
            window.pendingCreateInstance = true
        }
    }

    function openInstanceLogs(instanceId) {
        if (!instanceId || instanceId.length === 0) return
        window.pendingOpenInstanceId = instanceId
        window.pendingOpenInstanceTab = 4
        window.page = "instances"
        if (instancesPageLoader.item && typeof instancesPageLoader.item.openInstanceDetail === "function") {
            instancesPageLoader.item.openInstanceDetail(instanceId, 4)
            window.pendingOpenInstanceId = ""
        }
    }

    function openExploreForInstance(instanceId) {
        window.page = "explore"
        if (explorePageLoader.item && typeof explorePageLoader.item.selectInstanceForBrowse === "function") {
            explorePageLoader.item.selectInstanceForBrowse(instanceId)
            window.pendingExploreInstanceId = ""
        } else {
            window.pendingExploreInstanceId = instanceId
        }
    }
    onPageChanged: if (AppController.currentPage !== page) AppController.currentPage = page
    Connections {
        target: AppController
        function onCurrentPageChanged() {
            if (AppController.currentPage.length > 0 && window.page !== AppController.currentPage)
                window.page = AppController.currentPage
        }
        function onHighlightTargetChanged() {
            const targetId = AppController.highlightTarget
            if (!targetId || targetId.length === 0)
                return
            if (targetId.indexOf("__size__:") === 0) {
                const dims = targetId.substring("__size__:".length).split("x")
                if (dims.length === 2) {
                    window.width = parseInt(dims[0], 10)
                    window.height = parseInt(dims[1], 10)
                }
                AppController.clearHighlight()
                return
            }
            if (targetId.indexOf("__grab__:") === 0) {
                const outPath = targetId.substring("__grab__:".length)
                AppController.clearHighlight()
                if (outPath.length > 0) {
                    window.grabToFile(outPath)
                }
                return
            }
            window.applyHighlightNavigation(targetId)
        }
    }
    Timer {
        id: highlightClearTimer
        interval: 2000
        onTriggered: AppController.clearHighlight()
    }
    function applyHighlightNavigation(targetId) {
        if (!targetId || targetId.length === 0)
            return
        highlightClearTimer.restart()
        if (targetId === "doctor:open") {
            AppController.runDoctor()
            return
        }
        if (targetId.indexOf("settings:") === 0) {
            const parts = targetId.split(":")
            const section = parts.length > 1 ? parts[1] : "connection"
            window.pendingSettingsSection = section
            window.page = "settings"
            if (pageLoader.item && "currentSection" in pageLoader.item) {
                pageLoader.item.currentSection = section
                window.pendingSettingsSection = ""
            }
            return
        }
        if (targetId.indexOf("messages:") === 0) {
            window.page = "messages"
            return
        }
        if (targetId.indexOf("calls:") === 0) {
            window.page = "calls"
            return
        }
        if (targetId.indexOf("photos:") === 0) {
            window.page = "photos"
            return
        }
        if (targetId.indexOf("deck:") === 0) {
            window.page = "deck"
            return
        }
        if (targetId.indexOf("apps:") === 0) {
            window.page = "apps"
            return
        }
        if (targetId.indexOf("timeline:") === 0) {
            window.page = "timeline"
            return
        }
        window.page = "home"
    }
    function navigateAndHighlight(targetId) {
        if (!targetId || targetId.length === 0)
            return
        AppController.triggerHighlight(targetId)
        window.applyHighlightNavigation(targetId)
    }
    readonly property int currentDeviceIndex: DeviceList.count > 0
        ? Math.min(Math.max(0, AppController.currentDevice), DeviceList.count - 1) : 0
    readonly property string currentDeviceId: DeviceList.count > 0
        ? DeviceList.deviceIdAt(currentDeviceIndex) : ""
    readonly property string currentDeviceName: DeviceList.count > 0
        ? DeviceList.deviceNameAt(currentDeviceIndex) : ""

    minimumWidth: Theme.layout.minWindow[0]
    minimumHeight: Theme.layout.minWindow[1]
    property string normalScreen: Preferences.windowScreen
    property int normalWidth: Math.max(minimumWidth, Preferences.windowWidth > 0 ? Preferences.windowWidth : 1120)
    property int normalHeight: Math.max(minimumHeight, Preferences.windowHeight > 0 ? Preferences.windowHeight : 740)
    property int normalX: Preferences.windowX
    property int normalY: Preferences.windowY
    property bool hasNormalPosition: Preferences.hasWindowPosition
    property bool restoringGeometry: true

    width: normalWidth
    height: normalHeight
    title: "Hive Launcher"

    function screenKey(s) {
        if (!s) return ""
        const parts = [s.manufacturer || "", s.model || "", s.serialNumber || ""].filter(function(p) { return p.length > 0 })
        if (parts.length > 0) return parts.join(":")
        return s.name || ""
    }

    function findScreen(ident) {
        const screens = Qt.application.screens
        if (!ident || ident.length === 0 || !screens || screens.length === 0) return null
        for (let i = 0; i < screens.length; ++i) {
            const s = screens[i]
            if (screenKey(s) === ident || s.name === ident) {
                return s
            }
        }
        return null
    }

    function primaryScreen() {
        const screens = Qt.application.screens
        if (screens && screens.length > 0) return screens[0]
        return window.screen ? window.screen : null
    }

    function screenOriginX(s) {
        return (s && s.virtualX !== undefined) ? s.virtualX : 0
    }

    function screenOriginY(s) {
        return (s && s.virtualY !== undefined) ? s.virtualY : 0
    }

    // A screen's own size. Its desktopAvailable* properties cover the whole
    // virtual desktop, which spans every monitor.
    function screenAvailWidth(s) {
        if (s && s.width > 0) return s.width
        return Screen.width > 0 ? Screen.width : 1920
    }

    function screenAvailHeight(s) {
        if (s && s.height > 0) return s.height
        return Screen.height > 0 ? Screen.height : 1080
    }

    function currentScreen() {
        const screens = Qt.application.screens
        if (screens && screens.length > 0) {
            const cx = window.x + Math.round(window.width / 2)
            const cy = window.y + Math.round(window.height / 2)
            for (let i = 0; i < screens.length; ++i) {
                const s = screens[i]
                const sx = screenOriginX(s)
                const sy = screenOriginY(s)
                const sw = screenAvailWidth(s)
                const sh = screenAvailHeight(s)
                if (cx >= sx && cx < sx + sw && cy >= sy && cy < sy + sh) {
                    return s
                }
            }
        }
        return window.screen ? window.screen : primaryScreen()
    }

    function updateNormalPositionFromWindow() {
        const s = currentScreen()
        const key = screenKey(s)
        if (key.length > 0) {
            normalScreen = key
        }
        normalX = window.x - screenOriginX(s)
        normalY = window.y - screenOriginY(s)
        hasNormalPosition = true
    }

    Timer {
        id: restoreCompleteTimer
        interval: 180
        onTriggered: {
            if (!Preferences.windowMaximized && window.visibility === Window.Windowed) {
                const s = findScreen(window.normalScreen) || primaryScreen()
                const targetGlobalX = screenOriginX(s) + window.normalX
                const targetGlobalY = screenOriginY(s) + window.normalY
                // In case showing changed it (see restoreAndBringToFront).
                if (window.width !== window.normalWidth) window.width = window.normalWidth
                if (window.height !== window.normalHeight) window.height = window.normalHeight
                if (window.hasNormalPosition) {
                    if (window.x !== targetGlobalX) window.x = targetGlobalX
                    if (window.y !== targetGlobalY) window.y = targetGlobalY
                } else if (window.visible) {
                    window.updateNormalPositionFromWindow()
                }
            }
            window.restoringGeometry = false
        }
    }

    Timer {
        id: geometrySaveTimer
        interval: 250
        onTriggered: window.saveWindowState()
    }

    // Note: On Wayland compositors, client-side global window coordinates (x, y) read as 0
    // and setting them is a no-op; only window dimensions, target screen, and maximized state take effect.
    function restoreAndBringToFront() {
        restoringGeometry = true
        const savedScreen = findScreen(Preferences.windowScreen)
        const targetScreen = savedScreen ? savedScreen : primaryScreen()
        const sx = screenOriginX(targetScreen)
        const sy = screenOriginY(targetScreen)
        const availW = screenAvailWidth(targetScreen)
        const availH = screenAvailHeight(targetScreen)

        const desiredW = Math.max(minimumWidth, Preferences.windowWidth > 0 ? Preferences.windowWidth : 1120)
        const desiredH = Math.max(minimumHeight, Preferences.windowHeight > 0 ? Preferences.windowHeight : 740)
        const minW = Math.min(minimumWidth, availW)
        const minH = Math.min(minimumHeight, availH)
        const fittedW = Math.max(minW, Math.min(desiredW, availW))
        const fittedH = Math.max(minH, Math.min(desiredH, availH))

        normalWidth = fittedW
        normalHeight = fittedH
        width = fittedW
        height = fittedH

        const targetKey = screenKey(targetScreen)
        if (targetKey.length > 0) {
            normalScreen = targetKey
        }

        if (savedScreen && Preferences.hasWindowPosition) {
            const maxRelX = Math.max(0, availW - fittedW)
            const maxRelY = Math.max(0, availH - fittedH)
            normalX = Math.max(0, Math.min(Preferences.windowX, maxRelX))
            normalY = Math.max(0, Math.min(Preferences.windowY, maxRelY))
            hasNormalPosition = true
        } else {
            normalX = Math.max(0, Math.round((availW - fittedW) / 2))
            normalY = Math.max(0, Math.round((availH - fittedH) / 2))
            hasNormalPosition = true
        }

        // NativeWindow's QML type doesn't expose `screen`; a position in
        // desktop coordinates puts the window on the right monitor anyway.
        x = sx + normalX
        y = sy + normalY

        bringToFront()
        // Again once shown: a size set before the first show comes out
        // taller by the title bar on Windows. This is also the size
        // un-maximizing returns to.
        width = fittedW
        height = fittedH
        x = sx + normalX
        y = sy + normalY
        if (Preferences.windowMaximized)
            showMaximized()
        restoreCompleteTimer.restart()
    }

    function saveWindowState() {
        geometrySaveTimer.stop()
        if (window.visible && !restoringGeometry) {
            const s = currentScreen()
            const key = screenKey(s)
            if (key.length > 0) {
                normalScreen = key
            }
            if (window.visibility === Window.Windowed
                && window.width >= window.minimumWidth && window.height >= window.minimumHeight) {
                normalX = window.x - screenOriginX(s)
                normalY = window.y - screenOriginY(s)
                hasNormalPosition = true
                normalWidth = Math.max(window.minimumWidth, window.width)
                normalHeight = Math.max(window.minimumHeight, window.height)
            }
        }
        Preferences.saveWindowGeometry(
            normalScreen,
            hasNormalPosition,
            normalX,
            normalY,
            normalWidth,
            normalHeight,
            window.visibility === Window.Maximized
        )
    }

    property bool resizing: resizeSettleTimer.running
    Timer {
        id: resizeSettleTimer
        interval: 140
    }
    onXChanged: if (visible && !restoringGeometry) geometrySaveTimer.restart()
    onYChanged: if (visible && !restoringGeometry) geometrySaveTimer.restart()
    onWidthChanged: {
        if (visible) {
            resizeSettleTimer.restart()
            if (!restoringGeometry)
                geometrySaveTimer.restart()
        }
    }
    onHeightChanged: {
        if (visible) {
            resizeSettleTimer.restart()
            if (!restoringGeometry)
                geometrySaveTimer.restart()
        }
    }
    // QWindow::visibilityChanged is a revisioned signal that NativeWindow's
    // QML type doesn't expose as a handler, so connect to it instead.
    Connections {
        target: window
        function onVisibilityChanged() {
            if (window.visible && !window.restoringGeometry
                && (window.visibility === Window.Windowed || window.visibility === Window.Maximized))
                geometrySaveTimer.restart()
        }
    }

    // Mica/Acrylic is applied by Windows a moment after it's requested. Showing
    // through before it's there reveals the bare desktop (a flash), so the
    // window turns translucent only once the backdrop is in place, and opaque again
    // before it is removed.
    // Hive keeps its own fixed colors, so it never shows the wallpaper through.
    // Windows 10 has no backdrop: the window stays opaque there.
    // Fluent is Mica's own theme, so it always asks for it.
    readonly property bool wantBackdrop: Qt.platform.os === "windows" && systemBackdropSupported
        && (Preferences.backdrop || Theme.glass || Theme.fluent) && !Theme.amoled && !Theme.hive
    property bool micaApplied: false
    property bool micaVisible: false
    backdrop: micaApplied
    acrylic: Theme.glass && !Theme.amoled
    Timer {
        id: micaSettle
        interval: 220
        onTriggered: window.micaVisible = window.wantBackdrop
    }
    Timer {
        id: micaRelease
        interval: Theme.fadeNormal + 60
        onTriggered: window.micaApplied = window.wantBackdrop
    }
    function followBackdrop() {
        if (window.wantBackdrop) {
            micaRelease.stop()
            micaApplied = true
            micaSettle.restart()
        } else {
            micaSettle.stop()
            micaVisible = false
            micaRelease.restart()
        }
    }
    onWantBackdropChanged: followBackdrop()
    Connections {
        target: Preferences
        function onBackdropChanged() { window.followBackdrop() }
    }
    Connections {
        target: window
        function onActiveChanged() {
            if (window.active) {
                AppController.refreshToastsEnabled()
                if (!window.activeFocusItem && window.contentItem)
                    window.contentItem.forceActiveFocus()
            }
        }
        function onActiveFocusItemChanged() {
            if (!window.activeFocusItem && window.contentItem)
                Qt.callLater(() => {
                    if (!window.activeFocusItem && window.contentItem)
                        window.contentItem.forceActiveFocus()
                })
        }
    }
    Component.onCompleted: {
        followBackdrop()
        if (!window.activeFocusItem && window.contentItem)
            window.contentItem.forceActiveFocus()
    }
    darkFrame: Theme.dark
    captionHeight: Theme.topBarHeight

    function openPairing() { window.page = "instances" }

    // Window background: a tinted veil of the theme over Mica/Acrylic (so the
    // theme's seed color is rich and clear), opaque otherwise.
    readonly property color windowSurface: Theme.graphite || Theme.amoled || Theme.hive || Theme.fluent
        ? Theme.surface
        : Qt.tint(
            Theme.surface,
            Qt.rgba(
                Theme.primaryContainer.r,
                Theme.primaryContainer.g,
                Theme.primaryContainer.b,
                Theme.isPhoneSeed ? (Theme.dark ? 0.22 : 0.30) : (Theme.dark ? 0.12 : 0.18)
            )
        )
    Rectangle {
        anchors.fill: parent
        // Fluent: Mica itself, as WinUI apps show it; its solid color without it.
        color: window.micaVisible && !Theme.amoled
            ? Qt.rgba(
                window.windowSurface.r,
                window.windowSurface.g,
                window.windowSurface.b,
                Theme.fluent ? 0 : (Theme.glass ? (Theme.dark ? 0.38 : 0.46) : (Theme.dark ? 0.76 : 0.84))
            )
            : window.windowSurface
        Behavior on color { ColorAnimation { duration: Theme.fadeNormal } }
    }

    // Hive: the living comb behind everything, growing from the logo. It
    // holds its frame while the window isn't in front or is minimized.
    HiveBackdrop {
        id: hiveComb
        anchors.fill: parent
        visible: opacity > 0
        opacity: Theme.hive ? 1 : 0
        Behavior on opacity {
            enabled: !Theme.reduceMotion
            NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
        }
        animate: Theme.combMotion
        ownClock: false
        time: Theme.combTime
        cell: Theme.comb.cell
        frameMs: Theme.comb.frameMs
        breathSeconds: Theme.comb.breathSeconds
        pulseSeconds: Theme.comb.pulseSeconds
        lineColor: Theme.combLine
        glowColor: Theme.combGlow
        // The center of the logo mark in the rail; the comb and its pulses
        // carry across the whole window.
        origin: Qt.point(Theme.railWidth / 2, Theme.topBarHeight / 2)
        reach: 2.4
        pulseReach: 1.05
    }

    // The comb's clock runs while this window is in front and showing Hive.
    Binding {
        target: Theme
        property: "combClockRunning"
        value: window.active && window.visible
               && window.visibility !== Window.Minimized && window.visibility !== Window.Hidden
    }

    // Dynamic native GPU-blurred ambient layer when "Glass" theme mode is active.
    Item {
        id: artworkAmbient
        anchors.fill: parent
        clip: true
        opacity: Theme.ambientBlurActive ? 1.0 : 0.0
        visible: opacity > 0
        Behavior on opacity {
            enabled: !Theme.reduceMotion
            NumberAnimation { duration: 420; easing.type: Easing.OutCubic }
        }

        // Fixed-resolution 256x256 ambient mesh + blur so window resizing never
        // reallocates full-window GPU blur FBOs on every pixel.
        Item {
            id: glassColorMesh
            width: 256
            height: 256
            visible: false
            layer.enabled: glassMeshBlur.visible && window.visible && window.visibility !== Window.Minimized
            layer.textureSize: Qt.size(256, 256)
            layer.smooth: true

            Rectangle {
                width: 174; height: 174; radius: 87
                x: -31; y: -42
                color: Theme.primary
                opacity: Theme.dark ? 0.56 : 0.44
                Behavior on color { ColorAnimation { duration: 480 } }
            }
            Rectangle {
                width: 154; height: 154; radius: 77
                x: 123; y: 56
                color: Theme.primaryContainer
                opacity: Theme.dark ? 0.62 : 0.52
                Behavior on color { ColorAnimation { duration: 480 } }
            }
            Rectangle {
                width: 138; height: 138; radius: 69
                x: 31; y: 128
                color: Theme.secondaryContainer
                opacity: Theme.dark ? 0.54 : 0.46
                Behavior on color { ColorAnimation { duration: 480 } }
            }
            Rectangle {
                width: 108; height: 108; radius: 54
                x: 159; y: -15
                color: Qt.lighter(Theme.primary, 1.35)
                opacity: Theme.dark ? 0.34 : 0.28
                Behavior on color { ColorAnimation { duration: 480 } }
            }
        }

        MultiEffect {
            id: glassMeshBlur
            width: 256
            height: 256
            source: glassColorMesh
            visible: Theme.glass
            autoPaddingEnabled: false
            blurEnabled: true
            blurMax: 48
            blur: 1.0
            saturation: Theme.dark ? 0.42 : 0.30
            transform: Scale {
                xScale: artworkAmbient.width / 256
                yScale: artworkAmbient.height / 256
            }
        }

        // Translucent surface veil so UI cards and typography stay crisp over the blurred backdrop.
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(
                Theme.surface.r,
                Theme.surface.g,
                Theme.surface.b,
                Theme.glass ? (Theme.amoled ? 0.62 : (Theme.dark ? 0.22 : 0.28)) : (Theme.dark ? 0.60 : 0.66)
            )
            Behavior on color {
                enabled: !Theme.reduceMotion
                ColorAnimation { duration: 360; easing.type: Easing.OutCubic }
            }
        }
    }

    // ---- Navigation rail ----
    Rectangle {
        id: rail
        visible: !window.welcome
        width: Theme.railWidth
        height: parent.height
        color: "transparent"
        property string hoveredNav: ""

        Image {
            id: mark
            anchors.horizontalCenter: parent.horizontalCenter
            // Centered on the top bar, level with the page title and the window buttons.
            y: (Theme.topBarHeight - height) / 2 + 5
            width: 38; height: 38
            source: "qrc:/brand/hive-logo.png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: mark.bottom
            anchors.topMargin: 26
            spacing: 6
            NavItem {
                iconPath: Icons.home
                text: qsTr("Home")
                selected: window.page === "home"
                activeHover: rail.hoveredNav === "home"
                onHoveredChanged: {
                    if (hovered) rail.hoveredNav = "home"
                    else if (rail.hoveredNav === "home") rail.hoveredNav = ""
                }
                onClicked: window.page = "home"
            }
            NavItem {
                iconPath: Icons.apps
                text: qsTr("Instances")
                selected: window.page === "instances"
                activeHover: rail.hoveredNav === "instances"
                onHoveredChanged: {
                    if (hovered) rail.hoveredNav = "instances"
                    else if (rail.hoveredNav === "instances") rail.hoveredNav = ""
                }
                onClicked: window.page = "instances"
            }
            NavItem {
                iconPath: Icons.sparkle
                text: qsTr("Explore")
                selected: window.page === "explore"
                activeHover: rail.hoveredNav === "explore"
                onHoveredChanged: {
                    if (hovered) rail.hoveredNav = "explore"
                    else if (rail.hoveredNav === "explore") rail.hoveredNav = ""
                }
                onClicked: window.page = "explore"
            }
            NavItem {
                iconPath: Icons.palette
                text: qsTr("Skins")
                selected: window.page === "skins"
                activeHover: rail.hoveredNav === "skins"
                onHoveredChanged: {
                    if (hovered) rail.hoveredNav = "skins"
                    else if (rail.hoveredNav === "skins") rail.hoveredNav = ""
                }
                onClicked: window.page = "skins"
            }
            NavItem {
                iconPath: Icons.settings
                text: qsTr("Settings")
                selected: window.page === "settings"
                activeHover: rail.hoveredNav === "settings"
                onHoveredChanged: {
                    if (hovered) rail.hoveredNav = "settings"
                    else if (rail.hoveredNav === "settings") rail.hoveredNav = ""
                }
                onClicked: window.page = "settings"
            }
        }
        IconButton {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18
            iconPath: Icons.plus
            label: qsTr("New Instance")
            tonal: true
            onClicked: window.openCreateInstance()
        }
    }

    // ---- Title bar and pages ----
    Item {
        id: main
        visible: !window.welcome
        anchors.left: rail.right
        anchors.right: parent.right
        height: parent.height

        // Fluent: pages sit on one layer over Mica, rounded at the top left with
        // a hairline, as in WinUI's NavigationView. The title bar stays on Mica.
        Rectangle {
            visible: Theme.fluent
            x: 0
            y: Theme.topBarHeight
            width: parent.width + 1
            height: parent.height - Theme.topBarHeight + 1
            topLeftRadius: 8
            color: Theme.layerFill
            border.width: 1
            border.color: Theme.layerStroke
        }

        Item {
            id: topBar
            width: parent.width - captionButtons.width
            height: Theme.topBarHeight
            IconButton {
                id: backToHome
                anchors.left: parent.left
                anchors.leftMargin: Theme.contentPadding - 6
                anchors.verticalCenter: parent.verticalCenter
                visible: window.page === "timeline"
                iconPath: Icons.back
                label: qsTr("Back to Home")
                onClicked: window.page = "home"
                Component.onCompleted: window.addCaptionHole(backToHome)
            }
            Txt {
                id: pageTitle
                anchors.left: backToHome.visible ? backToHome.right : parent.left
                anchors.leftMargin: backToHome.visible ? 6 : Theme.contentPadding
                anchors.verticalCenter: parent.verticalCenter
                text: window.page === "home" ? qsTr("Home")
                    : window.page === "instances" ? qsTr("Instances")
                    : window.page === "explore" ? qsTr("Explore")
                    : window.page === "skins" ? qsTr("Skins & Capes")
                    : window.page === "accounts" ? qsTr("Accounts")
                    : qsTr("Settings")
                role: "headline"
                size: 20
            }
            // Screen sharing: a live pill in the title bar, so the page never shifts. It sits
            // centered, and slides aside rather than overlap the title or the actions.
            Rectangle {
                id: sharingPill
                readonly property bool shown: AppController.pcMirrorActive
                readonly property real room: topBarActions.x - (pageTitle.x + pageTitle.width) - 32
                readonly property string fullText: AppController.pcMirrorDeviceName.length > 0
                    ? qsTr("Sharing screen with %1").arg(AppController.pcMirrorDeviceName)
                    : qsTr("Sharing screen")

                height: 34
                width: Math.max(0, Math.min(14 + 10 + 8 + sharingLabel.implicitWidth + 12 + stopSharing.width + 4, room))
                radius: height / 2
                x: Math.max(pageTitle.x + pageTitle.width + 16,
                            Math.min((parent.width - width) / 2, topBarActions.x - width - 16))
                anchors.verticalCenter: parent.verticalCenter
                visible: (shown || opacity > 0) && room > 120
                opacity: shown ? 1 : 0
                scale: shown ? 1 : 0.94
                color: Theme.errorContainer
                border.width: 1
                border.color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, Theme.dark ? 0.45 : 0.30)
                Behavior on opacity { enabled: !Theme.reduceMotion; NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on scale { enabled: !Theme.reduceMotion; NumberAnimation { duration: 240; easing.type: Easing.OutBack } }

                Accessible.role: Accessible.StatusBar
                Accessible.name: fullText

                // Live dot with a slow halo, like a recording light.
                Item {
                    id: liveDot
                    width: 10; height: 10
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    Rectangle {
                        id: halo
                        anchors.centerIn: parent
                        width: 10; height: 10; radius: 5
                        color: Theme.error
                        opacity: 0
                        SequentialAnimation on opacity {
                            running: sharingPill.shown && !Theme.reduceMotion && Qt.application.state === Qt.ApplicationActive
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.45; to: 0; duration: 1400; easing.type: Easing.OutCubic }
                        }
                        SequentialAnimation on scale {
                            running: sharingPill.shown && !Theme.reduceMotion && Qt.application.state === Qt.ApplicationActive
                            loops: Animation.Infinite
                            NumberAnimation { from: 1; to: 2.4; duration: 1400; easing.type: Easing.OutCubic }
                        }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 8; height: 8; radius: 4
                        color: Theme.error
                    }
                }
                Txt {
                    id: sharingLabel
                    anchors.left: liveDot.right
                    anchors.leftMargin: 8
                    anchors.right: stopSharing.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: sharingPill.fullText
                    role: "label"
                    color: Theme.errorContainerContent
                    elide: Text.ElideRight
                }
                Button {
                    id: stopSharing
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    size: "sm"
                    variant: "tonal"
                    text: qsTr("Stop")
                    Accessible.name: qsTr("Stop sharing this PC's screen")
                    onClicked: AppController.stopPcMirror()
                    Component.onCompleted: window.addCaptionHole(stopSharing)
                }
            }
            Row {
                id: topBarActions
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // OneClient-style Notifications & Downloads Bell Button
                Item {
                    id: notifTopBtnWrap
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 30
                    Component.onCompleted: window.addCaptionHole(notifTopBtnWrap)

                    property var tasks: []
                    property var batchUpdateItems: [] // tracks individual filenames in current batch update
                    property int unreadCount: 0
                    property bool toastVisible: false
                    property string toastTitle: ""
                    property string toastBody: ""
                    property bool toastError: false
                    property real toastRemaining: 1.0 // 1.0 -> 0.0 over 5s
                    readonly property bool hasActive: {
                        for (var i = 0; i < tasks.length; i++) {
                            if (!tasks[i].done) return true
                        }
                        return false
                    }

                    function showToast(title, body, isError) {
                        toastTitle = title
                        toastBody = body
                        toastError = !!isError
                        toastRemaining = 1.0
                        toastVisible = true
                        toastTick.restart()
                    }

                    Timer {
                        id: toastTick
                        interval: 50
                        repeat: true
                        running: notifTopBtnWrap.toastVisible && !toastHover.hovered
                        onTriggered: {
                            notifTopBtnWrap.toastRemaining -= (50 / 5000)
                            if (notifTopBtnWrap.toastRemaining <= 0) {
                                notifTopBtnWrap.toastRemaining = 0
                                notifTopBtnWrap.toastVisible = false
                                stop()
                            }
                        }
                    }

                    Connections {
                        target: AppController
                        function onDownloadProgress(taskId, title, detail, progress, done, error) {
                            var list = notifTopBtnWrap.tasks.slice()

                            // Group batch mod updates (upd-*) into ONE summary notification entry
                            if (taskId && taskId.indexOf("upd-") === 0) {
                                var bItems = notifTopBtnWrap.batchUpdateItems.slice()
                                var bFound = false
                                for (var b = 0; b < bItems.length; b++) {
                                    if (bItems[b].id === taskId) {
                                        bItems[b] = { id: taskId, title: title, done: done, error: error }
                                        bFound = true
                                        break
                                    }
                                }
                                if (!bFound) {
                                    bItems.push({ id: taskId, title: title, done: done, error: error })
                                }
                                notifTopBtnWrap.batchUpdateItems = bItems

                                var bDone = 0
                                var bErr = 0
                                var bNames = []
                                for (var k = 0; k < bItems.length; k++) {
                                    if (bItems[k].done) bDone++
                                    if (bItems[k].error) bErr++
                                    if (bNames.length < 4) bNames.push(bItems[k].title)
                                }
                                var allDone = (bDone >= bItems.length)
                                var summaryTitle = allDone
                                    ? qsTr("Updated %1 file(s)").arg(bItems.length)
                                    : qsTr("Updating %1 / %2 files…").arg(bDone).arg(bItems.length)
                                var summaryDetail = bNames.join(", ") + (bItems.length > 4 ? qsTr(" +%1 more").arg(bItems.length - 4) : "")
                                var summaryPct = bItems.length > 0 ? (bDone / bItems.length) : 0

                                var gIdx = -1
                                for (var g = 0; g < list.length; g++) {
                                    if (list[g].id === "__batch_updates__") { gIdx = g; break }
                                }
                                var entry = { id: "__batch_updates__", title: summaryTitle, detail: summaryDetail, progress: summaryPct, done: allDone, error: bErr > 0 }
                                if (gIdx >= 0) list[gIdx] = entry
                                else list.unshift(entry)

                                if (list.length > 50) list = list.slice(0, 50)
                                notifTopBtnWrap.tasks = list
                                if (!notifPopup.opened) notifTopBtnWrap.unreadCount += 1
                                if (!notifPopup.opened && allDone) {
                                    notifTopBtnWrap.showToast(summaryTitle, summaryDetail, bErr > 0)
                                    notifTopBtnWrap.batchUpdateItems = []
                                }
                                return
                            }

                            var found = false
                            for (var i = 0; i < list.length; i++) {
                                if (list[i].id === taskId) {
                                    list[i] = { id: taskId, title: title, detail: detail, progress: progress, done: done, error: error }
                                    found = true
                                    break
                                }
                            }
                            if (!found) {
                                list.unshift({ id: taskId, title: title, detail: detail, progress: progress, done: done, error: error })
                            }
                            if (list.length > 50) list = list.slice(0, 50)
                            notifTopBtnWrap.tasks = list
                            if (!notifPopup.opened) notifTopBtnWrap.unreadCount += 1
                            // Show OneClient-style floating toast when started or finished
                            if (!notifPopup.opened && (done || !found)) {
                                notifTopBtnWrap.showToast(title, detail, error)
                            }
                        }
                        function onToast(message) {
                            if (!notifPopup.opened && message && message.length > 0) {
                                notifTopBtnWrap.showToast(qsTr("Notification"), message, false)
                            }
                        }
                    }

                    // OneClient-style floating toast popup with hover-pause timer bar
                    Popup {
                        id: oneClientToast
                        y: parent.height + 10
                        x: parent.width - width
                        width: 320
                        padding: 0
                        visible: notifTopBtnWrap.toastVisible && !notifPopup.opened
                        modal: false
                        focus: false
                        closePolicy: Popup.NoAutoClose

                        background: Rectangle {
                            radius: Theme.radiusLg
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: notifTopBtnWrap.toastError ? Theme.error : Theme.outlineVariant
                        }

                        contentItem: ColumnLayout {
                            spacing: 10
                            HoverHandler { id: toastHover }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.margins: 14
                                Layout.bottomMargin: 2
                                spacing: 12

                                Icon {
                                    Layout.alignment: Qt.AlignTop
                                    width: 22; height: 22
                                    path: notifTopBtnWrap.toastError ? Icons.warning : Icons.download
                                    color: notifTopBtnWrap.toastError ? Theme.error : Theme.primary
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    Txt {
                                        Layout.fillWidth: true
                                        role: "bodySmall"
                                        font.weight: Font.Bold
                                        elide: Text.ElideRight
                                        text: notifTopBtnWrap.toastTitle
                                    }
                                    Txt {
                                        Layout.fillWidth: true
                                        role: "caption"
                                        muted: true
                                        wrapMode: Text.WordWrap
                                        text: notifTopBtnWrap.toastBody
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.leftMargin: 14
                                Layout.rightMargin: 14
                                Layout.bottomMargin: 2
                                spacing: 8

                                Button {
                                    Layout.fillWidth: true
                                    size: "sm"
                                    variant: "outline"
                                    text: qsTr("Dismiss")
                                    onClicked: notifTopBtnWrap.toastVisible = false
                                }
                                Button {
                                    Layout.fillWidth: true
                                    size: "sm"
                                    variant: "fill"
                                    text: qsTr("View")
                                    onClicked: {
                                        notifTopBtnWrap.toastVisible = false
                                        notifTopBtnWrap.unreadCount = 0
                                        notifPopup.open()
                                    }
                                }
                            }

                            // Inset rounded timer bar (never pokes outside rounded card corners)
                            Item {
                                Layout.fillWidth: true
                                Layout.leftMargin: 16
                                Layout.rightMargin: 16
                                Layout.bottomMargin: 10
                                height: 3

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 2
                                    color: Qt.rgba(1, 1, 1, 0.08)
                                }
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    width: parent.width * Math.max(0, Math.min(1, notifTopBtnWrap.toastRemaining))
                                    radius: 2
                                    color: notifTopBtnWrap.toastError ? Theme.error : Theme.primary
                                }
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: notifPopup.opened || notifMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent"

                        Icon {
                            anchors.centerIn: parent
                            width: 16; height: 16
                            path: Icons.bell
                            color: notifTopBtnWrap.hasActive ? Theme.primary : Theme.surfaceContent
                        }

                        // Active / unread indicator dot
                        Rectangle {
                            visible: notifTopBtnWrap.hasActive || notifTopBtnWrap.unreadCount > 0
                            width: 7; height: 7; radius: 4
                            anchors.top: parent.top; anchors.right: parent.right
                            anchors.topMargin: 5; anchors.rightMargin: 6
                            color: notifTopBtnWrap.hasActive ? "#1BD96A" : Theme.primary
                        }

                        MouseArea {
                            id: notifMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (notifPopup.opened) {
                                    notifPopup.close()
                                } else {
                                    notifTopBtnWrap.unreadCount = 0
                                    notifPopup.open()
                                }
                            }
                        }
                    }

                    Popup {
                        id: notifPopup
                        y: parent.height + 8
                        x: parent.width - width
                        width: 320
                        padding: 12
                        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                        background: Rectangle {
                            radius: Theme.radiusLg
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.outlineVariant
                        }

                        contentItem: ColumnLayout {
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Txt {
                                    Layout.fillWidth: true
                                    role: "bodySmall"
                                    font.weight: Font.DemiBold
                                    text: qsTr("Notifications & Downloads")
                                }
                                Txt {
                                    visible: notifTopBtnWrap.tasks.length > 0
                                    role: "caption"
                                    muted: true
                                    text: qsTr("Clear")
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            notifTopBtnWrap.tasks = notifTopBtnWrap.tasks.filter(function(t) { return !t.done })
                                        }
                                    }
                                }
                            }

                            Txt {
                                Layout.fillWidth: true
                                visible: notifTopBtnWrap.tasks.length === 0
                                role: "caption"
                                muted: true
                                horizontalAlignment: Text.AlignHCenter
                                text: qsTr("No active downloads or notifications.")
                            }

                            Flickable {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(320, notifListCol.implicitHeight)
                                contentWidth: width
                                contentHeight: notifListCol.implicitHeight
                                clip: true
                                visible: notifTopBtnWrap.tasks.length > 0
                                boundsBehavior: Flickable.StopAtBounds

                                ScrollBar.vertical: ScrollBar {
                                    policy: ScrollBar.AsNeeded
                                    width: 3
                                    background: Item {}
                                    contentItem: Rectangle {
                                        implicitWidth: 3
                                        radius: 2
                                        color: parent.pressed ? Theme.primary : (parent.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                                    }
                                }

                                Column {
                                    id: notifListCol
                                    width: parent.width - 6
                                    spacing: 8

                                    Repeater {
                                        model: notifTopBtnWrap.tasks
                                    Rectangle {
                                        required property var modelData
                                        width: parent.width
                                        implicitHeight: taskCol.implicitHeight + 16
                                        radius: 8
                                        color: Theme.surfaceContainer
                                        border.width: 1
                                        border.color: modelData.error ? Theme.error : (modelData.done ? Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.45) : Theme.outlineVariant)

                                        Column {
                                            id: taskCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.top: parent.top
                                            anchors.margins: 8
                                            spacing: 4

                                            RowLayout {
                                                width: parent.width
                                                Txt {
                                                    Layout.fillWidth: true
                                                    role: "caption"
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                    text: modelData.title
                                                }
                                                Txt {
                                                    role: "caption"
                                                    color: modelData.error ? Theme.error : (modelData.done ? "#1BD96A" : Theme.primary)
                                                    text: modelData.error ? qsTr("Failed") : (modelData.done ? qsTr("Done") : Math.round((modelData.progress || 0) * 100) + "%")
                                                }
                                            }

                                            Txt {
                                                width: parent.width
                                                role: "caption"
                                                muted: true
                                                elide: Text.ElideRight
                                                text: modelData.detail
                                            }

                                                Rectangle {
                                                    visible: !modelData.done
                                                    width: parent.width
                                                    height: 4
                                                    radius: 2
                                                    color: Theme.surfaceContainerHighest
                                                    Rectangle {
                                                        height: parent.height
                                                        width: Math.max(6, parent.width * Math.min(1, Math.max(0, modelData.progress || 0)))
                                                        radius: 2
                                                        color: "#1BD96A"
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

                // OneClient-style Accounts Quick-Switcher (Squircle Skin Head Avatar + Gear Badge)
                Item {
                    id: accountTopBtnWrap
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 32
                    Component.onCompleted: window.addCaptionHole(accountTopBtnWrap)

                    readonly property var allAccounts: {
                        try { return JSON.parse(AppController.accountsJson || "[]") } catch(e) { return [] }
                    }
                    readonly property string activeAvatarUrl: {
                        var direct = AppController.activeAccountAvatar || ""
                        if (direct.length > 0) return direct
                        for (var i = 0; i < allAccounts.length; i++) {
                            if (allAccounts[i].username === AppController.activeAccountName && allAccounts[i].avatar) {
                                return allAccounts[i].avatar
                            }
                        }
                        return ""
                    }

                    // Main squircle player head avatar
                    Item {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28

                        Rectangle {
                            id: acctAvatarBg
                            anchors.fill: parent
                            radius: 8
                            color: Theme.surfaceContainerHigh
                            border.width: acctPopup.opened ? 2 : 1
                            border.color: acctPopup.opened ? Theme.primary : (acctMouse.containsMouse ? Theme.outline : Theme.outlineVariant)

                            RoundedImage {
                                id: topHeadImg
                                anchors.fill: parent
                                source: accountTopBtnWrap.activeAvatarUrl
                                radius: 8
                                fillMode: Image.PreserveAspectCrop
                                visible: source.toString().length > 0
                            }

                            Icon {
                                anchors.centerIn: parent
                                width: 15; height: 15
                                path: Icons.person
                                color: Theme.primary
                                visible: !topHeadImg.visible || topHeadImg.status !== Image.Ready
                            }
                        }

                        // Tiny dark-ringed gear badge in bottom-right corner
                        Rectangle {
                            width: 14; height: 14
                            radius: 7
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.rightMargin: -4
                            anchors.bottomMargin: -2
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.outlineVariant

                            Icon {
                                anchors.centerIn: parent
                                width: 9; height: 9
                                path: Icons.settings
                                color: Theme.surfaceContentVariant
                            }
                        }

                        MouseArea {
                            id: acctMouse
                            anchors.fill: parent
                            anchors.rightMargin: -5
                            anchors.bottomMargin: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: acctPopup.opened ? acctPopup.close() : acctPopup.open()
                        }
                    }

                    Popup {
                        id: acctPopup
                        y: parent.height + 8
                        x: parent.width - width
                        width: 240
                        padding: 8
                        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                        background: Rectangle {
                            radius: Theme.radiusLg
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.outlineVariant
                        }

                        contentItem: ColumnLayout {
                            spacing: 4

                            Txt {
                                Layout.leftMargin: 8
                                Layout.topMargin: 4
                                role: "caption"
                                muted: true
                                text: qsTr("Accounts")
                            }

                            Repeater {
                                model: accountTopBtnWrap.allAccounts
                                Rectangle {
                                    required property var modelData
                                    readonly property bool isCurrent: modelData.username === AppController.activeAccountName
                                    Layout.fillWidth: true
                                    height: 40
                                    radius: 8
                                    color: acctItemMouse.containsMouse
                                        ? Theme.surfaceContainerHighest
                                        : (isCurrent ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14) : "transparent")

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 10
                                        spacing: 10

                                        // Squircle skin face per account
                                        Rectangle {
                                            width: 26; height: 26
                                            radius: 8
                                            color: Theme.surfaceContainerHighest
                                            border.width: 1
                                            border.color: parent.parent.isCurrent ? Theme.primary : Theme.outlineVariant

                                            RoundedImage {
                                                id: rowHeadImg
                                                anchors.fill: parent
                                                source: modelData.avatar || ""
                                                radius: 8
                                                fillMode: Image.PreserveAspectCrop
                                                visible: source.toString().length > 0
                                            }

                                            Icon {
                                                anchors.centerIn: parent
                                                width: 13; height: 13
                                                path: Icons.person
                                                color: parent.parent.parent.isCurrent ? Theme.primary : Theme.surfaceContentVariant
                                                visible: !rowHeadImg.visible || rowHeadImg.status !== Image.Ready
                                            }
                                        }

                                        Txt {
                                            Layout.fillWidth: true
                                            role: "bodySmall"
                                            font.weight: parent.parent.isCurrent ? Font.DemiBold : Font.Normal
                                            elide: Text.ElideRight
                                            text: modelData.username || ""
                                            color: parent.parent.isCurrent ? Theme.primary : Theme.surfaceContent
                                        }
                                        Icon {
                                            width: 12; height: 12
                                            visible: parent.parent.isCurrent
                                            path: Icons.check
                                            color: Theme.primary
                                        }
                                    }

                                    MouseArea {
                                        id: acctItemMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (modelData.id) AppController.selectAccount(modelData.id)
                                            acctPopup.close()
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 1
                                color: Theme.outlineVariant
                                Layout.topMargin: 2
                                Layout.bottomMargin: 2
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 34
                                radius: 8
                                color: manageAcctMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8
                                    Icon { width: 13; height: 13; path: Icons.settings; color: Theme.surfaceContentVariant }
                                    Txt {
                                        Layout.fillWidth: true
                                        role: "caption"
                                        font.weight: Font.DemiBold
                                        text: qsTr("Manage Accounts")
                                    }
                                }
                                MouseArea {
                                    id: manageAcctMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        acctPopup.close()
                                        window.page = "accounts"
                                    }
                                }
                            }
                        }
                    }
                }
                IconButton {
                    id: timelineTopBtn
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (window.page === "home" || window.page === "timeline") && AppController.hasDevices
                    iconPath: Icons.history
                    iconSize: 16
                    text: qsTr("Timeline")
                    tonal: window.page === "timeline"
                    label: qsTr("Files, clips, links, photos, recordings and sessions")
                    onClicked: window.page = window.page === "timeline" ? "home" : "timeline"
                    Component.onCompleted: window.addCaptionHole(timelineTopBtn)
                }
                // Reconnects and syncs with the phones (the title bar lets
                // clicks through here).
                IconButton {
                    id: refresh
                    anchors.verticalCenter: parent.verticalCenter
                    visible: window.page === "home" && AppController.hasDevices
                    iconPath: Icons.refresh
                    iconSize: 16
                    label: qsTr("Refresh")
                    onClicked: {
                        AppController.syncNow()
                        if (!Theme.reduceMotion) spin.restart()
                    }
                    RotationAnimation on rotation {
                        id: spin
                        running: false
                        from: 0; to: 360
                        duration: 700
                        easing.type: Easing.OutCubic
                    }
                    Component.onCompleted: window.addCaptionHole(refresh)
                }
            }
        }

        Rectangle {
            id: pages
            anchors.top: topBar.bottom
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            topLeftRadius: Theme.graphite ? 0 : (Theme.fluent ? 8 : 18)
            // Hive: lets the comb show faintly through, under opaque cards.
            color: Theme.hive
                ? Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, Theme.dark ? 0.50 : 0.58)
                : Theme.amoled
                ? "#07080C"
                : (Theme.glass
                    ? Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, Theme.dark ? 0.34 : 0.46)
                    : (Theme.graphite
                        ? Theme.surfaceContainerLow
                        : Qt.rgba(Theme.surfaceContainerLow.r, Theme.surfaceContainerLow.g, Theme.surfaceContainerLow.b, Theme.dark ? 0.56 : 0.68)))
            Behavior on color { ColorAnimation { duration: Theme.fadeNormal } }
            border.width: 0

            // Cached lazy page stack: pages load once on first visit and stay alive,
            // making tab switching instant with zero destroy/recreate stutter.
            Item {
                id: pageLoader
                anchors.fill: parent
                readonly property bool isReady: !window.welcome && AppController.status === "ready"
                readonly property Item item: {
                    switch (window.page) {
                    case "settings": return settingsPageLoader.item
                    case "instances": return instancesPageLoader.item
                    case "explore": return explorePageLoader.item
                    case "skins": return skinsPageLoader.item
                    case "accounts": return accountsPageLoader.item
                    default: return homePageLoader.item
                    }
                }

                function wirePage(loadedItem) {
                    if (!loadedItem) return
                    if ("deviceId" in loadedItem)
                        loadedItem.deviceId = Qt.binding(() => window.currentDeviceId)
                    if ("deviceName" in loadedItem)
                        loadedItem.deviceName = Qt.binding(() => window.currentDeviceName)
                    if (loadedItem.pairRequested)
                        loadedItem.pairRequested.connect(window.openPairing)
                    if (loadedItem.showMeRequested)
                        loadedItem.showMeRequested.connect(window.navigateAndHighlight)
                    if (loadedItem.restartWalkthroughRequested)
                        loadedItem.restartWalkthroughRequested.connect(() => Preferences.restartWalkthrough())
                    if (loadedItem.textRequested) {
                        loadedItem.textRequested.connect((number, name) => {
                            Messages.startChat(window.currentDeviceId, number, name)
                            window.page = "messages"
                        })
                    }
                    if (window.pendingSettingsSection.length > 0 && "currentSection" in loadedItem) {
                        loadedItem.currentSection = window.pendingSettingsSection
                        window.pendingSettingsSection = ""
                    }
                    if (window.pendingCreateInstance && typeof loadedItem.openCreateModal === "function") {
                        window.pendingCreateInstance = false
                        loadedItem.openCreateModal()
                    }
                }

                function activateCurrent() {
                    if (!Theme.reduceMotion) {
                        pageFadeAnim.restart()
                    }
                    var cur = item
                    if (!cur) return
                    if (window.pendingSettingsSection.length > 0 && "currentSection" in cur) {
                        cur.currentSection = window.pendingSettingsSection
                        window.pendingSettingsSection = ""
                    }
                    if (window.pendingCreateInstance && typeof cur.openCreateModal === "function") {
                        window.pendingCreateInstance = false
                        cur.openCreateModal()
                    }
                }

                NumberAnimation {
                    id: pageFadeAnim
                    target: pageLoader
                    property: "opacity"
                    from: 0.72
                    to: 1.0
                    duration: 100
                    easing.type: Easing.OutCubic
                }

                Connections {
                    target: window
                    function onPageChanged() {
                        pageLoader.activateCurrent()
                    }
                }

                Loader {
                    id: homePageLoader
                    anchors.fill: parent
                    property bool visited: true
                    active: pageLoader.isReady && (visited || window.page === "home" || window.page === "")
                    source: "qrc:/qt/qml/app/hive/qml/pages/HomePage.qml"
                    visible: window.page === "home" || window.page === ""
                    onVisibleChanged: if (item) item.active = visible
                    onLoaded: {
                        visited = true
                        item.active = visible
                        pageLoader.wirePage(item)
                    }
                }

                Loader {
                    id: instancesPageLoader
                    anchors.fill: parent
                    property bool visited: false
                    active: pageLoader.isReady && (visited || window.page === "instances")
                    source: "qrc:/qt/qml/app/hive/qml/pages/InstancesPage.qml"
                    visible: window.page === "instances"
                    onVisibleChanged: if (visible && !visited) Qt.callLater(() => { instancesPageLoader.visited = true })
                    onLoaded: {
                        if ("active" in item) item.active = Qt.binding(() => instancesPageLoader.visible)
                        pageLoader.wirePage(item)
                        if (window.pendingOpenInstanceId.length > 0 && typeof item.openInstanceDetail === "function") {
                            item.openInstanceDetail(window.pendingOpenInstanceId, window.pendingOpenInstanceTab)
                            window.pendingOpenInstanceId = ""
                        }
                    }
                }

                Loader {
                    id: explorePageLoader
                    anchors.fill: parent
                    property bool visited: false
                    active: pageLoader.isReady && (visited || window.page === "explore")
                    source: "qrc:/qt/qml/app/hive/qml/pages/ExplorePage.qml"
                    visible: window.page === "explore"
                    onVisibleChanged: if (visible && !visited) Qt.callLater(() => { explorePageLoader.visited = true })
                    onLoaded: {
                        if ("active" in item) item.active = Qt.binding(() => explorePageLoader.visible)
                        pageLoader.wirePage(item)
                        if (window.pendingExploreInstanceId.length > 0 && typeof item.selectInstanceForBrowse === "function") {
                            item.selectInstanceForBrowse(window.pendingExploreInstanceId)
                            window.pendingExploreInstanceId = ""
                        }
                    }
                }

                Loader {
                    id: skinsPageLoader
                    anchors.fill: parent
                    property bool visited: false
                    active: pageLoader.isReady && (visited || window.page === "skins")
                    source: "qrc:/qt/qml/app/hive/qml/pages/SkinsPage.qml"
                    visible: window.page === "skins"
                    onVisibleChanged: if (visible && !visited) Qt.callLater(() => { skinsPageLoader.visited = true })
                    onLoaded: {
                        if ("active" in item) item.active = Qt.binding(() => skinsPageLoader.visible)
                        pageLoader.wirePage(item)
                    }
                }

                Loader {
                    id: accountsPageLoader
                    anchors.fill: parent
                    property bool visited: false
                    active: pageLoader.isReady && (visited || window.page === "accounts")
                    source: "qrc:/qt/qml/app/hive/qml/pages/AccountsPage.qml"
                    visible: window.page === "accounts"
                    onVisibleChanged: if (visible && !visited) Qt.callLater(() => { accountsPageLoader.visited = true })
                    onLoaded: {
                        if ("active" in item) item.active = Qt.binding(() => accountsPageLoader.visible)
                        pageLoader.wirePage(item)
                    }
                }

                Loader {
                    id: settingsPageLoader
                    anchors.fill: parent
                    property bool visited: false
                    active: pageLoader.isReady && (visited || window.page === "settings")
                    source: "qrc:/qt/qml/app/hive/qml/pages/SettingsPage.qml"
                    visible: window.page === "settings"
                    onVisibleChanged: if (visible) visited = true
                    onLoaded: {
                        visited = true
                        if ("active" in item) item.active = Qt.binding(() => settingsPageLoader.visible)
                        pageLoader.wirePage(item)
                    }
                }
            }
        }
    }

    StarPrompt {
        eligible: false
        onStarred: Qt.openUrlExternally("https://github.com/arcn-labs/Hive_Launcher")
        onSupported: Qt.openUrlExternally("https://github.com/arcn-labs/Hive_Launcher")
    }

    // ---- First run ----
    Loader {
        anchors.fill: parent
        active: AppController.status !== "ready"
        source: active ? "qrc:/qt/qml/app/hive/qml/pages/WelcomePage.qml" : ""
    }

    Loader {
        id: walkthroughLoader
        objectName: "walkthroughLoader"
        anchors.fill: parent
        active: window.showWalkthrough
        source: active ? "qrc:/qt/qml/app/hive/qml/pages/WalkthroughPage.qml" : ""
        onLoaded: {
            if ("deviceId" in item)
                item.deviceId = Qt.binding(() => window.currentDeviceId)
            if ("deviceName" in item)
                item.deviceName = Qt.binding(() => window.currentDeviceName)
            item.completed.connect(() => { window.page = "home" })
            item.openGuideRequested.connect(() => { window.page = "guide" })
        }
    }

    // ---- Overlays ----

    Sheet {
        id: ringingSheet
        opened: AppController.ringingFrom.length > 0
        dismissable: false
        cardWidth: 380
        Column {
            width: parent.width
            spacing: 16
            Avatar { anchors.horizontalCenter: parent.horizontalCenter; width: 56; height: 56; iconPath: Icons.ring; emphasized: true }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("%1 is ringing this PC").arg(AppController.ringingFrom)
                role: "headline"
                wrapMode: Text.WordWrap
            }
            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("Stop ringing")
                onClicked: AppController.stopRinging()
            }
        }
    }

    Sheet {
        id: remotePromptSheet
        opened: AppController.remotePromptDeviceId.length > 0
        cardWidth: 420
        onOpenedChanged: {
            if (!opened && AppController.remotePromptDeviceId.length > 0)
                AppController.dismissRemotePrompt()
        }
        Column {
            width: parent.width
            spacing: 16
            Avatar {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 56; height: 56
                iconPath: Icons.phone
                emphasized: true
            }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Allow %1 to control this PC?").arg(AppController.remotePromptDeviceName)
                role: "headline"
                wrapMode: Text.WordWrap
            }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("%1 wants to use this PC's mouse and keyboard. You can change this in Settings.").arg(AppController.remotePromptDeviceName)
                role: "body"
                muted: true
                wrapMode: Text.WordWrap
            }
            Row {
                anchors.right: parent.right
                spacing: 10
                Button {
                    variant: "text"
                    text: qsTr("Not now")
                    onClicked: AppController.dismissRemotePrompt()
                }
                Button {
                    text: qsTr("Allow")
                    onClicked: AppController.allowRemoteInput(AppController.remotePromptDeviceId)
                }
            }
        }
    }

    Sheet {
        id: pcMirrorPromptSheet
        opened: AppController.pcMirrorPromptDeviceId.length > 0
        cardWidth: 460
        onOpenedChanged: {
            if (!opened && AppController.pcMirrorPromptDeviceId.length > 0)
                AppController.dismissPcMirrorPrompt()
        }
        Column {
            width: parent.width
            spacing: 16
            Avatar {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 56; height: 56
                iconPath: Icons.mirror
                emphasized: true
            }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Allow %1 to view this PC's screen?").arg(AppController.pcMirrorPromptDeviceName)
                role: "headline"
                wrapMode: Text.WordWrap
            }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("%1 wants to view this PC's screen. Control needs Remote mouse, keyboard & Deck in Settings.").arg(AppController.pcMirrorPromptDeviceName)
                role: "body"
                muted: true
                wrapMode: Text.WordWrap
            }
            Row {
                anchors.right: parent.right
                spacing: 10
                Button {
                    variant: "text"
                    text: qsTr("Not now")
                    onClicked: AppController.dismissPcMirrorPrompt()
                }
                Button {
                    variant: "tonal"
                    text: qsTr("Allow")
                    onClicked: AppController.allowPcMirrorOnce(AppController.pcMirrorPromptDeviceId)
                }
                Button {
                    text: qsTr("Allow for this device")
                    onClicked: AppController.allowPcMirrorDevice(AppController.pcMirrorPromptDeviceId)
                }
            }
        }
    }

    Sheet {
        id: continuityPasteSheet
        opened: AppController.continuityPastePromptVisible
        cardWidth: 440
        onOpenedChanged: {
            if (!opened && AppController.continuityPastePromptVisible)
                AppController.dismissContinuityPaste()
        }
        Column {
            width: parent.width
            spacing: 16
            Avatar {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 56; height: 56
                iconPath: Icons.camera
                emphasized: true
            }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: AppController.continuityPastePromptTitle.length > 0
                    ? AppController.continuityPastePromptTitle
                    : qsTr("Photo ready on clipboard")
                role: "headline"
                wrapMode: Text.WordWrap
            }
            Txt {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: AppController.continuityPastePromptBody
                role: "body"
                muted: true
                wrapMode: Text.WordWrap
            }
            Row {
                anchors.right: parent.right
                spacing: 10
                Button {
                    variant: "text"
                    text: qsTr("Keep on clipboard")
                    onClicked: AppController.dismissContinuityPaste()
                }
                Button {
                    text: qsTr("Paste into active window")
                    onClicked: AppController.confirmContinuityPaste()
                }
            }
        }
    }

    CaptionButtons {
        id: captionButtons
        window: window
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.rightMargin: captionButtons.isModern ? 14 : 0
    }

    Loader {
        id: doctorLoader
        anchors.fill: parent
        active: false
        source: active ? "qrc:/qt/qml/app/hive/qml/components/DoctorSheet.qml" : ""
        onLoaded: item.open()
    }
    Connections {
        target: AppController
        function onDoctorRequested() {
            if (doctorLoader.active && doctorLoader.item)
                doctorLoader.item.open()
            else
                doctorLoader.active = true
        }
    }

    Shortcut {
        sequences: ["Ctrl+K", "Ctrl+P"]
        onActivated: {
            if (AppController.commandPaletteOpen)
                AppController.closeCommandPalette()
            else
                AppController.openCommandPalette()
        }
    }

    Loader {
        id: commandPaletteLoader
        anchors.fill: parent
        active: AppController.commandPaletteOpen
        source: active ? "qrc:/qt/qml/app/hive/qml/components/CommandPalette.qml" : ""
    }

    Toast {
        id: toast
        onActionTriggered: AppController.runClipSuggestion()
    }
    Connections {
        target: AppController
        function onToastWithAction(message, actionLabel) { toast.showWithAction(message, actionLabel) }
        function onPendingDialChanged() {
            if (AppController.pendingDial.length > 0 && window.page !== "calls")
                window.page = "calls"
        }
    }
}
