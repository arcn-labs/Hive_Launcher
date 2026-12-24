// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Native Nectar Unified Content Control Panel.
// Manages Mods, Resource Packs, Shaders, and Data Packs in one clean theme-native view
// with hover-open category/sort dropdowns, Nectar Segmented status control,
// embedded mod/pack logo & metadata extraction, toggling, and deletion.
Item {
    id: panel
    property string instanceId: ""
    signal browseRequested()

    // Data & filter state
    property var allItems: []
    property string searchQuery: ""
    property string categoryFilter: "all" // "all", "mod", "resourcepack", "shaderpack", "datapack"
    property string statusFilter: "all"   // "all", "enabled", "disabled"
    property string sortKey: "name_asc"   // "name_asc", "name_desc", "enabled", "type", "size"
    property var deleteTarget: null
    property bool bulkDeleteMode: false
    property var selectedMap: ({})
    property int selectedCount: 0
    property int visibleEnabledCount: 0
    property var categoryCounts: ({ all: 0, mod: 0, resourcepack: 0, shaderpack: 0, datapack: 0 })
    property bool checkingUpdates: false
    property var pendingUpdates: []
    property var updateSelectedMap: ({})
    property bool updateBatchRunning: false
    property int updateBatchDone: 0
    property int updateBatchTotal: 0
    property string updateBatchCurrentName: ""
    property var versionSwitchTarget: null
    property var compatibleVersions: []
    property bool loadingVersions: false

    readonly property int selectedUpdateCount: {
        var c = 0
        for (var i = 0; i < pendingUpdates.length; i++) {
            if (updateSelectedMap[pendingUpdates[i].filename] !== false) c++
        }
        return c
    }

    function toggleAllUpdates() {
        var allSelected = (selectedUpdateCount === pendingUpdates.length)
        var next = {}
        for (var i = 0; i < pendingUpdates.length; i++) {
            next[pendingUpdates[i].filename] = !allSelected
        }
        updateSelectedMap = next
    }

    function toggleSingleUpdate(fname) {
        var next = Object.assign({}, updateSelectedMap)
        next[fname] = (next[fname] === false) ? true : false
        updateSelectedMap = next
    }

    function currentInstanceMeta() {
        try {
            var list = JSON.parse(AppController.instancesJson || "[]")
            for (var i = 0; i < list.length; i++) {
                if (list[i].id === panel.instanceId) return list[i]
            }
        } catch(e) {}
        return null
    }

    function runCheckUpdates() {
        var meta = currentInstanceMeta()
        if (!meta) return
        checkingUpdates = true
        AppController.checkModUpdates(panel.instanceId, meta.mc_version || "", meta.loader || "")
    }

    function openUpdateReview() {
        var next = {}
        for (var i = 0; i < pendingUpdates.length; i++) {
            next[pendingUpdates[i].filename] = true
        }
        updateSelectedMap = next
        updateBatchRunning = false
        updateBatchDone = 0
        updateBatchTotal = 0
        updateBatchCurrentName = ""
        updateReviewPopup.open()
    }

    function runSelectedUpdates() {
        var chosen = []
        for (var i = 0; i < pendingUpdates.length; i++) {
            if (updateSelectedMap[pendingUpdates[i].filename] !== false) {
                chosen.push(pendingUpdates[i])
            }
        }
        if (chosen.length === 0) return
        updateBatchRunning = true
        updateBatchDone = 0
        updateBatchTotal = chosen.length
        updateBatchCurrentName = chosen[0].latestFilename || chosen[0].filename
        for (var j = 0; j < chosen.length; j++) {
            AppController.applyModUpdate(panel.instanceId, chosen[j].filename, chosen[j].downloadUrl, chosen[j].latestFilename)
        }
    }

    function openVersionSwitcher(filename, displayName) {
        var meta = currentInstanceMeta()
        if (!meta) return
        versionSwitchTarget = { filename: filename, name: displayName }
        compatibleVersions = []
        loadingVersions = true
        versionSwitcherPopup.open()
        AppController.listModVersionsByHash(panel.instanceId, filename, meta.mc_version || "", meta.loader || "")
    }

    Connections {
        target: AppController
        function onModUpdatesChecked(success, updatesJson) {
            panel.checkingUpdates = false
            if (!success) return
            try {
                panel.pendingUpdates = JSON.parse(updatesJson || "[]")
            } catch(e) {
                panel.pendingUpdates = []
            }
        }
        function onDownloadProgress(taskId, title, detail, progress, done, error) {
            if (!panel.updateBatchRunning || !taskId || taskId.indexOf("upd-") !== 0) return
            panel.updateBatchCurrentName = title
            if (done) {
                panel.updateBatchDone += 1
                if (panel.updateBatchDone >= panel.updateBatchTotal) {
                    panel.updateBatchRunning = false
                    panel.pendingUpdates = []
                    updateReviewPopup.close()
                    panel.reload()
                }
            }
        }
        function onModVersionsListed(success, versionsJson) {
            panel.loadingVersions = false
            if (!success) {
                panel.compatibleVersions = []
                return
            }
            try {
                panel.compatibleVersions = JSON.parse(versionsJson || "[]")
            } catch(e) {
                panel.compatibleVersions = []
            }
        }
    }

    // Stable diff-patched model: toggling or deleting updates ONLY the affected row in-place
    // without destroying/recreating other delegates or interrupting Toggle animations.
    ListModel {
        id: visibleModel
    }

    function computeItemKey(subfolder, filename) {
        var f = filename || ""
        if (f.length > 9 && f.slice(-9).toLowerCase() === ".disabled") {
            f = f.slice(0, -9)
        }
        return (subfolder || "") + "/" + f
    }

    function recomputeCounts() {
        var c = { all: 0, mod: 0, resourcepack: 0, shaderpack: 0, datapack: 0 }
        var list = panel.allItems || []
        c.all = list.length
        for (var i = 0; i < list.length; i++) {
            var t = list[i].content_type
            if (t === "mod") c.mod++
            else if (t === "resourcepack") c.resourcepack++
            else if (t === "shaderpack") c.shaderpack++
            else if (t === "datapack") c.datapack++
        }
        panel.categoryCounts = c
    }

    function computeFilteredSorted() {
        var list = (panel.allItems || []).slice()
        var cat = panel.categoryFilter
        var status = panel.statusFilter
        var q = panel.searchQuery.trim().toLowerCase()

        if (cat !== "all") {
            list = list.filter(function(item) { return item.content_type === cat })
        }
        if (status === "enabled") {
            list = list.filter(function(item) { return !!item.enabled })
        } else if (status === "disabled") {
            list = list.filter(function(item) { return !item.enabled })
        }
        if (q.length > 0) {
            list = list.filter(function(item) {
                return (item.name && item.name.toLowerCase().indexOf(q) !== -1)
                    || (item.filename && item.filename.toLowerCase().indexOf(q) !== -1)
                    || (item.author && item.author.toLowerCase().indexOf(q) !== -1)
            })
        }

        var sk = panel.sortKey
        list.sort(function(a, b) {
            if (sk === "name_desc") {
                return (b.name || "").toLowerCase().localeCompare((a.name || "").toLowerCase())
            } else if (sk === "enabled") {
                if (a.enabled !== b.enabled) return a.enabled ? -1 : 1
                return (a.name || "").toLowerCase().localeCompare((b.name || "").toLowerCase())
            } else if (sk === "type") {
                var tc = (a.content_type || "").localeCompare(b.content_type || "")
                if (tc !== 0) return tc
                return (a.name || "").toLowerCase().localeCompare((b.name || "").toLowerCase())
            } else if (sk === "size") {
                var diff = (b.size_bytes || 0) - (a.size_bytes || 0)
                if (diff !== 0) return diff
            }
            return (a.name || "").toLowerCase().localeCompare((b.name || "").toLowerCase())
        })
        return list
    }

    function toModelRow(item) {
        return {
            item_key: computeItemKey(item.subfolder, item.filename),
            item_name: item.name || "",
            item_filename: item.filename || "",
            content_type: item.content_type || "mod",
            subfolder: item.subfolder || "mods",
            item_version: item.version || "",
            author: item.author || "",
            icon_path: item.icon_path || "",
            is_enabled: !!item.enabled,
            size_bytes: item.size_bytes || 0
        }
    }

    // Diff-patches visibleModel in-place so existing delegates are never torn down unnecessarily.
    function syncVisibleModel() {
        var desired = computeFilteredSorted()
        var enabledCnt = 0
        var desiredKeys = {}
        for (var d = 0; d < desired.length; d++) {
            if (desired[d].enabled) enabledCnt++
            desiredKeys[computeItemKey(desired[d].subfolder, desired[d].filename)] = true
        }
        panel.visibleEnabledCount = enabledCnt

        // 1. Remove rows no longer present in desired
        for (var r = visibleModel.count - 1; r >= 0; r--) {
            if (!desiredKeys[visibleModel.get(r).item_key]) {
                visibleModel.remove(r, 1)
            }
        }

        // 2. Insert, move, or patch rows in-place to match desired order
        for (var i = 0; i < desired.length; i++) {
            var row = toModelRow(desired[i])
            if (i < visibleModel.count && visibleModel.get(i).item_key === row.item_key) {
                patchModelRow(i, row)
            } else {
                var foundIdx = -1
                for (var j = i + 1; j < visibleModel.count; j++) {
                    if (visibleModel.get(j).item_key === row.item_key) {
                        foundIdx = j
                        break
                    }
                }
                if (foundIdx !== -1) {
                    visibleModel.move(foundIdx, i, 1)
                    patchModelRow(i, row)
                } else {
                    visibleModel.insert(i, row)
                }
            }
        }
    }

    function patchModelRow(idx, row) {
        var cur = visibleModel.get(idx)
        if (cur.is_enabled !== row.is_enabled) visibleModel.setProperty(idx, "is_enabled", row.is_enabled)
        if (cur.item_filename !== row.item_filename) visibleModel.setProperty(idx, "item_filename", row.item_filename)
        if (cur.item_name !== row.item_name) visibleModel.setProperty(idx, "item_name", row.item_name)
        if (cur.item_version !== row.item_version) visibleModel.setProperty(idx, "item_version", row.item_version)
        if (cur.author !== row.author) visibleModel.setProperty(idx, "author", row.author)
        if (cur.icon_path !== row.icon_path) visibleModel.setProperty(idx, "icon_path", row.icon_path)
        if (cur.size_bytes !== row.size_bytes) visibleModel.setProperty(idx, "size_bytes", row.size_bytes)
    }

    // O(1) targeted toggle: renames 1 file on disk and updates ONLY that 1 row in-place.
    function toggleItem(itemKey, subfolder, filename) {
        if (!panel.instanceId) return
        var raw = AppController.toggleInstanceContentJson(panel.instanceId, subfolder, filename)
        var res = null
        try { res = JSON.parse(raw) } catch(e) {}
        if (!res || !res.ok) return

        // Sync fingerprint immediately so hot-reload timer does NOT re-scan
        if (res.fingerprint) {
            panel.lastFingerprint = res.fingerprint
        }

        // Update only that 1 entry inside allItems
        for (var i = 0; i < panel.allItems.length; i++) {
            if (computeItemKey(panel.allItems[i].subfolder, panel.allItems[i].filename) === itemKey) {
                panel.allItems[i].enabled = !!res.enabled
                panel.allItems[i].filename = res.new_filename
                break
            }
        }

        // Fast-path: if status filter is "all" and sort isn't "enabled", patch that 1 row directly
        if (panel.statusFilter === "all" && panel.sortKey !== "enabled") {
            for (var m = 0; m < visibleModel.count; m++) {
                if (visibleModel.get(m).item_key === itemKey) {
                    var wasEnabled = visibleModel.get(m).is_enabled
                    visibleModel.setProperty(m, "is_enabled", !!res.enabled)
                    visibleModel.setProperty(m, "item_filename", res.new_filename)
                    if (wasEnabled !== !!res.enabled) {
                        panel.visibleEnabledCount += res.enabled ? 1 : -1
                    }
                    return
                }
            }
        }
        syncVisibleModel()
    }

    // O(1) targeted delete: removes 1 file on disk and removes ONLY that 1 row.
    function deleteItem(itemKey, subfolder, filename) {
        if (!panel.instanceId) return
        if (!AppController.deleteInstanceContent(panel.instanceId, subfolder, filename)) return

        panel.lastFingerprint = AppController.getInstanceContentFingerprint(panel.instanceId)
        for (var i = 0; i < panel.allItems.length; i++) {
            if (computeItemKey(panel.allItems[i].subfolder, panel.allItems[i].filename) === itemKey) {
                panel.allItems.splice(i, 1)
                break
            }
        }
        recomputeCounts()
        for (var m = 0; m < visibleModel.count; m++) {
            if (visibleModel.get(m).item_key === itemKey) {
                if (visibleModel.get(m).is_enabled) {
                    panel.visibleEnabledCount = Math.max(0, panel.visibleEnabledCount - 1)
                }
                visibleModel.remove(m, 1)
                break
            }
        }
        if (panel.selectedMap[itemKey]) {
            var nmap = Object.assign({}, panel.selectedMap)
            delete nmap[itemKey]
            panel.selectedMap = nmap
            panel.selectedCount = Object.keys(nmap).length
        }
    }

    function toggleSelect(itemKey) {
        var next = Object.assign({}, panel.selectedMap)
        if (next[itemKey]) {
            delete next[itemKey]
        } else {
            next[itemKey] = true
        }
        panel.selectedMap = next
        panel.selectedCount = Object.keys(next).length
    }

    function clearSelection() {
        panel.selectedMap = ({})
        panel.selectedCount = 0
    }

    function selectAllVisible() {
        var next = {}
        for (var i = 0; i < visibleModel.count; i++) {
            next[visibleModel.get(i).item_key] = true
        }
        panel.selectedMap = next
        panel.selectedCount = Object.keys(next).length
    }

    function toggleSelectAll() {
        if (visibleModel.count > 0 && panel.selectedCount >= visibleModel.count) {
            clearSelection()
        } else {
            selectAllVisible()
        }
    }

    function bulkEnableSelected() {
        var keys = Object.keys(panel.selectedMap)
        for (var i = 0; i < keys.length; i++) {
            var key = keys[i]
            for (var j = 0; j < panel.allItems.length; j++) {
                var it = panel.allItems[j]
                if (computeItemKey(it.subfolder, it.filename) === key) {
                    if (!it.enabled) {
                        panel.toggleItem(key, it.subfolder, it.filename)
                    }
                    break
                }
            }
        }
    }

    function bulkDisableSelected() {
        var keys = Object.keys(panel.selectedMap)
        for (var i = 0; i < keys.length; i++) {
            var key = keys[i]
            for (var j = 0; j < panel.allItems.length; j++) {
                var it = panel.allItems[j]
                if (computeItemKey(it.subfolder, it.filename) === key) {
                    if (it.enabled) {
                        panel.toggleItem(key, it.subfolder, it.filename)
                    }
                    break
                }
            }
        }
    }

    function bulkDeleteSelected() {
        var keys = Object.keys(panel.selectedMap)
        for (var i = 0; i < keys.length; i++) {
            var key = keys[i]
            for (var j = 0; j < panel.allItems.length; j++) {
                var it = panel.allItems[j]
                if (computeItemKey(it.subfolder, it.filename) === key) {
                    panel.deleteItem(key, it.subfolder, it.filename)
                    break
                }
            }
        }
        clearSelection()
    }

    onSearchQueryChanged: syncVisibleModel()
    onCategoryFilterChanged: syncVisibleModel()
    onStatusFilterChanged: syncVisibleModel()
    onSortKeyChanged: syncVisibleModel()

    readonly property string activeCategoryLabel: {
        if (categoryFilter === "mod") return qsTr("Mods")
        if (categoryFilter === "resourcepack") return qsTr("Resource Packs")
        if (categoryFilter === "shaderpack") return qsTr("Shaders")
        if (categoryFilter === "datapack") return qsTr("Data Packs")
        return qsTr("All Content")
    }

    readonly property string activeCategoryIcon: iconForType(categoryFilter)

    readonly property string activeSortLabel: {
        if (sortKey === "name_desc") return qsTr("Name (Z-A)")
        if (sortKey === "enabled") return qsTr("Enabled")
        if (sortKey === "type") return qsTr("Category")
        if (sortKey === "size") return qsTr("Size")
        return qsTr("Name (A-Z)")
    }

    function iconForType(t) {
        if (t === "mod") return Icons.modBlocks
        if (t === "resourcepack") return Icons.brush
        if (t === "shaderpack") return Icons.sparkle
        if (t === "datapack") return Icons.fileCode
        return Icons.deck
    }

    function labelForType(t) {
        if (t === "mod") return qsTr("Mod")
        if (t === "resourcepack") return qsTr("Resource Pack")
        if (t === "shaderpack") return qsTr("Shader")
        if (t === "datapack") return qsTr("Data Pack")
        return qsTr("Item")
    }

    function subfolderForFilter(f) {
        if (f === "mod") return "mods"
        if (f === "resourcepack") return "resourcepacks"
        if (f === "shaderpack") return "shaderpacks"
        if (f === "datapack") return "datapacks"
        return ""
    }

    function formatBytes(bytes) {
        if (!bytes || bytes <= 0) return qsTr("Folder")
        var units = ["B", "KB", "MB", "GB"]
        var i = Math.floor(Math.log(bytes) / Math.log(1024))
        if (i < 0) i = 0
        if (i >= units.length) i = units.length - 1
        var val = bytes / Math.pow(1024, i)
        return (i === 0 ? val.toFixed(0) : val.toFixed(1)) + " " + units[i]
    }

    property string lastFingerprint: ""

    function reload() {
        if (!panel.instanceId) {
            allItems = []
            lastFingerprint = ""
            recomputeCounts()
            visibleModel.clear()
            visibleEnabledCount = 0
            return
        }
        try {
            lastFingerprint = AppController.getInstanceContentFingerprint(panel.instanceId)
            allItems = JSON.parse(AppController.getInstanceContent(panel.instanceId))
        } catch(e) {
            allItems = []
        }
        recomputeCounts()
        syncVisibleModel()
    }

    function checkHotReload() {
        if (!panel.instanceId || !panel.visible) return
        var fp = AppController.getInstanceContentFingerprint(panel.instanceId)
        if (fp !== panel.lastFingerprint) {
            panel.reload()
        }
    }

    onVisibleChanged: {
        if (visible && instanceId.length > 0) {
            checkHotReload()
        }
    }

    onInstanceIdChanged: {
        categoryFilter = "all"
        statusFilter = "all"
        searchQuery = ""
        contentSearchInput.text = ""
        lastFingerprint = ""
        reload()
    }

    // Automatic zero-flicker hot-reload watcher (runs only while this tab is visible)
    Timer {
        interval: 650
        repeat: true
        running: panel.visible && panel.instanceId.length > 0
        onTriggered: panel.checkHotReload()
    }

    // Hover close timers for smooth hover-to-open dropdowns
    Timer {
        id: catCloseTimer
        interval: 180
        onTriggered: {
            if (!catBtnHov.containsMouse && !catPopupHover.hovered) {
                categoryPopup.close()
            }
        }
    }

    Timer {
        id: sortCloseTimer
        interval: 180
        onTriggered: {
            if (!sortBtnHov.containsMouse && !sortPopupHover.hovered) {
                sortPopup.close()
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ========================================================
        // TOP CONTROL TOOLBAR: Search + Hover Dropdowns + Refresh + Folder
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Search Input
            Rectangle {
                Layout.fillWidth: true
                height: 38
                radius: Theme.radiusSm
                color: Theme.surfaceContainerHighest
                border.width: contentSearchInput.activeFocus ? 1.5 : 1
                border.color: contentSearchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    Icon {
                        path: Icons.search
                        width: 14; height: 14
                        color: Theme.surfaceContentVariant
                    }

                    TextInput {
                        id: contentSearchInput
                        Layout.fillWidth: true
                        font.pixelSize: 13
                        color: Theme.surfaceContent
                        selectByMouse: true
                        verticalAlignment: TextInput.AlignVCenter
                        onTextChanged: panel.searchQuery = text

                        Text {
                            anchors.fill: parent
                            text: panel.allItems.length > 0
                                ? qsTr("Search %1 installed items...").arg(panel.allItems.length)
                                : qsTr("Search installed content...")
                            color: Theme.surfaceContentVariant
                            opacity: 0.6
                            font: parent.font
                            verticalAlignment: Text.AlignVCenter
                            visible: !parent.text && !parent.activeFocus
                        }
                    }

                    Rectangle {
                        width: 18; height: 18; radius: 9
                        visible: contentSearchInput.text.length > 0
                        color: clrSearchHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                        Icon {
                            anchors.centerIn: parent
                            path: Icons.close
                            width: 11; height: 11
                            color: Theme.surfaceContentVariant
                        }

                        MouseArea {
                            id: clrSearchHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: contentSearchInput.text = ""
                        }
                    }
                }
            }

            // Category Filter Dropdown (Opens smoothly on hover or click)
            Rectangle {
                id: categoryBtn
                height: 38
                implicitWidth: catBtnRow.implicitWidth + 24
                radius: Theme.radiusSm
                color: (panel.categoryFilter !== "all" || categoryPopup.opened)
                    ? Theme.primaryContainer
                    : (catBtnHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer)
                border.width: 1
                border.color: (panel.categoryFilter !== "all" || categoryPopup.opened) ? Theme.primary : Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: 110 } }

                RowLayout {
                    id: catBtnRow
                    anchors.centerIn: parent
                    spacing: 7

                    Icon {
                        path: panel.activeCategoryIcon
                        width: 15; height: 15
                        color: (panel.categoryFilter !== "all" || categoryPopup.opened) ? Theme.primaryContainerContent : Theme.primary
                    }

                    Txt {
                        role: "label"
                        font.bold: panel.categoryFilter !== "all"
                        text: panel.activeCategoryLabel
                        color: (panel.categoryFilter !== "all" || categoryPopup.opened) ? Theme.primaryContainerContent : Theme.surfaceContent
                    }

                    Txt {
                        visible: (panel.categoryCounts[panel.categoryFilter] || 0) > 0
                        role: "caption"
                        text: "(" + (panel.categoryCounts[panel.categoryFilter] || 0) + ")"
                        color: (panel.categoryFilter !== "all" || categoryPopup.opened) ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                    }

                    Icon {
                        path: Icons.chevronDown
                        width: 12; height: 12
                        rotation: categoryPopup.opened ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        color: (panel.categoryFilter !== "all" || categoryPopup.opened) ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: catBtnHov
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        catCloseTimer.stop()
                        if (sortPopup.opened) sortPopup.close()
                        if (!categoryPopup.opened) categoryPopup.open()
                    }
                    onExited: catCloseTimer.restart()
                    onClicked: {
                        if (categoryPopup.opened) categoryPopup.close()
                        else categoryPopup.open()
                    }
                }

                Popup {
                    id: categoryPopup
                    y: parent.height + 2
                    x: Math.round((parent.width - width) / 2)
                    width: 224
                    padding: 6
                    modal: false
                    focus: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

                    enter: Transition {
                        ParallelAnimation {
                            NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
                            NumberAnimation { property: "scale"; from: 0.96; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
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

                    contentItem: Item {
                        implicitWidth: catPopCol.implicitWidth
                        implicitHeight: catPopCol.implicitHeight

                        HoverHandler {
                            id: catPopupHover
                            onHoveredChanged: {
                                if (hovered) catCloseTimer.stop()
                                else catCloseTimer.restart()
                            }
                        }

                        ColumnLayout {
                            id: catPopCol
                            anchors.fill: parent
                            spacing: 2

                            Repeater {
                                model: [
                                    { id: "all",          label: qsTr("All Content"),    icon: Icons.deck },
                                    { id: "mod",          label: qsTr("Mods"),           icon: Icons.modBlocks },
                                    { id: "resourcepack", label: qsTr("Resource Packs"), icon: Icons.brush },
                                    { id: "shaderpack",   label: qsTr("Shaders"),        icon: Icons.sparkle },
                                    { id: "datapack",     label: qsTr("Data Packs"),     icon: Icons.fileCode }
                                ]

                                Rectangle {
                                    id: catOpt
                                    readonly property bool selected: panel.categoryFilter === modelData.id
                                    readonly property int itemCount: panel.categoryCounts[modelData.id] || 0
                                    Layout.fillWidth: true
                                    height: 34
                                    radius: Theme.radiusSm
                                    color: catOpt.selected ? Theme.primaryContainer : (catOptHov.containsMouse ? Theme.surfaceContainerHigh : "transparent")

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Icon {
                                            path: modelData.icon
                                            width: 15; height: 15
                                            color: catOpt.selected ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                                        }

                                        Txt {
                                            Layout.fillWidth: true
                                            role: "bodySmall"
                                            font.bold: catOpt.selected
                                            text: modelData.label
                                            color: catOpt.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                                        }

                                        Rectangle {
                                            height: 20
                                            implicitWidth: Math.max(22, catCntTxt.implicitWidth + 10)
                                            radius: 10
                                            color: catOpt.selected
                                                ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                                                : Theme.surfaceContainer

                                            Txt {
                                                id: catCntTxt
                                                anchors.centerIn: parent
                                                role: "caption"
                                                text: catOpt.itemCount.toString()
                                                color: catOpt.selected ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: catOptHov
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            panel.categoryFilter = modelData.id
                                            categoryPopup.close()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Sort Dropdown (Opens smoothly on hover or click)
            Rectangle {
                id: sortBtn
                height: 38
                implicitWidth: sortBtnRow.implicitWidth + 22
                radius: Theme.radiusSm
                color: sortPopup.opened
                    ? Theme.primaryContainer
                    : (sortBtnHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer)
                border.width: 1
                border.color: sortPopup.opened ? Theme.primary : Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: 110 } }

                RowLayout {
                    id: sortBtnRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        path: Icons.sort
                        width: 14; height: 14
                        color: sortPopup.opened ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                    }

                    Txt {
                        role: "bodySmall"
                        text: panel.activeSortLabel
                        color: sortPopup.opened ? Theme.primaryContainerContent : Theme.surfaceContent
                    }

                    Icon {
                        path: Icons.chevronDown
                        width: 12; height: 12
                        rotation: sortPopup.opened ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        color: sortPopup.opened ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: sortBtnHov
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        sortCloseTimer.stop()
                        if (categoryPopup.opened) categoryPopup.close()
                        if (!sortPopup.opened) sortPopup.open()
                    }
                    onExited: sortCloseTimer.restart()
                    onClicked: {
                        if (sortPopup.opened) sortPopup.close()
                        else sortPopup.open()
                    }
                }

                Popup {
                    id: sortPopup
                    y: parent.height + 2
                    x: Math.round((parent.width - width) / 2)
                    width: 180
                    padding: 6
                    modal: false
                    focus: false
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

                    enter: Transition {
                        ParallelAnimation {
                            NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
                            NumberAnimation { property: "scale"; from: 0.96; to: 1.0; duration: 120; easing.type: Easing.OutCubic }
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

                    contentItem: Item {
                        implicitWidth: sortPopCol.implicitWidth
                        implicitHeight: sortPopCol.implicitHeight

                        HoverHandler {
                            id: sortPopupHover
                            onHoveredChanged: {
                                if (hovered) sortCloseTimer.stop()
                                else sortCloseTimer.restart()
                            }
                        }

                        ColumnLayout {
                            id: sortPopCol
                            anchors.fill: parent
                            spacing: 2

                            Repeater {
                                model: [
                                    { id: "name_asc",  label: qsTr("Name (A-Z)") },
                                    { id: "name_desc", label: qsTr("Name (Z-A)") },
                                    { id: "enabled",   label: qsTr("Enabled First") },
                                    { id: "type",      label: qsTr("Category") },
                                    { id: "size",      label: qsTr("Size (Largest)") }
                                ]

                                Rectangle {
                                    id: sOpt
                                    readonly property bool selected: panel.sortKey === modelData.id
                                    Layout.fillWidth: true
                                    height: 32
                                    radius: Theme.radiusSm
                                    color: sOpt.selected ? Theme.primaryContainer : (sOptHov.containsMouse ? Theme.surfaceContainerHigh : "transparent")

                                    Txt {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "bodySmall"
                                        font.bold: sOpt.selected
                                        text: modelData.label
                                        color: sOpt.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                                    }

                                    MouseArea {
                                        id: sOptHov
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            panel.sortKey = modelData.id
                                            sortPopup.close()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Refresh button
            IconButton {
                iconPath: Icons.refresh
                label: qsTr("Refresh Content")
                tonal: true
                onClicked: panel.reload()
            }

            // Smart Folder Opener
            Item {
                width: folderToolBtn.implicitWidth
                height: folderToolBtn.implicitHeight

                IconButton {
                    id: folderToolBtn
                    iconPath: Icons.folder
                    label: panel.categoryFilter === "all"
                        ? qsTr("Open Content Folders")
                        : qsTr("Open %1 Folder").arg(panel.activeCategoryLabel)
                    tonal: true
                    onClicked: {
                        var sub = panel.subfolderForFilter(panel.categoryFilter)
                        if (sub.length > 0) {
                            AppController.openInstanceSubfolder(panel.instanceId, sub)
                        } else {
                            folderMenuPopup.open()
                        }
                    }
                }

                Popup {
                    id: folderMenuPopup
                    y: parent.height + 6
                    x: parent.width - width
                    width: 205
                    padding: 6
                    background: Rectangle {
                        radius: Theme.radiusSm
                        color: Theme.surfaceContainerHighest
                        border.width: 1
                        border.color: Theme.outlineVariant
                    }

                    contentItem: ColumnLayout {
                        spacing: 2

                        Repeater {
                            model: [
                                { sub: "mods",          label: qsTr("Open Mods Folder"),    icon: Icons.modBlocks },
                                { sub: "resourcepacks", label: qsTr("Open Resource Packs"), icon: Icons.brush },
                                { sub: "shaderpacks",   label: qsTr("Open Shader Packs"),   icon: Icons.sparkle },
                                { sub: "datapacks",     label: qsTr("Open Data Packs"),     icon: Icons.fileCode }
                            ]

                            Rectangle {
                                Layout.fillWidth: true
                                height: 32
                                radius: Theme.radiusSm
                                color: fmHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    spacing: 8
                                    Icon { path: modelData.icon; width: 14; height: 14; color: Theme.surfaceContentVariant }
                                    Txt { role: "bodySmall"; text: modelData.label }
                                }

                                MouseArea {
                                    id: fmHov
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        folderMenuPopup.close()
                                        AppController.openInstanceSubfolder(panel.instanceId, modelData.sub)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ========================================================
        // BULK SELECTION ACTION BAR (when 1+ items checked, outside table container)
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            height: 34
            radius: Theme.radiusSm
            color: Theme.primaryContainer
            border.width: 1
            border.color: Theme.primary
            visible: panel.selectedCount > 0

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                spacing: 8

                Txt {
                    role: "label"
                    font.bold: true
                    color: Theme.primaryContainerContent
                    text: qsTr("%1 selected").arg(panel.selectedCount)
                }

                Item { Layout.fillWidth: true }

                Button {
                    size: "sm"
                    variant: "tonal"
                    text: (visibleModel.count > 0 && panel.selectedCount >= visibleModel.count)
                        ? qsTr("Deselect All")
                        : qsTr("Select All")
                    onClicked: panel.toggleSelectAll()
                }

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.check
                    text: qsTr("Enable")
                    onClicked: panel.bulkEnableSelected()
                }

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.close
                    text: qsTr("Disable")
                    onClicked: panel.bulkDisableSelected()
                }

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.trash
                    text: qsTr("Delete")
                    onClicked: {
                        panel.bulkDeleteMode = true
                        panel.deleteTarget = null
                        deleteItemDialog.open()
                    }
                }

                IconButton {
                    implicitWidth: 28
                    implicitHeight: 28
                    iconPath: Icons.close
                    label: qsTr("Clear Selection")
                    onClicked: panel.clearSelection()
                }
            }
        }

        // ========================================================
        // CONTENT CONTAINER CARD (Smooth curvy corners all around)
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 1
                spacing: 0

                // Top Status Strip (curved top corners matching parent radius)
                Rectangle {
                    Layout.fillWidth: true
                    height: 38
                    topLeftRadius: Math.max(0, Theme.radiusMd - 1)
                    topRightRadius: Math.max(0, Theme.radiusMd - 1)
                    bottomLeftRadius: 0
                    bottomRightRadius: 0
                    color: Theme.surfaceContainerHigh
                    visible: panel.allItems.length > 0

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 10
                        spacing: 10

                        Txt {
                            role: "caption"
                            muted: true
                            text: qsTr("%1 item(s) • %2 enabled").arg(visibleModel.count).arg(panel.visibleEnabledCount)
                        }

                        Item { Layout.fillWidth: true }

                        // Check Updates / Update All Button
                        Button {
                            implicitHeight: 28
                            size: "sm"
                            variant: panel.pendingUpdates.length > 0 ? "fill" : "tonal"
                            text: panel.checkingUpdates
                                ? qsTr("Checking…")
                                : (panel.pendingUpdates.length > 0
                                    ? qsTr("Update All (%1)").arg(panel.pendingUpdates.length)
                                    : qsTr("Check Updates"))
                            enabled: !panel.checkingUpdates
                            onClicked: {
                                if (panel.pendingUpdates.length > 0) {
                                    panel.openUpdateReview()
                                } else {
                                    panel.runCheckUpdates()
                                }
                            }
                        }

                        // Add Content Button (jumps to Explore with this instance)
                        Button {
                            implicitHeight: 28
                            size: "sm"
                            variant: "fill"
                            text: qsTr("+ Add Content")
                            onClicked: {
                                AppController.selectInstance(panel.instanceId)
                                panel.browseRequested()
                            }
                        }

                        // Native Nectar Segmented Control (System/Light/Dark sliding pill style)
                        Segmented {
                            implicitHeight: 28
                            trackColor: Theme.surfaceContainer
                            value: panel.statusFilter
                            options: [
                                { value: "all",      label: qsTr("All") },
                                { value: "enabled",  label: qsTr("Enabled") },
                                { value: "disabled", label: qsTr("Disabled") }
                            ]
                            onPicked: function(v) { panel.statusFilter = v }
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

                // Content List (diff-patched ListModel for O(1) toggle/delete & zero flicker)
                ListView {
                    id: contentList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    model: visibleModel
                    boundsBehavior: Flickable.StopAtBounds
                    topMargin: 12
                    bottomMargin: 12
                    spacing: 8

                    ScrollBar.vertical: ScrollBar {
                        id: contentVScroll
                        z: 10
                        width: 8
                        rightPadding: 2
                        policy: ScrollBar.AsNeeded
                        minimumSize: height > 36 ? (36 / height) : 0.08
                        contentItem: Rectangle {
                            implicitWidth: 6
                            implicitHeight: 36
                            radius: 3
                            color: contentVScroll.pressed ? Theme.primary : (contentVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }
                        background: Item {}
                    }

                    delegate: Item {
                        id: delegateRoot
                        required property string item_key
                        required property string item_name
                        required property string item_filename
                        required property string content_type
                        required property string subfolder
                        required property string item_version
                        required property string author
                        required property string icon_path
                        required property bool is_enabled
                        required property real size_bytes

                        width: contentList.width
                        height: 62

                        function menuPayload() {
                            return {
                                item_key: delegateRoot.item_key,
                                name: delegateRoot.item_name,
                                filename: delegateRoot.item_filename,
                                subfolder: delegateRoot.subfolder,
                                enabled: delegateRoot.is_enabled
                            }
                        }

                        Rectangle {
                            id: contentRow
                            readonly property bool isSelected: !!panel.selectedMap[delegateRoot.item_key]
                            readonly property bool hasLogo: !!(delegateRoot.icon_path && delegateRoot.icon_path.length > 0)
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            radius: Theme.radiusSm
                            color: isSelected
                                ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14)
                                : (rowHov.hovered ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                            border.width: 1
                            border.color: isSelected ? Theme.primary : (rowHov.hovered ? Theme.outline : Theme.outlineVariant)
                            opacity: delegateRoot.is_enabled ? 1.0 : 0.68

                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on border.color { ColorAnimation { duration: 100 } }
                            Behavior on opacity { NumberAnimation { duration: 140 } }

                            // Right-click anywhere on row -> open context menu at mouse position
                            MouseArea {
                                id: rowRightClick
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton
                                onClicked: function(mouse) {
                                    contentContextMenu.showAt(rowRightClick, mouse.x, mouse.y, delegateRoot.menuPayload())
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 12

                                // Checkbox for multi-selection
                                Rectangle {
                                    width: 18; height: 18
                                    radius: 5
                                    color: contentRow.isSelected ? Theme.primary : "transparent"
                                    border.width: contentRow.isSelected ? 0 : 1.5
                                    border.color: contentCbHov.containsMouse ? Theme.primary : Theme.outlineVariant

                                    Icon {
                                        anchors.centerIn: parent
                                        width: 12; height: 12
                                        path: Icons.check
                                        color: Theme.primaryContent
                                        visible: contentRow.isSelected
                                    }

                                    MouseArea {
                                        id: contentCbHov
                                        anchors.fill: parent
                                        anchors.margins: -6
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: function(mouse) {
                                            mouse.accepted = true
                                            panel.toggleSelect(delegateRoot.item_key)
                                        }
                                    }
                                }

                                // Real Mod/Pack Logo OR Category Icon Fallback
                                Item {
                                    width: 40; height: 40

                                    RoundedImage {
                                        anchors.fill: parent
                                        visible: contentRow.hasLogo
                                        radius: Theme.radiusSm
                                        source: contentRow.hasLogo ? ("file://" + delegateRoot.icon_path) : ""
                                        cache: true
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        visible: contentRow.hasLogo
                                        radius: Theme.radiusSm
                                        color: "transparent"
                                        border.width: 1
                                        border.color: Theme.outlineVariant
                                    }

                                    Rectangle {
                                        anchors.fill: parent
                                        visible: !contentRow.hasLogo
                                        radius: Theme.radiusSm
                                        color: delegateRoot.is_enabled ? Theme.primaryContainer : Theme.surfaceContainer

                                        Icon {
                                            anchors.centerIn: parent
                                            path: panel.iconForType(delegateRoot.content_type)
                                            width: 18; height: 18
                                            color: delegateRoot.is_enabled ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                                        }
                                    }
                                }

                                // Zone 1: Project / Item Name & Author (clean, no clutter)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 260
                                    Layout.minimumWidth: 150
                                    spacing: 3

                                    Txt {
                                        Layout.fillWidth: true
                                        role: "body"
                                        font.bold: true
                                        text: delegateRoot.item_name
                                        elide: Text.ElideRight
                                    }

                                    Txt {
                                        Layout.fillWidth: true
                                        role: "caption"
                                        muted: true
                                        elide: Text.ElideRight
                                        text: delegateRoot.author.length > 0
                                            ? qsTr("by %1").arg(delegateRoot.author)
                                            : panel.formatBytes(delegateRoot.size_bytes)
                                    }
                                }

                                // Zone 2: Version & Filename / Size (balanced middle column)
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 300
                                    Layout.minimumWidth: 160
                                    spacing: 3

                                    Txt {
                                        Layout.fillWidth: true
                                        role: "bodySmall"
                                        font.bold: true
                                        elide: Text.ElideRight
                                        text: delegateRoot.item_version.length > 0
                                            ? ("v" + delegateRoot.item_version)
                                            : panel.formatBytes(delegateRoot.size_bytes)
                                    }

                                    Txt {
                                        Layout.fillWidth: true
                                        role: "caption"
                                        muted: true
                                        elide: Text.ElideMiddle
                                        text: delegateRoot.item_filename
                                            + (delegateRoot.item_version.length > 0
                                                ? (" • " + panel.formatBytes(delegateRoot.size_bytes))
                                                : "")
                                    }
                                }

                                // Zone 3: Fixed-width right-aligned slot for Category Tag Pill
                                // Keeps middle version/filename/size column perfectly aligned across all content types
                                Item {
                                    Layout.preferredWidth: 120
                                    Layout.alignment: Qt.AlignVCenter
                                    height: 24

                                    Rectangle {
                                        id: typeTag
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 24
                                        implicitWidth: typeTagRow.implicitWidth + 16
                                        radius: Theme.fluent ? 4 : height / 2
                                        color: Theme.surfaceContainer
                                        border.width: 1
                                        border.color: Theme.outlineVariant

                                        RowLayout {
                                            id: typeTagRow
                                            anchors.centerIn: parent
                                            spacing: 5

                                            Icon {
                                                path: panel.iconForType(delegateRoot.content_type)
                                                width: 12; height: 12
                                                color: Theme.primary
                                            }

                                            Txt {
                                                role: "caption"
                                                font.bold: true
                                                text: panel.labelForType(delegateRoot.content_type)
                                                color: Theme.surfaceContentVariant
                                            }
                                        }
                                    }
                                }

                                // Nectar Native Toggle Switch (O(1) in-place update, smooth animation!)
                                Toggle {
                                    checked: delegateRoot.is_enabled
                                    label: qsTr("Toggle %1").arg(delegateRoot.item_name)
                                    onToggled: panel.toggleItem(
                                        delegateRoot.item_key,
                                        delegateRoot.subfolder,
                                        delegateRoot.item_filename
                                    )
                                }

                                // Fixed-width slot for Quick Version Switcher (keeps all content rows aligned!)
                                Item {
                                    Layout.preferredWidth: 32
                                    Layout.alignment: Qt.AlignVCenter
                                    height: 32

                                    IconButton {
                                        anchors.centerIn: parent
                                        visible: delegateRoot.content_type === "mod"
                                        iconPath: Icons.history
                                        iconSize: 15
                                        label: qsTr("Switch Version")
                                        onClicked: panel.openVersionSwitcher(delegateRoot.item_filename, delegateRoot.item_name)
                                    }
                                }

                                // Row Actions Menu (...) -> opens right below the 3-dot button
                                IconButton {
                                    id: itemMenuBtn
                                    iconPath: Icons.more
                                    label: qsTr("Item Options")
                                    onClicked: contentContextMenu.showAt(
                                        itemMenuBtn,
                                        itemMenuBtn.width - contentContextMenu.width,
                                        itemMenuBtn.height + 4,
                                        delegateRoot.menuPayload()
                                    )
                                }
                            }

                            HoverHandler { id: rowHov }
                        }
                    }

                    // Empty State
                    Item {
                        anchors.centerIn: parent
                        width: parent.width
                        height: 220
                        visible: contentList.count === 0

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 48, 420)
                            spacing: 10

                            Icon {
                                Layout.alignment: Qt.AlignHCenter
                                path: panel.searchQuery.trim().length > 0 ? Icons.search : panel.activeCategoryIcon
                                width: 40; height: 40
                                color: Theme.surfaceContentVariant
                                opacity: 0.75
                            }

                            Txt {
                                Layout.alignment: Qt.AlignHCenter
                                role: "title"
                                text: {
                                    if (panel.searchQuery.trim().length > 0 || panel.statusFilter !== "all") {
                                        return qsTr("No matching items")
                                    }
                                    if (panel.categoryFilter === "mod") return qsTr("No mods installed")
                                    if (panel.categoryFilter === "resourcepack") return qsTr("No resource packs installed")
                                    if (panel.categoryFilter === "shaderpack") return qsTr("No shaders installed")
                                    if (panel.categoryFilter === "datapack") return qsTr("No data packs installed")
                                    return qsTr("No content installed")
                                }
                            }

                            Txt {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                role: "bodySmall"
                                muted: true
                                text: {
                                    if (panel.searchQuery.trim().length > 0 || panel.statusFilter !== "all") {
                                        return qsTr("Try clearing your search or status filter.")
                                    }
                                    if (panel.categoryFilter === "mod") return qsTr("Drop .jar files into the mods folder or browse Explore to add mods.")
                                    if (panel.categoryFilter === "resourcepack") return qsTr("Drop .zip packs into the resourcepacks folder or browse Explore.")
                                    if (panel.categoryFilter === "shaderpack") return qsTr("Drop shader packs into the shaderpacks folder or browse Explore.")
                                    if (panel.categoryFilter === "datapack") return qsTr("Drop data packs into the datapacks folder to manage them here.")
                                    return qsTr("Add mods, resource packs, shaders, or data packs to manage all your instance content here.")
                                }
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 10
                                Layout.topMargin: 4

                                Button {
                                    visible: panel.searchQuery.trim().length > 0 || panel.statusFilter !== "all"
                                    variant: "tonal"
                                    iconPath: Icons.close
                                    text: qsTr("Reset Filters")
                                    onClicked: {
                                        contentSearchInput.text = ""
                                        panel.statusFilter = "all"
                                    }
                                }

                                Button {
                                    visible: panel.searchQuery.trim().length === 0 && panel.statusFilter === "all"
                                    variant: "fill"
                                    iconPath: Icons.compass
                                    text: qsTr("Browse Content")
                                    onClicked: panel.browseRequested()
                                }

                                Button {
                                    visible: panel.searchQuery.trim().length === 0 && panel.statusFilter === "all"
                                    variant: "tonal"
                                    iconPath: Icons.folder
                                    text: panel.categoryFilter === "all"
                                        ? qsTr("Open Instance Folder")
                                        : qsTr("Open %1 Folder").arg(panel.activeCategoryLabel)
                                    onClicked: {
                                        var sub = panel.subfolderForFilter(panel.categoryFilter)
                                        if (sub.length > 0) {
                                            AppController.openInstanceSubfolder(panel.instanceId, sub)
                                        } else {
                                            AppController.openInstanceFolder(panel.instanceId)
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

    // ========================================================
    // CONTEXT MENU: CONTENT ROW (Cursor on right-click, button on 3-dot)
    // ========================================================
    Popup {
        id: contentContextMenu
        parent: panel
        property var targetItem: null
        readonly property bool isMulti: panel.selectedCount > 1 && !!targetItem && !!panel.selectedMap[targetItem.item_key]
        width: 196
        padding: 6
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        function showAt(sourceItem, localX, localY, itemData) {
            targetItem = itemData
            var pt = sourceItem.mapToItem(panel, localX, localY)
            var menuH = implicitHeight > 0 ? implicitHeight : 160
            var clampedX = Math.max(8, Math.min(pt.x, panel.width - width - 8))
            var clampedY = pt.y + menuH > panel.height - 8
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
            width: contentContextMenu.width - 12

            // Action: Enable (single or bulk)
            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: cm0Hov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon {
                        path: (!contentContextMenu.isMulti && contentContextMenu.targetItem && contentContextMenu.targetItem.enabled) ? Icons.close : Icons.check
                        width: 14; height: 14; color: Theme.primary
                    }
                    Txt {
                        role: "bodySmall"
                        text: contentContextMenu.isMulti
                            ? qsTr("Enable Selected (%1)").arg(panel.selectedCount)
                            : ((contentContextMenu.targetItem && contentContextMenu.targetItem.enabled) ? qsTr("Disable") : qsTr("Enable"))
                    }
                }
                MouseArea {
                    id: cm0Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = contentContextMenu.targetItem
                        contentContextMenu.close()
                        if (contentContextMenu.isMulti) {
                            panel.bulkEnableSelected()
                        } else if (item) {
                            panel.toggleItem(item.item_key, item.subfolder, item.filename)
                        }
                    }
                }
            }

            // Action: Disable (shown when multi)
            Rectangle {
                visible: contentContextMenu.isMulti
                width: parent.width; height: visible ? 32 : 0; radius: Theme.radiusSm
                color: cm0bHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.close; width: 14; height: 14; color: Theme.primary }
                    Txt {
                        role: "bodySmall"
                        text: qsTr("Disable Selected (%1)").arg(panel.selectedCount)
                    }
                }
                MouseArea {
                    id: cm0bHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        contentContextMenu.close()
                        panel.bulkDisableSelected()
                    }
                }
            }

            Rectangle {
                visible: !contentContextMenu.isMulti
                width: parent.width; height: visible ? 32 : 0; radius: Theme.radiusSm
                color: cm1Hov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.folder; width: 14; height: 14; color: Theme.surfaceContentVariant }
                    Txt { role: "bodySmall"; text: qsTr("Open Folder") }
                }
                MouseArea {
                    id: cm1Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = contentContextMenu.targetItem
                        contentContextMenu.close()
                        if (item) AppController.openInstanceSubfolder(panel.instanceId, item.subfolder)
                    }
                }
            }

            Rectangle {
                visible: !contentContextMenu.isMulti
                width: parent.width; height: visible ? 32 : 0; radius: Theme.radiusSm
                color: cm2Hov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.copy; width: 14; height: 14; color: Theme.surfaceContentVariant }
                    Txt { role: "bodySmall"; text: qsTr("Copy Filename") }
                }
                MouseArea {
                    id: cm2Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = contentContextMenu.targetItem
                        contentContextMenu.close()
                        if (item) {
                            AppController.copyToClipboard(item.filename || "")
                            AppController.toast(qsTr("Filename copied"))
                        }
                    }
                }
            }

            Divider { width: parent.width }

            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: cm3Hov.containsMouse ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14) : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; spacing: 8
                    Icon { path: Icons.trash; width: 14; height: 14; color: Theme.error }
                    Txt {
                        role: "bodySmall"
                        text: contentContextMenu.isMulti ? qsTr("Delete Selected (%1)").arg(panel.selectedCount) : qsTr("Delete")
                        color: Theme.error
                    }
                }
                MouseArea {
                    id: cm3Hov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = contentContextMenu.targetItem
                        contentContextMenu.close()
                        if (contentContextMenu.isMulti) {
                            panel.bulkDeleteMode = true
                            panel.deleteTarget = null
                            deleteItemDialog.open()
                        } else if (item) {
                            panel.bulkDeleteMode = false
                            panel.deleteTarget = item
                            deleteItemDialog.open()
                        }
                    }
                }
            }
        }
    }

    // ========================================================
    // MODAL: DELETE CONTENT ITEM CONFIRMATION
    // ========================================================
    Popup {
        id: deleteItemDialog
        anchors.centerIn: parent
        width: 370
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
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: panel.bulkDeleteMode
                        ? qsTr("Delete %1 item(s)?").arg(panel.selectedCount)
                        : qsTr("Delete %1?").arg(panel.deleteTarget ? panel.deleteTarget.name : "")
                }
            }

            Txt {
                Layout.fillWidth: true
                role: "bodySmall"
                muted: true
                wrapMode: Text.WordWrap
                text: panel.bulkDeleteMode
                    ? qsTr("This will permanently remove the %1 selected items from this instance.").arg(panel.selectedCount)
                    : qsTr("This will permanently remove '%1' from this instance.").arg(panel.deleteTarget ? panel.deleteTarget.filename : "")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Button {
                    variant: "tonal"
                    text: qsTr("Cancel")
                    onClicked: deleteItemDialog.close()
                }

                Rectangle {
                    height: 36
                    implicitWidth: delBtnRow.implicitWidth + 24
                    radius: Theme.fluent ? 4 : height / 2
                    color: delBtnHov.containsMouse ? Qt.darker(Theme.error, 1.1) : Theme.error

                    RowLayout {
                        id: delBtnRow
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { path: Icons.trash; width: 14; height: 14; color: "#ffffff" }
                        Txt { role: "label"; font.bold: true; text: qsTr("Delete"); color: "#ffffff" }
                    }

                    MouseArea {
                        id: delBtnHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            deleteItemDialog.close()
                            if (panel.bulkDeleteMode) {
                                panel.bulkDeleteSelected()
                            } else if (panel.deleteTarget) {
                                panel.deleteItem(panel.deleteTarget.item_key, panel.deleteTarget.subfolder, panel.deleteTarget.filename)
                            }
                        }
                    }
                }
            }
        }
    }

    // In-Instance Mod Version Switcher Popup (centered in window + rich metadata)
    Popup {
        id: versionSwitcherPopup
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent ? parent.width - 64 : 560, 560)
        height: 460
        modal: true
        padding: 22
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.6) }
        background: Rectangle {
            radius: Theme.radiusLg
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Icon { width: 18; height: 18; path: Icons.history; color: Theme.primary }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Txt {
                        Layout.fillWidth: true
                        role: "title"
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        text: panel.versionSwitchTarget ? panel.versionSwitchTarget.name : qsTr("Switch Version")
                    }
                    Txt {
                        role: "caption"
                        muted: true
                        text: qsTr("%1 compatible version(s)").arg(panel.compatibleVersions.length)
                    }
                }
                IconButton {
                    iconPath: Icons.close
                    iconSize: 15
                    onClicked: versionSwitcherPopup.close()
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: Theme.outlineVariant }

            Spinner {
                Layout.alignment: Qt.AlignHCenter
                visible: panel.loadingVersions
            }

            Txt {
                Layout.alignment: Qt.AlignHCenter
                visible: !panel.loadingVersions && panel.compatibleVersions.length === 0
                role: "bodySmall"
                muted: true
                text: qsTr("No compatible Modrinth versions found for this file.")
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !panel.loadingVersions && panel.compatibleVersions.length > 0
                clip: true
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                model: panel.compatibleVersions
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isCurrent: !!(panel.versionSwitchTarget && panel.versionSwitchTarget.filename === modelData.filename)
                    width: parent ? parent.width - 6 : 480
                    implicitHeight: verItemCol.implicitHeight + 20
                    radius: 10
                    color: isCurrent
                        ? Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.12)
                        : (verRowHov.hovered ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                    border.width: 1
                    border.color: isCurrent ? "#1BD96A" : Theme.outlineVariant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 12

                        ColumnLayout {
                            id: verItemCol
                            Layout.fillWidth: true
                            spacing: 4

                            Row {
                                spacing: 8
                                Txt {
                                    role: "bodySmall"
                                    font.weight: Font.DemiBold
                                    text: modelData.versionNumber || modelData.name || ""
                                    color: parent.parent.parent.isCurrent ? "#1BD96A" : Theme.surfaceContent
                                }
                                Rectangle {
                                    visible: parent.parent.parent.parent.isCurrent
                                    implicitHeight: 18
                                    implicitWidth: curTxt.implicitWidth + 12
                                    radius: 9
                                    color: Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.2)
                                    Txt { id: curTxt; anchors.centerIn: parent; role: "caption"; text: qsTr("Current"); color: "#1BD96A" }
                                }
                            }

                            Txt {
                                Layout.fillWidth: true
                                role: "caption"
                                muted: true
                                elide: Text.ElideMiddle
                                text: (modelData.filename || "")
                                    + (modelData.sizeBytes > 0 ? (" • " + panel.formatBytes(modelData.sizeBytes)) : "")
                                    + (modelData.datePublished ? (" • " + modelData.datePublished.slice(0, 10)) : "")
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 5
                                Repeater {
                                    model: (modelData.loaders || []).slice(0, 3)
                                    Rectangle {
                                        implicitHeight: 18
                                        implicitWidth: ldrBadgeTxt.implicitWidth + 10
                                        radius: 6
                                        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14)
                                        Txt { id: ldrBadgeTxt; anchors.centerIn: parent; role: "caption"; text: modelData; color: Theme.primary }
                                    }
                                }
                                Repeater {
                                    model: (modelData.gameVersions || []).slice(0, 4)
                                    Rectangle {
                                        implicitHeight: 18
                                        implicitWidth: gvBadgeTxt.implicitWidth + 10
                                        radius: 6
                                        color: Qt.rgba(1, 1, 1, 0.06)
                                        Txt { id: gvBadgeTxt; anchors.centerIn: parent; role: "caption"; text: modelData; color: Theme.surfaceContentVariant }
                                    }
                                }
                            }
                        }

                        Button {
                            text: parent.parent.isCurrent ? qsTr("Installed") : qsTr("Use")
                            variant: parent.parent.isCurrent ? "outline" : "fill"
                            size: "sm"
                            enabled: !parent.parent.isCurrent
                            onClicked: {
                                if (panel.versionSwitchTarget) {
                                    AppController.applyModUpdate(
                                        panel.instanceId,
                                        panel.versionSwitchTarget.filename,
                                        modelData.downloadUrl,
                                        modelData.filename
                                    )
                                }
                                versionSwitcherPopup.close()
                            }
                        }
                    }

                    HoverHandler { id: verRowHov }
                }
            }
        }
    }

    // Update All Review & Live Progress Popup
    Popup {
        id: updateReviewPopup
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(parent ? parent.width - 64 : 580, 580)
        height: 480
        modal: true
        padding: 22
        closePolicy: panel.updateBatchRunning ? Popup.NoAutoClose : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.6) }
        background: Rectangle {
            radius: Theme.radiusLg
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Txt {
                        role: "title"
                        font.weight: Font.DemiBold
                        text: panel.updateBatchRunning
                            ? qsTr("Updating %1 / %2 mods…").arg(panel.updateBatchDone).arg(panel.updateBatchTotal)
                            : qsTr("Review Updates (%1)").arg(panel.pendingUpdates.length)
                    }
                    Txt {
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                        role: "caption"
                        muted: true
                        text: panel.updateBatchRunning
                            ? panel.updateBatchCurrentName
                            : qsTr("%1 selected to update").arg(panel.selectedUpdateCount)
                    }
                }
                Button {
                    visible: !panel.updateBatchRunning
                    size: "sm"
                    variant: "outline"
                    text: panel.selectedUpdateCount === panel.pendingUpdates.length ? qsTr("Deselect All") : qsTr("Select All")
                    onClicked: panel.toggleAllUpdates()
                }
                IconButton {
                    visible: !panel.updateBatchRunning
                    iconPath: Icons.close
                    iconSize: 15
                    onClicked: updateReviewPopup.close()
                }
            }

            // Live batch progress bar
            Rectangle {
                Layout.fillWidth: true
                visible: panel.updateBatchRunning
                height: 6
                radius: 3
                color: Theme.surfaceContainerHighest
                Rectangle {
                    height: parent.height
                    width: parent.width * (panel.updateBatchTotal > 0 ? panel.updateBatchDone / panel.updateBatchTotal : 0)
                    radius: 3
                    color: "#1BD96A"
                    Behavior on width { NumberAnimation { duration: 150 } }
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                boundsBehavior: Flickable.StopAtBounds
                model: panel.pendingUpdates
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool checked: panel.updateSelectedMap[modelData.filename] !== false
                    width: parent ? parent.width - 6 : 500
                    height: 54
                    radius: 8
                    color: checked
                        ? Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.08)
                        : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: checked ? Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.45) : Theme.outlineVariant

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Rectangle {
                            width: 18; height: 18
                            radius: 5
                            color: parent.parent.checked ? "#1BD96A" : "transparent"
                            border.width: 1
                            border.color: parent.parent.checked ? "#1BD96A" : Theme.outlineVariant
                            Icon {
                                anchors.centerIn: parent
                                width: 11; height: 11
                                path: Icons.check
                                color: "#07180D"
                                visible: parent.parent.parent.checked
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Txt {
                                Layout.fillWidth: true
                                role: "bodySmall"
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                                text: modelData.filename
                            }
                            Txt {
                                Layout.fillWidth: true
                                role: "caption"
                                color: "#1BD96A"
                                elide: Text.ElideMiddle
                                text: "→ " + modelData.latestVersionNumber
                                    + (modelData.sizeBytes > 0 ? (" • " + panel.formatBytes(modelData.sizeBytes)) : "")
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !panel.updateBatchRunning
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.toggleSingleUpdate(modelData.filename)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Item { Layout.fillWidth: true }
                Button {
                    text: qsTr("Cancel")
                    variant: "outline"
                    size: "md"
                    enabled: !panel.updateBatchRunning
                    onClicked: updateReviewPopup.close()
                }
                Button {
                    text: panel.updateBatchRunning
                        ? qsTr("Updating…")
                        : qsTr("Confirm Update (%1)").arg(panel.selectedUpdateCount)
                    variant: "fill"
                    size: "md"
                    busy: panel.updateBatchRunning
                    enabled: !panel.updateBatchRunning && panel.selectedUpdateCount > 0
                    onClicked: panel.runSelectedUpdates()
                }
            }
        }
    }
}
