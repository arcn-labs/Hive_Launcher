// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Dialogs
import app.nectar

// Modrinth-style Skin selector:
// - Minimal account dropdown
// - Native 60fps GPU QtQuick3D rotatable character + cape + elytra viewer
// - Preview -> Reset / Apply workflow (never pushes to Mojang until Apply!)
// - Heading-grouped skin sections (NO filter pills), multiple saved skins, remove buttons on saved skins & custom capes
Item {
    id: page
    property bool active: true

    property var accounts: []
    property string selectedAccountId: ""
    property var profileData: ({})
    property var bundledSkins: []
    property string searchQuery: ""
    property string customVariant: "classic"
    property bool loading: false
    property bool busy: false
    property bool savedOpen: true
    property bool capesOpen: true
    property string lastFetchedAccountId: ""
    property bool accountMenuOpen: false
    property bool showElytra: false
    property var modelParts: ({})
    property var collapsedSections: ({})

    // Pending preview state (preview first, push ONLY on Apply!)
    property bool hasPendingSkin: false
    property string pendingSkinKey: ""
    property string pendingSkinTexture: ""
    property string pendingSkinVariant: "classic"

    property bool hasPendingCape: false
    property bool pendingCapeIsCustom: false
    property string pendingCapeId: ""
    property string pendingCapeUrl: ""

    readonly property bool hasPendingChanges: hasPendingSkin || hasPendingCape

    readonly property bool isMicrosoft: !!(profileData && profileData.is_microsoft)
    readonly property var officialCapes: (profileData && profileData.official_capes) ? profileData.official_capes : []
    readonly property var customCapes: (profileData && profileData.custom_capes) ? profileData.custom_capes : []
    readonly property var customSkins: (profileData && profileData.custom_skins) ? profileData.custom_skins : []
    readonly property string activeSkinKey: (profileData && profileData.active_skin_key) ? profileData.active_skin_key : ""
    readonly property string activeSkinUrl: (profileData && profileData.active_skin_url) ? profileData.active_skin_url : ""
    readonly property string activeSkinVariant: (profileData && profileData.active_skin_variant) ? profileData.active_skin_variant : "classic"
    readonly property string activeSkinPreviewUrl: (profileData && profileData.active_skin_preview_url) ? profileData.active_skin_preview_url : ""
    readonly property string activeCapeId: (profileData && profileData.active_cape_id) ? profileData.active_cape_id : ""
    readonly property string activeCustomCapeId: (profileData && profileData.active_custom_cape_id) ? profileData.active_custom_cape_id : ""
    readonly property string apiError: (profileData && profileData.error_message) ? profileData.error_message : ""
    readonly property string activeUsername: (profileData && profileData.username) ? profileData.username : "Steve"

    readonly property string previewSkinSource: hasPendingSkin ? pendingSkinTexture : activeSkinUrl
    readonly property string previewSkinVar: hasPendingSkin ? pendingSkinVariant : activeSkinVariant
    readonly property string previewCapeSource: {
        if (hasPendingCape) return pendingCapeUrl
        for (var i = 0; i < officialCapes.length; i++) {
            if (officialCapes[i].id === activeCapeId) return officialCapes[i].url
        }
        for (var j = 0; j < customCapes.length; j++) {
            if (customCapes[j].id === activeCustomCapeId) return customCapes[j].url
        }
        return ""
    }

    // Group bundled skins cleanly by section heading (NO pill row!)
    readonly property var groupedSections: {
        var q = searchQuery.trim().toLowerCase()
        var buckets = {}
        var order = []
        for (var i = 0; i < bundledSkins.length; i++) {
            var sk = bundledSkins[i]
            var sec = sk.section || "Default skins"
            if (q.length > 0 && (sk.name || "").toLowerCase().indexOf(q) === -1 && sec.toLowerCase().indexOf(q) === -1) {
                continue
            }
            if (!buckets[sec]) {
                buckets[sec] = []
                order.push(sec)
            }
            buckets[sec].push(sk)
        }
        // Keep "Default skins" first
        order.sort(function(a, b) {
            if (a === "Default skins") return -1
            if (b === "Default skins") return 1
            return 0
        })
        var out = []
        for (var k = 0; k < order.length; k++) {
            out.push({ title: order[k], items: buckets[order[k]] })
        }
        return out
    }

    readonly property var filteredCustomSkins: {
        var q = searchQuery.trim().toLowerCase()
        if (q.length === 0) return customSkins
        var out = []
        for (var i = 0; i < customSkins.length; i++) {
            if ((customSkins[i].name || "").toLowerCase().indexOf(q) !== -1) out.push(customSkins[i])
        }
        return out
    }

    function toggleSection(name) {
        var next = Object.assign({}, collapsedSections)
        next[name] = !next[name]
        collapsedSections = next
    }

    function requestModelParts() {
        Qt.callLater(function() {
            var src = page.previewSkinSource
            if (!src || src.length === 0) return
            AppController.requestSkin3DParts(src, page.previewSkinVar, page.previewCapeSource)
        })
    }

    function resetPending() {
        hasPendingSkin = false
        pendingSkinKey = ""
        pendingSkinTexture = ""
        pendingSkinVariant = activeSkinVariant
        hasPendingCape = false
        pendingCapeIsCustom = false
        pendingCapeId = ""
        pendingCapeUrl = ""
        requestModelParts()
    }

    function applyPending() {
        if (!selectedAccountId || selectedAccountId.length === 0) return
        busy = true
        if (hasPendingSkin) {
            AppController.applySkin(selectedAccountId, pendingSkinTexture, pendingSkinVariant, pendingSkinKey)
        }
        if (hasPendingCape) {
            if (pendingCapeIsCustom) {
                AppController.selectCustomCape(selectedAccountId, pendingCapeId)
            } else {
                AppController.setOfficialCape(selectedAccountId, pendingCapeId)
            }
            if (!hasPendingSkin) busy = false
        }
        hasPendingSkin = false
        hasPendingCape = false
    }

    function loadAccounts() {
        try {
            accounts = JSON.parse(AppController.accountsJson || "[]")
        } catch(e) {
            accounts = []
        }
        if (accounts.length > 0 && selectedAccountId.length === 0) {
            var activeAcc = accounts[0]
            for (var i = 0; i < accounts.length; i++) {
                if (accounts[i].is_active) {
                    activeAcc = accounts[i]
                    break
                }
            }
            selectedAccountId = activeAcc.id
        }
    }

    function ensureBundledLoaded() {
        if (bundledSkins.length === 0) {
            try {
                bundledSkins = JSON.parse(AppController.getBundledSkins() || "[]")
            } catch(e) {
                bundledSkins = []
            }
        }
    }

    function refreshProfile(force) {
        if (!selectedAccountId || selectedAccountId.length === 0) return
        if (!force && (loading || lastFetchedAccountId === selectedAccountId)) return
        loading = true
        lastFetchedAccountId = selectedAccountId
        hasPendingSkin = false
        hasPendingCape = false
        AppController.fetchProfileSkins(selectedAccountId)
    }

    onSelectedAccountIdChanged: refreshProfile(true)
    onActiveChanged: {
        if (active) {
            loadAccounts()
            ensureBundledLoaded()
            refreshProfile(false)
        }
    }

    Component.onCompleted: {
        loadAccounts()
        ensureBundledLoaded()
        refreshProfile(false)
    }

    Connections {
        target: AppController
        function onProfileSkinsLoaded(json) {
            page.loading = false
            try {
                page.profileData = JSON.parse(json || "{}")
            } catch(e) {
                page.profileData = {}
            }
            page.requestModelParts()
        }
        function onSkinActionFinished(success, message) {
            page.busy = false
            page.requestModelParts()
        }
        function onSkin3DPartsReady(json) {
            try {
                page.modelParts = JSON.parse(json || "{}")
                // Force QtQuick3D scene reload so all cape & elytra textures swap immediately
                viewer3DLoader.active = false
                viewer3DLoader.active = true
            } catch(e) {
                page.modelParts = {}
            }
        }
        function onAccountsJsonChanged() {
            page.loadAccounts()
        }
    }

    FileDialog {
        id: skinFileDialog
        title: qsTr("Select Skin PNG (64x64)")
        nameFilters: [qsTr("PNG Images (*.png)")]
        onAccepted: {
            if (page.selectedAccountId.length > 0) {
                page.busy = true
                AppController.addCustomSkin(page.selectedAccountId, selectedFile.toString(), "", page.customVariant)
            }
        }
    }

    FileDialog {
        id: capeFileDialog
        title: qsTr("Select Custom Cape (PNG, GIF, AVIF, WebP)")
        nameFilters: [qsTr("Images (*.png *.gif *.webp *.avif)")]
        onAccepted: {
            if (page.selectedAccountId.length > 0) {
                page.busy = true
                AppController.addCustomCape(page.selectedAccountId, selectedFile.toString(), "")
            }
        }
    }

    // ============================================================
    // LEFT STICKY 60FPS 3D PREVIEW COLUMN (Locked to 280px)
    // ============================================================
    Item {
        id: leftPanel
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: 24
        width: 280

        Column {
            anchors.fill: parent
            spacing: 12

            Txt {
                role: "headline"
                text: qsTr("Skin selector")
            }

            // Minimal Account Dropdown
            Item {
                width: parent.width
                height: 36
                z: 50

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusSm
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: page.accountMenuOpen ? Theme.primary : Theme.outlineVariant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 8

                        Txt {
                            Layout.fillWidth: true
                            font.family: "Space Mono"
                            font.pixelSize: 13
                            font.bold: true
                            color: Theme.surfaceContent
                            elide: Text.ElideRight
                            text: page.activeUsername
                        }

                        Txt {
                            role: "caption"
                            color: Theme.surfaceContentVariant
                            text: page.accountMenuOpen ? "▴" : "▾"
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.accountMenuOpen = !page.accountMenuOpen
                    }
                }

                Rectangle {
                    visible: page.accountMenuOpen
                    width: parent.width
                    y: parent.height + 4
                    height: accountMenuCol.implicitHeight + 8
                    radius: Theme.radiusSm
                    color: Theme.surfaceContainerHighest
                    border.width: 1
                    border.color: Theme.outlineVariant
                    z: 100

                    Column {
                        id: accountMenuCol
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 2

                        Repeater {
                            model: page.accounts
                            delegate: Rectangle {
                                readonly property bool isSel: page.selectedAccountId === modelData.id
                                width: parent.width
                                height: 32
                                radius: 6
                                color: isSel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16) : (accHov.containsMouse ? Theme.surfaceContainer : "transparent")
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 6
                                    Txt {
                                        Layout.fillWidth: true
                                        font.family: "Space Mono"
                                        font.pixelSize: 12
                                        font.bold: isSel
                                        color: isSel ? Theme.primary : Theme.surfaceContent
                                        text: modelData.username || qsTr("Account")
                                    }
                                    Txt {
                                        role: "caption"
                                        color: modelData.kind === "microsoft" ? "#22C55E" : Theme.surfaceContentVariant
                                        text: modelData.kind === "microsoft" ? qsTr("Online") : qsTr("Offline")
                                    }
                                }
                                MouseArea {
                                    id: accHov
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.accountMenuOpen = false
                                        page.selectedAccountId = modelData.id
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Native 60fps GPU 3D Viewer Stage
            Item {
                width: parent.width
                height: Math.max(250, leftPanel.height - 295)

                Rectangle {
                    visible: page.hasPendingChanges
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 2
                    z: 10
                    height: 26
                    implicitWidth: prevTxt.implicitWidth + 22
                    radius: 13
                    color: Qt.rgba(0.22, 0.56, 1.0, 0.16)
                    border.width: 1
                    border.color: "#3B82F6"
                    Txt {
                        id: prevTxt
                        anchors.centerIn: parent
                        role: "caption"
                        font.bold: true
                        color: "#60A5FA"
                        text: qsTr("Previewing")
                    }
                }

                Loader {
                    id: viewer3DLoader
                    anchors.fill: parent
                    anchors.topMargin: page.hasPendingChanges ? 22 : 0
                    sourceComponent: SkinViewer3D {
                        parts: page.modelParts
                        showElytra: page.showElytra
                    }
                }
            }

            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                role: "caption"
                muted: true
                text: qsTr("Drag to rotate")
            }

            // Cape / Elytra Toggle (only when a cape is equipped or previewed)
            Segmented {
                visible: page.previewCapeSource.length > 0
                width: parent.width
                implicitHeight: 28
                trackColor: Theme.surfaceContainer
                value: page.showElytra ? "elytra" : "cape"
                options: [
                    { value: "cape",   label: qsTr("Cape") },
                    { value: "elytra", label: qsTr("Elytra") }
                ]
                onPicked: function(v) { page.showElytra = (v === "elytra") }
            }

            // Reset + Apply when previewing
            Row {
                visible: page.hasPendingChanges
                width: parent.width
                spacing: 8

                Button {
                    width: (parent.width - 8) / 2
                    variant: "tonal"
                    text: qsTr("Reset")
                    enabled: !page.busy
                    onClicked: page.resetPending()
                }
                Button {
                    width: (parent.width - 8) / 2
                    variant: "fill"
                    iconPath: Icons.check
                    text: page.busy ? qsTr("Applying…") : qsTr("Apply")
                    enabled: !page.busy
                    onClicked: page.applyPending()
                }
            }

            // Default upload controls when not previewing
            Column {
                visible: !page.hasPendingChanges
                width: parent.width
                spacing: 8

                Segmented {
                    width: parent.width
                    implicitHeight: 30
                    trackColor: Theme.surfaceContainer
                    value: page.customVariant
                    options: [
                        { value: "classic", label: qsTr("Classic") },
                        { value: "slim",    label: qsTr("Slim") }
                    ]
                    onPicked: function(v) { page.customVariant = v }
                }

                Row {
                    width: parent.width
                    spacing: 8
                    Button {
                        width: (parent.width - 8) / 2
                        variant: "tonal"
                        size: "sm"
                        text: qsTr("Upload Skin")
                        enabled: page.selectedAccountId.length > 0 && !page.busy
                        onClicked: skinFileDialog.open()
                    }
                    Button {
                        width: (parent.width - 8) / 2
                        variant: "tonal"
                        size: "sm"
                        text: qsTr("Upload Cape")
                        enabled: page.selectedAccountId.length > 0 && !page.busy
                        onClicked: capeFileDialog.open()
                    }
                }
            }

            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                role: "caption"
                color: page.isMicrosoft ? "#22C55E" : Theme.surfaceContentVariant
                text: page.isMicrosoft
                    ? qsTr("Microsoft • Syncs to Mojang servers")
                    : qsTr("Offline • Local & client-side only")
            }

            Rectangle {
                width: parent.width
                implicitHeight: wipTxt.implicitHeight + 12
                radius: Theme.radiusSm
                color: Qt.rgba(0.96, 0.72, 0.25, 0.14)
                border.width: 1
                border.color: Qt.rgba(0.96, 0.72, 0.25, 0.45)
                Txt {
                    id: wipTxt
                    anchors.fill: parent
                    anchors.margins: 6
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    role: "caption"
                    color: Theme.dark ? "#F5B841" : "#B45309"
                    text: qsTr("WIP: 3D cape & Elytra preview is still being refined in upcoming updates.")
                }
            }
        }
    }

    // ============================================================
    // RIGHT SCROLLABLE SKIN CATALOG (HEADING-GROUPED SECTIONS)
    // ============================================================
    Item {
        id: rightPanel
        anchors.left: leftPanel.right
        anchors.leftMargin: 28
        anchors.right: parent.right
        anchors.rightMargin: 24
        anchors.top: parent.top
        anchors.topMargin: 24
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16

        // Top Search + Add Skin Bar
        Item {
            id: rightTopBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 40

            Rectangle {
                anchors.right: addSkinBtn.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(280, Math.max(160, parent.width - addSkinBtn.width - 20))
                height: 36
                radius: 18
                color: Theme.surfaceContainer
                border.width: searchInput.activeFocus ? 2 : 1
                border.color: searchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 15; height: 15
                        path: Icons.search
                        color: Theme.surfaceContentVariant
                    }

                    TextInput {
                        id: searchInput
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        font.pixelSize: 13
                        color: Theme.surfaceContent
                        selectByMouse: true
                        text: page.searchQuery
                        onTextChanged: page.searchQuery = text

                        Text {
                            anchors.fill: parent
                            visible: !parent.text && !parent.activeFocus
                            text: qsTr("Search skins")
                            color: Theme.surfaceContentVariant
                            opacity: 0.65
                            font: parent.font
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
            }

            Button {
                id: addSkinBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                variant: "fill"
                iconPath: Icons.plus
                text: qsTr("Add skin")
                enabled: page.selectedAccountId.length > 0 && !page.busy
                onClicked: skinFileDialog.open()
            }
        }

        // API Error Banner
        Rectangle {
            id: errBanner
            visible: page.apiError.length > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: rightTopBar.bottom
            anchors.topMargin: 10
            height: visible ? 34 : 0
            radius: Theme.radiusSm
            color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14)
            border.width: 1
            border.color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.4)

            Txt {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: Text.AlignVCenter
                role: "caption"
                color: Theme.error
                elide: Text.ElideRight
                text: page.apiError
            }
        }

        Flickable {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: errBanner.visible ? errBanner.bottom : rightTopBar.bottom
            anchors.topMargin: 16
            anchors.bottom: parent.bottom
            clip: true
            contentWidth: width
            contentHeight: rightCol.implicitHeight + 32
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AsNeeded
                width: 5
                background: Item {}
            }

            Column {
                id: rightCol
                width: parent.width - 10
                spacing: 24

                // 1. SAVED SKINS (supports MULTIPLE saved skins + remove button!)
                Column {
                    width: parent.width
                    spacing: 12

                    Txt {
                        role: "title"
                        text: (page.savedOpen ? "▾ " : "▸ ") + qsTr("Saved skins")
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.savedOpen = !page.savedOpen
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 12
                        visible: page.savedOpen

                        // Current Mojang/active skin card (always shown)
                        Rectangle {
                            width: 152; height: 184
                            radius: 14
                            color: Theme.surfaceContainer
                            border.width: !page.hasPendingSkin ? 2 : 1
                            border.color: !page.hasPendingSkin ? Theme.primary : Theme.outlineVariant

                            Image {
                                anchors.centerIn: parent
                                width: 128; height: 156
                                fillMode: Image.PreserveAspectFit
                                smooth: false
                                cache: false
                                source: page.activeSkinPreviewUrl
                            }

                            Rectangle {
                                visible: page.hasPendingSkin
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 12
                                width: 10; height: 10; radius: 5
                                color: "#22C55E"
                            }

                            Rectangle {
                                visible: !page.hasPendingSkin
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 10
                                width: 22; height: 22; radius: 11
                                color: Theme.surfaceContent
                                Icon {
                                    anchors.centerIn: parent
                                    width: 13; height: 13
                                    path: Icons.check
                                    color: Theme.surface
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    page.hasPendingSkin = false
                                    page.requestModelParts()
                                }
                            }
                        }

                        // Multiple Saved / Custom Skins (with Remove button!)
                        Repeater {
                            model: page.filteredCustomSkins
                            delegate: Rectangle {
                                readonly property bool selected: page.hasPendingSkin ? (page.pendingSkinKey === modelData.key) : (page.activeSkinKey === modelData.key)
                                width: 152; height: 184
                                radius: 14
                                color: Theme.surfaceContainer
                                border.width: selected ? 2 : 1
                                border.color: selected ? Theme.primary : Theme.outlineVariant

                                Image {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -6
                                    width: 124; height: 146
                                    fillMode: Image.PreserveAspectFit
                                    smooth: false
                                    source: modelData.preview_url || modelData.texture
                                }

                                Txt {
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    role: "caption"
                                    text: modelData.name
                                }

                                // Delete button for saved skin
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 8
                                    width: 24; height: 24; radius: 12
                                    color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.90)
                                    z: 5
                                    Icon {
                                        anchors.centerIn: parent
                                        width: 12; height: 12
                                        path: Icons.trash
                                        color: "#FFFFFF"
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: AppController.removeCustomSkin(page.selectedAccountId, modelData.key)
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.hasPendingSkin = true
                                        page.pendingSkinKey = modelData.key
                                        page.pendingSkinTexture = modelData.texture
                                        page.pendingSkinVariant = modelData.variant
                                        page.requestModelParts()
                                    }
                                }
                            }
                        }
                    }
                }

                // 2. CAPES (Official Mojang + Custom client-side with Remove button!)
                Column {
                    width: parent.width
                    spacing: 12
                    visible: page.isMicrosoft || page.customCapes.length > 0

                    Txt {
                        role: "title"
                        text: (page.capesOpen ? "▾ " : "▸ ") + qsTr("Capes")
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.capesOpen = !page.capesOpen
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 12
                        visible: page.capesOpen

                        Repeater {
                            model: page.isMicrosoft ? page.officialCapes : []
                            delegate: Rectangle {
                                readonly property bool selected: page.hasPendingCape
                                    ? (!page.pendingCapeIsCustom && page.pendingCapeId === modelData.id)
                                    : (page.activeCapeId === modelData.id)
                                width: 126; height: 162
                                radius: 14
                                color: Theme.surfaceContainer
                                border.width: selected ? 2 : 1
                                border.color: selected ? Theme.primary : Theme.outlineVariant

                                Image {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -10
                                    width: 78; height: 118
                                    fillMode: Image.PreserveAspectFit
                                    smooth: false
                                    source: modelData.preview_url || modelData.url
                                }

                                Txt {
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    role: "caption"
                                    font.bold: selected
                                    text: modelData.alias
                                }

                                Rectangle {
                                    visible: selected
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 8
                                    width: 20; height: 20; radius: 10
                                    color: Theme.surfaceContent
                                    Icon {
                                        anchors.centerIn: parent
                                        width: 12; height: 12
                                        path: Icons.check
                                        color: Theme.surface
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.hasPendingCape = true
                                        page.pendingCapeIsCustom = false
                                        page.pendingCapeId = selected ? "" : modelData.id
                                        page.pendingCapeUrl = selected ? "" : modelData.url
                                        page.requestModelParts()
                                    }
                                }
                            }
                        }

                        // Custom Capes (with Delete button!)
                        Repeater {
                            model: page.customCapes
                            delegate: Rectangle {
                                readonly property bool selected: page.hasPendingCape
                                    ? (page.pendingCapeIsCustom && page.pendingCapeId === modelData.id)
                                    : (page.activeCustomCapeId === modelData.id)
                                width: 126; height: 162
                                radius: 14
                                color: Theme.surfaceContainer
                                border.width: selected ? 2 : 1
                                border.color: selected ? Theme.primary : Theme.outlineVariant

                                Image {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -10
                                    width: 78; height: 118
                                    fillMode: Image.PreserveAspectFit
                                    smooth: false
                                    source: modelData.preview_url || modelData.url
                                }

                                Txt {
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: 6
                                    anchors.rightMargin: 6
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    role: "caption"
                                    font.bold: selected
                                    text: modelData.alias
                                }

                                // Delete custom cape button
                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 8
                                    width: 24; height: 24; radius: 12
                                    color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.90)
                                    z: 5
                                    Icon {
                                        anchors.centerIn: parent
                                        width: 12; height: 12
                                        path: Icons.trash
                                        color: "#FFFFFF"
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: AppController.removeCustomCape(page.selectedAccountId, modelData.id)
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.hasPendingCape = true
                                        page.pendingCapeIsCustom = true
                                        page.pendingCapeId = selected ? "" : modelData.id
                                        page.pendingCapeUrl = selected ? "" : modelData.url
                                        page.requestModelParts()
                                    }
                                }
                            }
                        }
                    }
                }

                // 3. HEADING-GROUPED DEFAULT SKIN PACKS (No pill row!)
                Repeater {
                    model: page.groupedSections
                    delegate: Column {
                        readonly property bool isCollapsed: !!page.collapsedSections[modelData.title]
                        width: rightCol.width
                        spacing: 12

                        Txt {
                            role: "title"
                            text: (isCollapsed ? "▸ " : "▾ ") + modelData.title
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: page.toggleSection(modelData.title)
                            }
                        }

                        Flow {
                            width: parent.width
                            spacing: 12
                            visible: !isCollapsed

                            Repeater {
                                model: modelData.items
                                delegate: Rectangle {
                                    readonly property bool selected: page.hasPendingSkin
                                        ? (page.pendingSkinKey === modelData.key)
                                        : (page.activeSkinKey === modelData.key)
                                    width: 152; height: 184
                                    radius: 14
                                    color: Theme.surfaceContainer
                                    border.width: selected ? 2 : 1
                                    border.color: selected ? Theme.primary : Theme.outlineVariant

                                    Image {
                                        anchors.centerIn: parent
                                        anchors.verticalCenterOffset: -6
                                        width: 128; height: 150
                                        fillMode: Image.PreserveAspectFit
                                        smooth: false
                                        source: modelData.preview_url || modelData.texture
                                    }

                                    Txt {
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 8
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        role: "caption"
                                        text: modelData.name
                                    }

                                    Rectangle {
                                        visible: selected
                                        anchors.top: parent.top
                                        anchors.right: parent.right
                                        anchors.margins: 10
                                        width: 22; height: 22; radius: 11
                                        color: Theme.surfaceContent
                                        Icon {
                                            anchors.centerIn: parent
                                            width: 13; height: 13
                                            path: Icons.check
                                            color: Theme.surface
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            page.hasPendingSkin = true
                                            page.pendingSkinKey = modelData.key
                                            page.pendingSkinTexture = modelData.texture
                                            page.pendingSkinVariant = modelData.variant
                                            page.requestModelParts()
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
