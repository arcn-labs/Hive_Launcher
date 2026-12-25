// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Shapes
import QtQuick.Effects
import app.hive

// Explore Page: High-performance Modrinth & CurseForge catalog browser
// Supporting Mods, Resource Packs, Data Packs, Shaders, and Modpacks with
// Prism Launcher-style multi-select queue, dependency resolution, and batch installation.
Item {
    id: page
    property bool active: true
    visible: active

    // ----------------------------------------------------
    // State & Search Properties
    // ----------------------------------------------------
    property string source: "modrinth" // Exclusive 2-state: "modrinth" or "curseforge"
    property string contentType: "mod"  // "mod", "resourcepack", "datapack", "shader", "modpack"
    property string searchQuery: ""
    property string selectedVersion: ""
    property var selectedVersions: []
    property string selectedLoader: ""
    property var selectedLoaders: []
    readonly property color filterIncludeColor: "#1BD96A"
    readonly property color filterExcludeColor: "#E5484D"
    property var excludeLoaders: []
    property string selectedCategory: ""
    property var selectedCategories: []
    property var excludeCategories: []
    property var selectedEnvironments: [] // "client", "server"
    property var dependsOnProjects: []    // project IDs / slugs
    property bool filterOpenSource: false
    property bool filterAdditionalFiles: false
    property var excludeDisclosures: []
    property bool showAllVersions: false
    property bool showAllLoaders: false
    property bool showAllCategories: false
    property bool advancedExpanded: false
    property string sortBy: "relevance"
    property int currentPage: 1
    property int pageSize: 20
    property int totalResults: 0
    property bool hasMore: false
    property bool loading: false
    property bool offlineError: false
    property var pendingModpack: null

    readonly property bool isVanillaInstance: !!(currentInstance && (currentInstance.loader || "").toLowerCase() === "vanilla")
    readonly property bool vanillaBlockedTab: isVanillaInstance && (contentType === "mod" || contentType === "shader")

    function isNetworkError(msg) {
        if (!msg) return false
        var m = msg.toLowerCase()
        return m.indexOf("failed to reach") !== -1
            || m.indexOf("dns") !== -1
            || m.indexOf("connect") !== -1
            || m.indexOf("network") !== -1
            || m.indexOf("unreachable") !== -1
            || m.indexOf("timed out") !== -1
            || m.indexOf("lookup") !== -1
            || m.indexOf("name or service") !== -1
            || m.indexOf("error sending request") !== -1
    }

    // Catalog items
    property var searchResults: []

    // Multi-Select Queue (Prism-style)
    // Array of project objects: { id, slug, title, author, iconUrl, source, contentType, isInstalled }
    property var selectedProjects: []

    // Target Instance
    readonly property var rawInstances: {
        try {
            return JSON.parse(AppController.instancesJson || "[]")
        } catch(e) {
            return []
        }
    }
    property string selectedInstanceId: ""

    readonly property var currentInstance: {
        if (!rawInstances || rawInstances.length === 0) return null
        for (var i = 0; i < rawInstances.length; i++) {
            if (rawInstances[i].id === selectedInstanceId) return rawInstances[i]
        }
        return null
    }

    // Auto-align version/loader when instance changes
    function applyInstanceFilters(inst) {
        if (!inst) return
        if (inst.mc_version && inst.mc_version.length > 0) {
            selectedVersion = inst.mc_version
            selectedVersions = [inst.mc_version]
        }
        if (inst.loader && inst.loader !== "vanilla") {
            selectedLoader = inst.loader
            selectedLoaders = [inst.loader]
        } else {
            selectedLoader = ""
            selectedLoaders = []
        }
    }

    function selectInstanceForBrowse(id) {
        if (!id || id.length === 0) {
            selectedInstanceId = ""
            return
        }
        if (selectedInstanceId === id) {
            applyInstanceFilters(currentInstance)
            triggerSearch(true)
        } else {
            selectedInstanceId = id
        }
    }

    onSelectedInstanceIdChanged: {
        if (currentInstance) {
            applyInstanceFilters(currentInstance)
        }
        triggerSearch(true)
    }

    // Helper functions for selection queue
    function isProjectSelected(id) {
        for (var i = 0; i < selectedProjects.length; i++) {
            if (selectedProjects[i].id === id) return true
        }
        return false
    }

    function toggleSelectProject(item) {
        var next = []
        var found = false
        for (var i = 0; i < selectedProjects.length; i++) {
            if (selectedProjects[i].id === item.id) {
                found = true
            } else {
                next.push(selectedProjects[i])
            }
        }
        if (!found) {
            next.push({
                id: item.id,
                slug: item.slug || item.id,
                title: item.title,
                author: item.author,
                iconUrl: item.iconUrl || "",
                source: item.source || page.source,
                contentType: page.contentType,
                isInstalled: item.isInstalled || false
            })
        }
        selectedProjects = next
    }

    function clearSelection() {
        selectedProjects = []
    }

    // Formatting utilities
    function formatCount(num) {
        if (!num || num === 0) return "0"
        if (num >= 1000000000) return (num / 1000000000).toFixed(1) + "B"
        if (num >= 1000000) return (num / 1000000).toFixed(1) + "M"
        if (num >= 1000) return (num / 1000).toFixed(1) + "K"
        return num.toString()
    }

    function formatRelativeTime(dateStr) {
        if (!dateStr || dateStr.length === 0) return ""
        try {
            var d = new Date(dateStr)
            if (isNaN(d.getTime())) return dateStr
            var now = new Date()
            var diffSec = Math.floor((now - d) / 1000)
            if (diffSec < 60) return qsTr("just now")
            var diffMin = Math.floor(diffSec / 60)
            if (diffMin < 60) return diffMin + "m ago"
            var diffHr = Math.floor(diffMin / 60)
            if (diffHr < 24) return diffHr + "h ago"
            var diffDays = Math.floor(diffHr / 24)
            if (diffDays < 30) return diffDays + "d ago"
            var diffMonths = Math.floor(diffDays / 30)
            if (diffMonths < 12) return diffMonths + "mo ago"
            return Math.floor(diffMonths / 12) + "y ago"
        } catch(e) {
            return dateStr
        }
    }

    // Client-side cache to make tab/source switching instant: key -> { items, total, hasMore }
    property var contentCache: ({})
    property int activeRequestId: 0

    function supportsModLoader(type) {
        return type === "mod" || type === "modpack"
    }

    function effectiveLoaderForType(type, ldr) {
        if (!supportsModLoader(type)) return ""
        if (!ldr || ldr === "all" || ldr === "vanilla") return ""
        return ldr.toLowerCase()
    }

    readonly property var dynamicMcVersions: {
        var fallback = [
            "1.21.11", "1.21.10", "1.21.9", "1.21.8", "1.21.7", "1.21.6", "1.21.5",
            "1.21.4", "1.21.3", "1.21.2", "1.21.1", "1.21",
            "1.20.6", "1.20.4", "1.20.2", "1.20.1", "1.20",
            "1.19.4", "1.19.2", "1.18.2", "1.17.1", "1.16.5", "1.12.2", "1.8.9", "1.7.10"
        ]
        try {
            var raw = JSON.parse(AppController.availableMcVersionsJson || "[]")
            if (!raw || raw.length === 0) return fallback
            var out = []
            for (var i = 0; i < raw.length; i++) {
                var item = raw[i]
                var id = (typeof item === "string") ? item : (item.id || "")
                var kind = (typeof item === "string") ? "release" : (item.type || "release")
                if (id.length > 0 && kind === "release" && out.indexOf(id) === -1) {
                    out.push(id)
                }
            }
            return out.length > 0 ? out : fallback
        } catch(e) {
            return fallback
        }
    }

    function arrayContains(arr, val) {
        if (!arr) return false
        for (var i = 0; i < arr.length; i++) {
            if (arr[i] === val) return true
        }
        return false
    }

    function toggleInArray(arr, val) {
        var next = []
        var found = false
        for (var i = 0; i < (arr || []).length; i++) {
            if (arr[i] === val) found = true
            else next.push(arr[i])
        }
        if (!found) next.push(val)
        return next
    }

    function removeFromArray(arr, val) {
        var next = []
        for (var i = 0; i < (arr || []).length; i++) {
            if (arr[i] !== val) next.push(arr[i])
        }
        return next
    }

    function hasAnyActiveFilters() {
        return selectedVersion.length > 0
            || selectedVersions.length > 0
            || selectedLoader.length > 0
            || selectedLoaders.length > 0
            || excludeLoaders.length > 0
            || selectedCategory.length > 0
            || selectedCategories.length > 0
            || excludeCategories.length > 0
            || selectedEnvironments.length > 0
            || dependsOnProjects.length > 0
            || filterOpenSource
            || filterAdditionalFiles
            || excludeDisclosures.length > 0
    }

    function resetAllFilters() {
        selectedVersion = ""
        selectedVersions = []
        selectedLoader = ""
        selectedLoaders = []
        excludeLoaders = []
        selectedCategory = ""
        selectedCategories = []
        excludeCategories = []
        selectedEnvironments = []
        dependsOnProjects = []
        filterOpenSource = false
        filterAdditionalFiles = false
        excludeDisclosures = []
        triggerSearch(true)
    }

    function sortedJoin(arr) {
        if (!arr || arr.length === 0) return ""
        var copy = arr.slice().map(function(s) { return (s || "").toLowerCase().trim() })
        copy.sort()
        return copy.join(",")
    }

    function getCacheKey(src, type, query, sort, pg, ver, ldr, cat) {
        var normType = (type || "mod").toLowerCase()
        var allLdrs = []
        if (supportsModLoader(normType)) {
            allLdrs = (selectedLoaders || []).slice()
            var effSingle = effectiveLoaderForType(normType, ldr)
            if (effSingle.length > 0 && allLdrs.indexOf(effSingle) === -1) allLdrs.push(effSingle)
        }
        var effLdr = sortedJoin(allLdrs)
        var exLdr = supportsModLoader(normType) ? sortedJoin(excludeLoaders) : ""
        var allVers = (selectedVersions || []).slice()
        if (ver && ver !== "all" && allVers.indexOf(ver) === -1) allVers.push(ver)
        var normVer = sortedJoin(allVers)
        var incCats = (selectedCategories || []).slice()
        if (cat && cat !== "all" && incCats.indexOf(cat) === -1) incCats.push(cat)
        var normCat = sortedJoin(incCats)
        var exCat = sortedJoin(excludeCategories)
        var envs = sortedJoin(selectedEnvironments)
        var deps = sortedJoin(dependsOnProjects)
        var discs = sortedJoin(excludeDisclosures)
        return (src || "").toLowerCase() + "|" + normType + "|" + (query || "").trim().toLowerCase() + "|" + (sort || "").toLowerCase() + "|" + (pg || 1) + "|" + pageSize + "|" + normVer + "|" + effLdr + "|" + exLdr + "|" + normCat + "|" + exCat + "|" + envs + "|" + deps + "|" + (filterOpenSource ? "1" : "0") + "|" + (filterAdditionalFiles ? "1" : "0") + "|" + discs
    }

    onSourceChanged: {
        if (cardsList) cardsList.positionViewAtBeginning()
    }

    onContentTypeChanged: {
        if (cardsList) cardsList.positionViewAtBeginning()
    }

    // ----------------------------------------------------
    // Project Detail Page State (Roadmap Items #1 & #2)
    // ----------------------------------------------------
    property var activeDetailProject: null
    property var fullDetail: null
    property bool detailLoading: false
    property int detailTab: 0 // 0: Description, 1: Versions, 2: Gallery
    property string galleryViewerUrl: ""
    readonly property bool inProjectDetail: activeDetailProject !== null

    function openProjectDetail(project) {
        activeDetailProject = project
        detailTab = 0
        fullDetail = null
        detailLoading = true
        galleryViewerUrl = ""
        AppController.fetchProjectDetail(project.source || page.source, project.id)
    }

    function closeProjectDetail() {
        if (galleryViewerUrl.length > 0) {
            galleryViewerUrl = ""
            return
        }
        activeDetailProject = null
        fullDetail = null
    }

    Shortcut {
        sequence: "Escape"
        enabled: page.activeDetailProject !== null
        onActivated: page.closeProjectDetail()
    }

    // ----------------------------------------------------
    // Search Execution
    // ----------------------------------------------------
    function triggerSearch(resetPage) {
        if (resetPage) currentPage = 1

        var reqId = page.activeRequestId + 1
        page.activeRequestId = reqId

        var effLoader = effectiveLoaderForType(contentType, selectedLoader)
        var key = getCacheKey(source, contentType, searchQuery, sortBy, currentPage, selectedVersion, effLoader, selectedCategory)

        // Instant visual switch if already cached:
        if (contentCache[key]) {
            var cached = contentCache[key]
            page.searchResults = cached.items || []
            page.totalResults = cached.total || 0
            page.hasMore = cached.hasMore || false
            page.loading = false
            page.offlineError = false
        } else {
            page.searchResults = []
            page.totalResults = 0
            page.hasMore = false
            page.loading = true
            page.offlineError = false
        }

        var q = {
            query: searchQuery,
            source: source,
            contentType: contentType,
            sort: sortBy,
            page: currentPage,
            pageSize: pageSize,
            instanceId: selectedInstanceId.length > 0 ? selectedInstanceId : null,
            gameVersion: selectedVersion.length > 0 ? selectedVersion : (selectedVersions.length > 0 ? selectedVersions[0] : null),
            gameVersions: source === "modrinth" ? selectedVersions : (selectedVersion.length > 0 ? [selectedVersion] : []),
            loader: effLoader.length > 0 ? effLoader : null,
            loaders: supportsModLoader(contentType) ? selectedLoaders : [],
            excludeLoaders: supportsModLoader(contentType) ? excludeLoaders : [],
            category: selectedCategory.length > 0 ? selectedCategory : null,
            categories: selectedCategories,
            excludeCategories: excludeCategories,
            environments: source === "modrinth" ? selectedEnvironments : [],
            dependsOn: source === "modrinth" ? dependsOnProjects : [],
            openSource: source === "modrinth" ? filterOpenSource : false,
            additionalFiles: source === "modrinth" ? filterAdditionalFiles : false,
            excludeDisclosures: source === "modrinth" ? excludeDisclosures : [],
            requestId: reqId
        }

        AppController.searchContent(JSON.stringify(q))
    }

    // Search debounce timer
    Timer {
        id: searchDebounce
        interval: 350
        repeat: false
        onTriggered: page.triggerSearch(true)
    }

    // Bridge Connections
    Connections {
        target: AppController

        function onContentSearchFinished(success, resultsJson) {
            if (!success) {
                page.loading = false
                console.warn("Explore search failed:", resultsJson)
                if (page.isNetworkError(resultsJson)) {
                    page.offlineError = true
                    page.searchResults = []
                    page.totalResults = 0
                    page.hasMore = false
                } else if (!page.searchResults || page.searchResults.length === 0) {
                    page.searchResults = []
                    page.totalResults = 0
                    page.hasMore = false
                }
                return
            }
            page.offlineError = false
            try {
                var data = JSON.parse(resultsJson)
                var resultSource = (data.source && data.source.length > 0) ? data.source : page.source
                var resultReqId = data.requestId || 0
                var cacheKey = (data.cacheKey && data.cacheKey.length > 0)
                    ? data.cacheKey
                    : getCacheKey(resultSource, data.contentType || page.contentType, page.searchQuery, page.sortBy, data.page || page.currentPage, page.selectedVersion, page.selectedLoader, page.selectedCategory)

                // Always store under the response's OWN cache key (never current UI state)
                var nextCache = Object.assign({}, page.contentCache)
                nextCache[cacheKey] = {
                    items: data.items || [],
                    total: data.total || 0,
                    hasMore: data.hasMore || false
                }
                page.contentCache = nextCache

                // Ignore stale out-of-order responses so fast tab/source switching never flashes wrong items
                if (resultReqId !== 0 && resultReqId !== page.activeRequestId) {
                    return
                }
                if (resultSource === page.source) {
                    page.loading = false
                    page.searchResults = data.items || []
                    page.totalResults = data.total || 0
                    page.hasMore = data.hasMore || false
                }
            } catch(e) {
                page.loading = false
                console.warn("Failed to parse explore search results:", e)
                if (!page.searchResults || page.searchResults.length === 0) {
                    page.searchResults = []
                }
            }
        }

        function onContentInstallFinished(success, message) {
            reviewModal.installing = false
            if (success) {
                reviewModal.close()
                page.clearSelection()
                page.triggerSearch(false)
            } else {
                reviewModal.errorMessage = message
            }
        }

        function onProjectDetailFetched(success, detailJson) {
            page.detailLoading = false
            if (!success) {
                console.warn("Failed to fetch project detail:", detailJson)
                return
            }
            try {
                var data = JSON.parse(detailJson)
                page.fullDetail = data
            } catch(e) {
                console.warn("Failed to parse project detail JSON:", e)
            }
        }

        function onModpackInstallFinished(success, resultJson) {
            if (!modpackModal.opened) return
            modpackModal.creating = false
            if (success) {
                try {
                    var res = JSON.parse(resultJson)
                    if (res.instanceId) page.selectedInstanceId = res.instanceId
                } catch(e) {}
                modpackModal.close()
            } else {
                modpackModal.errorText = resultJson
            }
        }
    }

    Component.onCompleted: {
        triggerSearch(true)
    }

    // ----------------------------------------------------
    // Layout Structure: Main Catalog Feed
    // ----------------------------------------------------
    ColumnLayout {
        id: catalogLayout
        anchors.fill: parent
        anchors.margins: Theme.contentPadding
        spacing: 14
        visible: page.activeDetailProject === null

        // Top Navigation & Action Header
        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            // Title & Subtitle
            Column {
                spacing: 2
                Txt {
                    role: "headline"
                    text: qsTr("Explore")
                }
                Txt {
                    role: "bodySmall"
                    muted: true
                    text: qsTr("Discover mods, shaders, resource packs, data packs, and modpacks")
                }
            }

            Item { Layout.fillWidth: true }

            // Exclusive Source Switcher: Modrinth vs CurseForge (Brand Logos)
            Rectangle {
                id: sourceSwitcher
                implicitHeight: 38
                implicitWidth: 92
                radius: Theme.pill(height)
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                // Smooth sliding active thumb with snappy spring
                Rectangle {
                    id: switcherThumb
                    y: 3
                    x: page.source === "modrinth" ? 4 : parent.width - width - 4
                    width: 40
                    height: 32
                    radius: Theme.pill(height)
                    color: page.source === "modrinth"
                        ? Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.22)
                        : Qt.rgba(0xF1/255, 0x64/255, 0x36/255, 0.22)
                    border.width: 1
                    border.color: page.source === "modrinth" ? "#1BD96A" : "#F16436"

                    Behavior on x {
                        enabled: !Theme.reduceMotion
                        SpringAnimation { spring: Theme.springSnappy; damping: Theme.dampingSnappy }
                    }
                    Behavior on color {
                        enabled: !Theme.reduceMotion
                        ColorAnimation { duration: Theme.fadeFast }
                    }
                    Behavior on border.color {
                        enabled: !Theme.reduceMotion
                        ColorAnimation { duration: Theme.fadeFast }
                    }
                }

                Row {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 4

                    // Modrinth Logo Button
                    Item {
                        id: mrBtn
                        width: 40
                        height: 32
                        scale: mrMouse.pressed && !Theme.reduceMotion ? Theme.pressScale : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }

                        Shape {
                            anchors.centerIn: parent
                            width: 24
                            height: 24
                            scale: 20 / 24
                            preferredRendererType: Shape.GeometryRenderer
                            ShapePath {
                                fillColor: page.source === "modrinth" ? "#1BD96A" : Qt.rgba(1, 1, 1, 0.45)
                                strokeColor: "transparent"
                                PathSvg { path: Icons.modrinth }
                            }
                        }

                        MouseArea {
                            id: mrMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (page.source !== "modrinth") {
                                    page.source = "modrinth"
                                    page.triggerSearch(true)
                                }
                            }
                        }
                    }

                    // CurseForge Logo Button
                    Item {
                        id: cfBtn
                        width: 40
                        height: 32
                        scale: cfMouse.pressed && !Theme.reduceMotion ? Theme.pressScale : 1.0
                        Behavior on scale { NumberAnimation { duration: 100 } }

                        Shape {
                            anchors.centerIn: parent
                            width: 24
                            height: 24
                            scale: 20 / 24
                            preferredRendererType: Shape.GeometryRenderer
                            ShapePath {
                                fillColor: page.source === "curseforge" ? "#F16436" : Qt.rgba(1, 1, 1, 0.45)
                                strokeColor: "transparent"
                                PathSvg { path: Icons.curseforge }
                            }
                        }

                        MouseArea {
                            id: cfMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (page.source !== "curseforge") {
                                    page.source = "curseforge"
                                    page.triggerSearch(true)
                                }
                            }
                        }
                    }
                }
            }

            // Target Instance Selector Dropdown Pill (hidden on Modpacks tab - Roadmap #7)
            Rectangle {
                id: instancePill
                visible: page.contentType !== "modpack"
                implicitHeight: 38
                implicitWidth: Math.max(170, instRow.implicitWidth + 24)
                radius: Theme.pill(height)
                color: instMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                border.width: 1
                border.color: page.selectedInstanceId.length > 0 ? Theme.primary : Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                Row {
                    id: instRow
                    anchors.centerIn: parent
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16
                        height: 16
                        path: Icons.cube
                        color: page.selectedInstanceId.length > 0 ? Theme.primary : Theme.surfaceContentVariant
                    }

                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "bodySmall"
                        text: page.currentInstance ? page.currentInstance.name : qsTr("No Instance (Browse)")
                        color: page.selectedInstanceId.length > 0 ? Theme.surfaceContent : Theme.surfaceContentVariant
                    }

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12
                        height: 12
                        path: Icons.arrowDown
                        color: Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: instMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: instanceMenu.open()
                }

                Popup {
                    id: instanceMenu
                    y: instancePill.height + 6
                    x: Math.min(0, instancePill.width - width)
                    width: Math.max(240, instancePill.width)
                    padding: 6
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                    background: Rectangle {
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainerHigh
                        border.width: 1
                        border.color: Theme.outlineVariant
                    }

                    contentItem: Column {
                        spacing: 2

                        Rectangle {
                            width: parent.width
                            height: 34
                            radius: Theme.radiusSm
                            color: noInstMouse.containsMouse
                                ? Theme.surfaceContainerHighest
                                : (page.selectedInstanceId === "" ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14) : "transparent")

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8
                                Txt {
                                    Layout.fillWidth: true
                                    role: "bodySmall"
                                    text: qsTr("No Instance (Browse freely)")
                                    color: page.selectedInstanceId === "" ? Theme.primary : Theme.surfaceContent
                                    elide: Text.ElideRight
                                }
                                Icon {
                                    width: 12; height: 12
                                    visible: page.selectedInstanceId === ""
                                    path: Icons.check
                                    color: Theme.primary
                                }
                            }

                            MouseArea {
                                id: noInstMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    page.selectedInstanceId = ""
                                    page.triggerSearch(true)
                                    instanceMenu.close()
                                }
                            }
                        }

                        Rectangle {
                            visible: page.rawInstances.length > 0
                            width: parent.width - 12
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1
                            color: Theme.outlineVariant
                        }

                        Repeater {
                            model: page.rawInstances
                            Rectangle {
                                required property var modelData
                                readonly property bool isSel: page.selectedInstanceId === modelData.id
                                width: parent.width
                                height: 34
                                radius: Theme.radiusSm
                                color: instItemMouse.containsMouse
                                    ? Theme.surfaceContainerHighest
                                    : (isSel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14) : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8
                                    Txt {
                                        Layout.fillWidth: true
                                        role: "bodySmall"
                                        text: modelData.name
                                        color: parent.parent.isSel ? Theme.primary : Theme.surfaceContent
                                        elide: Text.ElideRight
                                    }
                                    Txt {
                                        role: "caption"
                                        muted: true
                                        text: modelData.mc_version + " · " + modelData.loader
                                    }
                                    Icon {
                                        width: 12; height: 12
                                        visible: parent.parent.isSel
                                        path: Icons.check
                                        color: Theme.primary
                                    }
                                }

                                MouseArea {
                                    id: instItemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        page.selectedInstanceId = modelData.id
                                        instanceMenu.close()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Content Type Filter Pills Row (Mods, Resource Packs, Data Packs, Shaders, Modpacks)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            readonly property var types: [
                { id: "mod", label: qsTr("Mods") },
                { id: "resourcepack", label: qsTr("Resource Packs") },
                { id: "datapack", label: qsTr("Data Packs") },
                { id: "shader", label: qsTr("Shaders") },
                { id: "modpack", label: qsTr("Modpacks") }
            ]

            Repeater {
                model: parent.types
                Rectangle {
                    required property var modelData
                    readonly property bool active: page.contentType === modelData.id
                    implicitHeight: 32
                    implicitWidth: typeTxt.implicitWidth + 24
                    radius: Theme.pill(height)
                    color: active
                        ? (Theme.graphite ? Theme.surfaceContent : Theme.primary)
                        : (typeMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                    border.width: active ? 0 : 1
                    border.color: Theme.outlineVariant

                    Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                    Txt {
                        id: typeTxt
                        anchors.centerIn: parent
                        role: "bodySmall"
                        text: modelData.label
                        color: parent.active
                            ? (Theme.graphite ? Theme.surface : Theme.primaryContent)
                            : Theme.surfaceContent
                    }

                    MouseArea {
                        id: typeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (page.contentType !== modelData.id) {
                                page.contentType = modelData.id
                                page.triggerSearch(true)
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Pagination + Per-page controls (moved up from bottom to keep feed space clear)
            Row {
                spacing: 8

                // Items per page selector (10, 20, 50, 100)
                Rectangle {
                    id: perPagePill
                    implicitHeight: 30
                    implicitWidth: perPageRow.implicitWidth + 18
                    radius: Theme.pill(height)
                    color: perPageMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outlineVariant

                    Row {
                        id: perPageRow
                        anchors.centerIn: parent
                        spacing: 5
                        Txt {
                            anchors.verticalCenter: parent.verticalCenter
                            role: "caption"
                            text: page.pageSize + " / page"
                            color: Theme.surfaceContent
                        }
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 11; height: 11
                            path: Icons.chevronDown
                            color: Theme.surfaceContentVariant
                        }
                    }

                    MouseArea {
                        id: perPageMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: perPageMenu.open()
                    }

                    Popup {
                        id: perPageMenu
                        y: perPagePill.height + 6
                        width: 128
                        padding: 6
                        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                        background: Rectangle {
                            radius: Theme.radiusMd
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.outlineVariant
                        }

                        contentItem: Column {
                            spacing: 2

                            Repeater {
                                model: [10, 20, 50, 100]
                                Rectangle {
                                    required property int modelData
                                    readonly property bool isSel: page.pageSize === modelData
                                    width: parent.width
                                    height: 32
                                    radius: Theme.radiusSm
                                    color: ppItemMouse.containsMouse
                                        ? Theme.surfaceContainerHighest
                                        : (isSel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14) : "transparent")

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        Txt {
                                            Layout.fillWidth: true
                                            role: "caption"
                                            font.weight: parent.parent.isSel ? Font.DemiBold : Font.Normal
                                            text: modelData + qsTr(" / page")
                                            color: parent.parent.isSel ? Theme.primary : Theme.surfaceContent
                                        }
                                        Icon {
                                            width: 11; height: 11
                                            visible: parent.parent.isSel
                                            path: Icons.check
                                            color: Theme.primary
                                        }
                                    }

                                    MouseArea {
                                        id: ppItemMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (page.pageSize !== modelData) {
                                                page.pageSize = modelData
                                                page.triggerSearch(true)
                                            }
                                            perPageMenu.close()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Row {
                    spacing: 8
                    visible: page.totalResults > page.pageSize

                    Button {
                        text: qsTr("Previous")
                        variant: "outline"
                        size: "sm"
                        enabled: page.currentPage > 1
                        onClicked: {
                            page.currentPage--
                            page.triggerSearch(false)
                        }
                    }

                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        muted: true
                        text: qsTr("Page %1 of %2").arg(page.currentPage).arg(Math.max(1, Math.ceil(page.totalResults / page.pageSize)))
                    }

                    Button {
                        text: qsTr("Next")
                        variant: "outline"
                        size: "sm"
                        enabled: page.hasMore || (page.currentPage * page.pageSize < page.totalResults)
                        onClicked: {
                            page.currentPage++
                            page.triggerSearch(false)
                        }
                    }
                }
            }

            // Active filters indicator / clear button
            Rectangle {
                visible: page.hasAnyActiveFilters()
                implicitHeight: 28
                implicitWidth: clearFiltersRow.implicitWidth + 16
                radius: Theme.pill(height)
                color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.12)
                border.width: 1
                border.color: Theme.error

                Row {
                    id: clearFiltersRow
                    anchors.centerIn: parent
                    spacing: 6
                    Txt {
                        role: "caption"
                        text: qsTr("Reset Filters")
                        color: Theme.error
                    }
                    Icon {
                        width: 12
                        height: 12
                        path: Icons.close
                        color: Theme.error
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.resetAllFilters()
                }
            }
        }

        // Main Work Area: Left Filter Sidebar + Right Mod Cards Stream
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            // ====================================================
            // LEFT SIDEBAR: MODRINTH-STYLE FILTER CARDS
            // ====================================================
            Item {
                Layout.preferredWidth: 278
                Layout.fillHeight: true

                Flickable {
                    id: sidebarFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: sidebarCol.implicitHeight + 16
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AlwaysOff
                    }

                    Column {
                        id: sidebarCol
                        width: sidebarFlick.width
                        spacing: 12

                        // ------------------------------------------------
                        // CARD 1: Game version, Loader, Environment
                        // ------------------------------------------------
                        Rectangle {
                            width: parent.width
                            implicitHeight: card1Col.implicitHeight + 28
                            radius: Theme.radiusLg
                            color: Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.outlineVariant

                            Column {
                                id: card1Col
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 14

                                // 1. GAME VERSION
                                Column {
                                    width: parent.width
                                    spacing: 8

                                    RowLayout {
                                        width: parent.width
                                        Txt {
                                            role: "body"
                                            font.weight: Font.DemiBold
                                            text: qsTr("Game version")
                                        }
                                        Item { Layout.fillWidth: true }
                                        Txt {
                                            visible: page.selectedVersions.length > 0 || page.selectedVersion.length > 0
                                            role: "caption"
                                            font.weight: Font.Medium
                                            text: qsTr("Clear")
                                            color: clearVerMouse.containsMouse ? Theme.surfaceContent : Theme.surfaceContentVariant
                                            MouseArea {
                                                id: clearVerMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    page.selectedVersion = ""
                                                    page.selectedVersions = []
                                                    page.triggerSearch(true)
                                                }
                                            }
                                        }
                                    }

                                    // Version Search Input
                                    Rectangle {
                                        width: parent.width
                                        height: 34
                                        radius: 8
                                        color: Theme.surfaceContainerHigh
                                        border.width: 1
                                        border.color: verInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 8
                                            spacing: 6
                                            Icon {
                                                width: 14; height: 14
                                                path: Icons.search
                                                color: Theme.surfaceContentVariant
                                            }
                                            TextInput {
                                                id: verInput
                                                Layout.fillWidth: true
                                                font.pixelSize: 12
                                                color: Theme.surfaceContent
                                                clip: true
                                                Txt {
                                                    anchors.fill: parent
                                                    role: "caption"
                                                    text: qsTr("Search…")
                                                    color: Theme.surfaceContentVariant
                                                    visible: verInput.text.length === 0
                                                }
                                            }
                                            IconButton {
                                                visible: verInput.text.length > 0
                                                iconPath: Icons.close
                                                iconSize: 11
                                                onClicked: verInput.text = ""
                                            }
                                        }
                                    }

                                    // Version Chips Grid + More
                                    Flow {
                                        width: parent.width
                                        spacing: 6

                                        readonly property var filteredVersions: {
                                            var filter = verInput.text.toLowerCase().trim()
                                            var base = page.dynamicMcVersions
                                            if (filter.length > 0) {
                                                return base.filter(function(v) { return v.toLowerCase().indexOf(filter) !== -1 })
                                            }
                                            return page.showAllVersions ? base : base.slice(0, 7)
                                        }

                                        Repeater {
                                            model: parent.filteredVersions

                                            Rectangle {
                                                required property var modelData
                                                readonly property bool isSelected: page.source === "modrinth"
                                                    ? (page.arrayContains(page.selectedVersions, modelData) || page.selectedVersion === modelData)
                                                    : (page.selectedVersion === modelData)
                                                implicitHeight: 28
                                                implicitWidth: verChipTxt.implicitWidth + 18
                                                radius: 8
                                                color: isSelected
                                                    ? Qt.rgba(page.filterIncludeColor.r, page.filterIncludeColor.g, page.filterIncludeColor.b, 0.16)
                                                    : (verChipMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                                border.width: 1
                                                border.color: isSelected ? page.filterIncludeColor : Theme.outlineVariant

                                                Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                                                Txt {
                                                    id: verChipTxt
                                                    anchors.centerIn: parent
                                                    role: "caption"
                                                    font.weight: parent.isSelected ? Font.DemiBold : Font.Medium
                                                    text: modelData
                                                    color: parent.isSelected ? page.filterIncludeColor : Theme.surfaceContent
                                                }

                                                MouseArea {
                                                    id: verChipMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (page.source === "modrinth") {
                                                            var cur = page.selectedVersions.slice()
                                                            if (page.selectedVersion.length > 0 && cur.indexOf(page.selectedVersion) === -1) {
                                                                cur.push(page.selectedVersion)
                                                            }
                                                            var nextVers = page.toggleInArray(cur, modelData)
                                                            page.selectedVersions = nextVers
                                                            page.selectedVersion = nextVers.length > 0 ? nextVers[0] : ""
                                                        } else {
                                                            var single = (page.selectedVersion === modelData) ? "" : modelData
                                                            page.selectedVersion = single
                                                            page.selectedVersions = single.length > 0 ? [single] : []
                                                        }
                                                        page.triggerSearch(true)
                                                    }
                                                }
                                            }
                                        }

                                        // More / Less toggle chip
                                        Rectangle {
                                            visible: verInput.text.trim().length === 0 && page.dynamicMcVersions.length > 7
                                            implicitHeight: 28
                                            implicitWidth: moreVerTxt.implicitWidth + 12
                                            color: "transparent"

                                            Txt {
                                                id: moreVerTxt
                                                anchors.centerIn: parent
                                                role: "caption"
                                                font.weight: Font.Medium
                                                text: page.showAllVersions ? qsTr("Less") : qsTr("More")
                                                color: moreVerMouse.containsMouse ? Theme.surfaceContent : Theme.surfaceContentVariant
                                            }

                                            MouseArea {
                                                id: moreVerMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: page.showAllVersions = !page.showAllVersions
                                            }
                                        }
                                    }
                                }

                                // 2. LOADER (split include/exclude chips on Modrinth)
                                Column {
                                    width: parent.width
                                    spacing: 8
                                    visible: page.supportsModLoader(page.contentType)

                                    RowLayout {
                                        width: parent.width
                                        Txt {
                                            role: "body"
                                            font.weight: Font.DemiBold
                                            text: qsTr("Loader")
                                        }
                                        Item { Layout.fillWidth: true }
                                        Txt {
                                            visible: page.selectedLoader.length > 0 || page.selectedLoaders.length > 0 || page.excludeLoaders.length > 0
                                            role: "caption"
                                            font.weight: Font.Medium
                                            text: qsTr("Clear")
                                            color: clearLdrMouse.containsMouse ? Theme.surfaceContent : Theme.surfaceContentVariant
                                            MouseArea {
                                                id: clearLdrMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    page.selectedLoader = ""
                                                    page.selectedLoaders = []
                                                    page.excludeLoaders = []
                                                    page.triggerSearch(true)
                                                }
                                            }
                                        }
                                    }

                                    Flow {
                                        width: parent.width
                                        spacing: 6

                                        readonly property var allLoaders: [
                                            "Fabric", "Forge", "NeoForge", "Quilt"
                                        ]

                                        Repeater {
                                            model: parent.allLoaders

                                            Rectangle {
                                                required property var modelData
                                                readonly property string lId: modelData.toLowerCase().replace(" ", "-")
                                                readonly property bool isIncluded: page.arrayContains(page.selectedLoaders, lId) || page.selectedLoader === lId
                                                readonly property bool isExcluded: page.source === "modrinth" && page.arrayContains(page.excludeLoaders, lId)
                                                readonly property bool excludable: page.source === "modrinth"

                                                implicitHeight: 28
                                                implicitWidth: excludable ? (ldrRow.implicitWidth + 46) : (ldrRow.implicitWidth + 20)
                                                radius: 8
                                                clip: true
                                                color: isIncluded
                                                    ? Qt.rgba(page.filterIncludeColor.r, page.filterIncludeColor.g, page.filterIncludeColor.b, 0.16)
                                                    : (isExcluded
                                                        ? Qt.rgba(page.filterExcludeColor.r, page.filterExcludeColor.g, page.filterExcludeColor.b, 0.18)
                                                        : "transparent")
                                                border.width: 1
                                                border.color: isIncluded ? page.filterIncludeColor : (isExcluded ? page.filterExcludeColor : Theme.outlineVariant)

                                                // Left include area
                                                Item {
                                                    anchors.left: parent.left
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    anchors.right: parent.excludable ? ldrExcludeBtn.left : parent.right

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        color: ldrIncMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                                                    }

                                                    Row {
                                                        id: ldrRow
                                                        anchors.centerIn: parent
                                                        spacing: 5
                                                        Icon {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: 12; height: 12
                                                            visible: parent.parent.parent.isIncluded
                                                            path: Icons.check
                                                            color: page.filterIncludeColor
                                                        }
                                                        Txt {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            role: "caption"
                                                            font.weight: Font.Medium
                                                            font.strikeout: parent.parent.parent.isExcluded
                                                            text: modelData
                                                            color: parent.parent.parent.isIncluded
                                                                ? page.filterIncludeColor
                                                                : (parent.parent.parent.isExcluded ? page.filterExcludeColor : Theme.surfaceContent)
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: ldrIncMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            var cur = page.selectedLoaders.slice()
                                                            if (page.selectedLoader.length > 0 && cur.indexOf(page.selectedLoader) === -1) {
                                                                cur.push(page.selectedLoader)
                                                            }
                                                            var nextInc = page.toggleInArray(cur, lId)
                                                            page.selectedLoaders = nextInc
                                                            page.selectedLoader = nextInc.length > 0 ? nextInc[0] : ""
                                                            if (page.arrayContains(nextInc, lId)) {
                                                                page.excludeLoaders = page.removeFromArray(page.excludeLoaders, lId)
                                                            }
                                                            page.triggerSearch(true)
                                                        }
                                                    }
                                                }

                                                // Right exclude button (Modrinth only)
                                                Rectangle {
                                                    id: ldrExcludeBtn
                                                    visible: parent.excludable
                                                    anchors.right: parent.right
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    width: 26
                                                    color: ldrExcMouse.containsMouse ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14) : "transparent"

                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.top: parent.top
                                                        anchors.bottom: parent.bottom
                                                        width: 1
                                                        color: parent.parent.border.color
                                                    }

                                                    Icon {
                                                        anchors.centerIn: parent
                                                        width: 12; height: 12
                                                        path: Icons.ban
                                                        color: parent.parent.isExcluded
                                                            ? page.filterExcludeColor
                                                            : (parent.parent.isIncluded ? page.filterIncludeColor : (ldrExcMouse.containsMouse ? page.filterExcludeColor : Theme.surfaceContentVariant))
                                                    }

                                                    MouseArea {
                                                        id: ldrExcMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            var nextEx = page.toggleInArray(page.excludeLoaders, lId)
                                                            page.excludeLoaders = nextEx
                                                            if (page.arrayContains(nextEx, lId)) {
                                                                page.selectedLoaders = page.removeFromArray(page.selectedLoaders, lId)
                                                                if (page.selectedLoader === lId) {
                                                                    page.selectedLoader = page.selectedLoaders.length > 0 ? page.selectedLoaders[0] : ""
                                                                }
                                                            }
                                                            page.triggerSearch(true)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                    }
                                }

                                // 3. ENVIRONMENT (Modrinth only)
                                Column {
                                    width: parent.width
                                    spacing: 8
                                    visible: page.source === "modrinth"

                                    RowLayout {
                                        width: parent.width
                                        Txt {
                                            role: "body"
                                            font.weight: Font.DemiBold
                                            text: qsTr("Environment")
                                        }
                                        Item { Layout.fillWidth: true }
                                        Txt {
                                            visible: page.selectedEnvironments.length > 0
                                            role: "caption"
                                            font.weight: Font.Medium
                                            text: qsTr("Clear")
                                            color: clearEnvMouse.containsMouse ? Theme.surfaceContent : Theme.surfaceContentVariant
                                            MouseArea {
                                                id: clearEnvMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    page.selectedEnvironments = []
                                                    page.triggerSearch(true)
                                                }
                                            }
                                        }
                                    }

                                    Flow {
                                        width: parent.width
                                        spacing: 6

                                        Repeater {
                                            model: [
                                                { id: "client", label: qsTr("Client"), icon: Icons.desktop },
                                                { id: "server", label: qsTr("Server"), icon: Icons.shelf }
                                            ]

                                            Rectangle {
                                                required property var modelData
                                                readonly property bool active: page.arrayContains(page.selectedEnvironments, modelData.id)
                                                implicitHeight: 28
                                                implicitWidth: envRow.implicitWidth + 18
                                                radius: 8
                                                color: active
                                                    ? Qt.rgba(page.filterIncludeColor.r, page.filterIncludeColor.g, page.filterIncludeColor.b, 0.16)
                                                    : (envMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                                border.width: 1
                                                border.color: active ? page.filterIncludeColor : Theme.outlineVariant

                                                Row {
                                                    id: envRow
                                                    anchors.centerIn: parent
                                                    spacing: 6
                                                    Icon {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 13; height: 13
                                                        path: parent.parent.active ? Icons.check : modelData.icon
                                                        color: parent.parent.active ? page.filterIncludeColor : Theme.surfaceContentVariant
                                                    }
                                                    Txt {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        role: "caption"
                                                        font.weight: Font.Medium
                                                        text: modelData.label
                                                        color: parent.parent.active ? page.filterIncludeColor : Theme.surfaceContent
                                                    }
                                                }

                                                MouseArea {
                                                    id: envMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        page.selectedEnvironments = page.toggleInArray(page.selectedEnvironments, modelData.id)
                                                        page.triggerSearch(true)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ------------------------------------------------
                        // CARD 2: Category & Depends on
                        // ------------------------------------------------
                        Rectangle {
                            width: parent.width
                            implicitHeight: card2Col.implicitHeight + 28
                            radius: Theme.radiusLg
                            color: Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.outlineVariant

                            Column {
                                id: card2Col
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 14

                                // CATEGORY
                                Column {
                                    width: parent.width
                                    spacing: 8

                                    RowLayout {
                                        width: parent.width
                                        Txt {
                                            role: "body"
                                            font.weight: Font.DemiBold
                                            text: qsTr("Category")
                                        }
                                        Item { Layout.fillWidth: true }
                                        Txt {
                                            visible: page.selectedCategories.length > 0 || page.excludeCategories.length > 0 || page.selectedCategory.length > 0
                                            role: "caption"
                                            font.weight: Font.Medium
                                            text: qsTr("Clear")
                                            color: clearCatMouse.containsMouse ? Theme.surfaceContent : Theme.surfaceContentVariant
                                            MouseArea {
                                                id: clearCatMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    page.selectedCategory = ""
                                                    page.selectedCategories = []
                                                    page.excludeCategories = []
                                                    page.triggerSearch(true)
                                                }
                                            }
                                        }
                                    }

                                    Flow {
                                        width: parent.width
                                        spacing: 6

                                        readonly property var allCats: [
                                            "Adventure", "Cursed", "Decoration", "Economy",
                                            "Equipment", "Food", "Game Mechanics", "Library",
                                            "Magic", "Management", "Minigames", "Mobs",
                                            "Optimization", "Social", "Storage", "Technology",
                                            "Transportation", "Utility", "Worldgen"
                                        ]
                                        readonly property var visibleCats: page.showAllCategories ? allCats : allCats.slice(0, 8)

                                        Repeater {
                                            model: parent.visibleCats

                                            Rectangle {
                                                required property var modelData
                                                readonly property string cId: modelData.toLowerCase().replace(" ", "-")
                                                readonly property bool isIncluded: page.arrayContains(page.selectedCategories, cId) || page.selectedCategory === cId
                                                readonly property bool isExcluded: page.source === "modrinth" && page.arrayContains(page.excludeCategories, cId)
                                                readonly property bool excludable: page.source === "modrinth"

                                                implicitHeight: 28
                                                implicitWidth: excludable ? (catChipRow.implicitWidth + 42) : (catChipRow.implicitWidth + 16)
                                                radius: 8
                                                clip: true
                                                color: isIncluded
                                                    ? Qt.rgba(page.filterIncludeColor.r, page.filterIncludeColor.g, page.filterIncludeColor.b, 0.16)
                                                    : (isExcluded
                                                        ? Qt.rgba(page.filterExcludeColor.r, page.filterExcludeColor.g, page.filterExcludeColor.b, 0.18)
                                                        : "transparent")
                                                border.width: 1
                                                border.color: isIncluded ? page.filterIncludeColor : (isExcluded ? page.filterExcludeColor : Theme.outlineVariant)

                                                Item {
                                                    anchors.left: parent.left
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    anchors.right: parent.excludable ? catExcludeBtn.left : parent.right

                                                    Rectangle {
                                                        anchors.fill: parent
                                                        color: catIncMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                                                    }

                                                    Row {
                                                        id: catChipRow
                                                        anchors.centerIn: parent
                                                        spacing: 5
                                                        Icon {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: 11; height: 11
                                                            visible: parent.parent.parent.isIncluded
                                                            path: Icons.check
                                                            color: page.filterIncludeColor
                                                        }
                                                        Txt {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            role: "caption"
                                                            font.weight: Font.Medium
                                                            font.strikeout: parent.parent.parent.isExcluded
                                                            text: modelData
                                                            color: parent.parent.parent.isIncluded
                                                                ? page.filterIncludeColor
                                                                : (parent.parent.parent.isExcluded ? page.filterExcludeColor : Theme.surfaceContent)
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: catIncMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            var nextInc = page.toggleInArray(page.selectedCategories, cId)
                                                            page.selectedCategories = nextInc
                                                            if (page.arrayContains(nextInc, cId)) {
                                                                page.excludeCategories = page.removeFromArray(page.excludeCategories, cId)
                                                            }
                                                            if (page.selectedCategory === cId) page.selectedCategory = ""
                                                            page.triggerSearch(true)
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    id: catExcludeBtn
                                                    visible: parent.excludable
                                                    anchors.right: parent.right
                                                    anchors.top: parent.top
                                                    anchors.bottom: parent.bottom
                                                    width: 26
                                                    color: catExcMouse.containsMouse ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14) : "transparent"

                                                    Rectangle {
                                                        anchors.left: parent.left
                                                        anchors.top: parent.top
                                                        anchors.bottom: parent.bottom
                                                        width: 1
                                                        color: parent.parent.border.color
                                                    }

                                                    Icon {
                                                        anchors.centerIn: parent
                                                        width: 12; height: 12
                                                        path: Icons.ban
                                                        color: parent.parent.isExcluded
                                                            ? page.filterExcludeColor
                                                            : (parent.parent.isIncluded ? page.filterIncludeColor : (catExcMouse.containsMouse ? page.filterExcludeColor : Theme.surfaceContentVariant))
                                                    }

                                                    MouseArea {
                                                        id: catExcMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            var nextEx = page.toggleInArray(page.excludeCategories, cId)
                                                            page.excludeCategories = nextEx
                                                            if (page.arrayContains(nextEx, cId)) {
                                                                page.selectedCategories = page.removeFromArray(page.selectedCategories, cId)
                                                                if (page.selectedCategory === cId) page.selectedCategory = ""
                                                            }
                                                            page.triggerSearch(true)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // 11 more / Less link
                                    Txt {
                                        role: "caption"
                                        font.weight: Font.Medium
                                        text: page.showAllCategories ? qsTr("Show less") : qsTr("11 more")
                                        color: moreCatMouse.containsMouse ? Theme.surfaceContent : Theme.surfaceContentVariant

                                        MouseArea {
                                            id: moreCatMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: page.showAllCategories = !page.showAllCategories
                                        }
                                    }
                                }

                                // DEPENDS ON (Modrinth only)
                                Column {
                                    width: parent.width
                                    spacing: 8
                                    visible: page.source === "modrinth"

                                    Txt {
                                        role: "body"
                                        font.weight: Font.DemiBold
                                        text: qsTr("Depends on")
                                    }

                                    Rectangle {
                                        width: parent.width
                                        height: 34
                                        radius: 8
                                        color: Theme.surfaceContainerHigh
                                        border.width: 1
                                        border.color: depInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 8
                                            spacing: 6
                                            Icon {
                                                width: 14; height: 14
                                                path: Icons.search
                                                color: Theme.surfaceContentVariant
                                            }
                                            TextInput {
                                                id: depInput
                                                Layout.fillWidth: true
                                                font.pixelSize: 12
                                                color: Theme.surfaceContent
                                                clip: true
                                                onAccepted: {
                                                    var val = text.trim()
                                                    if (val.length > 0 && !page.arrayContains(page.dependsOnProjects, val)) {
                                                        page.dependsOnProjects = page.dependsOnProjects.concat([val])
                                                        text = ""
                                                        page.triggerSearch(true)
                                                    }
                                                }
                                                Txt {
                                                    anchors.fill: parent
                                                    role: "caption"
                                                    text: qsTr("Project ID or slug…")
                                                    color: Theme.surfaceContentVariant
                                                    visible: depInput.text.length === 0
                                                }
                                            }
                                        }
                                    }

                                    Flow {
                                        width: parent.width
                                        spacing: 6
                                        visible: page.dependsOnProjects.length > 0

                                        Repeater {
                                            model: page.dependsOnProjects

                                            Rectangle {
                                                required property var modelData
                                                implicitHeight: 24
                                                implicitWidth: depTagRow.implicitWidth + 14
                                                radius: 6
                                                color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.16)
                                                border.width: 1
                                                border.color: Theme.primary

                                                Row {
                                                    id: depTagRow
                                                    anchors.centerIn: parent
                                                    spacing: 4
                                                    Txt {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        role: "caption"
                                                        text: modelData
                                                        color: Theme.primary
                                                    }
                                                    Icon {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 10; height: 10
                                                        path: Icons.close
                                                        color: Theme.primary
                                                    }
                                                }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        page.dependsOnProjects = page.removeFromArray(page.dependsOnProjects, modelData)
                                                        page.triggerSearch(true)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // ------------------------------------------------
                        // CARD 3: Advanced (Collapsible - Modrinth only)
                        // ------------------------------------------------
                        Rectangle {
                            width: parent.width
                            implicitHeight: advCol.implicitHeight + 28
                            radius: Theme.radiusLg
                            color: Theme.surfaceContainer
                            border.width: 1
                            border.color: Theme.outlineVariant
                            visible: page.source === "modrinth"

                            Column {
                                id: advCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 12

                                // Collapsible Header
                                Item {
                                    width: parent.width
                                    height: advHeaderRow.implicitHeight

                                    RowLayout {
                                        id: advHeaderRow
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        spacing: 8

                                        Txt {
                                            role: "body"
                                            font.weight: Font.DemiBold
                                            text: qsTr("Advanced")
                                        }

                                        Rectangle {
                                            readonly property int cnt: (page.filterOpenSource ? 1 : 0) + (page.filterAdditionalFiles ? 1 : 0) + page.excludeDisclosures.length
                                            visible: cnt > 0
                                            implicitHeight: 18
                                            implicitWidth: Math.max(18, advCntTxt.implicitWidth + 8)
                                            radius: 9
                                            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.2)
                                            Txt {
                                                id: advCntTxt
                                                anchors.centerIn: parent
                                                role: "caption"
                                                font.weight: Font.DemiBold
                                                text: parent.cnt
                                                color: Theme.primary
                                            }
                                        }

                                        Item { Layout.fillWidth: true }

                                        Icon {
                                            width: 14; height: 14
                                            path: page.advancedExpanded ? Icons.chevronUp : Icons.chevronDown
                                            color: Theme.surfaceContentVariant
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: page.advancedExpanded = !page.advancedExpanded
                                    }
                                }

                                // Expanded body
                                Column {
                                    width: parent.width
                                    spacing: 10
                                    visible: page.advancedExpanded

                                    // Project details
                                    Txt {
                                        role: "caption"
                                        font.weight: Font.DemiBold
                                        muted: true
                                        text: qsTr("Project details")
                                    }

                                    Column {
                                        width: parent.width
                                        spacing: 6

                                        // OSI-approved license
                                        Rectangle {
                                            implicitHeight: 28
                                            implicitWidth: osiRow.implicitWidth + 18
                                            radius: 8
                                            color: page.filterOpenSource
                                                ? Qt.rgba(page.filterIncludeColor.r, page.filterIncludeColor.g, page.filterIncludeColor.b, 0.16)
                                                : (osiMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                            border.width: 1
                                            border.color: page.filterOpenSource ? page.filterIncludeColor : Theme.outlineVariant

                                            Row {
                                                id: osiRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Icon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 13; height: 13
                                                    path: page.filterOpenSource ? Icons.check : Icons.scale
                                                    color: page.filterOpenSource ? page.filterIncludeColor : Theme.surfaceContentVariant
                                                }
                                                Txt {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    role: "caption"
                                                    font.weight: Font.Medium
                                                    text: qsTr("OSI-approved license")
                                                    color: page.filterOpenSource ? page.filterIncludeColor : Theme.surfaceContent
                                                }
                                            }

                                            MouseArea {
                                                id: osiMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    page.filterOpenSource = !page.filterOpenSource
                                                    page.triggerSearch(true)
                                                }
                                            }
                                        }

                                        // Additional files
                                        Rectangle {
                                            implicitHeight: 28
                                            implicitWidth: addRow.implicitWidth + 18
                                            radius: 8
                                            color: page.filterAdditionalFiles
                                                ? Qt.rgba(page.filterIncludeColor.r, page.filterIncludeColor.g, page.filterIncludeColor.b, 0.16)
                                                : (addMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                            border.width: 1
                                            border.color: page.filterAdditionalFiles ? page.filterIncludeColor : Theme.outlineVariant

                                            Row {
                                                id: addRow
                                                anchors.centerIn: parent
                                                spacing: 6
                                                Icon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 13; height: 13
                                                    path: page.filterAdditionalFiles ? Icons.check : Icons.file
                                                    color: page.filterAdditionalFiles ? page.filterIncludeColor : Theme.surfaceContentVariant
                                                }
                                                Txt {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    role: "caption"
                                                    font.weight: Font.Medium
                                                    text: qsTr("Additional files")
                                                    color: page.filterAdditionalFiles ? page.filterIncludeColor : Theme.surfaceContent
                                                }
                                            }

                                            MouseArea {
                                                id: addMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    page.filterAdditionalFiles = !page.filterAdditionalFiles
                                                    page.triggerSearch(true)
                                                }
                                            }
                                        }
                                    }

                                    // Disclosures
                                    Txt {
                                        role: "caption"
                                        font.weight: Font.DemiBold
                                        muted: true
                                        text: qsTr("Disclosures")
                                    }

                                    Row {
                                        spacing: 5
                                        Icon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 12; height: 12
                                            path: Icons.info
                                            color: Theme.surfaceContentVariant
                                        }
                                        Txt {
                                            anchors.verticalCenter: parent.verticalCenter
                                            role: "caption"
                                            muted: true
                                            text: qsTr("Exclude tagged content")
                                        }
                                    }

                                    Flow {
                                        width: parent.width
                                        spacing: 6

                                        Repeater {
                                            model: [
                                                { id: "ai_content", label: qsTr("AI-generated content") },
                                                { id: "ai_functionality", label: qsTr("Generative AI functionality") },
                                                { id: "advertisements", label: qsTr("Advertisements") },
                                                { id: "epilepsy_triggers", label: qsTr("Photosensitivity triggers") },
                                                { id: "telemetry", label: qsTr("Telemetry") },
                                                { id: "system_interactions", label: qsTr("External system interactions") },
                                                { id: "paid_features", label: qsTr("Paid features") },
                                                { id: "archived", label: qsTr("Archived") }
                                            ]

                                            Rectangle {
                                                required property var modelData
                                                readonly property bool excluded: page.arrayContains(page.excludeDisclosures, modelData.id)
                                                implicitHeight: 28
                                                implicitWidth: discRow.implicitWidth + 16
                                                radius: 8
                                                color: excluded
                                                    ? Qt.rgba(page.filterExcludeColor.r, page.filterExcludeColor.g, page.filterExcludeColor.b, 0.18)
                                                    : (discMouse.containsMouse ? Theme.surfaceContainerHighest : "transparent")
                                                border.width: 1
                                                border.color: excluded ? page.filterExcludeColor : Theme.outlineVariant

                                                Row {
                                                    id: discRow
                                                    anchors.centerIn: parent
                                                    spacing: 5
                                                    Icon {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        width: 12; height: 12
                                                        path: Icons.ban
                                                        color: parent.parent.excluded ? page.filterExcludeColor : Theme.surfaceContentVariant
                                                    }
                                                    Txt {
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        role: "caption"
                                                        font.weight: Font.Medium
                                                        font.strikeout: parent.parent.excluded
                                                        text: modelData.label
                                                        color: parent.parent.excluded ? page.filterExcludeColor : Theme.surfaceContent
                                                    }
                                                }

                                                MouseArea {
                                                    id: discMouse
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        page.excludeDisclosures = page.toggleInArray(page.excludeDisclosures, modelData.id)
                                                        page.triggerSearch(true)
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

            // ====================================================
            // RIGHT MAIN CONTENT: STREAM & CARDS
            // ====================================================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                // Search Bar & Sort Controls Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Main Search Input
                    Rectangle {
                        Layout.fillWidth: true
                        height: 42
                        radius: Theme.radiusMd
                        color: Theme.surfaceContainer
                        border.width: 1
                        border.color: mainSearchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 10

                            Icon {
                                width: 18; height: 18
                                path: Icons.search
                                color: Theme.surfaceContentVariant
                            }

                            TextInput {
                                id: mainSearchInput
                                Layout.fillWidth: true
                                font.pixelSize: 14
                                color: Theme.surfaceContent
                                clip: true
                                onTextChanged: {
                                    page.searchQuery = text
                                    searchDebounce.restart()
                                }
                                onAccepted: {
                                    page.searchQuery = text
                                    page.triggerSearch(true)
                                }

                                Txt {
                                    anchors.fill: parent
                                    role: "body"
                                    text: qsTr("Search %1…").arg(page.contentType === "mod" ? "mods" : (page.contentType === "shader" ? "shaders" : (page.contentType === "resourcepack" ? "resource packs" : (page.contentType === "datapack" ? "data packs" : "modpacks"))))
                                    color: Theme.surfaceContentVariant
                                    visible: mainSearchInput.text.length === 0
                                }
                            }

                            IconButton {
                                visible: mainSearchInput.text.length > 0
                                iconPath: Icons.close
                                iconSize: 14
                                onClicked: {
                                    mainSearchInput.text = ""
                                    page.searchQuery = ""
                                    page.triggerSearch(true)
                                }
                            }
                        }
                    }

                    // Sort By Dropdown
                    Rectangle {
                        id: sortPill
                        implicitHeight: 42
                        implicitWidth: sortRow.implicitWidth + 24
                        radius: Theme.radiusMd
                        color: sortMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: Theme.outlineVariant

                        Row {
                            id: sortRow
                            anchors.centerIn: parent
                            spacing: 6
                            Txt {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "bodySmall"
                                muted: true
                                text: qsTr("Sort by:")
                            }
                            Txt {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "bodySmall"
                                text: {
                                    switch(page.sortBy) {
                                    case "downloads": return qsTr("Downloads")
                                    case "follows": return qsTr("Popularity")
                                    case "updated": return qsTr("Recently Updated")
                                    case "newest": return qsTr("Newest")
                                    default: return qsTr("Relevance")
                                    }
                                }
                                color: Theme.surfaceContent
                            }
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 12; height: 12
                                path: Icons.chevronDown
                                color: Theme.surfaceContentVariant
                            }
                        }

                        MouseArea {
                            id: sortMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sortMenu.open()
                        }

                        Popup {
                            id: sortMenu
                            y: sortPill.height + 6
                            x: sortPill.width - width
                            width: 190
                            padding: 6
                            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                            background: Rectangle {
                                radius: Theme.radiusMd
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outlineVariant
                            }

                            contentItem: Column {
                                spacing: 2

                                Repeater {
                                    model: [
                                        { id: "relevance", label: qsTr("Relevance") },
                                        { id: "downloads", label: qsTr("Downloads") },
                                        { id: "follows", label: qsTr("Popularity / Likes") },
                                        { id: "updated", label: qsTr("Recently Updated") },
                                        { id: "newest", label: qsTr("Newest") }
                                    ]

                                    Rectangle {
                                        required property var modelData
                                        readonly property bool isSel: page.sortBy === modelData.id
                                        width: parent.width
                                        height: 32
                                        radius: Theme.radiusSm
                                        color: sortItemMouse.containsMouse
                                            ? Theme.surfaceContainerHighest
                                            : (isSel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14) : "transparent")

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            Txt {
                                                Layout.fillWidth: true
                                                role: "bodySmall"
                                                font.weight: parent.parent.isSel ? Font.DemiBold : Font.Normal
                                                text: modelData.label
                                                color: parent.parent.isSel ? Theme.primary : Theme.surfaceContent
                                            }
                                            Icon {
                                                width: 12; height: 12
                                                visible: parent.parent.isSel
                                                path: Icons.check
                                                color: Theme.primary
                                            }
                                        }

                                        MouseArea {
                                            id: sortItemMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                page.sortBy = modelData.id
                                                page.triggerSearch(true)
                                                sortMenu.close()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Vanilla Instance Content Guard Banner (Roadmap #6)
                Rectangle {
                    Layout.fillWidth: true
                    visible: page.vanillaBlockedTab
                    implicitHeight: vanillaBannerRow.implicitHeight + 20
                    radius: Theme.radiusMd
                    color: Qt.rgba(0xF5/255, 0x9E/255, 0x0B/255, 0.12)
                    border.width: 1
                    border.color: Qt.rgba(0xF5/255, 0x9E/255, 0x0B/255, 0.45)

                    RowLayout {
                        id: vanillaBannerRow
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Icon {
                            width: 18; height: 18
                            path: Icons.warning
                            color: "#F59E0B"
                        }

                        Txt {
                            Layout.fillWidth: true
                            role: "bodySmall"
                            wrapMode: Text.WordWrap
                            color: Theme.surfaceContent
                            text: page.contentType === "shader"
                                ? qsTr("Vanilla instances do not support shaders. Select or create a Fabric, NeoForge, or Forge instance to install shaders.")
                                : qsTr("Vanilla instances do not support mods. Select or create a Fabric, NeoForge, or Forge instance to install mods.")
                        }
                    }
                }

                // Results status count bar
                RowLayout {
                    Layout.fillWidth: true
                    Txt {
                        role: "caption"
                        muted: true
                        text: page.loading
                            ? qsTr("Loading items from %1…").arg(page.source === "modrinth" ? "Modrinth" : "CurseForge")
                            : qsTr("Found %1 results").arg(page.totalResults)
                    }
                    Item { Layout.fillWidth: true }
                    Txt {
                        role: "caption"
                        muted: true
                        text: qsTr("Page %1").arg(page.currentPage)
                    }
                }

                // Cards Scroll Stream
                ListView {
                    id: cardsList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 10
                    boundsBehavior: Flickable.StopAtBounds
                    model: page.searchResults

                    ScrollBar.vertical: ScrollBar {
                        policy: ScrollBar.AsNeeded
                        width: 4
                        background: Item {}
                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 2
                            color: parent.pressed ? Theme.primary : (parent.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.55))
                        }
                    }

                    // Empty / Loading / Offline state overlay (Roadmap #9)
                    Item {
                        anchors.fill: parent
                        visible: cardsList.count === 0

                        Column {
                            anchors.centerIn: parent
                            spacing: 12
                            width: Math.min(parent.width - 48, 420)

                            Spinner {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: page.loading && !page.offlineError
                            }

                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 44; height: 44
                                path: page.offlineError ? Icons.wifiOff : Icons.sparkle
                                color: page.offlineError ? Theme.error : Theme.surfaceContentVariant
                                visible: !page.loading
                            }

                            Txt {
                                anchors.horizontalCenter: parent.horizontalCenter
                                role: page.offlineError ? "title" : "body"
                                font.weight: page.offlineError ? Font.DemiBold : Font.Normal
                                color: page.offlineError ? Theme.surfaceContent : Theme.surfaceContentVariant
                                muted: !page.offlineError
                                text: page.loading
                                    ? qsTr("Fetching content…")
                                    : (page.offlineError ? qsTr("No Internet Connection") : qsTr("No matching items found."))
                            }

                            Txt {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                role: "bodySmall"
                                muted: true
                                visible: page.offlineError && !page.loading
                                text: qsTr("Unable to reach Modrinth and CurseForge. Check your network connection and try again.")
                            }

                            Button {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: page.offlineError && !page.loading
                                text: qsTr("Retry Connection")
                                variant: "fill"
                                size: "sm"
                                onClicked: page.triggerSearch(false)
                            }
                        }
                    }

                    // ====================================================
                    // MODRINTH-STYLE HORIZONTAL CARD DELEGATE
                    // ====================================================
                    delegate: Rectangle {
                        id: cardDelegate
                        required property var modelData
                        required property int index

                        width: cardsList.width - 12
                        height: 124
                        radius: 12
                        clip: true
                        color: delegateMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                        border.width: 1
                        border.color: page.isProjectSelected(modelData.id) ? Theme.primary : Theme.outlineVariant

                        Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                        // Background Click: Opens Project Detail Page (Roadmap Item #1)
                        MouseArea {
                            id: delegateMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                page.openProjectDetail(modelData)
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 14
                            anchors.bottomMargin: 14
                            spacing: 14

                            // 1. 64x64 Rounded Project Icon
                            Item {
                                width: 64
                                height: 64
                                Layout.preferredWidth: 64
                                Layout.preferredHeight: 64
                                Layout.alignment: Qt.AlignVCenter

                                RoundedImage {
                                    id: cardProjectIcon
                                    anchors.fill: parent
                                    source: modelData.iconUrl || ""
                                    radius: 12
                                    fillMode: Image.PreserveAspectCrop
                                }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 12
                                    color: "transparent"
                                    border.width: 1
                                    border.color: Theme.outlineVariant
                                }

                                Icon {
                                    anchors.centerIn: parent
                                    width: 28; height: 28
                                    path: page.contentType === "shader" ? Icons.brush : Icons.cube
                                    color: Theme.surfaceContentVariant
                                    visible: !modelData.iconUrl || modelData.iconUrl.length === 0 || cardProjectIcon.status !== Image.Ready
                                }
                            }

                            // 2. Middle Info: Title, Author, Description, Badges
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 0

                                // Title & Author
                                Row {
                                    spacing: 8

                                    Txt {
                                        role: "body"
                                        text: modelData.title || ""
                                        font.weight: Font.DemiBold
                                        font.pixelSize: 15
                                    }

                                    Txt {
                                        anchors.verticalCenter: parent.verticalCenter
                                        role: "bodySmall"
                                        muted: true
                                        text: "by " + (modelData.author || "Unknown")
                                        font.pixelSize: 13
                                    }
                                }

                                Item { Layout.preferredHeight: 4 }

                                // 2-line Description snippet using Figtree UI font
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.description || ""
                                    color: Theme.surfaceContentVariant
                                    font.family: Theme.fontUi
                                    font.pixelSize: 13
                                    lineHeight: 1.25
                                    maximumLineCount: 2
                                    wrapMode: Text.Wrap
                                    elide: Text.ElideRight
                                }

                                Item { Layout.fillHeight: true; Layout.minimumHeight: 6 }

                                // Badges: Flow layout bounded to width so it never overflows
                                Flow {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 22
                                    height: 22
                                    spacing: 6
                                    clip: true

                                    // Environment badge
                                    Rectangle {
                                        visible: modelData.environment && modelData.environment.length > 0
                                        implicitHeight: 22
                                        implicitWidth: envTxt.implicitWidth + 12
                                        radius: Theme.pill(height)
                                        color: Qt.rgba(1, 1, 1, 0.06)

                                        Txt {
                                            id: envTxt
                                            anchors.centerIn: parent
                                            role: "caption"
                                            text: {
                                                if (modelData.environment === "client_and_server") return "Client or server"
                                                if (modelData.environment === "client") return "Client"
                                                if (modelData.environment === "server") return "Server"
                                                return modelData.environment || ""
                                            }
                                            color: Theme.surfaceContentVariant
                                        }
                                    }

                                    // Primary Category (1)
                                    Repeater {
                                        model: (modelData.categories || []).slice(0, 1)
                                        Rectangle {
                                            required property var modelData
                                            implicitHeight: 22
                                            implicitWidth: catBadgeTxt.implicitWidth + 12
                                            radius: Theme.pill(height)
                                            color: Qt.rgba(1, 1, 1, 0.06)

                                            Txt {
                                                id: catBadgeTxt
                                                anchors.centerIn: parent
                                                role: "caption"
                                                text: modelData
                                                color: Theme.surfaceContentVariant
                                            }
                                        }
                                    }

                                    // Loaders (up to 2)
                                    Repeater {
                                        model: (modelData.loaders || []).slice(0, 2)
                                        Rectangle {
                                            required property var modelData
                                            implicitHeight: 22
                                            implicitWidth: loaderBadgeTxt.implicitWidth + 12
                                            radius: Theme.pill(height)
                                            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.12)

                                            Txt {
                                                id: loaderBadgeTxt
                                                anchors.centerIn: parent
                                                role: "caption"
                                                text: modelData
                                                color: Theme.primary
                                            }
                                        }
                                    }

                                    // More loaders count if > 2
                                    Rectangle {
                                        visible: (modelData.loaders || []).length > 2
                                        implicitHeight: 22
                                        implicitWidth: moreLoadersTxt.implicitWidth + 10
                                        radius: Theme.pill(height)
                                        color: Qt.rgba(1, 1, 1, 0.06)

                                        Txt {
                                            id: moreLoadersTxt
                                            anchors.centerIn: parent
                                            role: "caption"
                                            text: "+" + ((modelData.loaders || []).length - 2)
                                            color: Theme.surfaceContentVariant
                                        }
                                    }
                                }
                            }

                            // 3. Right Stats & Selection Action
                            ColumnLayout {
                                Layout.preferredWidth: 154
                                Layout.fillHeight: true
                                spacing: 0

                                // Stats: Downloads & Likes (heart icon like Modrinth)
                                Row {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: 10

                                    // Downloads
                                    Row {
                                        spacing: 4
                                        Icon {
                                            width: 12; height: 12
                                            path: Icons.arrowDown
                                            color: Theme.surfaceContentVariant
                                        }
                                        Txt {
                                            role: "caption"
                                            text: page.formatCount(modelData.downloads)
                                            color: Theme.surfaceContentVariant
                                        }
                                    }

                                    // Likes / Follows (Heart like Modrinth)
                                    Row {
                                        spacing: 4
                                        Icon {
                                            width: 12; height: 12
                                            path: Icons.heart
                                            color: Theme.surfaceContentVariant
                                        }
                                        Txt {
                                            role: "caption"
                                            text: page.formatCount(modelData.follows)
                                            color: Theme.surfaceContentVariant
                                        }
                                    }
                                }

                                Item { Layout.preferredHeight: 3 }

                                // Updated time with clock icon like Modrinth
                                Row {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: 4
                                    Icon {
                                        width: 11; height: 11
                                        path: Icons.clock
                                        color: Theme.surfaceContentVariant
                                        opacity: 0.7
                                    }
                                    Txt {
                                        role: "caption"
                                        muted: true
                                        text: page.formatRelativeTime(modelData.dateModified)
                                    }
                                }

                                Item { Layout.fillHeight: true; Layout.minimumHeight: 6 }

                                // Selection / Install Action Button Row
                                Row {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: 6

                                    // Installed tag if already present in selected instance
                                    Rectangle {
                                        visible: modelData.isInstalled || false
                                        implicitHeight: 26
                                        implicitWidth: 64
                                        radius: Theme.pill(height)
                                        color: Qt.rgba(0x1B/255, 0xD9/255, 0x6A/255, 0.15)
                                        border.width: 1
                                        border.color: "#1BD96A"

                                        Txt {
                                            anchors.centerIn: parent
                                            role: "caption"
                                            text: qsTr("Installed")
                                            color: "#1BD96A"
                                        }
                                    }

                                    // Select Toggle Button
                                    Rectangle {
                                        readonly property bool selected: page.isProjectSelected(modelData.id)
                                        implicitHeight: 26
                                        implicitWidth: selBtnRow.implicitWidth + 16
                                        radius: Theme.pill(height)
                                        color: selected
                                            ? Theme.primary
                                            : (selMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                                        border.width: selected ? 0 : 1
                                        border.color: Theme.outlineVariant

                                        Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                                        Row {
                                            id: selBtnRow
                                            anchors.centerIn: parent
                                            spacing: 5

                                            Icon {
                                                width: 11; height: 11
                                                path: page.contentType === "modpack"
                                                    ? Icons.plus
                                                    : (parent.parent.selected ? Icons.check : Icons.plus)
                                                color: parent.parent.selected ? Theme.primaryContent : Theme.surfaceContent
                                            }

                                            Txt {
                                                role: "caption"
                                                text: page.contentType === "modpack"
                                                    ? qsTr("Install as Instance")
                                                    : (parent.parent.selected ? qsTr("Selected") : qsTr("Select"))
                                                color: parent.parent.selected ? Theme.primaryContent : Theme.surfaceContent
                                            }
                                        }

                                        MouseArea {
                                            id: selMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: (mouse) => {
                                                mouse.accepted = true
                                                if (page.contentType === "modpack") {
                                                    page.pendingModpack = modelData
                                                    modpackModal.open()
                                                } else if (!page.vanillaBlockedTab) {
                                                    page.toggleSelectProject(modelData)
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
    }

    // ====================================================
    // PROJECT DETAIL VIEW (Opened on Card Click - Roadmap Item #1)
    // ====================================================
    ColumnLayout {
        id: projectDetailView
        anchors.fill: parent
        anchors.margins: Theme.contentPadding
        spacing: 16
        visible: page.activeDetailProject !== null

        // Top Navigation Bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Back to Explore Button
            Rectangle {
                implicitHeight: 36
                implicitWidth: backBtnRow.implicitWidth + 24
                radius: Theme.radiusSm
                color: backMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                Row {
                    id: backBtnRow
                    anchors.centerIn: parent
                    spacing: 8

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        path: Icons.back
                        color: Theme.surfaceContent
                    }

                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "bodySmall"
                        font.weight: Font.DemiBold
                        text: qsTr("Back to Explore")
                        color: Theme.surfaceContent
                    }
                }

                MouseArea {
                    id: backMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.closeProjectDetail()
                }
            }

            Item { Layout.fillWidth: true }

            // Source Badge (Modrinth or CurseForge)
            Rectangle {
                implicitHeight: 28
                implicitWidth: sourceBadgeRow.implicitWidth + 18
                radius: Theme.pill(height)
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                Row {
                    id: sourceBadgeRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        path: (page.activeDetailProject && page.activeDetailProject.source === "curseforge") ? Icons.curseforge : Icons.modrinth
                        color: (page.activeDetailProject && page.activeDetailProject.source === "curseforge") ? "#F16436" : "#1BD96A"
                    }

                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "caption"
                        font.weight: Font.DemiBold
                        text: (page.activeDetailProject && page.activeDetailProject.source === "curseforge") ? "CurseForge" : "Modrinth"
                        color: Theme.surfaceContent
                    }
                }
            }
        }

        // Hero Card
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: heroLayout.implicitHeight + 36
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant

            RowLayout {
                id: heroLayout
                anchors.fill: parent
                anchors.margins: 18
                spacing: 18

                // Project Icon
                Item {
                    width: 76; height: 76
                    Layout.preferredWidth: 76; Layout.preferredHeight: 76
                    Layout.alignment: Qt.AlignTop

                    RoundedImage {
                        id: detailHeroIcon
                        anchors.fill: parent
                        source: page.activeDetailProject ? (page.activeDetailProject.iconUrl || "") : ""
                        radius: 16
                        fillMode: Image.PreserveAspectCrop
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.outlineVariant
                    }

                    Icon {
                        anchors.centerIn: parent
                        width: 32; height: 32
                        path: page.contentType === "shader" ? Icons.brush : Icons.cube
                        color: Theme.surfaceContentVariant
                        visible: !page.activeDetailProject || !page.activeDetailProject.iconUrl || detailHeroIcon.status !== Image.Ready
                    }
                }

                // Middle Info
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Row {
                        spacing: 8
                        Txt {
                            role: "headline"
                            font.weight: Font.Bold
                            text: page.activeDetailProject ? (page.activeDetailProject.title || "") : ""
                        }
                    }

                    Row {
                        spacing: 6
                        Txt {
                            role: "bodySmall"
                            muted: true
                            text: qsTr("by")
                        }
                        Txt {
                            role: "bodySmall"
                            font.weight: Font.Medium
                            color: Theme.primary
                            text: page.activeDetailProject ? (page.activeDetailProject.author || "") : ""
                        }
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        wrapMode: Text.WordWrap
                        text: page.activeDetailProject ? (page.activeDetailProject.description || "") : ""
                        color: Theme.surfaceContentVariant
                    }

                    // Metadata row: Downloads, Likes, Updated
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16

                        // Downloads
                        Row {
                            spacing: 5
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 13; height: 13
                                path: Icons.arrowDown
                                color: Theme.surfaceContentVariant
                            }
                            Txt {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "caption"
                                text: page.activeDetailProject ? page.formatCount(page.activeDetailProject.downloads) : "0"
                                color: Theme.surfaceContentVariant
                            }
                        }

                        // Follows / Stars
                        Row {
                            spacing: 5
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 13; height: 13
                                path: Icons.heart
                                color: Theme.surfaceContentVariant
                            }
                            Txt {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "caption"
                                text: page.activeDetailProject ? page.formatCount(page.activeDetailProject.follows) : "0"
                                color: Theme.surfaceContentVariant
                            }
                        }

                        // Updated
                        Row {
                            spacing: 5
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 12; height: 12
                                path: Icons.clock
                                color: Theme.surfaceContentVariant
                            }
                            Txt {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "caption"
                                muted: true
                                text: page.activeDetailProject ? page.formatRelativeTime(page.activeDetailProject.dateModified) : ""
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }
                }

                // Action Column (Select Toggle)
                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 8

                    Rectangle {
                        readonly property bool isSel: page.activeDetailProject ? page.isProjectSelected(page.activeDetailProject.id) : false
                        implicitHeight: 38
                        implicitWidth: detailSelRow.implicitWidth + 24
                        radius: Theme.pill(height)
                        color: isSel ? Theme.primary : (detailSelMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh)
                        border.width: isSel ? 0 : 1
                        border.color: Theme.outlineVariant

                        Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                        Row {
                            id: detailSelRow
                            anchors.centerIn: parent
                            spacing: 8

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 14; height: 14
                                path: parent.parent.isSel ? Icons.check : Icons.plus
                                color: parent.parent.isSel ? Theme.primaryContent : Theme.surfaceContent
                            }

                            Txt {
                                anchors.verticalCenter: parent.verticalCenter
                                role: "bodySmall"
                                font.weight: Font.DemiBold
                                text: parent.parent.isSel ? qsTr("Selected") : qsTr("Select for Install")
                                color: parent.parent.isSel ? Theme.primaryContent : Theme.surfaceContent
                            }
                        }

                        MouseArea {
                            id: detailSelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (page.activeDetailProject) {
                                    page.toggleSelectProject(page.activeDetailProject)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Detail Tab Bar (Modrinth-Style: Description, Versions, Gallery)
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Tab 0: Description
            Rectangle {
                implicitHeight: 34
                implicitWidth: descTabRow.implicitWidth + 24
                radius: Theme.pill(height)
                color: page.detailTab === 0
                    ? Theme.surfaceContainerHighest
                    : (descTabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                border.width: page.detailTab === 0 ? 1 : 0
                border.color: Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                Row {
                    id: descTabRow
                    anchors.centerIn: parent
                    spacing: 6
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        path: Icons.fileText
                        color: page.detailTab === 0 ? Theme.primary : Theme.surfaceContentVariant
                    }
                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "bodySmall"
                        font.weight: page.detailTab === 0 ? Font.DemiBold : Font.Normal
                        text: qsTr("Description")
                        color: page.detailTab === 0 ? Theme.surfaceContent : Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: descTabMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.detailTab = 0
                }
            }

            // Tab 1: Versions
            Rectangle {
                implicitHeight: 34
                implicitWidth: versTabRow.implicitWidth + 24
                radius: Theme.pill(height)
                color: page.detailTab === 1
                    ? Theme.surfaceContainerHighest
                    : (versTabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                border.width: page.detailTab === 1 ? 1 : 0
                border.color: Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                Row {
                    id: versTabRow
                    anchors.centerIn: parent
                    spacing: 6
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        path: Icons.cube
                        color: page.detailTab === 1 ? Theme.primary : Theme.surfaceContentVariant
                    }
                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "bodySmall"
                        font.weight: page.detailTab === 1 ? Font.DemiBold : Font.Normal
                        text: {
                            var count = (page.fullDetail && page.fullDetail.versions) ? page.fullDetail.versions.length : 0
                            return count > 0 ? qsTr("Versions (%1)").arg(count) : qsTr("Versions")
                        }
                        color: page.detailTab === 1 ? Theme.surfaceContent : Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: versTabMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.detailTab = 1
                }
            }

            // Tab 2: Gallery
            Rectangle {
                visible: (page.fullDetail && page.fullDetail.gallery && page.fullDetail.gallery.length > 0) || false
                implicitHeight: 34
                implicitWidth: galTabRow.implicitWidth + 24
                radius: Theme.pill(height)
                color: page.detailTab === 2
                    ? Theme.surfaceContainerHighest
                    : (galTabMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                border.width: page.detailTab === 2 ? 1 : 0
                border.color: Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                Row {
                    id: galTabRow
                    anchors.centerIn: parent
                    spacing: 6
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14; height: 14
                        path: Icons.brush
                        color: page.detailTab === 2 ? Theme.primary : Theme.surfaceContentVariant
                    }
                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        role: "bodySmall"
                        font.weight: page.detailTab === 2 ? Font.DemiBold : Font.Normal
                        text: {
                            var count = (page.fullDetail && page.fullDetail.gallery) ? page.fullDetail.gallery.length : 0
                            return count > 0 ? qsTr("Gallery (%1)").arg(count) : qsTr("Gallery")
                        }
                        color: page.detailTab === 2 ? Theme.surfaceContent : Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: galTabMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: page.detailTab = 2
                }
            }

            Item { Layout.fillWidth: true }
        }

        // Tab Content Container
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true

            // Loading Spinner
            Column {
                anchors.centerIn: parent
                spacing: 12
                visible: page.detailLoading

                Spinner {
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    role: "bodySmall"
                    muted: true
                    text: qsTr("Loading project details…")
                }
            }

            // ------------------------------------------------
            // View 0: Markdown Description (Modrinth / CurseForge)
            // ------------------------------------------------
            Flickable {
                id: descFlick
                anchors.fill: parent
                anchors.margins: 20
                visible: page.detailTab === 0 && !page.detailLoading
                contentWidth: width
                contentHeight: descText.implicitHeight + 40
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    id: descText
                    width: parent.width - 16
                    textFormat: Text.RichText
                    text: (page.fullDetail && page.fullDetail.body && page.fullDetail.body.length > 0)
                        ? page.fullDetail.body
                        : (page.activeDetailProject ? ("<p>" + page.activeDetailProject.description + "</p>") : "")
                    color: Theme.surfaceContent
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontUi
                    font.pixelSize: 14
                    lineHeight: 1.45
                    onLinkActivated: function(link) {
                        Qt.openUrlExternally(link)
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 6
                    background: Item {}
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.pressed ? Theme.primary : (parent.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.4))
                    }
                }
            }

            // ------------------------------------------------
            // View 1: Versions List
            // ------------------------------------------------
            ListView {
                id: versionsList
                anchors.fill: parent
                anchors.margins: 16
                visible: page.detailTab === 1 && !page.detailLoading
                clip: true
                spacing: 10
                boundsBehavior: Flickable.StopAtBounds
                model: (page.fullDetail && page.fullDetail.versions) ? page.fullDetail.versions : []

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 6
                    background: Item {}
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.pressed ? Theme.primary : (parent.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.4))
                    }
                }

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    width: versionsList.width - 10
                    implicitHeight: verRowLayout.implicitHeight + 20
                    radius: Theme.radiusSm
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outlineVariant

                    RowLayout {
                        id: verRowLayout
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        anchors.topMargin: 10
                        anchors.bottomMargin: 10
                        spacing: 14

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4

                            Row {
                                spacing: 8
                                Txt {
                                    role: "bodySmall"
                                    font.weight: Font.DemiBold
                                    text: modelData.name || modelData.versionNumber || ""
                                    color: Theme.surfaceContent
                                }
                                Txt {
                                    role: "caption"
                                    muted: true
                                    text: modelData.versionNumber ? ("v" + modelData.versionNumber) : ""
                                }
                            }

                            // Badges: Loaders & Game Versions
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: (modelData.loaders || []).slice(0, 3)
                                    Rectangle {
                                        implicitHeight: 20
                                        implicitWidth: loaderTxt.implicitWidth + 12
                                        radius: Theme.pill(height)
                                        color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.12)
                                        border.width: 1
                                        border.color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.3)

                                        Txt {
                                            id: loaderTxt
                                            anchors.centerIn: parent
                                            role: "caption"
                                            text: modelData
                                            color: Theme.primary
                                        }
                                    }
                                }

                                Repeater {
                                    model: (modelData.gameVersions || []).slice(0, 3)
                                    Rectangle {
                                        implicitHeight: 20
                                        implicitWidth: gvTxt.implicitWidth + 12
                                        radius: Theme.pill(height)
                                        color: Qt.rgba(1, 1, 1, 0.06)

                                        Txt {
                                            id: gvTxt
                                            anchors.centerIn: parent
                                            role: "caption"
                                            text: modelData
                                            color: Theme.surfaceContentVariant
                                        }
                                    }
                                }
                            }
                        }

                        // Right: File Size & Select Action
                        ColumnLayout {
                            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                            spacing: 6

                            Txt {
                                Layout.alignment: Qt.AlignRight
                                role: "caption"
                                muted: true
                                text: modelData.sizeBytes > 0 ? (Math.round(modelData.sizeBytes / 1024 / 1024 * 10) / 10 + " MB") : ""
                            }

                            Rectangle {
                                Layout.alignment: Qt.AlignRight
                                implicitHeight: 28
                                implicitWidth: verSelTxt.implicitWidth + 18
                                radius: Theme.pill(height)
                                color: verSelHov.containsMouse ? Theme.primary : Theme.surfaceContainerHighest
                                border.width: 1
                                border.color: Theme.primary

                                Behavior on color { ColorAnimation { duration: Theme.fadeFast } }

                                Txt {
                                    id: verSelTxt
                                    anchors.centerIn: parent
                                    role: "caption"
                                    font.weight: Font.DemiBold
                                    text: qsTr("Select File")
                                    color: verSelHov.containsMouse ? Theme.primaryContent : Theme.primary
                                }

                                MouseArea {
                                    id: verSelHov
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (page.activeDetailProject) {
                                            page.toggleSelectProject(page.activeDetailProject)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------
            // View 2: Gallery Grid
            // ------------------------------------------------
            Flickable {
                anchors.fill: parent
                anchors.margins: 16
                visible: page.detailTab === 2 && !page.detailLoading
                clip: true
                contentWidth: width
                contentHeight: galleryFlow.implicitHeight + 40
                boundsBehavior: Flickable.StopAtBounds

                Flow {
                    id: galleryFlow
                    width: parent.width - 10
                    spacing: 14

                    Repeater {
                        model: (page.fullDetail && page.fullDetail.gallery) ? page.fullDetail.gallery : []
                        Rectangle {
                            required property var modelData
                            required property int index

                            width: Math.max(220, (galleryFlow.width - 28) / 3)
                            height: 160
                            radius: 10
                            color: Theme.surfaceContainerHighest
                            clip: true
                            border.width: 1
                            border.color: galHov.containsMouse ? Theme.primary : Theme.outlineVariant

                            Behavior on border.color { ColorAnimation { duration: Theme.fadeFast } }

                            RoundedImage {
                                anchors.fill: parent
                                source: modelData.url || ""
                                radius: 10
                                fillMode: Image.PreserveAspectCrop
                            }

                            // Dark caption gradient
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 32
                                color: Qt.rgba(0, 0, 0, 0.65)
                                visible: (modelData.title && modelData.title.length > 0) || false

                                Txt {
                                    anchors.centerIn: parent
                                    role: "caption"
                                    elide: Text.ElideRight
                                    text: modelData.title || ""
                                    color: "#FFFFFF"
                                }
                            }

                            MouseArea {
                                id: galHov
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    page.galleryViewerUrl = modelData.url
                                }
                            }
                        }
                    }
                }

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 6
                    background: Item {}
                    contentItem: Rectangle {
                        implicitWidth: 6
                        radius: 3
                        color: parent.pressed ? Theme.primary : (parent.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.4))
                    }
                }
            }
        }
    }

    // ====================================================
    // LIGHTBOX SCREENSHOT VIEWER (Expand-to-Lightbox)
    // ====================================================
    Rectangle {
        id: lightboxModal
        anchors.fill: parent
        z: 100
        visible: page.galleryViewerUrl.length > 0
        color: Qt.rgba(0, 0, 0, 0.88)

        MouseArea {
            anchors.fill: parent
            onClicked: page.galleryViewerUrl = ""
        }

        Image {
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, implicitWidth > 0 ? implicitWidth : parent.width)
            height: Math.min(parent.height - 64, implicitHeight > 0 ? implicitHeight : parent.height)
            source: page.galleryViewerUrl
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }

        // Close button
        Rectangle {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 24
            width: 36; height: 36
            radius: 18
            color: Qt.rgba(1, 1, 1, 0.15)

            Icon {
                anchors.centerIn: parent
                width: 18; height: 18
                path: Icons.close
                color: "#FFFFFF"
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: page.galleryViewerUrl = ""
            }
        }
    }

    // ====================================================
    // PRISM LAUNCHER-STYLE MULTI-SELECT FLOATING DOCK
    // ====================================================
    Rectangle {
        id: floatingDock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        z: 50

        readonly property bool hasSelection: page.selectedProjects.length > 0
        visible: hasSelection || yAnim.running
        opacity: hasSelection ? 1.0 : 0.0

        implicitHeight: 56
        implicitWidth: dockRow.implicitWidth + 32
        radius: Theme.pill(height)
        color: Theme.surfaceContainerHighest
        border.width: 1
        border.color: Theme.primary

        Behavior on opacity { NumberAnimation { id: yAnim; duration: 200 } }

        RowLayout {
            id: dockRow
            anchors.centerIn: parent
            spacing: 16

            // Selected count badge
            Row {
                spacing: 8
                Rectangle {
                    width: 24; height: 24
                    radius: 12
                    color: Theme.primary
                    Icon {
                        anchors.centerIn: parent
                        width: 14; height: 14
                        path: Icons.check
                        color: Theme.primaryContent
                    }
                }

                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    role: "body"
                    font.weight: Font.DemiBold
                    text: qsTr("%1 selected").arg(page.selectedProjects.length)
                }
            }

            // Mini Avatars Preview of selected items (up to 5 circles: 4 normal, 5th with dark overlay and + if >5 selected)
            Row {
                spacing: -6
                Repeater {
                    model: page.selectedProjects.slice(0, 5)
                    Item {
                        required property var modelData
                        required property int index
                        width: 28; height: 28

                        // Solid circular background so transparent icons do not show overlapping avatars
                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: Theme.surfaceContainerHighest
                        }

                        RoundedImage {
                            id: dockProjectIcon
                            anchors.fill: parent
                            source: modelData.iconUrl || ""
                            radius: 14
                            fillMode: Image.PreserveAspectCrop
                        }

                        // Circular border
                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: "transparent"
                            border.width: 1
                            border.color: Theme.surface
                        }

                        Icon {
                            anchors.centerIn: parent
                            width: 14; height: 14
                            path: Icons.cube
                            color: Theme.surfaceContentVariant
                            visible: !modelData.iconUrl || modelData.iconUrl.length === 0 || dockProjectIcon.status !== Image.Ready
                        }

                        // Dark overlay and + symbol on the 5th circle when more than 5 mods selected
                        Rectangle {
                            anchors.fill: parent
                            radius: 14
                            color: Qt.rgba(0, 0, 0, 0.62)
                            visible: index === 4 && page.selectedProjects.length > 5

                            Icon {
                                anchors.centerIn: parent
                                width: 12; height: 12
                                path: Icons.plus
                                color: "#FFFFFF"
                            }
                        }
                    }
                }
            }

            // Clear Button
            Button {
                text: qsTr("Clear")
                variant: "text"
                size: "sm"
                onClicked: page.clearSelection()
            }

            // Review & Install Primary Button
            Button {
                text: qsTr("Review & Install (%1)").arg(page.selectedProjects.length)
                variant: "fill"
                size: "md"
                onClicked: reviewModal.open()
            }
        }
    }

    // ====================================================
    // PRISM LAUNCHER-STYLE REVIEW & DEPENDENCY MODAL
    // ====================================================
    Item {
        id: reviewModal
        anchors.fill: parent
        visible: false
        z: 999

        property bool resolving: false
        property bool installing: false
        property string errorMessage: ""
        property var resolvedFiles: [] // Array of { id, project_title, filename, version_number, size_bytes, is_dependency, required, enabled, icon_url }

        function open() {
            errorMessage = ""
            visible = true
            resolvedFiles = []
            resolveDependencies()
        }

        function close() {
            visible = false
            resolving = false
            installing = false
            errorMessage = ""
        }

        function resolveDependencies() {
            if (page.selectedProjects.length === 0) return
            resolving = true

            var inst = page.currentInstance
            var mcVer = inst ? inst.mc_version : page.selectedVersion
            var loader = inst ? inst.loader : page.selectedLoader

            // Prime list with selected items
            var initialList = []
            for (var i = 0; i < page.selectedProjects.length; i++) {
                var p = page.selectedProjects[i]
                initialList.push({
                    id: p.id,
                    project_id: p.id,
                    project_title: p.title,
                    project_icon: p.iconUrl,
                    name: p.title,
                    version_number: "Latest",
                    filename: p.slug + (p.contentType === "mod" ? ".jar" : ".zip"),
                    download_url: "",
                    size_bytes: 0,
                    contentType: p.contentType,
                    content_type: p.contentType,
                    source: p.source,
                    is_dependency: false,
                    required: true,
                    enabled: true,
                    is_installed: p.isInstalled
                })
            }
            reviewModal.resolvedFiles = initialList

            // Query bridge for each selected project (pass explicit contentType so Modrinth datapacks stay datapacks)
            for (var j = 0; j < page.selectedProjects.length; j++) {
                var it = page.selectedProjects[j]
                var effLdr = page.supportsModLoader(it.contentType) ? loader : ""
                AppController.resolveContentDependencies(it.source, it.id, "", mcVer, effLdr, it.contentType || page.contentType)
            }
        }

        Connections {
            target: AppController
            function onContentDependenciesResolved(success, dependenciesJson) {
                if (!reviewModal.visible) return
                if (success) {
                    try {
                        var deps = JSON.parse(dependenciesJson)
                        var current = reviewModal.resolvedFiles.slice()

                        for (var i = 0; i < deps.length; i++) {
                            var d = deps[i]
                            var exists = false
                            for (var k = 0; k < current.length; k++) {
                                var curPid = current[k].projectId || current[k].project_id || current[k].id
                                var dPid = d.projectId || d.project_id || d.id
                                if (current[k].id === d.id || (curPid.length > 0 && curPid === dPid)) {
                                    exists = true
                                    // Update details
                                    current[k].downloadUrl = d.downloadUrl || d.download_url
                                    current[k].sizeBytes = d.sizeBytes || d.size_bytes || 0
                                    current[k].versionNumber = d.versionNumber || d.version_number
                                    current[k].filename = d.filename
                                    break
                                }
                            }
                            if (!exists) {
                                var isDep = d.isDependency !== undefined ? d.isDependency : (d.is_dependency || false)
                                var isReq = d.required !== undefined ? d.required : true
                                if (isDep && !isReq) {
                                    continue // Only install required dependencies
                                }
                                d.enabled = true
                                d.downloadUrl = d.downloadUrl || d.download_url
                                d.sizeBytes = d.sizeBytes || d.size_bytes || 0
                                d.versionNumber = d.versionNumber || d.version_number
                                d.projectTitle = d.projectTitle || d.project_title || d.name
                                d.projectIcon = d.projectIcon || d.project_icon
                                d.contentType = d.contentType || d.content_type || page.contentType
                                d.isDependency = isDep
                                current.push(d)
                            }
                        }
                        reviewModal.resolvedFiles = current
                    } catch(e) {
                        console.warn("Parse deps error:", e)
                    }
                }
                reviewModal.resolving = false
            }
        }

        function toggleItemEnabled(index) {
            var arr = resolvedFiles.slice()
            arr[index].enabled = !arr[index].enabled
            resolvedFiles = arr
        }

        function executeInstall() {
            if (!page.selectedInstanceId || page.selectedInstanceId.length === 0) {
                errorMessage = qsTr("Please select a target instance above first.")
                return
            }

            var toInstall = []
            for (var i = 0; i < resolvedFiles.length; i++) {
                var it = resolvedFiles[i]
                if (it.enabled) {
                    toInstall.push({
                        id: it.id || "",
                        projectId: it.projectId || it.project_id || it.id || "",
                        projectTitle: it.projectTitle || it.project_title || it.name || "",
                        projectIcon: it.projectIcon || it.project_icon || "",
                        name: it.name || "",
                        versionNumber: it.versionNumber || it.version_number || "",
                        filename: it.filename || "",
                        downloadUrl: it.downloadUrl || it.download_url || "",
                        sizeBytes: it.sizeBytes || it.size_bytes || 0,
                        contentType: it.contentType || it.content_type || page.contentType,
                        source: it.source || page.source,
                        isDependency: it.isDependency !== undefined ? it.isDependency : (it.is_dependency || false),
                        required: it.required !== undefined ? it.required : true,
                        isInstalled: it.isInstalled !== undefined ? it.isInstalled : (it.is_installed || false)
                    })
                }
            }

            if (toInstall.length === 0) {
                errorMessage = qsTr("No files selected for installation.")
                return
            }

            installing = true
            errorMessage = ""
            AppController.installContentBatch(page.selectedInstanceId, JSON.stringify(toInstall))
        }

        // Scrim
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.70)
            opacity: reviewModal.visible ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            MouseArea {
                anchors.fill: parent
                onClicked: if (!reviewModal.installing) reviewModal.close()
            }
        }

        // Modal Dialog Box
        Rectangle {
            id: reviewCard
            width: Math.min(parent.width - 48, 620)
            height: Math.min(parent.height - 64, 580)
            anchors.centerIn: parent
            radius: Theme.radiusLg
            color: Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.outlineVariant

            MouseArea {
                anchors.fill: parent
                onClicked: {} // Absorb click
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 14

                // Header
                RowLayout {
                    Layout.fillWidth: true

                    Column {
                        spacing: 2
                        Txt {
                            role: "title"
                            text: qsTr("Review & Install")
                        }
                        Txt {
                            role: "bodySmall"
                            muted: true
                            text: qsTr("Verify selected content and required dependencies")
                        }
                    }

                    Item { Layout.fillWidth: true }

                    IconButton {
                        iconPath: Icons.close
                        enabled: !reviewModal.installing
                        onClicked: reviewModal.close()
                    }
                }

                // Target Instance Info Banner / Selector
                Rectangle {
                    Layout.fillWidth: true
                    height: 52
                    radius: 10
                    color: page.selectedInstanceId.length > 0 ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.10) : Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.12)
                    border.width: 1
                    border.color: page.selectedInstanceId.length > 0 ? Theme.primary : Theme.error

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14

                        Icon {
                            width: 18; height: 18
                            path: Icons.cube
                            color: page.selectedInstanceId.length > 0 ? Theme.primary : Theme.error
                        }

                        Column {
                            Layout.fillWidth: true
                            spacing: 2
                            Txt {
                                role: "caption"
                                text: qsTr("Install Destination:")
                                color: Theme.surfaceContentVariant
                            }
                            Txt {
                                role: "bodySmall"
                                font.weight: Font.DemiBold
                                text: page.currentInstance ? page.currentInstance.name + " (" + page.currentInstance.mc_version + " - " + page.currentInstance.loader + ")" : qsTr("No Instance Selected! Choose an instance to install into.")
                                color: page.selectedInstanceId.length > 0 ? Theme.surfaceContent : Theme.error
                            }
                        }

                        Button {
                            text: qsTr("Change")
                            variant: "outline"
                            size: "sm"
                            enabled: !reviewModal.installing
                            onClicked: modalInstanceMenu.open()
                        }
                    }

                    Popup {
                        id: modalInstanceMenu
                        y: parent.height + 6
                        x: parent.width - width
                        width: 260
                        padding: 6
                        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                        background: Rectangle {
                            radius: Theme.radiusMd
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.outlineVariant
                        }

                        contentItem: Column {
                            spacing: 2

                            Repeater {
                                model: page.rawInstances
                                Rectangle {
                                    required property var modelData
                                    readonly property bool isSel: page.selectedInstanceId === modelData.id
                                    width: parent.width
                                    height: 34
                                    radius: Theme.radiusSm
                                    color: mInstMouse.containsMouse
                                        ? Theme.surfaceContainerHighest
                                        : (isSel ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.14) : "transparent")

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        Txt {
                                            Layout.fillWidth: true
                                            role: "bodySmall"
                                            text: modelData.name
                                            color: parent.parent.isSel ? Theme.primary : Theme.surfaceContent
                                            elide: Text.ElideRight
                                        }
                                        Txt {
                                            role: "caption"
                                            muted: true
                                            text: modelData.mc_version + " · " + modelData.loader
                                        }
                                        Icon {
                                            width: 12; height: 12
                                            visible: parent.parent.isSel
                                            path: Icons.check
                                            color: Theme.primary
                                        }
                                    }

                                    MouseArea {
                                        id: mInstMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            page.selectedInstanceId = modelData.id
                                            reviewModal.resolveDependencies()
                                            modalInstanceMenu.close()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Error Message banner if any
                Rectangle {
                    visible: reviewModal.errorMessage.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 8
                    color: Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.15)
                    border.width: 1
                    border.color: Theme.error

                    Txt {
                        anchors.centerIn: parent
                        role: "caption"
                        text: reviewModal.errorMessage
                        color: Theme.error
                    }
                }

                // Dependency Checklist Stream
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 10
                    color: Theme.surfaceContainer
                    border.width: 1
                    border.color: Theme.outlineVariant
                    clip: true

                    ListView {
                        id: reviewList
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 6
                        model: reviewModal.resolvedFiles
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            required property var modelData
                            required property int index

                            width: reviewList.width
                            height: 48
                            radius: 8
                            color: itemMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: modelData.enabled ? Theme.outlineVariant : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                // Checkbox: user can toggle any mod or dependency off
                                Rectangle {
                                    width: 18; height: 18
                                    radius: 4
                                    color: modelData.enabled ? Theme.primary : "transparent"
                                    border.width: 1
                                    border.color: modelData.enabled ? Theme.primary : Theme.outlineVariant

                                    Icon {
                                        anchors.centerIn: parent
                                        width: 12; height: 12
                                        path: Icons.check
                                        color: Theme.primaryContent
                                        visible: modelData.enabled
                                    }
                                }

                                // Project Icon
                                Item {
                                    width: 28; height: 28

                                    RoundedImage {
                                        id: modalProjectIcon
                                        anchors.fill: parent
                                        source: modelData.projectIcon || modelData.project_icon || ""
                                        radius: 6
                                        fillMode: Image.PreserveAspectCrop
                                    }
                                    Icon {
                                        anchors.centerIn: parent
                                        width: 14; height: 14
                                        path: {
                                            var ct = (modelData.contentType || modelData.content_type || page.contentType || "mod").toLowerCase()
                                            if (ct === "shader" || ct === "shaderpack") return Icons.sparkle
                                            if (ct === "resourcepack") return Icons.brush
                                            if (ct === "datapack") return Icons.fileCode
                                            return Icons.cube
                                        }
                                        color: Theme.surfaceContentVariant
                                        visible: !(modelData.projectIcon || modelData.project_icon) || modalProjectIcon.status !== Image.Ready
                                    }
                                }

                                // Title & Filename
                                Column {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Row {
                                        spacing: 6
                                        Txt {
                                            role: "bodySmall"
                                            text: modelData.projectTitle || modelData.project_title || modelData.name || ""
                                            font.weight: Font.DemiBold
                                        }
                                        Txt {
                                            role: "caption"
                                            muted: true
                                            text: {
                                                var v = modelData.versionNumber || modelData.version_number
                                                return v ? "v" + v : ""
                                            }
                                        }
                                    }

                                    Txt {
                                        role: "caption"
                                        muted: true
                                        text: modelData.filename || ""
                                    }
                                }

                                // Dependency Role Badge
                                Rectangle {
                                    readonly property bool isDep: modelData.isDependency !== undefined ? modelData.isDependency : (modelData.is_dependency || false)
                                    implicitHeight: 20
                                    implicitWidth: roleBadgeTxt.implicitWidth + 10
                                    radius: Theme.pill(height)
                                    color: isDep
                                        ? (modelData.required ? Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.15) : Qt.rgba(1, 1, 1, 0.08))
                                        : Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.15)

                                    Txt {
                                        id: roleBadgeTxt
                                        anchors.centerIn: parent
                                        role: "caption"
                                        text: {
                                            if (parent.isDep) {
                                                return modelData.required ? qsTr("Required Dependency") : qsTr("Optional")
                                            }
                                            var ct = (modelData.contentType || modelData.content_type || page.contentType || "mod").toLowerCase()
                                            if (ct === "shader" || ct === "shaderpack") return qsTr("Selected Shader")
                                            if (ct === "resourcepack") return qsTr("Selected Resource Pack")
                                            if (ct === "datapack") return qsTr("Selected Data Pack")
                                            if (ct === "modpack") return qsTr("Selected Modpack")
                                            return qsTr("Selected Mod")
                                        }
                                        color: parent.isDep
                                            ? (modelData.required ? Theme.warning : Theme.surfaceContentVariant)
                                            : Theme.primary
                                    }
                                }

                                // File size
                                Txt {
                                    role: "caption"
                                    muted: true
                                    text: {
                                        var sz = modelData.sizeBytes || modelData.size_bytes || 0
                                        return sz > 0 ? (sz / (1024 * 1024)).toFixed(1) + " MB" : ""
                                    }
                                }
                            }

                            MouseArea {
                                id: itemMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: reviewModal.toggleItemEnabled(index)
                            }
                        }
                    }
                }

                // Bottom Action Buttons
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Txt {
                        role: "caption"
                        muted: true
                        text: {
                            var count = 0
                            for (var i = 0; i < reviewModal.resolvedFiles.length; i++) {
                                if (reviewModal.resolvedFiles[i].enabled) count++
                            }
                            return qsTr("%1 file(s) ready to install").arg(count)
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Button {
                        text: qsTr("Cancel")
                        variant: "outline"
                        size: "md"
                        enabled: !reviewModal.installing
                        onClicked: reviewModal.close()
                    }

                    Button {
                        text: reviewModal.installing ? qsTr("Installing…") : qsTr("Install Files")
                        variant: "fill"
                        size: "md"
                        busy: reviewModal.installing
                        enabled: !reviewModal.installing && page.selectedInstanceId.length > 0 && reviewModal.resolvedFiles.length > 0
                        onClicked: reviewModal.executeInstall()
                    }
                }
            }
        }
    }

    // ====================================================
    // MODPACK "INSTALL AS INSTANCE" MODAL (Roadmap #7)
    // ====================================================
    Popup {
        id: modpackModal
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 460)
        modal: true
        padding: 24
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        property string instanceName: ""
        property string mcVersion: "1.21.4"
        property string loaderName: "fabric"
        property bool creating: false
        property string errorText: ""

        onOpened: {
            if (page.pendingModpack) {
                instanceName = page.pendingModpack.title || "Modpack"
                var gvs = page.pendingModpack.gameVersions || []
                mcVersion = (gvs.length > 0 && gvs[0]) ? gvs[0] : (page.selectedVersion || "1.21.4")
                var ldrs = page.pendingModpack.loaders || []
                loaderName = (ldrs.length > 0 && ldrs[0]) ? ldrs[0].toLowerCase() : "fabric"
                creating = false
                errorText = ""
            }
        }

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }

        background: Rectangle {
            radius: Theme.radiusLg
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                RoundedImage {
                    width: 44; height: 44
                    Layout.preferredWidth: 44; Layout.preferredHeight: 44
                    source: page.pendingModpack ? (page.pendingModpack.iconUrl || "") : ""
                    radius: 10
                    fillMode: Image.PreserveAspectCrop
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Txt {
                        role: "title"
                        font.weight: Font.DemiBold
                        text: qsTr("Install Modpack as Instance")
                    }
                    Txt {
                        role: "caption"
                        muted: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        text: page.pendingModpack ? (qsTr("by %1 · %2").arg(page.pendingModpack.author || "Unknown").arg(page.pendingModpack.source === "curseforge" ? "CurseForge" : "Modrinth")) : ""
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                Txt { role: "caption"; muted: true; text: qsTr("Instance Name") }
                Rectangle {
                    Layout.fillWidth: true
                    height: 38
                    radius: 8
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: mpNameInput.activeFocus ? Theme.primary : Theme.outlineVariant
                    TextInput {
                        id: mpNameInput
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        font.pixelSize: 13
                        color: Theme.surfaceContent
                        text: modpackModal.instanceName
                        onTextChanged: modpackModal.instanceName = text
                        clip: true
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    Layout.fillWidth: true
                    height: 36
                    radius: 8
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outlineVariant
                    Txt {
                        anchors.centerIn: parent
                        role: "caption"
                        text: qsTr("MC %1").arg(modpackModal.mcVersion)
                    }
                }
                Rectangle {
                    Layout.fillWidth: true
                    height: 36
                    radius: 8
                    color: Theme.surfaceContainerHigh
                    border.width: 1
                    border.color: Theme.outlineVariant
                    Txt {
                        anchors.centerIn: parent
                        role: "caption"
                        text: modpackModal.loaderName.charAt(0).toUpperCase() + modpackModal.loaderName.slice(1)
                    }
                }
            }

            Txt {
                Layout.fillWidth: true
                visible: modpackModal.errorText.length > 0
                role: "caption"
                wrapMode: Text.WordWrap
                color: Theme.error
                text: modpackModal.errorText
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Item { Layout.fillWidth: true }
                Button {
                    text: qsTr("Cancel")
                    variant: "outline"
                    size: "md"
                    enabled: !modpackModal.creating
                    onClicked: modpackModal.close()
                }
                Button {
                    text: modpackModal.creating ? qsTr("Downloading & Installing…") : qsTr("Install Modpack")
                    variant: "fill"
                    size: "md"
                    busy: modpackModal.creating
                    enabled: !modpackModal.creating && modpackModal.instanceName.trim().length > 0 && page.pendingModpack !== null
                    onClicked: {
                        modpackModal.creating = true
                        modpackModal.errorText = ""
                        AppController.installModpackRemote(
                            page.pendingModpack.source || page.source,
                            page.pendingModpack.id,
                            modpackModal.instanceName.trim()
                        )
                    }
                }
            }
        }
    }
}
