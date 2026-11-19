// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import app.nectar

Item {
    id: panel
    property string instanceId: ""
    property var screenshots: []
    property var selectedMap: ({})
    property int selectedCount: 0
    property int viewerIndex: -1
    property bool bulkDeleteMode: false
    property var singleDeleteTarget: null

    // Zoom & Pan state for Image Viewer
    property real zoomScale: 1.0
    property real zoomX: 0.0
    property real zoomY: 0.0

    readonly property var currentViewerItem: {
        if (viewerIndex >= 0 && viewerIndex < screenshots.length) {
            return screenshots[viewerIndex]
        }
        return null
    }

    function reload() {
        if (!instanceId || instanceId.length === 0) {
            screenshots = []
            selectedMap = ({})
            selectedCount = 0
            viewerIndex = -1
            zoomScale = 1.0
            zoomX = 0
            zoomY = 0
            return
        }
        try {
            var raw = JSON.parse(AppController.getInstanceScreenshots(instanceId))
            screenshots = Array.isArray(raw) ? raw : []
        } catch(e) {
            screenshots = []
        }

        // Prune any selected keys that no longer exist
        var valid = {}
        for (var i = 0; i < screenshots.length; i++) {
            valid[screenshots[i].filename] = true
        }
        var nextMap = {}
        var cnt = 0
        for (var k in selectedMap) {
            if (valid[k]) {
                nextMap[k] = true
                cnt++
            }
        }
        selectedMap = nextMap
        selectedCount = cnt

        // Adjust viewerIndex if current item was deleted
        if (viewerIndex >= screenshots.length) {
            viewerIndex = screenshots.length - 1
            zoomScale = 1.0
            zoomX = 0
            zoomY = 0
        }
    }

    onInstanceIdChanged: reload()
    onVisibleChanged: { if (visible) reloadQuietly() }

    // Fast hot-reload that detects new or deleted screenshots silently without UI flicker
    function reloadQuietly() {
        if (!instanceId || instanceId.length === 0) return
        try {
            var raw = JSON.parse(AppController.getInstanceScreenshots(instanceId))
            var newList = Array.isArray(raw) ? raw : []
            // Fast equality check: same count and identical filenames & sizes?
            if (newList.length === screenshots.length) {
                var same = true
                for (var i = 0; i < newList.length; i++) {
                    if (newList[i].filename !== screenshots[i].filename ||
                        newList[i].size_bytes !== screenshots[i].size_bytes) {
                        same = false
                        break
                    }
                }
                if (same) return // No change detected, preserve existing state & avoid re-render
            }

            var currentFilename = currentViewerItem ? currentViewerItem.filename : null
            screenshots = newList

            // Prune selection map
            var valid = {}
            for (var j = 0; j < screenshots.length; j++) {
                valid[screenshots[j].filename] = true
            }
            var nextMap = {}
            var cnt = 0
            for (var k in selectedMap) {
                if (valid[k]) {
                    nextMap[k] = true
                    cnt++
                }
            }
            selectedMap = nextMap
            selectedCount = cnt

            // Maintain viewer position on the same screenshot
            if (currentFilename) {
                var foundIdx = -1
                for (var m = 0; m < screenshots.length; m++) {
                    if (screenshots[m].filename === currentFilename) {
                        foundIdx = m
                        break
                    }
                }
                if (foundIdx >= 0) {
                    viewerIndex = foundIdx
                } else {
                    viewerIndex = Math.min(viewerIndex, screenshots.length - 1)
                }
            }
        } catch(e) {}
    }

    // Auto-refresh when user alt-tabs back to Nectar from Minecraft or another window
    Connections {
        target: Qt.application
        function onStateChanged() {
            if (Qt.application.state === Qt.ApplicationActive && panel.visible) {
                panel.reloadQuietly()
            }
        }
    }

    // Background live watcher: polls quietly every 1.5s while Screenshots tab is open
    Timer {
        id: liveWatcherTimer
        interval: 1500
        running: panel.visible && !deleteItemDialog.opened
        repeat: true
        onTriggered: panel.reloadQuietly()
    }

    function toggleSelect(filename) {
        var next = Object.assign({}, selectedMap)
        if (next[filename]) {
            delete next[filename]
        } else {
            next[filename] = true
        }
        selectedMap = next
        selectedCount = Object.keys(next).length
    }

    function clearSelection() {
        selectedMap = ({})
        selectedCount = 0
    }

    function selectAll() {
        var next = {}
        for (var i = 0; i < screenshots.length; i++) {
            next[screenshots[i].filename] = true
        }
        selectedMap = next
        selectedCount = screenshots.length
    }

    function toggleSelectAll() {
        if (screenshots.length > 0 && selectedCount >= screenshots.length) {
            clearSelection()
        } else {
            selectAll()
        }
    }

    function copySelectedNames() {
        var names = Object.keys(selectedMap)
        if (names.length > 0) {
            AppController.copyToClipboard(names.join("\n"))
            AppController.toast(qsTr("Copied %1 filename(s)").arg(names.length))
        }
    }

    function copySelectedPaths() {
        var paths = []
        for (var i = 0; i < screenshots.length; i++) {
            if (selectedMap[screenshots[i].filename]) {
                paths.push(screenshots[i].path)
            }
        }
        if (paths.length > 0) {
            AppController.copyToClipboard(paths.join("\n"))
            AppController.toast(qsTr("Copied %1 path(s)").arg(paths.length))
        }
    }

    function bulkDeleteSelected() {
        var names = Object.keys(selectedMap)
        var deletedCount = 0
        for (var i = 0; i < names.length; i++) {
            if (AppController.deleteInstanceFile(instanceId, "screenshots/" + names[i])) {
                deletedCount++
            }
        }
        clearSelection()
        reload()
        if (deletedCount > 0) {
            AppController.toast(qsTr("Deleted %1 screenshot(s)").arg(deletedCount))
        }
    }

    function deleteSingle(item) {
        if (!item || !item.filename) return
        var fn = item.filename
        var wasInViewer = (viewerIndex >= 0 && currentViewerItem && currentViewerItem.filename === fn)
        if (AppController.deleteInstanceFile(instanceId, "screenshots/" + fn)) {
            AppController.toast(qsTr("Deleted %1").arg(fn))
            reload()
            if (wasInViewer) {
                zoomScale = 1.0
                zoomX = 0
                zoomY = 0
                if (screenshots.length === 0) {
                    viewerIndex = -1
                } else if (viewerIndex >= screenshots.length) {
                    viewerIndex = screenshots.length - 1
                }
            }
        }
    }

    function openViewer(idx) {
        if (idx >= 0 && idx < screenshots.length) {
            zoomScale = 1.0
            zoomX = 0
            zoomY = 0
            viewerIndex = idx
            viewerOverlay.forceActiveFocus()
        }
    }

    function closeViewer() {
        zoomScale = 1.0
        zoomX = 0
        zoomY = 0
        viewerIndex = -1
    }

    function nextViewer() {
        if (viewerIndex < screenshots.length - 1) {
            zoomScale = 1.0
            zoomX = 0
            zoomY = 0
            viewerIndex++
        }
    }

    function prevViewer() {
        if (viewerIndex > 0) {
            zoomScale = 1.0
            zoomX = 0
            zoomY = 0
            viewerIndex--
        }
    }

    function formatBytes(bytes) {
        var b = Number(bytes) || 0
        if (b < 1024) return b + " B"
        var kb = b / 1024
        if (kb < 1024) return kb.toFixed(1) + " KB"
        var mb = kb / 1024
        if (mb < 1024) return mb.toFixed(1) + " MB"
        var gb = mb / 1024
        return gb.toFixed(2) + " GB"
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        // ========================================================
        // TOP CONTROL HEADER
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Txt {
                role: "label"
                font.bold: true
                text: qsTr("Screenshots (%1)").arg(panel.screenshots.length)
                color: Theme.surfaceContentVariant
            }

            Item { Layout.fillWidth: true }

            Button {
                size: "sm"
                variant: "tonal"
                iconPath: Icons.refresh
                text: qsTr("Refresh")
                onClicked: panel.reload()
            }

            Button {
                size: "sm"
                variant: "tonal"
                iconPath: Icons.folder
                text: qsTr("Open Folder")
                onClicked: {
                    if (panel.instanceId) AppController.openInstanceSubfolder(panel.instanceId, "screenshots")
                }
            }
        }

        // ========================================================
        // BULK SELECTION ACTION BAR (visible when 1+ selected)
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
                    text: (panel.screenshots.length > 0 && panel.selectedCount >= panel.screenshots.length)
                        ? qsTr("Deselect All")
                        : qsTr("Select All")
                    onClicked: panel.toggleSelectAll()
                }

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.copy
                    text: qsTr("Copy Names")
                    onClicked: panel.copySelectedNames()
                }

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.trash
                    text: qsTr("Delete")
                    onClicked: {
                        panel.bulkDeleteMode = true
                        panel.singleDeleteTarget = null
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
        // SCREENSHOTS GRID CONTAINER CARD
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true

            GridView {
                id: scGrid
                anchors.fill: parent
                anchors.margins: 12
                clip: true
                cellWidth: Math.max(220, Math.floor((width - 6) / Math.max(1, Math.floor((width - 6) / 220))))
                cellHeight: Math.round(cellWidth * 0.68)
                model: panel.screenshots
                boundsBehavior: Flickable.StopAtBounds

                ScrollBar.vertical: ScrollBar {
                    id: scVScroll
                    width: 8
                    rightPadding: 2
                    policy: ScrollBar.AsNeeded
                    minimumSize: height > 36 ? (36 / height) : 0.08
                    contentItem: Rectangle {
                        implicitWidth: 6
                        implicitHeight: 36
                        radius: 3
                        color: scVScroll.pressed ? Theme.primary : (scVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }
                    background: Item {}
                }

                delegate: Rectangle {
                    id: cardRoot
                    readonly property bool isSelected: !!panel.selectedMap[modelData.filename]
                    readonly property bool isHovered: cardHov.hovered
                    width: scGrid.cellWidth - 10
                    height: scGrid.cellHeight - 10
                    radius: Theme.radiusMd
                    clip: true
                    color: Theme.surfaceContainerHigh
                    border.width: isSelected ? 2 : 1
                    border.color: isSelected ? Theme.primary : (cardRoot.isHovered ? Theme.outline : Theme.outlineVariant)

                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    // HoverHandler tracks entire card bounds without child MouseArea conflicts (zero flickering!)
                    HoverHandler {
                        id: cardHov
                        cursorShape: Qt.PointingHandCursor
                    }

                    // 1. Full-bleed rounded image filling the entire card (smoothly rounded on outer edges)
                    RoundedImage {
                        anchors.fill: parent
                        radius: Theme.radiusMd
                        source: modelData.path ? ("file://" + modelData.path) : ""
                        fillMode: Image.PreserveAspectCrop
                    }

                    // 2. Hover brightness overlay
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusMd
                        color: Qt.rgba(Theme.surfaceContent.r, Theme.surfaceContent.g, Theme.surfaceContent.b, 0.06)
                        visible: cardRoot.isHovered && !cardRoot.isSelected
                    }

                    // 3. Solid Bottom Metadata Footer (seamlessly covers bottom 32px with rounded bottom corners)
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 32
                        radius: Theme.radiusMd
                        color: cardRoot.isSelected ? Theme.primaryContainer : Theme.surfaceContainerHighest
                        border.width: 0

                        Behavior on color { ColorAnimation { duration: 120 } }

                        // Square off the top corners of the footer so it joins the image seamlessly
                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: Theme.radiusMd
                            color: parent.color
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            Txt {
                                Layout.fillWidth: true
                                role: "caption"
                                font.bold: true
                                color: cardRoot.isSelected ? Theme.primaryContainerContent : Theme.surfaceContent
                                text: modelData.filename || ""
                                elide: Text.ElideMiddle
                            }

                            Txt {
                                role: "caption"
                                color: cardRoot.isSelected ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                                font.pixelSize: 11
                                text: panel.formatBytes(modelData.size_bytes)
                            }
                        }
                    }

                    // 4. Card clicks (Left-click opens viewer, Right-click opens context menu)
                    MouseArea {
                        id: cardArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        enabled: panel.viewerIndex < 0
                        onClicked: function(mouse) {
                            if (mouse.button === Qt.RightButton) {
                                screenshotContextMenu.showAt(cardArea, mouse.x, mouse.y, modelData, index)
                            } else {
                                panel.openViewer(index)
                            }
                        }
                    }

                    // 5. Top-Left Multi-Select Checkbox (ABOVE cardArea in z-order, blocks card click)
                    Rectangle {
                        id: cbBox
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.margins: 8
                        width: 22
                        height: 22
                        radius: Theme.radiusXs
                        z: 10
                        color: cardRoot.isSelected ? Theme.primary : (cbMouse.containsMouse ? Qt.rgba(0, 0, 0, 0.75) : Qt.rgba(0, 0, 0, 0.45))
                        border.width: cardRoot.isSelected ? 0 : 1.5
                        border.color: cardRoot.isSelected ? "transparent" : (cbMouse.containsMouse ? "#ffffff" : Qt.rgba(1, 1, 1, 0.75))
                        visible: cardRoot.isHovered || cardRoot.isSelected || panel.selectedCount > 0
                        opacity: visible ? 1.0 : 0.0

                        Behavior on opacity { NumberAnimation { duration: 120 } }
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Icon {
                            anchors.centerIn: parent
                            path: Icons.check
                            width: 14
                            height: 14
                            color: Theme.primaryContent
                            visible: cardRoot.isSelected
                        }

                        MouseArea {
                            id: cbMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            preventStealing: true
                            acceptedButtons: Qt.LeftButton
                            enabled: panel.viewerIndex < 0
                            onClicked: function(mouse) {
                                mouse.accepted = true
                                panel.toggleSelect(modelData.filename)
                            }
                        }
                    }
                }

                // Empty state
                Item {
                    anchors.centerIn: parent
                    width: parent.width
                    visible: panel.screenshots.length === 0
                    height: 180

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 10

                        Icon {
                            Layout.alignment: Qt.AlignHCenter
                            path: Icons.photos
                            width: 40
                            height: 40
                            color: Theme.surfaceContentVariant
                        }

                        Txt {
                            Layout.alignment: Qt.AlignHCenter
                            role: "title"
                            text: qsTr("No screenshots yet")
                        }

                        Txt {
                            Layout.alignment: Qt.AlignHCenter
                            role: "bodySmall"
                            muted: true
                            text: qsTr("Press F2 in-game to capture screenshots and they will appear here.")
                        }
                    }
                }
            }
        }
    }

    // ========================================================
    // CONTEXT MENU: RIGHT-CLICK ON PREVIEW CARD
    // ========================================================
    Popup {
        id: screenshotContextMenu
        width: 200
        padding: 6
        modal: false
        dim: false
        z: 1000
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        property var targetItem: null
        property int targetIndex: -1

        readonly property bool isMulti: panel.selectedCount > 1 && !!targetItem && !!panel.selectedMap[targetItem.filename]

        function showAt(parentItem, px, py, item, idx) {
            targetItem = item
            targetIndex = idx
            x = Math.max(8, Math.min(panel.width - width - 8, parentItem.mapToItem(panel, px, py).x))
            y = Math.max(8, Math.min(panel.height - height - 8, parentItem.mapToItem(panel, px, py).y))
            open()
        }

        background: Rectangle {
            radius: Theme.radiusMd
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: Column {
            spacing: 2
            width: parent.width

            // 1. View Screenshot in Lightbox (visible in grid view only)
            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                visible: panel.viewerIndex < 0
                color: cmViewHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Icon { path: Icons.photo; width: 14; height: 14; color: Theme.primary }
                    Txt { Layout.fillWidth: true; role: "bodySmall"; text: qsTr("View Screenshot"); color: Theme.surfaceContent }
                }
                MouseArea {
                    id: cmViewHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var idx = screenshotContextMenu.targetIndex
                        screenshotContextMenu.close()
                        if (idx >= 0) panel.openViewer(idx)
                    }
                }
            }

            // 2. Open Externally (OS viewer)
            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: cmExtHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Icon { path: Icons.openExternal; width: 14; height: 14; color: Theme.surfaceContentVariant }
                    Txt { Layout.fillWidth: true; role: "bodySmall"; text: qsTr("Open Externally"); color: Theme.surfaceContent }
                }
                MouseArea {
                    id: cmExtHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = screenshotContextMenu.targetItem
                        screenshotContextMenu.close()
                        if (item) AppController.openInstancePath(panel.instanceId, "screenshots/" + item.filename)
                    }
                }
            }

            // 3. Select / Deselect (grid view only)
            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                visible: panel.viewerIndex < 0
                color: cmSelHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Icon { path: Icons.check; width: 14; height: 14; color: Theme.primary }
                    Txt {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        color: Theme.surfaceContent
                        text: (screenshotContextMenu.targetItem && panel.selectedMap[screenshotContextMenu.targetItem.filename])
                            ? qsTr("Deselect")
                            : qsTr("Select")
                    }
                }
                MouseArea {
                    id: cmSelHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = screenshotContextMenu.targetItem
                        screenshotContextMenu.close()
                        if (item) panel.toggleSelect(item.filename)
                    }
                }
            }

            // 4. Copy Image (Primary Action)
            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: cmCopyImgHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Icon { path: Icons.copy; width: 14; height: 14; color: Theme.primary }
                    Txt { Layout.fillWidth: true; role: "bodySmall"; font.bold: true; text: qsTr("Copy Image"); color: Theme.surfaceContent }
                }
                MouseArea {
                    id: cmCopyImgHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = screenshotContextMenu.targetItem
                        screenshotContextMenu.close()
                        if (item) {
                            AppController.copyImageToClipboard(item.path)
                            AppController.toast(qsTr("Image copied to clipboard"))
                        }
                    }
                }
            }

            // 5. Copy Path
            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: cmCopyPathHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Icon { path: Icons.folder; width: 14; height: 14; color: Theme.surfaceContentVariant }
                    Txt { Layout.fillWidth: true; role: "bodySmall"; text: qsTr("Copy Path"); color: Theme.surfaceContent }
                }
                MouseArea {
                    id: cmCopyPathHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = screenshotContextMenu.targetItem
                        screenshotContextMenu.close()
                        if (item) {
                            AppController.copyToClipboard(item.path)
                            AppController.toast(qsTr("Path copied to clipboard"))
                        }
                    }
                }
            }

            Divider { width: parent.width }

            // 6. Delete
            Rectangle {
                width: parent.width; height: 32; radius: Theme.radiusSm
                color: cmDelHov.containsMouse ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.14) : "transparent"
                RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                    Icon { path: Icons.trash; width: 14; height: 14; color: Theme.error }
                    Txt {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        color: Theme.error
                        text: screenshotContextMenu.isMulti
                            ? qsTr("Delete Selected (%1)").arg(panel.selectedCount)
                            : qsTr("Delete")
                    }
                }
                MouseArea {
                    id: cmDelHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var item = screenshotContextMenu.targetItem
                        var isM = screenshotContextMenu.isMulti
                        screenshotContextMenu.close()
                        if (isM) {
                            panel.bulkDeleteMode = true
                            panel.singleDeleteTarget = null
                            deleteItemDialog.open()
                        } else if (item) {
                            panel.bulkDeleteMode = false
                            panel.singleDeleteTarget = item
                            deleteItemDialog.open()
                        }
                    }
                }
            }
        }
    }

    // ========================================================
    // MODRINTH-STYLE IMAGE VIEWER (LIGHTBOX MODAL)
    // ========================================================
    Rectangle {
        id: viewerOverlay
        anchors.fill: parent
        z: 500
        visible: panel.viewerIndex >= 0
        focus: visible
        radius: Theme.radiusMd
        clip: true
        color: Theme.dark ? Qt.rgba(0, 0, 0, 0.90) : Qt.rgba(0.05, 0.05, 0.07, 0.82)
        border.width: 1
        border.color: Theme.outlineVariant

        Keys.onLeftPressed: panel.prevViewer()
        Keys.onRightPressed: panel.nextViewer()
        Keys.onEscapePressed: panel.closeViewer()

        // Background click-catcher: left-click closes lightbox, right-click opens context menu for current screenshot
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: function(mouse) {
                if (mouse.button === Qt.RightButton) {
                    if (panel.currentViewerItem) {
                        screenshotContextMenu.showAt(viewerOverlay, mouse.x, mouse.y, panel.currentViewerItem, panel.viewerIndex)
                    }
                } else {
                    panel.closeViewer()
                }
            }
        }

        // Top Floating Header Bar (follows Theme)
        Rectangle {
            id: viewerHeader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            height: 48
            radius: Theme.radiusMd
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
            z: 10

            // Prevent clicks inside header from closing backdrop
            MouseArea { anchors.fill: parent }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 10

                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.back
                    text: qsTr("Back")
                    onClicked: panel.closeViewer()
                }

                Icon {
                    path: Icons.photo
                    width: 16
                    height: 16
                    color: Theme.primary
                }

                Txt {
                    Layout.fillWidth: true
                    role: "bodySmall"
                    font.bold: true
                    color: Theme.surfaceContent
                    text: panel.currentViewerItem ? panel.currentViewerItem.filename : ""
                    elide: Text.ElideMiddle
                }

                // Zoom reset indicator badge (visible when zoomed in)
                Rectangle {
                    height: 22
                    implicitWidth: zoomTxt.implicitWidth + 14
                    radius: 11
                    color: Theme.secondaryContainer
                    visible: Math.abs(panel.zoomScale - 1.0) > 0.05

                    Txt {
                        id: zoomTxt
                        anchors.centerIn: parent
                        role: "caption"
                        font.bold: true
                        color: Theme.secondaryContainerContent
                        text: Math.round(panel.zoomScale * 100) + "%"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            panel.zoomScale = 1.0
                            panel.zoomX = 0
                            panel.zoomY = 0
                        }
                    }
                }

                // Counter pill (e.g. "3 / 10")
                Rectangle {
                    height: 22
                    implicitWidth: countTxt.implicitWidth + 14
                    radius: 11
                    color: Theme.primaryContainer

                    Txt {
                        id: countTxt
                        anchors.centerIn: parent
                        role: "caption"
                        font.bold: true
                        color: Theme.primaryContainerContent
                        text: (panel.viewerIndex + 1) + " / " + panel.screenshots.length
                    }
                }

                // File size label
                Txt {
                    role: "caption"
                    color: Theme.surfaceContentVariant
                    font.pixelSize: 12
                    text: panel.currentViewerItem ? panel.formatBytes(panel.currentViewerItem.size_bytes) : ""
                }

                // Primary Copy Image Button
                Button {
                    size: "sm"
                    variant: "tonal"
                    iconPath: Icons.copy
                    text: qsTr("Copy Image")
                    onClicked: {
                        if (panel.currentViewerItem) {
                            AppController.copyImageToClipboard(panel.currentViewerItem.path)
                            AppController.toast(qsTr("Image copied to clipboard"))
                        }
                    }
                }

                IconButton {
                    implicitWidth: 32
                    implicitHeight: 32
                    iconPath: Icons.trash
                    label: qsTr("Delete")
                    tonal: true
                    onClicked: {
                        if (panel.currentViewerItem) {
                            panel.bulkDeleteMode = false
                            panel.singleDeleteTarget = panel.currentViewerItem
                            deleteItemDialog.open()
                        }
                    }
                }
            }
        }

        // Center Large Image Viewport with Zoom & Pan
        Item {
            id: imageArea
            anchors.top: viewerHeader.bottom
            anchors.bottom: thumbBar.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            clip: true

            // Mouse wheel zoom
            WheelHandler {
                id: wheelHandler
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: function(event) {
                    var delta = event.angleDelta.y
                    if (delta === 0) delta = event.pixelDelta.y
                    if (delta > 0) {
                        panel.zoomScale = Math.min(5.0, panel.zoomScale * 1.15)
                    } else if (delta < 0) {
                        panel.zoomScale = Math.max(1.0, panel.zoomScale / 1.15)
                    }
                    if (panel.zoomScale <= 1.02) {
                        panel.zoomScale = 1.0
                        panel.zoomX = 0
                        panel.zoomY = 0
                    }
                }
            }

            // Touchpad pinch-to-zoom
            PinchHandler {
                id: pinchHandler
                target: null
                minimumScale: 1.0
                maximumScale: 5.0
                onScaleChanged: {
                    panel.zoomScale = Math.max(1.0, Math.min(5.0, pinchHandler.scale))
                    if (panel.zoomScale <= 1.02) {
                        panel.zoomScale = 1.0
                        panel.zoomX = 0
                        panel.zoomY = 0
                    }
                }
            }

            // Image Container with Zoom Scale & Pan Translation
            Item {
                id: imgContainer
                anchors.fill: parent
                scale: panel.zoomScale
                transformOrigin: Item.Center

                transform: Translate {
                    x: panel.zoomX
                    y: panel.zoomY
                }

                Behavior on scale {
                    enabled: !wheelHandler.active && !pinchHandler.active
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                Image {
                    id: mainViewerImg
                    anchors.fill: parent
                    source: panel.currentViewerItem ? ("file://" + panel.currentViewerItem.path) : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    asynchronous: true
                }
            }

            // Unified viewport mouse handling: dragging pans image, double-click toggles zoom, right-click opens current item context menu
            MouseArea {
                id: imgInteractiveArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: panel.zoomScale > 1.0 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor

                property real startMouseX: 0
                property real startMouseY: 0
                property real startZoomX: 0
                property real startZoomY: 0
                property bool didDrag: false

                onPressed: function(mouse) {
                    startMouseX = mouse.x
                    startMouseY = mouse.y
                    startZoomX = panel.zoomX
                    startZoomY = panel.zoomY
                    didDrag = false
                }

                onPositionChanged: function(mouse) {
                    if (pressed && (mouse.buttons & Qt.LeftButton)) {
                        var dx = mouse.x - startMouseX
                        var dy = mouse.y - startMouseY
                        if (Math.abs(dx) > 4 || Math.abs(dy) > 4) {
                            didDrag = true
                        }
                        if (panel.zoomScale > 1.0) {
                            var maxPanX = Math.max(0, (mainViewerImg.paintedWidth * panel.zoomScale - imageArea.width) / 2) + 60
                            var maxPanY = Math.max(0, (mainViewerImg.paintedHeight * panel.zoomScale - imageArea.height) / 2) + 60
                            panel.zoomX = Math.max(-maxPanX, Math.min(maxPanX, startZoomX + dx))
                            panel.zoomY = Math.max(-maxPanY, Math.min(maxPanY, startZoomY + dy))
                        }
                    }
                }

                onReleased: function(mouse) {
                    if (mouse.button === Qt.LeftButton && panel.zoomScale === 1.0 && didDrag) {
                        var totalDx = mouse.x - startMouseX
                        if (totalDx < -60) {
                            panel.nextViewer()
                        } else if (totalDx > 60) {
                            panel.prevViewer()
                        }
                    }
                }

                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton) {
                        if (panel.currentViewerItem) {
                            screenshotContextMenu.showAt(imgInteractiveArea, mouse.x, mouse.y, panel.currentViewerItem, panel.viewerIndex)
                        }
                        return
                    }
                    if (didDrag) return
                    var cx = imageArea.width / 2 + panel.zoomX
                    var cy = imageArea.height / 2 + panel.zoomY
                    var halfW = (mainViewerImg.paintedWidth * panel.zoomScale) / 2
                    var halfH = (mainViewerImg.paintedHeight * panel.zoomScale) / 2
                    var inside = (mouse.x >= cx - halfW && mouse.x <= cx + halfW &&
                                  mouse.y >= cy - halfH && mouse.y <= cy + halfH)
                    if (!inside) {
                        panel.closeViewer()
                    }
                }

                onDoubleClicked: function(mouse) {
                    if (mouse.button !== Qt.LeftButton) return
                    if (panel.zoomScale > 1.0) {
                        panel.zoomScale = 1.0
                        panel.zoomX = 0
                        panel.zoomY = 0
                    } else {
                        panel.zoomScale = 2.0
                    }
                }
            }
        }

        // Left Navigation Chevron Button
        Rectangle {
            id: prevBtn
            anchors.left: parent.left
            anchors.verticalCenter: imageArea.verticalCenter
            anchors.leftMargin: 20
            width: 44
            height: 44
            radius: 22
            z: 20
            color: prevMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.outlineVariant
            visible: panel.viewerIndex > 0

            Behavior on color { ColorAnimation { duration: 100 } }

            Icon {
                anchors.centerIn: parent
                path: Icons.back
                width: 18
                height: 18
                color: Theme.surfaceContent
            }

            MouseArea {
                id: prevMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: panel.prevViewer()
            }
        }

        // Right Navigation Chevron Button
        Rectangle {
            id: nextBtn
            anchors.right: parent.right
            anchors.verticalCenter: imageArea.verticalCenter
            anchors.rightMargin: 20
            width: 44
            height: 44
            radius: 22
            z: 20
            color: nextMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
            border.width: 1
            border.color: Theme.outlineVariant
            visible: panel.viewerIndex < panel.screenshots.length - 1

            Behavior on color { ColorAnimation { duration: 100 } }

            Icon {
                anchors.centerIn: parent
                path: Icons.chevronRight
                width: 18
                height: 18
                color: Theme.surfaceContent
            }

            MouseArea {
                id: nextMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: panel.nextViewer()
            }
        }

        // Bottom Centered Filmstrip Dock
        Rectangle {
            id: thumbBar
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: 14
            height: 64
            readonly property real filmstripWidth: panel.screenshots.length > 0 ? (panel.screenshots.length * 76 + (panel.screenshots.length - 1) * 8) : 0
            width: Math.min(parent.width - 96, Math.max(120, filmstripWidth + 32))
            radius: Theme.radiusMd
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
            z: 10
            clip: true

            // Absorb left and right clicks on dock bar background so clicks don't close viewer or hit background
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: function(mouse) {
                    if (mouse.button === Qt.RightButton && panel.currentViewerItem) {
                        screenshotContextMenu.showAt(thumbBar, mouse.x, mouse.y, panel.currentViewerItem, panel.viewerIndex)
                    }
                }
            }

            // Mouse wheel horizontally scrolls thumbnail strip
            WheelHandler {
                target: null
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: function(event) {
                    var delta = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x
                    if (delta === 0) delta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.pixelDelta.x
                    thumbList.contentX = Math.max(0, Math.min(Math.max(0, thumbList.contentWidth - thumbList.width), thumbList.contentX - delta))
                }
            }

            ListView {
                id: thumbList
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 7
                anchors.bottomMargin: 7
                clip: true
                orientation: ListView.Horizontal
                spacing: 8
                model: panel.screenshots
                currentIndex: panel.viewerIndex
                boundsBehavior: Flickable.StopAtBounds

                onCurrentIndexChanged: {
                    if (currentIndex >= 0) {
                        thumbList.positionViewAtIndex(currentIndex, ListView.Center)
                    }
                }

                delegate: Rectangle {
                    id: tItem
                    readonly property bool isActive: index === panel.viewerIndex
                    readonly property bool isHov: tHov.hovered
                    width: 76
                    height: 50
                    radius: Theme.radiusSm
                    clip: true
                    color: Theme.surfaceContainerHigh
                    border.width: isActive ? 2 : 1
                    border.color: isActive ? Theme.primary : (isHov ? Theme.outline : Theme.outlineVariant)
                    opacity: isActive ? 1.0 : (isHov ? 0.9 : 0.6)

                    Behavior on opacity { NumberAnimation { duration: 100 } }
                    Behavior on border.color { ColorAnimation { duration: 100 } }

                    RoundedImage {
                        anchors.fill: parent
                        anchors.margins: isActive ? 2 : 1
                        radius: Math.max(0, Theme.radiusSm - (isActive ? 2 : 1))
                        source: modelData.path ? ("file://" + modelData.path) : ""
                        fillMode: Image.PreserveAspectCrop
                    }

                    // Hover tracker without stealing drag events
                    HoverHandler {
                        id: tHov
                        cursorShape: Qt.PointingHandCursor
                    }

                    // TapHandler selects screenshot on click, but allows ListView to drag/slide smoothly!
                    TapHandler {
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onTapped: function(eventPoint, button) {
                            if (button === Qt.RightButton) {
                                screenshotContextMenu.showAt(tItem, eventPoint.position.x, eventPoint.position.y, modelData, index)
                            } else {
                                panel.zoomScale = 1.0
                                panel.zoomX = 0
                                panel.zoomY = 0
                                panel.viewerIndex = index
                            }
                        }
                    }
                }
            }
        }
    }

    // ========================================================
    // MODAL: DELETE CONFIRMATION DIALOG
    // ========================================================
    Popup {
        id: deleteItemDialog
        parent: Overlay.overlay
        x: parent ? Math.round((parent.width - width) / 2) : 0
        y: parent ? Math.round((parent.height - height) / 2) : 0
        width: parent ? Math.min(parent.width - 40, 370) : 370
        padding: 20
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.95; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 100; easing.type: Easing.InCubic }
                NumberAnimation { property: "scale"; from: 1.0; to: 0.95; duration: 100; easing.type: Easing.InCubic }
            }
        }

        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }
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
                        ? qsTr("Delete %1 screenshot(s)?").arg(panel.selectedCount)
                        : qsTr("Delete screenshot?")
                }
            }

            Txt {
                Layout.fillWidth: true
                role: "bodySmall"
                muted: true
                wrapMode: Text.WordWrap
                text: panel.bulkDeleteMode
                    ? qsTr("This will permanently remove the %1 selected screenshots from this instance.").arg(panel.selectedCount)
                    : qsTr("This will permanently remove '%1' from this instance.").arg(panel.singleDeleteTarget ? panel.singleDeleteTarget.filename : "")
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
                            } else if (panel.singleDeleteTarget) {
                                panel.deleteSingle(panel.singleDeleteTarget)
                            }
                        }
                    }
                }
            }
        }
    }
}
