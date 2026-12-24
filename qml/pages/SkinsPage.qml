// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Dialogs
import app.nectar

// Modrinth-style Skin selector matching reference/theseus/apps/app-frontend/src/pages/Skins.vue.
// Explicit anchored two-column layout so the left preview panel NEVER crowds out the skin grid.
Item {
    id: page
    property bool active: true

    property var accounts: []
    property string selectedAccountId: ""
    property var profileData: ({})
    property var bundledSkins: []
    property string searchQuery: ""
    property string activeSection: "All"
    property string customVariant: "classic"
    property bool loading: false
    property bool busy: false
    property bool savedOpen: true
    property bool capesOpen: true
    property bool defaultsOpen: true
    property string lastFetchedAccountId: ""

    // Drag-to-rotate state for the character preview
    property real previewYaw: 0
    property bool showBack: false

    readonly property bool isMicrosoft: !!(profileData && profileData.is_microsoft)
    readonly property var officialCapes: (profileData && profileData.official_capes) ? profileData.official_capes : []
    readonly property var customCapes: (profileData && profileData.custom_capes) ? profileData.custom_capes : []
    readonly property var customSkins: (profileData && profileData.custom_skins) ? profileData.custom_skins : []
    readonly property string activeSkinKey: (profileData && profileData.active_skin_key) ? profileData.active_skin_key : ""
    readonly property string activeSkinPreviewUrl: (profileData && profileData.active_skin_preview_url) ? profileData.active_skin_preview_url : ""
    readonly property string activeCapeId: (profileData && profileData.active_cape_id) ? profileData.active_cape_id : ""
    readonly property string activeCustomCapeId: (profileData && profileData.active_custom_cape_id) ? profileData.active_custom_cape_id : ""
    readonly property string apiError: (profileData && profileData.error_message) ? profileData.error_message : ""
    readonly property string activeUsername: (profileData && profileData.username) ? profileData.username : "Steve"

    readonly property string equippedCapePreview: {
        for (var i = 0; i < officialCapes.length; i++) {
            if (officialCapes[i].id === activeCapeId) return officialCapes[i].preview_url || officialCapes[i].url
        }
        for (var j = 0; j < customCapes.length; j++) {
            if (customCapes[j].id === activeCustomCapeId) return customCapes[j].preview_url || customCapes[j].url
        }
        return ""
    }

    readonly property var sectionNames: {
        var seen = {}
        var out = ["All"]
        for (var i = 0; i < bundledSkins.length; i++) {
            var s = bundledSkins[i].section || "Default skins"
            if (!seen[s]) {
                seen[s] = true
                out.push(s)
            }
        }
        return out
    }

    readonly property var filteredBundledSkins: {
        var q = searchQuery.trim().toLowerCase()
        var out = []
        for (var i = 0; i < bundledSkins.length; i++) {
            var sk = bundledSkins[i]
            if (activeSection !== "All" && (sk.section || "Default skins") !== activeSection) continue
            if (q.length > 0 && (sk.name || "").toLowerCase().indexOf(q) === -1 && (sk.section || "").toLowerCase().indexOf(q) === -1) continue
            out.push(sk)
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
        }
        function onSkinActionFinished(success, message) {
            page.busy = false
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
    // LEFT STICKY PREVIEW COLUMN (Locked to 280px width!)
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
            spacing: 14

            Txt {
                role: "headline"
                text: qsTr("Skin selector")
            }

            // Account switcher pills
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: page.accounts
                    delegate: Rectangle {
                        readonly property bool sel: page.selectedAccountId === modelData.id
                        height: 28
                        implicitWidth: accTxt.implicitWidth + 20
                        radius: 6
                        color: sel ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: sel ? Theme.primary : Theme.outlineVariant
                        Txt {
                            id: accTxt
                            anchors.centerIn: parent
                            font.family: "Space Mono"
                            font.pixelSize: 13
                            font.bold: true
                            color: sel ? Theme.surfaceContent : Theme.surfaceContentVariant
                            text: modelData.username || qsTr("Account")
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.selectedAccountId = modelData.id
                        }
                    }
                }
            }

            // Interactive Drag-to-Rotate Preview Stage
            Item {
                id: previewStage
                width: parent.width
                height: Math.max(240, leftPanel.height - 270)

                // Nametag badge (Modrinth style)
                Rectangle {
                    id: nametagBadge
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    height: 28
                    implicitWidth: nameTxt.implicitWidth + 20
                    radius: 6
                    color: Qt.rgba(Theme.surfaceContainer.r, Theme.surfaceContainer.g, Theme.surfaceContainer.b, 0.9)
                    border.width: 1
                    border.color: Theme.outlineVariant
                    Txt {
                        id: nameTxt
                        anchors.centerIn: parent
                        font.family: "Space Mono"
                        font.pixelSize: 13
                        font.bold: true
                        text: page.activeUsername
                        color: Theme.surfaceContent
                    }
                }

                // Rotatable 3/4 Character + Cape Preview
                Item {
                    id: modelHolder
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 10
                    width: 210
                    height: 270

                    // Optional back cape preview when rotated
                    Image {
                        visible: page.showBack && page.equippedCapePreview.length > 0
                        anchors.centerIn: parent
                        width: 112
                        height: 178
                        fillMode: Image.PreserveAspectFit
                        smooth: false
                        source: page.equippedCapePreview
                    }

                    Image {
                        id: heroPreview
                        visible: !page.showBack || page.equippedCapePreview.length === 0
                        anchors.centerIn: parent
                        width: 200
                        height: 264
                        fillMode: Image.PreserveAspectFit
                        smooth: false
                        cache: false
                        source: {
                            if (page.activeSkinPreviewUrl && page.activeSkinPreviewUrl.length > 0)
                                return page.activeSkinPreviewUrl
                            return "https://minotar.net/armor/body/" + encodeURIComponent(page.activeUsername) + "/180.png"
                        }
                    }

                    transform: [
                        Rotation {
                            origin.x: modelHolder.width / 2
                            origin.y: modelHolder.height / 2
                            axis { x: 0; y: 1; z: 0 }
                            angle: page.previewYaw
                        }
                    ]
                }

                // Drag handler for smooth 360° yaw rotation
                MouseArea {
                    anchors.fill: parent
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real startX: 0
                    property real startYaw: 0
                    onPressed: function(mouse) {
                        startX = mouse.x
                        startYaw = page.previewYaw
                    }
                    onPositionChanged: function(mouse) {
                        if (!pressed) return
                        var next = (startYaw + (mouse.x - startX) * 0.85) % 360
                        if (next < 0) next += 360
                        page.previewYaw = next
                        page.showBack = (next > 95 && next < 265)
                    }
                }
            }

            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                role: "caption"
                muted: true
                text: qsTr("Drag to rotate")
            }

            // Model toggle (Classic / Slim)
            Segmented {
                width: parent.width
                implicitHeight: 32
                trackColor: Theme.surfaceContainer
                value: page.customVariant
                options: [
                    { value: "classic", label: qsTr("Classic") },
                    { value: "slim",    label: qsTr("Slim") }
                ]
                onPicked: function(v) { page.customVariant = v }
            }

            // Action buttons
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

            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                role: "caption"
                color: page.isMicrosoft ? "#22C55E" : Theme.surfaceContentVariant
                text: page.isMicrosoft
                    ? qsTr("Microsoft • Syncs to Mojang servers")
                    : qsTr("Offline • Local & client-side only")
            }
        }
    }

    // ============================================================
    // RIGHT SCROLLABLE SKIN CATALOG (Fills ALL remaining width!)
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

        // Error Banner (only if Mojang API returns error)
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
                text: page.apiError + " — " + qsTr("Try re-signing in from Accounts if the problem persists.")
            }
        }

        // Scrollable catalog sections
        Flickable {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: errBanner.visible ? errBanner.bottom : rightTopBar.bottom
            anchors.topMargin: 16
            anchors.bottom: parent.bottom
            clip: true
            contentWidth: width
            contentHeight: rightCol.implicitHeight + 28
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

                // 1. SAVED SKINS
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

                        // Active equipped skin card
                        Rectangle {
                            width: 152; height: 184
                            radius: 14
                            color: Theme.surfaceContainer
                            border.width: 2
                            border.color: Theme.primary

                            Image {
                                anchors.centerIn: parent
                                width: 128; height: 156
                                fillMode: Image.PreserveAspectFit
                                smooth: false
                                cache: false
                                source: page.activeSkinPreviewUrl
                            }

                            Rectangle {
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
                        }

                        // Custom uploaded skins
                        Repeater {
                            model: page.filteredCustomSkins
                            delegate: Rectangle {
                                readonly property bool equipped: page.activeSkinKey === modelData.key
                                width: 152; height: 184
                                radius: 14
                                color: Theme.surfaceContainer
                                border.width: equipped ? 2 : 1
                                border.color: equipped ? Theme.primary : Theme.outlineVariant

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

                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 8
                                    width: 22; height: 22; radius: 11
                                    color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.85)
                                    visible: !equipped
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
                                    z: -1
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.busy = true
                                        AppController.applySkin(page.selectedAccountId, modelData.texture, modelData.variant, modelData.key)
                                    }
                                }
                            }
                        }
                    }
                }

                // 2. CAPES (Official Mojang + Custom client-side)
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
                                readonly property bool equipped: page.activeCapeId === modelData.id
                                width: 126; height: 162
                                radius: 14
                                color: Theme.surfaceContainer
                                border.width: equipped ? 2 : 1
                                border.color: equipped ? Theme.primary : Theme.outlineVariant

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
                                    font.bold: equipped
                                    text: modelData.alias
                                }

                                Rectangle {
                                    visible: equipped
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
                                    onClicked: AppController.setOfficialCape(page.selectedAccountId, equipped ? "" : modelData.id)
                                }
                            }
                        }

                        Repeater {
                            model: page.customCapes
                            delegate: Rectangle {
                                readonly property bool equipped: page.activeCustomCapeId === modelData.id
                                width: 126; height: 162
                                radius: 14
                                color: Theme.surfaceContainer
                                border.width: equipped ? 2 : 1
                                border.color: equipped ? Theme.primary : Theme.outlineVariant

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
                                    font.bold: equipped
                                    text: modelData.alias
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: AppController.selectCustomCape(page.selectedAccountId, equipped ? "" : modelData.id)
                                }
                            }
                        }
                    }
                }

                // 3. DEFAULT SKINS (All 99 Modrinth bundled skins!)
                Column {
                    width: parent.width
                    spacing: 12

                    Txt {
                        role: "title"
                        text: (page.defaultsOpen ? "▾ " : "▸ ") + qsTr("Default skins") + " (" + page.filteredBundledSkins.length + ")"
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: page.defaultsOpen = !page.defaultsOpen
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 6
                        visible: page.defaultsOpen
                        Repeater {
                            model: page.sectionNames
                            delegate: Rectangle {
                                readonly property bool sel: page.activeSection === modelData
                                height: 28
                                implicitWidth: secLbl.implicitWidth + 18
                                radius: 14
                                color: sel ? Theme.primary : Theme.surfaceContainer
                                border.width: 1
                                border.color: sel ? Theme.primary : Theme.outlineVariant
                                Txt {
                                    id: secLbl
                                    anchors.centerIn: parent
                                    role: "caption"
                                    font.bold: sel
                                    color: sel ? Theme.primaryContent : Theme.surfaceContent
                                    text: modelData
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.activeSection = modelData
                                }
                            }
                        }
                    }

                    Flow {
                        width: parent.width
                        spacing: 12
                        visible: page.defaultsOpen
                        Repeater {
                            model: page.filteredBundledSkins
                            delegate: Rectangle {
                                readonly property bool equipped: page.activeSkinKey === modelData.key
                                width: 152; height: 184
                                radius: 14
                                color: Theme.surfaceContainer
                                border.width: equipped ? 2 : 1
                                border.color: equipped ? Theme.primary : Theme.outlineVariant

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
                                    visible: equipped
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
                                        page.busy = true
                                        AppController.applySkin(page.selectedAccountId, modelData.texture, modelData.variant, modelData.key)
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
