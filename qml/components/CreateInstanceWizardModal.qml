// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Dialogs
import app.nectar

// Modrinth/Prism-style "Create instance" wizard modal dialog with:
// - Live modpack search (Modrinth & CurseForge toggle)
// - "Quick-start from a project" (renamed from "Start from a mod or modpack")
// - "Upload a modpack" (.mrpack, CurseForge .zip, Prism/MultiMC .zip)
// - "Import instance" (device launcher scanner, multi-select copy, safe delete confirmation)
Item {
    id: modal
    anchors.fill: parent
    visible: false
    z: 998

    signal customSetupRequested
    signal browseRequested(string query)
    signal uploadRequested
    signal importRequested
    signal cancelled

    // Views: "home", "import"
    property string view: "home"
    property string searchSource: "modrinth"
    property string searchContentType: "modpack" // "modpack" on home, "mod" or "modpack" in quickstart
    property var searchResults: []
    property bool searchLoading: false
    property string installingPackId: ""
    property string statusError: ""
    property int searchReqId: 0

    // Import instance state
    property var detectedLaunchers: []
    property string selectedLauncherId: ""
    property string selectedLauncherName: ""
    property var externalInstances: []
    property var selectedImportPaths: []
    property bool deleteAfterImport: false
    property bool importing: false
    property var importedSourcePathsPendingDelete: []

    function open() {
        searchInput.text = ""
        searchResults = []
        searchLoading = false
        installingPackId = ""
        searchContentType = "modpack"
        statusError = ""
        view = "home"
        visible = true
    }

    function close() {
        visible = false
        cancelled()
    }

    function isPathSelected(p) {
        for (var i = 0; i < selectedImportPaths.length; i++) {
            if (selectedImportPaths[i] === p) return true
        }
        return false
    }

    function toggleImportPath(p) {
        var next = []
        var found = false
        for (var i = 0; i < selectedImportPaths.length; i++) {
            if (selectedImportPaths[i] === p) found = true
            else next.push(selectedImportPaths[i])
        }
        if (!found) next.push(p)
        selectedImportPaths = next
    }

    function runModpackSearch() {
        var q = searchInput.text.trim()
        if (q.length === 0) {
            searchResults = []
            searchLoading = false
            return
        }
        searchReqId += 1
        searchLoading = true
        statusError = ""
        AppController.searchContent(JSON.stringify({
            query: q,
            source: searchSource,
            contentType: searchContentType,
            sort: "downloads",
            page: 1,
            pageSize: 6,
            requestId: searchReqId
        }))
    }

    function openImportScanner() {
        view = "import"
        statusError = ""
        selectedImportPaths = []
        selectedLauncherId = ""
        selectedLauncherName = ""
        externalInstances = []
        try {
            detectedLaunchers = JSON.parse(AppController.scanExternalLaunchers() || "[]")
        } catch(e) {
            detectedLaunchers = []
        }
    }

    Timer {
        id: modpackSearchDebounce
        interval: 300
        repeat: false
        onTriggered: modal.runModpackSearch()
    }

    FileDialog {
        id: modpackFileDialog
        title: qsTr("Select Modpack Archive (.mrpack or .zip)")
        nameFilters: ["Modpack archives (*.mrpack *.zip)", "Modrinth modpack (*.mrpack)", "Zip archives (*.zip)"]
        onAccepted: {
            modal.installingPackId = "__archive__"
            modal.statusError = ""
            AppController.installModpackArchive(selectedFile.toString(), "")
        }
    }

    Connections {
        target: AppController

        function onContentSearchFinished(success, resultsJson) {
            if (!modal.visible || modal.view !== "home") return
            if (!success) {
                modal.searchLoading = false
                return
            }
            try {
                var data = JSON.parse(resultsJson)
                if ((data.requestId || 0) !== modal.searchReqId) return
                modal.searchLoading = false
                modal.searchResults = data.items || []
            } catch(e) {
                modal.searchLoading = false
            }
        }

        function onModpackInstallFinished(success, resultJson) {
            if (!modal.visible) return
            modal.installingPackId = ""
            if (success) {
                modal.close()
            } else {
                modal.statusError = resultJson
            }
        }

        function onExternalImportFinished(success, resultJson) {
            if (!modal.visible) return
            modal.importing = false
            if (success) {
                if (modal.deleteAfterImport && modal.selectedImportPaths.length > 0) {
                    modal.importedSourcePathsPendingDelete = modal.selectedImportPaths.slice()
                    deleteWarnPopup.open()
                } else {
                    modal.close()
                }
            } else {
                modal.statusError = qsTr("Failed to import selected instance(s).")
            }
        }
    }

    // Backdrop Scrim matching container curvature
    Rectangle {
        id: scrim
        anchors.fill: parent
        topLeftRadius: Theme.graphite ? 0 : (Theme.fluent ? 8 : 18)
        color: Qt.rgba(0, 0, 0, 0.65)
        opacity: modal.visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        MouseArea {
            anchors.fill: parent
            onClicked: modal.close()
        }
    }

    // Modal Card (100% solid, fully opaque across all themes)
    Rectangle {
        id: dialogCard
        width: Math.min(parent.width - 32, 520)
        implicitHeight: dialogColumn.implicitHeight + 40
        height: Math.min(parent.height - 48, implicitHeight)
        anchors.centerIn: parent
        radius: Theme.radiusLg
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant
        clip: true

        MouseArea { anchors.fill: parent; onClicked: {} }

        // Top-right close button
        IconButton {
            id: closeBtn
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 16
            anchors.rightMargin: 16
            iconPath: Icons.close
            iconSize: 16
            z: 100
            onClicked: modal.close()
        }

        ColumnLayout {
            id: dialogColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            anchors.topMargin: 18
            anchors.bottomMargin: 22
            spacing: 14

            // Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                IconButton {
                    visible: modal.view !== "home"
                    iconPath: Icons.back
                    iconSize: 16
                    onClicked: {
                        if (modal.selectedLauncherId.length > 0) {
                            modal.selectedLauncherId = ""
                            modal.externalInstances = []
                            modal.selectedImportPaths = []
                        } else {
                            modal.view = "home"
                        }
                    }
                }

                Txt {
                    Layout.fillWidth: true
                    role: "headline"
                    size: 19
                    text: modal.view === "import"
                        ? (modal.selectedLauncherName.length > 0 ? qsTr("Import from %1").arg(modal.selectedLauncherName) : qsTr("Import instance"))
                        : qsTr("Create instance")
                }

                Item { width: 36 }
            }

            // Status / Error Banner
            Rectangle {
                Layout.fillWidth: true
                visible: modal.statusError.length > 0
                implicitHeight: errTxt.implicitHeight + 16
                radius: 8
                color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14)
                border.width: 1
                border.color: Theme.error
                Txt {
                    id: errTxt
                    anchors.fill: parent
                    anchors.margins: 8
                    role: "caption"
                    wrapMode: Text.WordWrap
                    color: Theme.error
                    text: modal.statusError
                }
            }

            // ====================================================
            // VIEW 1: HOME (Search Modpacks + 4 Options)
            // ====================================================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 14
                visible: modal.view === "home"

                // Modpack Search with Modrinth/CurseForge Toggle
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Txt {
                            Layout.fillWidth: true
                            role: "label"
                            text: qsTr("Search modpacks to install")
                            color: Theme.surfaceContentVariant
                        }

                        // Mini source toggle
                        Row {
                            spacing: 4
                            Rectangle {
                                height: 24; width: 72
                                radius: 12
                                color: modal.searchSource === "modrinth" ? Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.2) : "transparent"
                                border.width: 1
                                border.color: modal.searchSource === "modrinth" ? "#1BD96A" : Theme.outlineVariant
                                Txt {
                                    anchors.centerIn: parent
                                    role: "caption"
                                    text: "Modrinth"
                                    color: modal.searchSource === "modrinth" ? "#1BD96A" : Theme.surfaceContentVariant
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        modal.searchSource = "modrinth"
                                        if (searchInput.text.trim().length > 0) modal.runModpackSearch()
                                    }
                                }
                            }
                            Rectangle {
                                height: 24; width: 78
                                radius: 12
                                color: modal.searchSource === "curseforge" ? Qt.rgba(0xF1/255, 0x64/255, 0x36/255, 0.2) : "transparent"
                                border.width: 1
                                border.color: modal.searchSource === "curseforge" ? "#F16436" : Theme.outlineVariant
                                Txt {
                                    anchors.centerIn: parent
                                    role: "caption"
                                    text: "CurseForge"
                                    color: modal.searchSource === "curseforge" ? "#F16436" : Theme.surfaceContentVariant
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        modal.searchSource = "curseforge"
                                        if (searchInput.text.trim().length > 0) modal.runModpackSearch()
                                    }
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 42
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainerHighest
                        border.width: searchInput.activeFocus ? 2 : 1
                        border.color: searchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Icon {
                                path: Icons.search
                                width: 16; height: 16
                                color: Theme.surfaceContentVariant
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                font.pixelSize: 13
                                color: Theme.surfaceContent
                                selectByMouse: true
                                verticalAlignment: TextInput.AlignVCenter
                                onTextChanged: modpackSearchDebounce.restart()
                                onAccepted: modal.runModpackSearch()

                                Text {
                                    anchors.fill: parent
                                    text: qsTr("Search modpacks on %1…").arg(modal.searchSource === "modrinth" ? "Modrinth" : "CurseForge")
                                    color: Theme.surfaceContentVariant
                                    opacity: 0.6
                                    font: parent.font
                                    verticalAlignment: Text.AlignVCenter
                                    visible: !parent.text && !parent.activeFocus
                                }
                            }

                            Spinner { visible: modal.searchLoading || modal.installingPackId.length > 0 }
                        }
                    }

                    // Live Modpack Results
                    Column {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: modal.searchResults.length > 0

                        Repeater {
                            model: modal.searchResults.slice(0, 4)
                            Rectangle {
                                required property var modelData
                                width: parent.width
                                height: 50
                                radius: 8
                                color: resHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                                border.width: 1
                                border.color: Theme.outlineVariant

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    RoundedImage {
                                        width: 30; height: 30
                                        Layout.preferredWidth: 30; Layout.preferredHeight: 30
                                        source: modelData.iconUrl || ""
                                        radius: 6
                                        fillMode: Image.PreserveAspectCrop
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Txt {
                                            Layout.fillWidth: true
                                            role: "bodySmall"
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                            text: modelData.title || ""
                                        }
                                        Txt {
                                            Layout.fillWidth: true
                                            role: "caption"
                                            muted: true
                                            elide: Text.ElideRight
                                            text: qsTr("by %1").arg(modelData.author || "Unknown")
                                        }
                                    }

                                    Button {
                                        readonly property bool isThisInstalling: modal.installingPackId === modelData.id
                                        text: isThisInstalling ? qsTr("Installing…") : qsTr("Install")
                                        variant: "fill"
                                        size: "sm"
                                        enabled: modal.installingPackId.length === 0
                                        onClicked: {
                                            modal.installingPackId = modelData.id
                                            modal.statusError = ""
                                            AppController.installModpackRemote(
                                                modelData.source || modal.searchSource,
                                                modelData.id,
                                                modelData.title || ""
                                            )
                                        }
                                    }
                                }

                                MouseArea {
                                    id: resHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.NoButton
                                }
                            }
                        }
                    }
                }

                // "or" Divider
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Divider { Layout.fillWidth: true }
                    Txt { role: "caption"; color: Theme.surfaceContentVariant; text: qsTr("or") }
                    Divider { Layout.fillWidth: true }
                }

                // Choose instance type
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Txt {
                        role: "label"
                        text: qsTr("Choose instance type")
                        color: Theme.surfaceContentVariant
                    }

                    // 1. Custom Setup
                    Rectangle {
                        Layout.fillWidth: true
                        height: 62
                        radius: Theme.radiusMd
                        color: customHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: customHover.containsMouse ? Theme.outline : Theme.outlineVariant
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 14
                            Rectangle {
                                width: 38; height: 38; radius: Theme.radiusSm; color: Theme.surfaceContainerHighest
                                Icon { anchors.centerIn: parent; path: Icons.cube; width: 20; height: 20; color: Theme.primary }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Txt { role: "title"; size: 14; text: qsTr("Custom setup") }
                                Txt { role: "body"; size: 12; color: Theme.surfaceContentVariant; text: qsTr("Start from scratch by picking a loader and game version.") }
                            }
                        }
                        MouseArea {
                            id: customHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { modal.close(); modal.customSetupRequested() }
                        }
                    }

                    // 2. Quick-start from a project (renamed from "Start from a mod or modpack")
                    Rectangle {
                        Layout.fillWidth: true
                        height: 62
                        radius: Theme.radiusMd
                        color: quickHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: quickHover.containsMouse ? Theme.outline : Theme.outlineVariant
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 14
                            Rectangle {
                                width: 38; height: 38; radius: Theme.radiusSm; color: Theme.surfaceContainerHighest
                                Icon { anchors.centerIn: parent; path: Icons.compass; width: 20; height: 20; color: Theme.primary }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Txt { role: "title"; size: 14; text: qsTr("Quick-start from a project") }
                                Txt { role: "body"; size: 12; color: Theme.surfaceContentVariant; text: qsTr("Pick a mod or modpack and we auto-configure its version & loader.") }
                            }
                        }
                        MouseArea {
                            id: quickHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                modal.searchContentType = "modpack"
                                searchInput.forceActiveFocus()
                            }
                        }
                    }

                    // 3. Upload a modpack (.mrpack, CurseForge .zip, Prism .zip)
                    Rectangle {
                        Layout.fillWidth: true
                        height: 62
                        radius: Theme.radiusMd
                        color: uploadHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: uploadHover.containsMouse ? Theme.outline : Theme.outlineVariant
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 14
                            Rectangle {
                                width: 38; height: 38; radius: Theme.radiusSm; color: Theme.surfaceContainerHighest
                                Icon { anchors.centerIn: parent; path: Icons.upload; width: 20; height: 20; color: Theme.primary }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Txt { role: "title"; size: 14; text: qsTr("Upload a modpack") }
                                Txt { role: "body"; size: 12; color: Theme.surfaceContentVariant; text: qsTr("Install from .mrpack, CurseForge .zip, or Prism .zip.") }
                            }
                        }
                        MouseArea {
                            id: uploadHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: modpackFileDialog.open()
                        }
                    }

                    // 4. Import instance (Device launcher scanner)
                    Rectangle {
                        Layout.fillWidth: true
                        height: 62
                        radius: Theme.radiusMd
                        color: importHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: importHover.containsMouse ? Theme.outline : Theme.outlineVariant
                        RowLayout {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 14
                            Rectangle {
                                width: 38; height: 38; radius: Theme.radiusSm; color: Theme.surfaceContainerHighest
                                Icon { anchors.centerIn: parent; path: Icons.deck; width: 20; height: 20; color: Theme.primary }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                Txt { role: "title"; size: 14; text: qsTr("Import instance") }
                                Txt { role: "body"; size: 12; color: Theme.surfaceContentVariant; text: qsTr("Scan launchers on this device and import multiple instances.") }
                            }
                        }
                        MouseArea {
                            id: importHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: modal.openImportScanner()
                        }
                    }
                }
            }

            // ====================================================
            // VIEW 2: IMPORT INSTANCE (Device Scanner + Multi-Select)
            // ====================================================
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 12
                visible: modal.view === "import"

                // Launcher List
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: modal.selectedLauncherId.length === 0

                    Txt {
                        role: "bodySmall"
                        muted: true
                        text: modal.detectedLaunchers.length > 0
                            ? qsTr("Select a launcher detected on your device:")
                            : qsTr("No supported launchers were found on this device.")
                    }

                    Repeater {
                        model: modal.detectedLaunchers
                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            height: 54
                            radius: Theme.radiusMd
                            color: lHover.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.outlineVariant
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                                Icon { width: 20; height: 20; path: Icons.deck; color: Theme.primary }
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Txt { role: "body"; font.weight: Font.DemiBold; text: modelData.name }
                                    Txt { role: "caption"; muted: true; text: qsTr("%1 instance(s) found").arg(modelData.instanceCount) }
                                }
                                Icon { width: 14; height: 14; path: Icons.chevronRight; color: Theme.surfaceContentVariant }
                            }
                            MouseArea {
                                id: lHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    modal.selectedLauncherId = modelData.id
                                    modal.selectedLauncherName = modelData.name
                                    modal.selectedImportPaths = []
                                    try {
                                        modal.externalInstances = JSON.parse(AppController.listExternalInstances(modelData.id) || "[]")
                                    } catch(e) {
                                        modal.externalInstances = []
                                    }
                                }
                            }
                        }
                    }
                }

                // Multi-Select Instances List
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    visible: modal.selectedLauncherId.length > 0

                    Txt {
                        role: "bodySmall"
                        muted: true
                        text: qsTr("Choose instances to copy into Nectar:")
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 210
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant
                        clip: true

                        ListView {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6
                            model: modal.externalInstances
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool checked: modal.isPathSelected(modelData.path)
                                width: parent ? parent.width : 400
                                height: 46
                                radius: 8
                                color: checked
                                    ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14)
                                    : (instPickMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                                border.width: 1
                                border.color: checked ? Theme.primary : Theme.outlineVariant

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                                    Rectangle {
                                        width: 18; height: 18; radius: 4
                                        color: parent.parent.checked ? Theme.primary : "transparent"
                                        border.width: 1
                                        border.color: parent.parent.checked ? Theme.primary : Theme.outlineVariant
                                        Icon {
                                            anchors.centerIn: parent; width: 12; height: 12
                                            path: Icons.check; color: Theme.primaryContent
                                            visible: parent.parent.parent.checked
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true; spacing: 1
                                        Txt { role: "bodySmall"; font.weight: Font.DemiBold; elide: Text.ElideRight; Layout.fillWidth: true; text: modelData.name }
                                        Txt { role: "caption"; muted: true; text: "MC " + modelData.mcVersion + " · " + modelData.loader }
                                    }
                                }

                                MouseArea {
                                    id: instPickMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: modal.toggleImportPath(modelData.path)
                                }
                            }
                        }
                    }

                    // Optional Delete After Import checkbox
                    Rectangle {
                        Layout.fillWidth: true
                        height: 36
                        radius: 8
                        color: "transparent"
                        RowLayout {
                            anchors.fill: parent; spacing: 8
                            Rectangle {
                                width: 16; height: 16; radius: 4
                                color: modal.deleteAfterImport ? Theme.error : "transparent"
                                border.width: 1
                                border.color: modal.deleteAfterImport ? Theme.error : Theme.outlineVariant
                                Icon {
                                    anchors.centerIn: parent; width: 10; height: 10
                                    path: Icons.check; color: "#FFFFFF"
                                    visible: modal.deleteAfterImport
                                }
                            }
                            Txt {
                                Layout.fillWidth: true
                                role: "caption"
                                text: qsTr("Delete from %1 after import completes (asks confirmation)").arg(modal.selectedLauncherName)
                                color: modal.deleteAfterImport ? Theme.error : Theme.surfaceContentVariant
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: modal.deleteAfterImport = !modal.deleteAfterImport
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Item { Layout.fillWidth: true }
                        Button {
                            text: qsTr("Cancel")
                            variant: "outline"
                            size: "sm"
                            onClicked: modal.close()
                        }
                        Button {
                            text: modal.importing ? qsTr("Importing…") : qsTr("Import Selected (%1)").arg(modal.selectedImportPaths.length)
                            variant: "fill"
                            size: "sm"
                            busy: modal.importing
                            enabled: !modal.importing && modal.selectedImportPaths.length > 0
                            onClicked: {
                                modal.importing = true
                                modal.statusError = ""
                                AppController.importExternalInstances(
                                    modal.selectedLauncherId,
                                    JSON.stringify(modal.selectedImportPaths)
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    // ====================================================
    // SAFE DELETE WARNING POPUP
    // ====================================================
    Popup {
        id: deleteWarnPopup
        anchors.centerIn: parent
        width: 400
        modal: true
        padding: 20
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.65) }
        background: Rectangle {
            radius: Theme.radiusLg
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.error
        }

        contentItem: ColumnLayout {
            spacing: 14
            RowLayout {
                spacing: 10
                Icon { width: 20; height: 20; path: Icons.warning; color: Theme.error }
                Txt { role: "title"; font.weight: Font.DemiBold; text: qsTr("Delete Original Instances?") }
            }
            Txt {
                Layout.fillWidth: true
                role: "bodySmall"
                wrapMode: Text.WordWrap
                color: Theme.surfaceContentVariant
                text: qsTr("Import completed safely! Permanently delete %1 instance(s) from %2? This cannot be undone.").arg(modal.importedSourcePathsPendingDelete.length).arg(modal.selectedLauncherName)
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Item { Layout.fillWidth: true }
                Button {
                    text: qsTr("Keep Originals")
                    variant: "outline"
                    size: "sm"
                    onClicked: {
                        deleteWarnPopup.close()
                        modal.close()
                    }
                }
                Button {
                    text: qsTr("Confirm Delete")
                    variant: "fill"
                    size: "sm"
                    onClicked: {
                        AppController.deleteExternalInstances(JSON.stringify(modal.importedSourcePathsPendingDelete))
                        deleteWarnPopup.close()
                        modal.close()
                    }
                }
            }
        }
    }
}
