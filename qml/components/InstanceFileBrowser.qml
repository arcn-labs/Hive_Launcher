// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Native Nectar in-app File Browser for an instance's minecraft/ directory.
// Supports directory navigation, breadcrumbs, sorting, search, file/folder creation,
// renaming, deletion with confirmation, inline text editing, and image preview.
Item {
    id: browser
    property string instanceId: ""

    // Navigation & listing state
    property string currentSubPath: ""
    property var entries: []
    property string searchQuery: ""
    property string sortKey: "name" // "name", "size", "modified"
    property bool sortAsc: true
    property var selectedMap: ({})
    property int selectedCount: 0

    // Inline editor / preview state
    property string activeViewMode: "list" // "list", "editor", "image"
    property string activeFilePath: ""
    property string activeFileName: ""
    property string activeImageSource: ""
    property string editorOriginalText: ""
    property bool editorDirty: false

    // Dialog target state
    property string createMode: "folder" // "folder" or "file"
    property var actionTarget: null
    property bool bulkDeleteMode: false

    readonly property var breadcrumbParts: {
        if (!currentSubPath || currentSubPath.trim() === "") return []
        return currentSubPath.split("/").filter(function(p) { return p.length > 0 })
    }

    readonly property var filteredEntries: {
        var list = (browser.entries || []).slice()
        var q = browser.searchQuery.trim().toLowerCase()
        if (q.length > 0) {
            list = list.filter(function(e) {
                return e.name && e.name.toLowerCase().indexOf(q) !== -1
            })
        }

        var key = browser.sortKey
        var dir = browser.sortAsc ? 1 : -1
        list.sort(function(a, b) {
            // Always keep directories grouped above files
            if (a.is_dir !== b.is_dir) return a.is_dir ? -1 : 1
            if (key === "size") {
                var sa = a.is_dir ? (a.item_count || 0) : (a.size_bytes || 0)
                var sb = b.is_dir ? (b.item_count || 0) : (b.size_bytes || 0)
                if (sa !== sb) return (sa - sb) * dir
            } else if (key === "modified") {
                var ma = a.modified_ts || 0
                var mb = b.modified_ts || 0
                if (ma !== mb) return (ma - mb) * dir
            }
            return (a.name || "").toLowerCase().localeCompare((b.name || "").toLowerCase()) * dir
        })
        return list
    }

    property string lastFilesFingerprint: ""

    function reload() {
        if (!browser.instanceId) {
            entries = []
            lastFilesFingerprint = ""
            return
        }
        try {
            lastFilesFingerprint = AppController.getInstanceFilesFingerprint(browser.instanceId, browser.currentSubPath)
            entries = JSON.parse(AppController.getInstanceFiles(browser.instanceId, browser.currentSubPath))
        } catch(e) {
            entries = []
        }
        clearSelection()
    }

    function checkHotReload() {
        if (!browser.instanceId || !browser.visible || browser.activeViewMode !== "list") return
        var fp = AppController.getInstanceFilesFingerprint(browser.instanceId, browser.currentSubPath)
        if (fp !== browser.lastFilesFingerprint) {
            browser.reload()
        }
    }

    onVisibleChanged: {
        if (visible && instanceId.length > 0 && activeViewMode === "list") {
            checkHotReload()
        }
    }

    Timer {
        interval: 650
        repeat: true
        running: browser.visible && browser.instanceId.length > 0 && browser.activeViewMode === "list"
        onTriggered: browser.checkHotReload()
    }

    function resetToRoot() {
        closePreviewOrEditor()
        currentSubPath = ""
        searchQuery = ""
        searchInput.text = ""
        reload()
    }

    function navigateTo(subPath) {
        closePreviewOrEditor()
        currentSubPath = subPath || ""
        searchQuery = ""
        searchInput.text = ""
        reload()
    }

    function goUp() {
        if (!currentSubPath || currentSubPath.length === 0) return
        var parts = breadcrumbParts.slice()
        parts.pop()
        navigateTo(parts.join("/"))
    }

    function toggleSort(key) {
        if (sortKey === key) {
            sortAsc = !sortAsc
        } else {
            sortKey = key
            sortAsc = (key === "name")
        }
    }

    function clearSelection() {
        selectedMap = ({})
        selectedCount = 0
    }

    function toggleSelect(relPath) {
        var next = Object.assign({}, selectedMap)
        if (next[relPath]) {
            delete next[relPath]
        } else {
            next[relPath] = true
        }
        selectedMap = next
        selectedCount = Object.keys(next).length
    }

    function toggleSelectAll() {
        var list = filteredEntries
        if (list.length === 0) return
        if (selectedCount >= list.length) {
            clearSelection()
        } else {
            var next = {}
            for (var i = 0; i < list.length; i++) {
                next[list[i].rel_path] = true
            }
            selectedMap = next
            selectedCount = list.length
        }
    }

    function copySelectedNames() {
        var names = []
        for (var k in browser.selectedMap) {
            var parts = k.split("/")
            names.push(parts[parts.length - 1])
        }
        if (names.length > 0) {
            AppController.copyToClipboard(names.join("\n"))
            AppController.toast(qsTr("Copied %1 filename(s)").arg(names.length))
        }
    }

    function copySelectedPaths() {
        var paths = Object.keys(browser.selectedMap)
        if (paths.length > 0) {
            AppController.copyToClipboard(paths.join("\n"))
            AppController.toast(qsTr("Copied %1 path(s)").arg(paths.length))
        }
    }

    function isImageExt(ext) {
        var e = (ext || "").toLowerCase()
        return e === "png" || e === "jpg" || e === "jpeg" || e === "webp" || e === "bmp" || e === "gif"
    }

    function openEntry(entry) {
        if (!entry) return
        if (entry.is_dir) {
            navigateTo(entry.rel_path)
            return
        }
        if (entry.is_editable) {
            var text = AppController.readInstanceTextFile(browser.instanceId, entry.rel_path)
            activeFilePath = entry.rel_path
            activeFileName = entry.name
            editorOriginalText = text
            fileEditorArea.text = text
            editorDirty = false
            activeViewMode = "editor"
            return
        }
        if (isImageExt(entry.extension)) {
            var absPath = AppController.getInstanceFileAbsPath(browser.instanceId, entry.rel_path)
            if (absPath.length > 0) {
                activeFilePath = entry.rel_path
                activeFileName = entry.name
                activeImageSource = "file://" + absPath
                activeViewMode = "image"
                return
            }
        }
        AppController.openInstancePath(browser.instanceId, entry.rel_path)
    }

    function closePreviewOrEditor() {
        activeViewMode = "list"
        activeFilePath = ""
        activeFileName = ""
        activeImageSource = ""
        editorOriginalText = ""
        editorDirty = false
    }

    function saveEditorFile() {
        if (!activeFilePath) return
        if (AppController.writeInstanceTextFile(browser.instanceId, activeFilePath, fileEditorArea.text)) {
            editorOriginalText = fileEditorArea.text
            editorDirty = false
            reload()
        }
    }

    function iconForEntry(entry) {
        if (!entry) return Icons.file
        if (entry.is_dir) {
            var n = (entry.name || "").toLowerCase()
            if (n === "mods") return Icons.modBlocks
            if (n === "resourcepacks") return Icons.brush
            if (n === "shaderpacks") return Icons.sparkle
            if (n === "saves") return Icons.compass
            if (n === "screenshots") return Icons.camera
            if (n === "config" || n === "configs") return Icons.settings
            if (n === "logs" || n === "crash-reports") return Icons.terminal
            if (n === "datapacks") return Icons.fileCode
            return Icons.folder
        }
        var ext = (entry.extension || "").toLowerCase()
        if (ext === "json" || ext === "json5" || ext === "toml" || ext === "yml" || ext === "yaml" || ext === "cfg" || ext === "conf" || ext === "properties" || ext === "ini" || ext === "mcmeta" || ext === "xml") {
            return Icons.fileCode
        }
        if (ext === "txt" || ext === "log" || ext === "md" || ext === "csv") {
            return Icons.fileText
        }
        if (isImageExt(ext)) {
            return Icons.photo
        }
        if (ext === "jar" || ext === "zip" || ext === "gz" || ext === "mrpack" || ext === "rar" || ext === "7z") {
            return Icons.archive
        }
        return Icons.file
    }

    function formatBytes(bytes) {
        if (!bytes || bytes <= 0) return "0 B"
        var units = ["B", "KB", "MB", "GB"]
        var i = Math.floor(Math.log(bytes) / Math.log(1024))
        if (i < 0) i = 0
        if (i >= units.length) i = units.length - 1
        var val = bytes / Math.pow(1024, i)
        return (i === 0 ? val.toFixed(0) : val.toFixed(1)) + " " + units[i]
    }

    onInstanceIdChanged: {
        if (instanceId.length > 0) {
            resetToRoot()
        } else {
            entries = []
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ========================================================
        // TOP TOOLBAR: Breadcrumbs + Search + Actions
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            visible: browser.activeViewMode === "list"

            // Home button
            IconButton {
                iconPath: Icons.home
                label: qsTr("Instance Root")
                tonal: browser.currentSubPath.length === 0
                onClicked: browser.navigateTo("")
            }

            // Up button
            IconButton {
                iconPath: Icons.arrowUp
                label: qsTr("Parent Folder")
                tonal: true
                enabled: browser.currentSubPath.length > 0
                opacity: enabled ? 1.0 : 0.4
                onClicked: browser.goUp()
            }

            // Breadcrumb Pill Bar
            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: Theme.radiusSm
                color: Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outlineVariant
                clip: true

                Flickable {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    contentWidth: crumbRow.implicitWidth
                    contentHeight: height
                    flickableDirection: Flickable.HorizontalFlick
                    clip: true

                    RowLayout {
                        id: crumbRow
                        height: parent.height
                        spacing: 4

                        Rectangle {
                            height: 24
                            implicitWidth: rootLabel.implicitWidth + 12
                            radius: Theme.radiusSm
                            color: rootHov.containsMouse ? Theme.surfaceContainerHighest : "transparent"

                            Txt {
                                id: rootLabel
                                anchors.centerIn: parent
                                role: "bodySmall"
                                font.bold: browser.breadcrumbParts.length === 0
                                text: "minecraft"
                                color: browser.breadcrumbParts.length === 0 ? Theme.primary : Theme.surfaceContentVariant
                            }

                            MouseArea {
                                id: rootHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: browser.navigateTo("")
                            }
                        }

                        Repeater {
                            model: browser.breadcrumbParts

                            RowLayout {
                                spacing: 4

                                Icon {
                                    path: Icons.chevronRight
                                    width: 12; height: 12
                                    color: Theme.surfaceContentVariant
                                    opacity: 0.6
                                }

                                Rectangle {
                                    id: segPill
                                    readonly property bool isLast: index === browser.breadcrumbParts.length - 1
                                    height: 24
                                    implicitWidth: segTxt.implicitWidth + 12
                                    radius: Theme.radiusSm
                                    color: segHov.containsMouse ? Theme.surfaceContainerHighest : (segPill.isLast ? Theme.primaryContainer : "transparent")

                                    Txt {
                                        id: segTxt
                                        anchors.centerIn: parent
                                        role: "bodySmall"
                                        font.bold: segPill.isLast
                                        text: modelData
                                        color: segPill.isLast ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                                    }

                                    MouseArea {
                                        id: segHov
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var target = browser.breadcrumbParts.slice(0, index + 1).join("/")
                                            browser.navigateTo(target)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Search input
            Rectangle {
                Layout.preferredWidth: 210
                height: 36
                radius: Theme.radiusSm
                color: Theme.surfaceContainerHighest
                border.width: searchInput.activeFocus ? 1.5 : 1
                border.color: searchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 6

                    Icon {
                        path: Icons.search
                        width: 14; height: 14
                        color: Theme.surfaceContentVariant
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        font.pixelSize: 13
                        color: Theme.surfaceContent
                        selectByMouse: true
                        verticalAlignment: TextInput.AlignVCenter
                        onTextChanged: browser.searchQuery = text

                        Text {
                            anchors.fill: parent
                            text: qsTr("Filter files...")
                            color: Theme.surfaceContentVariant
                            opacity: 0.6
                            font: parent.font
                            verticalAlignment: Text.AlignVCenter
                            visible: !parent.text && !parent.activeFocus
                        }
                    }

                    Rectangle {
                        width: 18; height: 18; radius: 9
                        visible: searchInput.text.length > 0
                        color: clrHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                        Icon {
                            anchors.centerIn: parent
                            path: Icons.close
                            width: 11; height: 11
                            color: Theme.surfaceContentVariant
                        }

                        MouseArea {
                            id: clrHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: searchInput.text = ""
                        }
                    }
                }
            }

            // Refresh button
            IconButton {
                iconPath: Icons.refresh
                label: qsTr("Refresh")
                tonal: true
                onClicked: browser.reload()
            }

            // New / Actions dropdown button
            Item {
                width: newBtn.implicitWidth
                height: newBtn.implicitHeight

                Button {
                    id: newBtn
                    variant: "tonal"
                    iconPath: Icons.plus
                    text: qsTr("New")
                    onClicked: createMenuPopup.open()
                }

                Popup {
                    id: createMenuPopup
                    y: parent.height + 6
                    x: parent.width - width
                    width: 200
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
                            Layout.fillWidth: true; height: 34; radius: Theme.radiusSm
                            color: nfHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; spacing: 8
                                Icon { path: Icons.folderPlus; width: 15; height: 15; color: Theme.primary }
                                Txt { role: "bodySmall"; text: qsTr("New Folder") }
                            }
                            MouseArea {
                                id: nfHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    createMenuPopup.close()
                                    browser.createMode = "folder"
                                    createInput.text = ""
                                    createDialog.open()
                                    createInput.forceActiveFocus()
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true; height: 34; radius: Theme.radiusSm
                            color: nfileHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; spacing: 8
                                Icon { path: Icons.fileText; width: 15; height: 15; color: Theme.surfaceContentVariant }
                                Txt { role: "bodySmall"; text: qsTr("New File") }
                            }
                            MouseArea {
                                id: nfileHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    createMenuPopup.close()
                                    browser.createMode = "file"
                                    createInput.text = ""
                                    createDialog.open()
                                    createInput.forceActiveFocus()
                                }
                            }
                        }

                        Divider { Layout.fillWidth: true }

                        Rectangle {
                            Layout.fillWidth: true; height: 34; radius: Theme.radiusSm
                            color: extHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 10; spacing: 8
                                Icon { path: Icons.openExternal; width: 15; height: 15; color: Theme.surfaceContentVariant }
                                Txt { role: "bodySmall"; text: qsTr("Open in File Manager") }
                            }
                            MouseArea {
                                id: extHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    createMenuPopup.close()
                                    AppController.openInstancePath(browser.instanceId, browser.currentSubPath)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ========================================================
        // BULK SELECTION ACTION BAR (when 1+ rows checked)
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: Theme.radiusSm
            color: Theme.primaryContainer
            border.width: 1
            border.color: Theme.primary
            visible: browser.activeViewMode === "list" && browser.selectedCount > 0

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                spacing: 8

                Txt {
                    role: "label"
                    font.bold: true
                    color: Theme.primaryContainerContent
                    text: qsTr("%1 selected").arg(browser.selectedCount)
                }

                Item { Layout.fillWidth: true }

                Button {
                    size: "sm"
                    variant: "tonal"
                    text: (browser.filteredEntries.length > 0 && browser.selectedCount >= browser.filteredEntries.length)
                        ? qsTr("Deselect All")
                        : qsTr("Select All")
                    onClicked: browser.toggleSelectAll()
                }

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.copy
                    text: qsTr("Copy Names")
                    onClicked: browser.copySelectedNames()
                }

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.trash
                    text: qsTr("Delete")
                    onClicked: {
                        browser.bulkDeleteMode = true
                        browser.actionTarget = null
                        deleteConfirmDialog.open()
                    }
                }

                IconButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    iconPath: Icons.close
                    label: qsTr("Clear Selection")
                    onClicked: browser.clearSelection()
                }
            }
        }

        // ========================================================
        // MODE A: DIRECTORY FILE TABLE
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true
            visible: browser.activeViewMode === "list"

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 1
                spacing: 0

                // Table Column Header
                Rectangle {
                    Layout.fillWidth: true
                    height: 40
                    topLeftRadius: Math.max(0, Theme.radiusMd - 1)
                    topRightRadius: Math.max(0, Theme.radiusMd - 1)
                    bottomLeftRadius: 0
                    bottomRightRadius: 0
                    color: Theme.surfaceContainerHigh

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 12

                        // Select All Checkbox
                        Rectangle {
                            readonly property bool allSelected: browser.filteredEntries.length > 0 && browser.selectedCount >= browser.filteredEntries.length
                            width: 18; height: 18
                            radius: 5
                            color: allSelected ? Theme.primary : "transparent"
                            border.width: allSelected ? 0 : 1.5
                            border.color: Theme.outlineVariant

                            Icon {
                                anchors.centerIn: parent
                                width: 12; height: 12
                                path: Icons.check
                                color: Theme.primaryContent
                                visible: parent.allSelected
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: browser.toggleSelectAll()
                            }
                        }

                        // Name header (sortable)
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            RowLayout {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5

                                Txt {
                                    role: "label"
                                    font.bold: browser.sortKey === "name"
                                    text: qsTr("Name")
                                    color: browser.sortKey === "name" ? Theme.primary : Theme.surfaceContentVariant
                                }

                                Icon {
                                    visible: browser.sortKey === "name"
                                    path: browser.sortAsc ? Icons.chevronUp : Icons.chevronDown
                                    width: 12; height: 12
                                    color: Theme.primary
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: browser.toggleSort("name")
                            }
                        }

                        // Size header (sortable)
                        Item {
                            Layout.preferredWidth: 100
                            Layout.fillHeight: true

                            RowLayout {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5

                                Txt {
                                    role: "label"
                                    font.bold: browser.sortKey === "size"
                                    text: qsTr("Size")
                                    color: browser.sortKey === "size" ? Theme.primary : Theme.surfaceContentVariant
                                }

                                Icon {
                                    visible: browser.sortKey === "size"
                                    path: browser.sortAsc ? Icons.chevronUp : Icons.chevronDown
                                    width: 12; height: 12
                                    color: Theme.primary
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: browser.toggleSort("size")
                            }
                        }

                        // Modified header (sortable)
                        Item {
                            Layout.preferredWidth: 165
                            Layout.fillHeight: true

                            RowLayout {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 5

                                Txt {
                                    role: "label"
                                    font.bold: browser.sortKey === "modified"
                                    text: qsTr("Modified")
                                    color: browser.sortKey === "modified" ? Theme.primary : Theme.surfaceContentVariant
                                }

                                Icon {
                                    visible: browser.sortKey === "modified"
                                    path: browser.sortAsc ? Icons.chevronUp : Icons.chevronDown
                                    width: 12; height: 12
                                    color: Theme.primary
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: browser.toggleSort("modified")
                            }
                        }

                        // Actions column header
                        Txt {
                            Layout.preferredWidth: 40
                            horizontalAlignment: Text.AlignRight
                            role: "label"
                            text: ""
                            color: Theme.surfaceContentVariant
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Theme.outlineVariant
                    }
                }

                // Entries List
                ScrollView {
                    id: filesScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    ScrollBar.vertical: ScrollBar {
                        id: filesVScroll
                        parent: filesScroll
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        anchors.rightMargin: 3
                        anchors.topMargin: 3
                        anchors.bottomMargin: 3
                        z: 10
                        width: 6
                        policy: ScrollBar.AsNeeded
                        minimumSize: height > 36 ? (36 / height) : 0.08
                        contentItem: Rectangle {
                            implicitWidth: 6
                            implicitHeight: 36
                            radius: 3
                            color: filesVScroll.pressed ? Theme.primary : (filesVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }
                        background: Item {}
                    }

                    ListView {
                        id: filesListView
                        width: filesScroll.availableWidth
                        model: browser.filteredEntries
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: fileRow
                            readonly property bool isSelected: !!browser.selectedMap[modelData.rel_path]
                            readonly property bool isHovered: rowHov.hovered
                            width: filesListView.width
                            height: 50
                            color: "transparent"

                            HoverHandler {
                                id: rowHov
                                cursorShape: Qt.PointingHandCursor
                            }

                            // Smooth flicker-free hover background
                            Rectangle {
                                id: rowHoverBg
                                anchors.fill: parent
                                color: Theme.surfaceContainerHighest
                                opacity: (!fileRow.isSelected && fileRow.isHovered) ? 1.0 : 0.0
                                Behavior on opacity {
                                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                }
                            }

                            // Smooth selection background
                            Rectangle {
                                id: rowSelectedBg
                                anchors.fill: parent
                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14)
                                opacity: fileRow.isSelected ? 1.0 : 0.0
                                Behavior on opacity {
                                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                                }
                            }

                            // Click row to open folder / edit text / preview image
                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    if (mouse.button === Qt.RightButton) {
                                        fileContextMenu.showAt(rowArea, mouse.x, mouse.y, modelData)
                                    } else {
                                        browser.openEntry(modelData)
                                    }
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 12

                                // Row Checkbox
                                Rectangle {
                                    width: 18; height: 18
                                    radius: 5
                                    color: fileRow.isSelected ? Theme.primary : "transparent"
                                    border.width: fileRow.isSelected ? 0 : 1.5
                                    border.color: cbHov.containsMouse ? Theme.primary : Theme.outlineVariant

                                    Icon {
                                        anchors.centerIn: parent
                                        width: 12; height: 12
                                        path: Icons.check
                                        color: Theme.primaryContent
                                        visible: fileRow.isSelected
                                    }

                                    MouseArea {
                                        id: cbHov
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(mouse) {
                                            mouse.accepted = true
                                            browser.toggleSelect(modelData.rel_path)
                                        }
                                    }
                                }

                                // Icon Badge
                                Rectangle {
                                    width: 32; height: 32
                                    radius: Theme.radiusSm
                                    color: modelData.is_dir ? Theme.primaryContainer : Theme.surfaceContainerHigh

                                    Icon {
                                        anchors.centerIn: parent
                                        width: 16; height: 16
                                        path: browser.iconForEntry(modelData)
                                        color: modelData.is_dir ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                                    }
                                }

                                // Name & subtle type badge (fixed layout width avoids jitter)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Txt {
                                        Layout.fillWidth: true
                                        role: "body"
                                        font.bold: modelData.is_dir
                                        text: modelData.name || ""
                                        elide: Text.ElideRight
                                    }

                                    Rectangle {
                                        visible: modelData.is_editable
                                        opacity: fileRow.isHovered ? 1.0 : 0.0
                                        Behavior on opacity { NumberAnimation { duration: 120 } }
                                        height: 20
                                        implicitWidth: editBadgeTxt.implicitWidth + 12
                                        radius: 10
                                        color: Theme.surfaceContainerHigh
                                        border.width: 1
                                        border.color: Theme.outlineVariant

                                        Txt {
                                            id: editBadgeTxt
                                            anchors.centerIn: parent
                                            role: "caption"
                                            text: qsTr("Edit")
                                            color: Theme.primary
                                        }
                                    }
                                }

                                // Size or Item Count
                                Txt {
                                    Layout.preferredWidth: 100
                                    role: "caption"
                                    muted: true
                                    text: modelData.is_dir
                                        ? qsTr("%1 items").arg(modelData.item_count)
                                        : browser.formatBytes(modelData.size_bytes)
                                    elide: Text.ElideRight
                                }

                                // Modified Timestamp
                                Txt {
                                    Layout.preferredWidth: 165
                                    role: "caption"
                                    muted: true
                                    text: modelData.modified_at || ""
                                    elide: Text.ElideRight
                                }

                                // Row Actions Button (...) -> opens right below the 3-dot button
                                Item {
                                    Layout.preferredWidth: 40
                                    Layout.fillHeight: true

                                    IconButton {
                                        id: rowMoreBtn
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        iconPath: Icons.more
                                        label: qsTr("Actions")
                                        onClicked: fileContextMenu.showAt(
                                            rowMoreBtn,
                                            rowMoreBtn.width - fileContextMenu.width,
                                            rowMoreBtn.height + 4,
                                            modelData
                                        )
                                    }
                                }
                            }

                            // Subtle row divider
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                height: 1
                                color: Theme.outlineVariant
                                opacity: 0.45
                            }
                        }

                        // Empty Folder / No Filter Match State
                        Item {
                            anchors.centerIn: parent
                            width: parent.width
                            height: 220
                            visible: filesListView.count === 0

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 10

                                Icon {
                                    Layout.alignment: Qt.AlignHCenter
                                    path: browser.searchQuery.length > 0 ? Icons.search : Icons.folder
                                    width: 40; height: 40
                                    color: Theme.surfaceContentVariant
                                    opacity: 0.7
                                }

                                Txt {
                                    Layout.alignment: Qt.AlignHCenter
                                    role: "title"
                                    text: browser.searchQuery.length > 0
                                        ? qsTr("No matching files")
                                        : qsTr("This folder is empty")
                                }

                                Txt {
                                    Layout.alignment: Qt.AlignHCenter
                                    role: "bodySmall"
                                    muted: true
                                    text: browser.searchQuery.length > 0
                                        ? qsTr("Try clearing your search filter.")
                                        : qsTr("Create a folder or open this directory in your system file manager.")
                                }

                                RowLayout {
                                    Layout.alignment: Qt.AlignHCenter
                                    spacing: 8
                                    visible: browser.searchQuery.length === 0

                                    Button {
                                        variant: "tonal"
                                        iconPath: Icons.folderPlus
                                        text: qsTr("New Folder")
                                        onClicked: {
                                            browser.createMode = "folder"
                                            createInput.text = ""
                                            createDialog.open()
                                            createInput.forceActiveFocus()
                                        }
                                    }

                                    Button {
                                        variant: "tonal"
                                        iconPath: Icons.openExternal
                                        text: qsTr("Open Externally")
                                        onClicked: AppController.openInstancePath(browser.instanceId, browser.currentSubPath)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ========================================================
        // MODE B: BUILT-IN TEXT / CONFIG EDITOR
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true
            visible: browser.activeViewMode === "editor"

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                // Editor Header Bar
                Rectangle {
                    Layout.fillWidth: true
                    height: 38
                    topLeftRadius: Math.max(0, Theme.radiusMd - 1)
                    topRightRadius: Math.max(0, Theme.radiusMd - 1)
                    bottomLeftRadius: 0
                    bottomRightRadius: 0
                    color: Theme.surfaceContainerHigh

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Button {
                            size: "sm"
                            variant: "tonal"
                            iconPath: Icons.back
                            text: qsTr("Back")
                            onClicked: browser.closePreviewOrEditor()
                        }

                        Icon {
                            path: Icons.fileCode
                            width: 15; height: 15
                            color: Theme.primary
                        }

                        Txt {
                            role: "bodySmall"
                            font.bold: true
                            text: browser.activeFilePath
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }

                        // Unsaved indicator pill
                        Rectangle {
                            visible: browser.editorDirty
                            height: 20
                            implicitWidth: dirtyTxt.implicitWidth + 12
                            radius: 10
                            color: Theme.primaryContainer

                            Txt {
                                id: dirtyTxt
                                anchors.centerIn: parent
                                role: "caption"
                                font.bold: true
                                color: Theme.primaryContainerContent
                                text: qsTr("Unsaved")
                            }
                        }

                        IconButton {
                            implicitWidth: 30
                            implicitHeight: 30
                            iconPath: Icons.openExternal
                            label: qsTr("Open Externally")
                            tonal: true
                            onClicked: AppController.openInstancePath(browser.instanceId, browser.activeFilePath)
                        }

                        Button {
                            size: "sm"
                            variant: "fill"
                            iconPath: Icons.check
                            text: qsTr("Save")
                            enabled: browser.editorDirty
                            opacity: enabled ? 1.0 : 0.55
                            onClicked: browser.saveEditorFile()
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Theme.outlineVariant
                    }
                }

                // Monospace Editor Surface
                ScrollView {
                    id: editorScrollView
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    ScrollBar.vertical: ScrollBar {
                        id: editorVScroll
                        parent: editorScrollView
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        z: 10
                        width: 6
                        policy: ScrollBar.AsNeeded
                        minimumSize: height > 36 ? (36 / height) : 0.08
                        contentItem: Rectangle {
                            implicitWidth: 6
                            implicitHeight: 36
                            radius: 3
                            color: editorVScroll.pressed ? Theme.primary : (editorVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }
                        background: Item {}
                    }

                    TextArea {
                        id: fileEditorArea
                        font.family: "Space Mono"
                        font.pixelSize: 13
                        color: Theme.surfaceContent
                        selectionColor: Theme.primaryContainer
                        selectedTextColor: Theme.primaryContainerContent
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        leftPadding: 16
                        rightPadding: 18
                        topPadding: 14
                        bottomPadding: 14
                        background: Rectangle { color: Theme.surfaceContainerLow }

                        onTextChanged: {
                            browser.editorDirty = (text !== browser.editorOriginalText)
                        }

                        Keys.onPressed: function(event) {
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                                browser.saveEditorFile()
                                event.accepted = true
                            }
                        }
                    }
                }
            }
        }

        // ========================================================
        // MODE C: BUILT-IN IMAGE PREVIEW
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true
            visible: browser.activeViewMode === "image"

            ColumnLayout {
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    Layout.fillWidth: true
                    height: 38
                    topLeftRadius: Math.max(0, Theme.radiusMd - 1)
                    topRightRadius: Math.max(0, Theme.radiusMd - 1)
                    bottomLeftRadius: 0
                    bottomRightRadius: 0
                    color: Theme.surfaceContainerHigh

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Button {
                            size: "sm"
                            variant: "tonal"
                            iconPath: Icons.back
                            text: qsTr("Back")
                            onClicked: browser.closePreviewOrEditor()
                        }

                        Icon {
                            path: Icons.photo
                            width: 15; height: 15
                            color: Theme.primary
                        }

                        Txt {
                            role: "bodySmall"
                            font.bold: true
                            text: browser.activeFilePath
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                        }

                        Button {
                            size: "sm"
                            variant: "tonal"
                            iconPath: Icons.openExternal
                            text: qsTr("Open Externally")
                            onClicked: AppController.openInstancePath(browser.instanceId, browser.activeFilePath)
                        }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 1
                        color: Theme.outlineVariant
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Image {
                        anchors.fill: parent
                        anchors.margins: 20
                        source: browser.activeImageSource
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        cache: false
                    }
                }
            }
        }
    }

    // ========================================================
    // CONTEXT MENU: FILE / FOLDER ROW (Cursor on right-click, button on 3-dot)
    // ========================================================
    Popup {
        id: fileContextMenu
        parent: browser
        property var targetEntry: null
        width: 200
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        function showAt(sourceItem, localX, localY, entryData) {
            targetEntry = entryData
            var pt = sourceItem.mapToItem(browser, localX, localY)
            var menuH = implicitHeight > 0 ? implicitHeight : 190
            var clampedX = Math.max(8, Math.min(pt.x, browser.width - width - 8))
            var clampedY = pt.y + menuH > browser.height - 8
                ? Math.max(8, pt.y - menuH)
                : Math.max(8, pt.y)
            x = Math.round(clampedX)
            y = Math.round(clampedY)
            open()
        }

        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.95; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 90; easing.type: Easing.InCubic }
        }

        background: Rectangle {
            radius: Theme.radiusSm
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: Column {
            spacing: 2
            width: fileContextMenu.width - 12

            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: fm1Hov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon {
                        path: (fileContextMenu.targetEntry && fileContextMenu.targetEntry.is_dir)
                            ? Icons.folder
                            : ((fileContextMenu.targetEntry && fileContextMenu.targetEntry.is_editable) ? Icons.edit : Icons.openExternal)
                        width: 14; height: 14; color: Theme.primary
                    }
                    Txt {
                        role: "bodySmall"
                        text: (fileContextMenu.targetEntry && fileContextMenu.targetEntry.is_dir)
                            ? qsTr("Open Folder")
                            : ((fileContextMenu.targetEntry && fileContextMenu.targetEntry.is_editable) ? qsTr("Edit File") : qsTr("Open"))
                    }
                }
                MouseArea {
                    id: fm1Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = fileContextMenu.targetEntry
                        fileContextMenu.close()
                        if (item) browser.openEntry(item)
                    }
                }
            }

            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: fm2Hov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.edit; width: 14; height: 14; color: Theme.surfaceContentVariant }
                    Txt { role: "bodySmall"; text: qsTr("Rename") }
                }
                MouseArea {
                    id: fm2Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = fileContextMenu.targetEntry
                        fileContextMenu.close()
                        if (item) {
                            browser.actionTarget = item
                            renameInput.text = item.name || ""
                            renameDialog.open()
                            renameInput.forceActiveFocus()
                            renameInput.selectAll()
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: fm3Hov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.copy; width: 14; height: 14; color: Theme.surfaceContentVariant }
                    Txt { role: "bodySmall"; text: qsTr("Copy Path") }
                }
                MouseArea {
                    id: fm3Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = fileContextMenu.targetEntry
                        fileContextMenu.close()
                        if (item) {
                            var absPath = AppController.getInstanceFileAbsPath(browser.instanceId, item.rel_path)
                            AppController.copyToClipboard(absPath.length > 0 ? absPath : item.rel_path)
                            AppController.toast(qsTr("Path copied to clipboard"))
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: fm4Hov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.openExternal; width: 14; height: 14; color: Theme.surfaceContentVariant }
                    Txt { role: "bodySmall"; text: qsTr("Open Externally") }
                }
                MouseArea {
                    id: fm4Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = fileContextMenu.targetEntry
                        fileContextMenu.close()
                        if (item) AppController.openInstancePath(browser.instanceId, item.rel_path)
                    }
                }
            }

            Divider { width: parent.width }

            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: fm5Hov.containsMouse ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14) : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.trash; width: 14; height: 14; color: Theme.error }
                    Txt { role: "bodySmall"; text: qsTr("Delete"); color: Theme.error }
                }
                MouseArea {
                    id: fm5Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = fileContextMenu.targetEntry
                        fileContextMenu.close()
                        if (item) {
                            browser.bulkDeleteMode = false
                            browser.actionTarget = item
                            deleteConfirmDialog.open()
                        }
                    }
                }
            }
        }
    }

    // ========================================================
    // MODAL: CREATE NEW FOLDER / FILE
    // ========================================================
    Popup {
        id: createDialog
        anchors.centerIn: parent
        width: 360
        padding: 20
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle {
            radius: Theme.radiusMd
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: 14

            Txt {
                role: "title"
                text: browser.createMode === "folder" ? qsTr("New Folder") : qsTr("New File")
            }

            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: Theme.radiusSm
                color: Theme.surfaceContainer
                border.width: createInput.activeFocus ? 1.5 : 1
                border.color: createInput.activeFocus ? Theme.primary : Theme.outlineVariant

                TextInput {
                    id: createInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    font.pixelSize: 13
                    color: Theme.surfaceContent
                    selectByMouse: true
                    verticalAlignment: TextInput.AlignVCenter
                    onAccepted: createConfirmBtn.clicked()

                    Text {
                        anchors.fill: parent
                        text: browser.createMode === "folder" ? qsTr("Folder name...") : qsTr("e.g. config.json")
                        color: Theme.surfaceContentVariant
                        opacity: 0.55
                        font: parent.font
                        verticalAlignment: Text.AlignVCenter
                        visible: !parent.text && !parent.activeFocus
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Button {
                    variant: "tonal"
                    text: qsTr("Cancel")
                    onClicked: createDialog.close()
                }

                Button {
                    id: createConfirmBtn
                    variant: "fill"
                    text: qsTr("Create")
                    onClicked: {
                        var name = createInput.text.trim()
                        if (name.length === 0) return
                        var ok = browser.createMode === "folder"
                            ? AppController.createInstanceFolder(browser.instanceId, browser.currentSubPath, name)
                            : AppController.createInstanceFile(browser.instanceId, browser.currentSubPath, name)
                        if (ok) {
                            createDialog.close()
                            browser.reload()
                        }
                    }
                }
            }
        }
    }

    // ========================================================
    // MODAL: RENAME FILE / FOLDER
    // ========================================================
    Popup {
        id: renameDialog
        anchors.centerIn: parent
        width: 360
        padding: 20
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle {
            radius: Theme.radiusMd
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: 14

            Txt {
                role: "title"
                text: qsTr("Rename")
            }

            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: Theme.radiusSm
                color: Theme.surfaceContainer
                border.width: renameInput.activeFocus ? 1.5 : 1
                border.color: renameInput.activeFocus ? Theme.primary : Theme.outlineVariant

                TextInput {
                    id: renameInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    font.pixelSize: 13
                    color: Theme.surfaceContent
                    selectByMouse: true
                    verticalAlignment: TextInput.AlignVCenter
                    onAccepted: renameConfirmBtn.clicked()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Button {
                    variant: "tonal"
                    text: qsTr("Cancel")
                    onClicked: renameDialog.close()
                }

                Button {
                    id: renameConfirmBtn
                    variant: "fill"
                    text: qsTr("Rename")
                    onClicked: {
                        var nextName = renameInput.text.trim()
                        if (!browser.actionTarget || nextName.length === 0) return
                        if (nextName === browser.actionTarget.name) {
                            renameDialog.close()
                            return
                        }
                        if (AppController.renameInstanceFile(browser.instanceId, browser.actionTarget.rel_path, nextName)) {
                            renameDialog.close()
                            browser.reload()
                        }
                    }
                }
            }
        }
    }

    // ========================================================
    // MODAL: DELETE CONFIRMATION
    // ========================================================
    Popup {
        id: deleteConfirmDialog
        anchors.centerIn: parent
        width: 380
        padding: 20
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.45) }
        background: Rectangle {
            radius: Theme.radiusMd
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: 14

            RowLayout {
                spacing: 10
                Icon { path: Icons.warning; width: 20; height: 20; color: Theme.error }
                Txt {
                    role: "title"
                    text: browser.bulkDeleteMode
                        ? qsTr("Delete %1 item(s)?").arg(browser.selectedCount)
                        : qsTr("Delete %1?").arg(browser.actionTarget ? browser.actionTarget.name : "")
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            Txt {
                Layout.fillWidth: true
                role: "bodySmall"
                muted: true
                wrapMode: Text.WordWrap
                text: browser.bulkDeleteMode
                    ? qsTr("The selected files and folders will be permanently removed from this instance.")
                    : (browser.actionTarget && browser.actionTarget.is_dir
                        ? qsTr("This folder and everything inside it will be permanently deleted.")
                        : qsTr("This file will be permanently deleted from this instance."))
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Button {
                    variant: "tonal"
                    text: qsTr("Cancel")
                    onClicked: deleteConfirmDialog.close()
                }

                Rectangle {
                    height: 36
                    implicitWidth: delConfirmRow.implicitWidth + 24
                    radius: Theme.fluent ? 4 : height / 2
                    color: delConfirmHov.containsMouse ? Qt.darker(Theme.error, 1.1) : Theme.error

                    RowLayout {
                        id: delConfirmRow
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { path: Icons.trash; width: 14; height: 14; color: "#ffffff" }
                        Txt { role: "label"; font.bold: true; text: qsTr("Delete"); color: "#ffffff" }
                    }

                    MouseArea {
                        id: delConfirmHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (browser.bulkDeleteMode) {
                                var paths = Object.keys(browser.selectedMap)
                                for (var i = 0; i < paths.length; i++) {
                                    AppController.deleteInstanceFile(browser.instanceId, paths[i])
                                }
                            } else if (browser.actionTarget) {
                                AppController.deleteInstanceFile(browser.instanceId, browser.actionTarget.rel_path)
                            }
                            deleteConfirmDialog.close()
                            browser.reload()
                        }
                    }
                }
            }
        }
    }
}
