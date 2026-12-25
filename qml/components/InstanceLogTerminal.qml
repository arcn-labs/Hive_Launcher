// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.hive

// Native Hive Minimal Live Log Terminal & Viewer.
// Adapts cleanly to all Hive themes, provides distraction-free monospace viewing,
// line filtering, auto-scroll, and 1-click sharing to https://mclo.gs/.
Item {
    id: terminal
    property string instanceId: ""
    property string instanceName: ""
    signal launchRequested()

    // State
    property var availableLogs: ["Live Log"]
    property string selectedLog: "Live Log"
    property string rawContent: ""
    property string searchQuery: ""
    property bool autoFollow: true
    property bool _programmaticScroll: false
    property real _lastContentY: 0
    property bool isUploading: false
    property string mclogsUrl: ""
    property int fontSize: 12

    readonly property bool isLiveMode: selectedLog === "Live Log"
    readonly property color warnColor: Theme.dark ? "#F5B841" : "#B45309"

    // Parse lines: [{ num, text, level }]
    readonly property var parsedLines: {
        if (!terminal.rawContent || terminal.rawContent.length === 0) return []
        var raw = terminal.rawContent.split("\n")
        var out = []
        for (var i = 0; i < raw.length; i++) {
            var line = raw[i]
            if (i === raw.length - 1 && line.length === 0) continue

            var level = "plain"
            var upper = line.toUpperCase()

            if (upper.indexOf("ERROR") !== -1 || upper.indexOf("FATAL") !== -1 || /^\s+at\s+/.test(line) || line.indexOf("Caused by:") === 0) {
                level = "error"
            } else if (upper.indexOf("WARN") !== -1) {
                level = "warn"
            } else if (upper.indexOf("DEBUG") !== -1 || upper.indexOf("TRACE") !== -1) {
                level = "debug"
            } else if (upper.indexOf("INFO") !== -1) {
                level = "info"
            }

            out.push({
                num: i + 1,
                text: line,
                level: level
            })
        }
        return out
    }

    readonly property var filteredLines: {
        var lines = terminal.parsedLines
        var q = terminal.searchQuery.trim().toLowerCase()
        if (q.length === 0) return lines

        var out = []
        for (var i = 0; i < lines.length; i++) {
            if (lines[i].text.toLowerCase().indexOf(q) !== -1) {
                out.push(lines[i])
            }
        }
        return out
    }

    function reloadLogsList() {
        if (!terminal.instanceId) {
            availableLogs = ["Live Log"]
            return
        }
        try {
            var parsed = JSON.parse(AppController.getInstanceLogsList(terminal.instanceId))
            availableLogs = (parsed && parsed.length > 0) ? parsed : ["Live Log"]
        } catch(e) {
            availableLogs = ["Live Log"]
        }
    }

    function reloadContent() {
        if (!terminal.instanceId) {
            rawContent = ""
            return
        }
        var next = AppController.getInstanceLogFileContent(terminal.instanceId, terminal.selectedLog)
        if (next !== rawContent) {
            rawContent = next
            if (autoFollow) {
                Qt.callLater(scrollToBottom)
            }
        }
    }

    function reloadAll() {
        reloadLogsList()
        reloadContent()
    }

    function escapeHtml(s) {
        return String(s)
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
    }

    readonly property string formattedRichHtml: {
        var lines = terminal.filteredLines
        if (!lines || lines.length === 0) return ""
        var parts = []
        var baseCol = Theme.surfaceContent.toString()
        var errCol = Theme.error.toString()
        var warnCol = terminal.warnColor.toString()
        var dimCol = Theme.surfaceContentVariant.toString()
        for (var i = 0; i < lines.length; i++) {
            var ln = lines[i]
            var col = baseCol
            if (ln.level === "error") col = errCol
            else if (ln.level === "warn") col = warnCol
            else if (ln.level === "debug") col = dimCol
            var numStr = ("    " + ln.num).slice(-4)
            parts.push(
                "<span style='color:" + dimCol + ";'>" + numStr + "  </span>" +
                "<span style='color:" + col + ";'>" + escapeHtml(ln.text) + "</span>"
            )
        }
        return "<pre style='margin:0; font-family:\"Space Mono\", monospace; font-size:" + terminal.fontSize + "px;'>" + parts.join("\n") + "</pre>"
    }

    function scrollToBottom() {
        if (logFlickable && logFlickable.contentHeight > logFlickable.height) {
            _programmaticScroll = true
            logFlickable.contentY = logFlickable.contentHeight - logFlickable.height
            _lastContentY = logFlickable.contentY
            _programmaticScroll = false
        }
    }

    function copyLogs() {
        if (!rawContent || rawContent.length === 0) {
            AppController.toast(qsTr("No log output to copy"))
            return
        }
        AppController.copyToClipboard(rawContent)
    }

    function clearLogs() {
        AppController.clearInstanceLiveLog(terminal.instanceId)
        terminal.rawContent = ""
        AppController.toast(qsTr("Live log buffer cleared"))
    }

    function uploadMclogs() {
        if (!rawContent || rawContent.trim().length === 0) {
            AppController.toast(qsTr("No logs available to upload"))
            return
        }
        isUploading = true
        AppController.uploadToMclogs(rawContent)
    }

    Connections {
        target: AppController
        function onMclogsUploadFinished(success, urlOrError) {
            terminal.isUploading = false
            if (success) {
                terminal.mclogsUrl = urlOrError
                AppController.copyToClipboard(urlOrError)
                mclogsDialog.open()
                // Link already copied to clipboard; avoid noisy popup
            } else {
                AppController.toast(qsTr("Upload failed: %1").arg(urlOrError || qsTr("Unknown error")))
            }
        }
    }

    onInstanceIdChanged: {
        selectedLog = "Live Log"
        rawContent = ""
        searchQuery = ""
        logSearchInput.text = ""
        if (instanceId.length > 0) {
            reloadAll()
        }
    }

    onVisibleChanged: {
        if (!visible && mclogsDialog.opened) {
            mclogsDialog.close()
        }
        if (visible) {
            reloadAll()
        }
    }

    // Auto-refresh when on Live Log
    Timer {
        interval: 1000
        repeat: true
        running: terminal.visible && terminal.instanceId.length > 0 && terminal.isLiveMode
        onTriggered: terminal.reloadContent()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ========================================================
        // ULTRA-MINIMAL SINGLE TOOLBAR
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // 1. Log Source Selector Dropdown
            Rectangle {
                height: 34
                implicitWidth: Math.min(220, sourceRow.implicitWidth + 24)
                radius: Theme.radiusSm
                color: srcHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outlineVariant

                RowLayout {
                    id: sourceRow
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 8

                    Rectangle {
                        visible: terminal.isLiveMode
                        width: 8; height: 8; radius: 4
                        color: Theme.primary

                        SequentialAnimation on opacity {
                            loops: Animation.Infinite
                            running: terminal.visible && terminal.isLiveMode && !Theme.reduceMotion
                            NumberAnimation { to: 0.35; duration: 900 }
                            NumberAnimation { to: 1.0; duration: 900 }
                        }
                    }

                    Icon {
                        visible: !terminal.isLiveMode
                        path: Icons.fileText
                        width: 14; height: 14
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "bodySmall"
                        font.bold: true
                        text: terminal.selectedLog
                        elide: Text.ElideMiddle
                    }

                    Icon {
                        path: Icons.chevronDown
                        width: 12; height: 12
                        color: Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: srcHov
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        terminal.reloadLogsList()
                        sourcePopup.open()
                    }
                }

                Popup {
                    id: sourcePopup
                    y: parent.height + 6
                    x: 0
                    width: 240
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
                            model: terminal.availableLogs

                            Rectangle {
                                id: srcOpt
                                readonly property bool selected: terminal.selectedLog === modelData
                                Layout.fillWidth: true
                                height: 32
                                radius: Theme.radiusSm
                                color: srcOpt.selected ? Theme.primaryContainer : (srcOptHov.containsMouse ? Theme.surfaceContainerHigh : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Icon {
                                        path: modelData === "Live Log" ? Icons.terminal : (modelData.indexOf("crash-reports/") === 0 ? Icons.warning : Icons.fileText)
                                        width: 14; height: 14
                                        color: srcOpt.selected ? Theme.primaryContainerContent : (modelData.indexOf("crash-reports/") === 0 ? Theme.error : Theme.surfaceContentVariant)
                                    }

                                    Txt {
                                        Layout.fillWidth: true
                                        role: "bodySmall"
                                        font.bold: srcOpt.selected
                                        text: modelData
                                        elide: Text.ElideMiddle
                                        color: srcOpt.selected ? Theme.primaryContainerContent : Theme.surfaceContent
                                    }
                                }

                                MouseArea {
                                    id: srcOptHov
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        terminal.selectedLog = modelData
                                        sourcePopup.close()
                                        terminal.reloadContent()
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 2. Search / Filter Box
            Rectangle {
                Layout.fillWidth: true
                height: 34
                radius: Theme.radiusSm
                color: Theme.surfaceContainer
                border.width: logSearchInput.activeFocus ? 1.5 : 1
                border.color: logSearchInput.activeFocus ? Theme.primary : Theme.outlineVariant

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
                        id: logSearchInput
                        Layout.fillWidth: true
                        font.pixelSize: 13
                        color: Theme.surfaceContent
                        selectByMouse: true
                        verticalAlignment: TextInput.AlignVCenter
                        onTextChanged: terminal.searchQuery = text

                        Text {
                            anchors.fill: parent
                            text: qsTr("Filter logs...")
                            color: Theme.surfaceContentVariant
                            opacity: 0.6
                            font: parent.font
                            verticalAlignment: Text.AlignVCenter
                            visible: !parent.text && !parent.activeFocus
                        }
                    }

                    // Result count indicator
                    Txt {
                        visible: terminal.searchQuery.trim().length > 0
                        role: "caption"
                        color: Theme.surfaceContentVariant
                        text: qsTr("%1 lines").arg(terminal.filteredLines.length)
                    }

                    // Clear search button
                    Rectangle {
                        width: 18; height: 18; radius: 9
                        visible: logSearchInput.text.length > 0
                        color: logClrHov.containsMouse ? Theme.surfaceContainerHighest : "transparent"

                        Icon {
                            anchors.centerIn: parent
                            path: Icons.close
                            width: 11; height: 11
                            color: Theme.surfaceContentVariant
                        }

                        MouseArea {
                            id: logClrHov
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: logSearchInput.text = ""
                        }
                    }
                }
            }

            // 3. One-Click Upload to mclo.gs
            Rectangle {
                id: uploadBtn
                height: 34
                implicitWidth: uploadRow.implicitWidth + 24
                radius: Theme.radiusSm
                color: terminal.isUploading 
                    ? Theme.surfaceContainerHighest 
                    : (uploadMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer)
                border.width: 1
                border.color: Theme.outlineVariant
                opacity: (terminal.rawContent.trim().length === 0) ? 0.45 : 1.0

                RowLayout {
                    id: uploadRow
                    anchors.centerIn: parent
                    spacing: 8

                    Spinner {
                        visible: terminal.isUploading
                        implicitWidth: 14; implicitHeight: 14
                        color: Theme.primary
                    }

                    Icon {
                        visible: !terminal.isUploading
                        path: Icons.share
                        width: 14; height: 14
                        color: Theme.primary
                    }

                    Txt {
                        role: "bodySmall"
                        font.bold: true
                        color: terminal.isUploading ? Theme.surfaceContentVariant : Theme.surfaceContent
                        text: terminal.isUploading ? qsTr("Uploading to mclo.gs…") : qsTr("Upload to mclo.gs")
                    }
                }

                MouseArea {
                    id: uploadMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: (terminal.isUploading || terminal.rawContent.trim().length === 0) 
                        ? Qt.ArrowCursor 
                        : Qt.PointingHandCursor
                    enabled: !terminal.isUploading && terminal.rawContent.trim().length > 0
                    onClicked: terminal.uploadMclogs()
                }
            }

            // 4. Auto-Scroll Toggle Pill
            Rectangle {
                height: 34
                implicitWidth: scrollRow.implicitWidth + 20
                radius: Theme.radiusSm
                color: terminal.autoFollow ? Theme.primaryContainer : (scrollHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer)
                border.width: 1
                border.color: terminal.autoFollow ? Theme.primary : Theme.outlineVariant

                RowLayout {
                    id: scrollRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        path: Icons.arrowDown
                        width: 12; height: 12
                        color: terminal.autoFollow ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                    }

                    Txt {
                        role: "caption"
                        font.bold: terminal.autoFollow
                        text: qsTr("Auto-scroll")
                        color: terminal.autoFollow ? Theme.primaryContainerContent : Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: scrollHov
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        terminal.autoFollow = !terminal.autoFollow
                        if (terminal.autoFollow) terminal.scrollToBottom()
                    }
                }
            }

            // 5. Copy All Logs
            IconButton {
                implicitWidth: 32; implicitHeight: 32
                iconPath: Icons.copy
                label: qsTr("Copy Logs")
                tonal: true
                onClicked: terminal.copyLogs()
            }

            // 6. Clear Live Buffer (Live mode only)
            IconButton {
                implicitWidth: 32; implicitHeight: 32
                iconPath: Icons.trash
                label: qsTr("Clear Buffer")
                tonal: true
                visible: terminal.isLiveMode
                onClicked: terminal.clearLogs()
            }

            // 7. Open Logs Folder
            IconButton {
                implicitWidth: 32; implicitHeight: 32
                iconPath: Icons.folder
                label: qsTr("Open Logs Folder")
                tonal: true
                onClicked: {
                    if (terminal.instanceId) AppController.openInstanceSubfolder(terminal.instanceId, "logs")
                }
            }
        }

        // ========================================================
        // LOG TERMINAL VIEWPORT
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainerLow
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true

            // Clean Minimal Empty State
            Item {
                anchors.fill: parent
                visible: terminal.filteredLines.length === 0

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 12

                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        path: terminal.parsedLines.length > 0 ? Icons.search : Icons.terminal
                        width: 36; height: 36
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.alignment: Qt.AlignHCenter
                        role: "title"
                        text: terminal.parsedLines.length > 0
                            ? qsTr("No matching log lines")
                            : (terminal.isLiveMode ? qsTr("Waiting for live output") : qsTr("Log file is empty"))
                    }

                    Txt {
                        Layout.alignment: Qt.AlignHCenter
                        role: "bodySmall"
                        muted: true
                        text: terminal.parsedLines.length > 0
                            ? qsTr("Clear the filter to view all lines.")
                            : qsTr("Start this instance to stream game and loader logs.")
                    }

                    Button {
                        Layout.alignment: Qt.AlignHCenter
                        visible: terminal.parsedLines.length === 0 && terminal.isLiveMode
                        variant: "tonal"
                        iconPath: Icons.play
                        text: qsTr("Launch Instance")
                        onClicked: terminal.launchRequested()
                    }
                }
            }

            // Active Monospace Log Viewer (Single TextEdit for seamless multi-line drag selection)
            Flickable {
                id: logFlickable
                anchors.fill: parent
                anchors.margins: 4
                visible: terminal.filteredLines.length > 0
                clip: true
                contentWidth: width - 12
                contentHeight: Math.max(height, logRichEdit.implicitHeight + 16)
                boundsBehavior: Flickable.StopAtBounds

                onMovementStarted: {
                    if (contentY + height < contentHeight - 8) terminal.autoFollow = false
                }
                onContentYChanged: {
                    if (!terminal._programmaticScroll && contentY < terminal._lastContentY - 1) {
                        terminal.autoFollow = false
                    }
                    terminal._lastContentY = contentY
                }

                ScrollBar.vertical: ScrollBar {
                    id: logVScroll
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    z: 10
                    width: 6
                    policy: ScrollBar.AsNeeded
                    minimumSize: height > 36 ? (36 / height) : 0.08
                    onPositionChanged: {
                        if (logVScroll.pressed && logFlickable.contentY + logFlickable.height < logFlickable.contentHeight - 12) {
                            terminal.autoFollow = false
                        }
                    }
                    contentItem: Rectangle {
                        implicitWidth: 6
                        implicitHeight: 36
                        radius: 3
                        color: logVScroll.pressed ? Theme.primary : (logVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }
                    background: Item {}
                }

                TextEdit {
                    id: logRichEdit
                    x: 8
                    y: 8
                    width: logFlickable.contentWidth - 12
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.RichText
                    wrapMode: TextEdit.WrapAnywhere
                    font.family: "Space Mono"
                    font.pixelSize: terminal.fontSize
                    color: Theme.surfaceContent
                    selectionColor: Theme.primaryContainer
                    selectedTextColor: Theme.primaryContainerContent
                    text: terminal.formattedRichHtml
                    onContentHeightChanged: {
                        if (terminal.autoFollow) {
                            Qt.callLater(terminal.scrollToBottom)
                        }
                    }
                }
            }

            // Floating "Jump to Latest" pill when scrolled up
            Rectangle {
                visible: terminal.filteredLines.length > 0 && (logFlickable.contentY + logFlickable.height < logFlickable.contentHeight - 8)
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 14
                height: 30
                implicitWidth: jumpRow.implicitWidth + 18
                radius: 15
                color: Theme.primary
                z: 5

                RowLayout {
                    id: jumpRow
                    anchors.centerIn: parent
                    spacing: 6

                    Icon {
                        path: Icons.arrowDown
                        width: 12; height: 12
                        color: Theme.primaryContent
                    }

                    Txt {
                        role: "caption"
                        font.bold: true
                        color: Theme.primaryContent
                        text: qsTr("Latest")
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        terminal.autoFollow = true
                        terminal.scrollToBottom()
                    }
                }
            }
        }
    }

    // ========================================================
    // MODAL: MCLO.GS UPLOAD SUCCESS DIALOG
    // ========================================================
    Popup {
        id: mclogsDialog
        parent: Overlay.overlay
        x: parent ? Math.round((parent.width - width) / 2) : 0
        y: parent ? Math.round((parent.height - height) / 2) : 0
        width: parent ? Math.min(parent.width - 40, 460) : 460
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
            spacing: 16

            RowLayout {
                spacing: 12
                Rectangle {
                    width: 36; height: 36; radius: 18
                    color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.15)
                    Icon {
                        anchors.centerIn: parent
                        path: Icons.check
                        width: 18; height: 18
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Txt {
                        role: "title"
                        text: qsTr("Log Uploaded to mclo.gs")
                    }
                    Txt {
                        role: "caption"
                        muted: true
                        text: qsTr("Your log was sanitized and uploaded successfully.")
                    }
                }
            }

            // URL Box
            Rectangle {
                Layout.fillWidth: true
                height: 40
                radius: Theme.radiusSm
                color: Theme.surfaceContainerLow
                border.width: 1
                border.color: Theme.outlineVariant

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    TextEdit {
                        Layout.fillWidth: true
                        readOnly: true
                        selectByMouse: true
                        font.family: "Space Mono"
                        font.pixelSize: 12
                        color: Theme.primary
                        text: terminal.mclogsUrl
                        verticalAlignment: TextEdit.AlignVCenter
                    }

                    IconButton {
                        implicitWidth: 28; implicitHeight: 28
                        iconPath: Icons.copy
                        label: qsTr("Copy Link")
                        tonal: true
                        onClicked: {
                            AppController.copyToClipboard(terminal.mclogsUrl)
                            // Link copied quietly
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Item { Layout.fillWidth: true }

                Button {
                    variant: "tonal"
                    text: qsTr("Close")
                    onClicked: mclogsDialog.close()
                }

                Button {
                    variant: "fill"
                    iconPath: Icons.openExternal
                    text: qsTr("Open in Browser")
                    onClicked: {
                        Qt.openUrlExternally(terminal.mclogsUrl)
                        mclogsDialog.close()
                    }
                }
            }
        }
    }
}
