// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Native Nectar Custom Live Log Terminal.
// Adapts to all Nectar themes (Bloom, Hive, Glass, Graphite, Amoled, Fluent),
// uses bundled Space Mono font, and supports live tailing, level filtering with counts,
// search, word wrap, font sizing, expand mode, and archived/crash log viewing.
Item {
    id: terminal
    property string instanceId: ""
    property string instanceName: ""
    property bool expanded: false
    signal launchRequested()

    // Log state
    property var availableLogs: ["Live Log"]
    property string selectedLog: "Live Log"
    property string rawContent: ""
    property string searchQuery: ""
    property string levelFilter: "all" // "all", "info", "warn", "error", "debug"
    property bool autoFollow: true
    property bool wrapLines: true
    property int fontSize: 12

    readonly property bool isLiveMode: selectedLog === "Live Log"
    readonly property color warnColor: Theme.dark ? "#F5B841" : "#B45309"

    // Parsed line objects: [{ num, text, level, timestamp, thread, message, isStack }]
    readonly property var parsedLines: {
        if (!terminal.rawContent || terminal.rawContent.length === 0) return []
        var raw = terminal.rawContent.split("\n")
        var out = []
        var lastLevel = "plain"
        for (var i = 0; i < raw.length; i++) {
            var line = raw[i]
            if (i === raw.length - 1 && line.length === 0) continue

            var level = "plain"
            var isStack = false
            var ts = ""
            var thread = ""
            var msg = line

            // Parse standard Minecraft / Nectar format: [HH:MM:SS] [Thread/LEVEL]: message
            var m = line.match(/^(\[\d{2}:\d{2}:\d{2}(?:\.\d+)?\])\s+\[([^\]]+)\]:?\s*(.*)$/)
            if (m) {
                ts = m[1]
                thread = m[2]
                msg = m[3]
                var upperThread = thread.toUpperCase()
                if (upperThread.indexOf("ERROR") !== -1 || upperThread.indexOf("FATAL") !== -1) {
                    level = "error"
                } else if (upperThread.indexOf("WARN") !== -1) {
                    level = "warn"
                } else if (upperThread.indexOf("DEBUG") !== -1 || upperThread.indexOf("TRACE") !== -1) {
                    level = "debug"
                } else if (upperThread.indexOf("INFO") !== -1) {
                    level = "info"
                }
                lastLevel = level
            } else {
                var upper = line.toUpperCase()
                if (/^\s+at\s+/.test(line) || line.indexOf("Caused by:") === 0 || /^\s+\.\.\.\s+\d+\s+more/.test(line)) {
                    isStack = true
                    level = "error"
                } else if (upper.indexOf("ERROR") !== -1 || upper.indexOf("FATAL") !== -1 || line.indexOf("Exception") !== -1) {
                    level = "error"
                } else if (upper.indexOf("WARN") !== -1) {
                    level = "warn"
                } else if (upper.indexOf("DEBUG") !== -1 || upper.indexOf("TRACE") !== -1) {
                    level = "debug"
                } else if (upper.indexOf("INFO") !== -1) {
                    level = "info"
                } else if (lastLevel === "error" && /^\s/.test(line)) {
                    isStack = true
                    level = "error"
                }
            }

            out.push({
                num: i + 1,
                text: line,
                level: level,
                timestamp: ts,
                thread: thread,
                message: msg,
                isStack: isStack
            })
        }
        return out
    }

    readonly property var levelCounts: {
        var counts = { all: 0, info: 0, warn: 0, error: 0, debug: 0 }
        var lines = terminal.parsedLines
        counts.all = lines.length
        for (var i = 0; i < lines.length; i++) {
            var lv = lines[i].level
            if (lv === "info") counts.info++
            else if (lv === "warn") counts.warn++
            else if (lv === "error") counts.error++
            else if (lv === "debug") counts.debug++
        }
        return counts
    }

    readonly property var filteredLines: {
        var lines = terminal.parsedLines
        var q = terminal.searchQuery.trim().toLowerCase()
        var lv = terminal.levelFilter
        if (q.length === 0 && lv === "all") return lines

        var out = []
        for (var i = 0; i < lines.length; i++) {
            var item = lines[i]
            if (lv !== "all" && item.level !== lv) continue
            if (q.length > 0 && item.text.toLowerCase().indexOf(q) === -1) continue
            out.push(item)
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

    function scrollToBottom() {
        if (logListView.count > 0) {
            logListView.positionViewAtEnd()
        }
    }

    function copyVisibleLogs() {
        var lines = terminal.filteredLines
        if (lines.length === 0) {
            AppController.toast(qsTr("No log output to copy"))
            return
        }
        var parts = []
        for (var i = 0; i < lines.length; i++) parts.push(lines[i].text)
        AppController.copyToClipboard(parts.join("\n"))
        AppController.toast(qsTr("Copied %1 log lines").arg(parts.length))
    }

    onInstanceIdChanged: {
        selectedLog = "Live Log"
        rawContent = ""
        searchQuery = ""
        logSearchInput.text = ""
        levelFilter = "all"
        if (instanceId.length > 0) {
            reloadAll()
        }
    }

    // Live polling timer (only when terminal is visible and on Live Log)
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
        // TOOLBAR ROW 1: Search + Log Selector + Terminal Actions
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // Search box
            Rectangle {
                Layout.fillWidth: true
                height: 36
                radius: Theme.radiusSm
                color: Theme.surfaceContainerHighest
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
                            text: qsTr("Search logs...")
                            color: Theme.surfaceContentVariant
                            opacity: 0.6
                            font: parent.font
                            verticalAlignment: Text.AlignVCenter
                            visible: !parent.text && !parent.activeFocus
                        }
                    }

                    // Match count pill
                    Rectangle {
                        visible: terminal.searchQuery.trim().length > 0
                        height: 20
                        implicitWidth: matchTxt.implicitWidth + 12
                        radius: 10
                        color: Theme.primaryContainer

                        Txt {
                            id: matchTxt
                            anchors.centerIn: parent
                            role: "caption"
                            color: Theme.primaryContainerContent
                            text: qsTr("%1").arg(terminal.filteredLines.length)
                        }
                    }

                    Rectangle {
                        width: 18; height: 18; radius: 9
                        visible: logSearchInput.text.length > 0
                        color: logClrHov.containsMouse ? Theme.surfaceContainerHigh : "transparent"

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

            // Log source selector dropdown
            Rectangle {
                height: 36
                implicitWidth: Math.min(240, Math.max(140, sourceRow.implicitWidth + 24))
                radius: Theme.radiusSm
                color: srcHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                border.width: 1
                border.color: Theme.outlineVariant

                RowLayout {
                    id: sourceRow
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 10
                    spacing: 8

                    // Live pulsing dot when Live Log is active
                    Rectangle {
                        visible: terminal.isLiveMode
                        width: 8; height: 8; radius: 4
                        color: Theme.primary

                        SequentialAnimation on opacity {
                            loops: Animation.Infinite
                            running: terminal.visible && terminal.isLiveMode && !Theme.reduceMotion
                            NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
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
                    x: parent.width - width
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

            // Refresh
            IconButton {
                iconPath: Icons.refresh
                label: qsTr("Refresh Logs")
                tonal: true
                onClicked: terminal.reloadAll()
            }

            // Word wrap toggle
            IconButton {
                iconPath: Icons.wrapText
                label: terminal.wrapLines ? qsTr("Disable Line Wrap") : qsTr("Enable Line Wrap")
                tonal: terminal.wrapLines
                onClicked: terminal.wrapLines = !terminal.wrapLines
            }

            // Copy logs
            IconButton {
                iconPath: Icons.copy
                label: qsTr("Copy Logs")
                tonal: true
                onClicked: terminal.copyVisibleLogs()
            }

            // Clear live buffer
            IconButton {
                iconPath: Icons.trash
                label: qsTr("Clear Live Buffer")
                tonal: true
                visible: terminal.isLiveMode
                onClicked: {
                    AppController.clearInstanceLiveLog(terminal.instanceId)
                    terminal.rawContent = ""
                    AppController.toast(qsTr("Live log buffer cleared"))
                }
            }

            // Open logs folder
            IconButton {
                iconPath: Icons.folder
                label: qsTr("Open Logs Folder")
                tonal: true
                onClicked: {
                    if (terminal.instanceId) AppController.openInstanceSubfolder(terminal.instanceId, "logs")
                }
            }

            // Expand / Compress fullscreen terminal
            Button {
                variant: terminal.expanded ? "fill" : "tonal"
                iconPath: terminal.expanded ? Icons.compress : Icons.expand
                text: terminal.expanded ? qsTr("Restore") : qsTr("Expand")
                onClicked: terminal.expanded = !terminal.expanded
            }
        }

        // ========================================================
        // TOOLBAR ROW 2: Level Filter Pills + Follow Toggle
        // ========================================================
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Icon {
                path: Icons.filter
                width: 14; height: 14
                color: Theme.surfaceContentVariant
            }

            Repeater {
                model: [
                    { id: "all",   label: qsTr("All") },
                    { id: "info",  label: qsTr("Info") },
                    { id: "warn",  label: qsTr("Warn") },
                    { id: "error", label: qsTr("Error") },
                    { id: "debug", label: qsTr("Debug") }
                ]

                Rectangle {
                    id: lvlPill
                    readonly property bool active: terminal.levelFilter === modelData.id
                    readonly property int count: terminal.levelCounts[modelData.id] || 0
                    readonly property color accentColor: modelData.id === "error" ? Theme.error
                        : (modelData.id === "warn" ? terminal.warnColor : Theme.primary)

                    height: 28
                    implicitWidth: lvlRow.implicitWidth + 18
                    radius: Theme.fluent ? 4 : height / 2
                    color: lvlPill.active
                        ? (modelData.id === "error" || modelData.id === "warn"
                            ? Qt.rgba(lvlPill.accentColor.r, lvlPill.accentColor.g, lvlPill.accentColor.b, 0.2)
                            : Theme.primaryContainer)
                        : (lvlHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer)
                    border.width: 1
                    border.color: lvlPill.active ? lvlPill.accentColor : Theme.outlineVariant

                    Behavior on color { ColorAnimation { duration: 110 } }

                    RowLayout {
                        id: lvlRow
                        anchors.centerIn: parent
                        spacing: 6

                        Txt {
                            role: "caption"
                            font.bold: lvlPill.active
                            text: modelData.label
                            color: lvlPill.active
                                ? (modelData.id === "error" || modelData.id === "warn" ? lvlPill.accentColor : Theme.primaryContainerContent)
                                : Theme.surfaceContent
                        }

                        Txt {
                            visible: lvlPill.count > 0
                            role: "caption"
                            text: lvlPill.count.toString()
                            color: lvlPill.active
                                ? (modelData.id === "error" || modelData.id === "warn" ? lvlPill.accentColor : Theme.primaryContainerContent)
                                : Theme.surfaceContentVariant
                            opacity: 0.85
                        }
                    }

                    MouseArea {
                        id: lvlHov
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: terminal.levelFilter = modelData.id
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Auto-Follow Tail Toggle Pill
            Rectangle {
                height: 28
                implicitWidth: followRow.implicitWidth + 18
                radius: Theme.fluent ? 4 : height / 2
                color: terminal.autoFollow ? Theme.primaryContainer : (followHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer)
                border.width: 1
                border.color: terminal.autoFollow ? Theme.primary : Theme.outlineVariant

                RowLayout {
                    id: followRow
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
                    id: followHov
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        terminal.autoFollow = !terminal.autoFollow
                        if (terminal.autoFollow) terminal.scrollToBottom()
                    }
                }
            }
        }

        // ========================================================
        // TERMINAL VIEWPORT CARD
        // ========================================================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Theme.radiusMd
            color: Theme.surfaceContainerLow
            border.width: 1
            border.color: Theme.outlineVariant
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 1
                spacing: 0

                // Main Terminal Canvas
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    // 1. Nectar Standby / Empty State
                    Item {
                        anchors.fill: parent
                        visible: terminal.filteredLines.length === 0

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 48, 460)
                            spacing: 16

                            // Nectar emblem badge
                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                width: 56; height: 56
                                radius: 16
                                color: Theme.primaryContainer
                                border.width: 1
                                border.color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.35)

                                Icon {
                                    anchors.centerIn: parent
                                    path: terminal.parsedLines.length > 0 ? Icons.search : Icons.terminal
                                    width: 24; height: 24
                                    color: Theme.primaryContainerContent
                                }
                            }

                            // Monospace Nectar terminal prompt line
                            Rectangle {
                                Layout.alignment: Qt.AlignHCenter
                                height: 34
                                implicitWidth: promptRow.implicitWidth + 24
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainer
                                border.width: 1
                                border.color: Theme.outlineVariant
                                visible: terminal.parsedLines.length === 0

                                RowLayout {
                                    id: promptRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Text {
                                        font.family: "Space Mono"
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: Theme.primary
                                        text: "nectar@" + (terminal.instanceId || "instance")
                                    }

                                    Text {
                                        font.family: "Space Mono"
                                        font.pixelSize: 12
                                        color: Theme.surfaceContentVariant
                                        text: "~ $"
                                    }

                                    Text {
                                        font.family: "Space Mono"
                                        font.pixelSize: 12
                                        color: Theme.surfaceContent
                                        text: terminal.isLiveMode ? "tail -f live.log" : ("cat " + terminal.selectedLog)
                                    }

                                    // Blinking cursor
                                    Rectangle {
                                        width: 7; height: 14
                                        radius: 1
                                        color: Theme.primary

                                        SequentialAnimation on opacity {
                                            loops: Animation.Infinite
                                            running: terminal.visible && terminal.filteredLines.length === 0 && !Theme.reduceMotion
                                            NumberAnimation { to: 0.0; duration: 520 }
                                            NumberAnimation { to: 1.0; duration: 520 }
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Txt {
                                    Layout.alignment: Qt.AlignHCenter
                                    role: "title"
                                    text: terminal.parsedLines.length > 0
                                        ? qsTr("No matching log entries")
                                        : (terminal.isLiveMode ? qsTr("Waiting for live output") : qsTr("Log file is empty"))
                                }

                                Txt {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    role: "bodySmall"
                                    muted: true
                                    text: terminal.parsedLines.length > 0
                                        ? qsTr("Adjust your level filter or clear the search query to see all %1 lines.").arg(terminal.parsedLines.length)
                                        : qsTr("Start this instance to stream live game and loader logs directly into Nectar's console.")
                                }
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 10

                                Button {
                                    visible: terminal.parsedLines.length === 0 && terminal.isLiveMode
                                    variant: "fill"
                                    iconPath: Icons.play
                                    text: qsTr("Launch Instance")
                                    onClicked: terminal.launchRequested()
                                }

                                Button {
                                    visible: terminal.parsedLines.length > 0
                                    variant: "tonal"
                                    iconPath: Icons.close
                                    text: qsTr("Reset Filters")
                                    onClicked: {
                                        terminal.levelFilter = "all"
                                        logSearchInput.text = ""
                                    }
                                }

                                Button {
                                    variant: "tonal"
                                    iconPath: Icons.folder
                                    text: qsTr("Open Logs Folder")
                                    onClicked: {
                                        if (terminal.instanceId) AppController.openInstanceSubfolder(terminal.instanceId, "logs")
                                    }
                                }
                            }
                        }
                    }

                    // 2. Active Monospace Log Stream
                    ScrollView {
                        id: logScroll
                        anchors.fill: parent
                        visible: terminal.filteredLines.length > 0
                        clip: true

                        ScrollBar.vertical: ScrollBar {
                            id: logVScroll
                            parent: logScroll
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
                                color: logVScroll.pressed ? Theme.primary : (logVScroll.hovered ? Theme.outline : Qt.rgba(Theme.outlineVariant.r, Theme.outlineVariant.g, Theme.outlineVariant.b, 0.5))
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                            background: Item {}
                        }

                        ListView {
                            id: logListView
                            width: logScroll.availableWidth
                            model: terminal.filteredLines
                            boundsBehavior: Flickable.StopAtBounds
                            topMargin: 8
                            bottomMargin: 12
                            spacing: 1

                            onMovementStarted: {
                                // If user manually scrolls upward, pause auto-follow
                                if (!atYEnd) {
                                    terminal.autoFollow = false
                                }
                            }

                            delegate: Rectangle {
                                id: lineRow
                                readonly property string lv: modelData.level
                                readonly property bool hasSearchHit: terminal.searchQuery.trim().length > 0
                                width: terminal.wrapLines ? logListView.width : Math.max(logListView.width, lineRowLayout.implicitWidth + 24)
                                height: Math.max(22, lineText.implicitHeight + 6)
                                color: {
                                    if (lineHov.containsMouse) return Theme.surfaceContainerHigh
                                    if (lv === "error") return Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.08)
                                    if (lv === "warn") return Qt.rgba(terminal.warnColor.r, terminal.warnColor.g, terminal.warnColor.b, 0.06)
                                    if (hasSearchHit) return Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.05)
                                    return "transparent"
                                }

                                // Left severity accent bar for errors and warnings
                                Rectangle {
                                    width: 3
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    visible: lineRow.lv === "error" || lineRow.lv === "warn"
                                    color: lineRow.lv === "error" ? Theme.error : terminal.warnColor
                                }

                                RowLayout {
                                    id: lineRowLayout
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 34
                                    spacing: 10

                                    // Line number gutter
                                    Text {
                                        Layout.preferredWidth: 44
                                        Layout.alignment: Qt.AlignTop
                                        topPadding: 3
                                        font.family: "Space Mono"
                                        font.pixelSize: Math.max(10, terminal.fontSize - 1)
                                        color: Theme.surfaceContentVariant
                                        opacity: 0.45
                                        horizontalAlignment: Text.AlignRight
                                        text: modelData.num.toString()
                                    }

                                    // Gutter divider
                                    Rectangle {
                                        width: 1
                                        Layout.fillHeight: true
                                        color: Theme.outlineVariant
                                        opacity: 0.35
                                    }

                                    // Structured timestamp badge (when parsed)
                                    Text {
                                        visible: modelData.timestamp.length > 0
                                        Layout.alignment: Qt.AlignTop
                                        topPadding: 3
                                        font.family: "Space Mono"
                                        font.pixelSize: terminal.fontSize
                                        color: Theme.surfaceContentVariant
                                        opacity: 0.72
                                        text: modelData.timestamp
                                    }

                                    // Thread / level tag (when parsed)
                                    Text {
                                        visible: modelData.thread.length > 0
                                        Layout.alignment: Qt.AlignTop
                                        topPadding: 3
                                        font.family: "Space Mono"
                                        font.pixelSize: terminal.fontSize
                                        font.bold: lineRow.lv === "error" || lineRow.lv === "warn"
                                        color: lineRow.lv === "error" ? Theme.error
                                            : (lineRow.lv === "warn" ? terminal.warnColor
                                            : (lineRow.lv === "info" ? Theme.primary : Theme.surfaceContentVariant))
                                        text: "[" + modelData.thread + "]"
                                    }

                                    // Selectable log message text
                                    TextEdit {
                                        id: lineText
                                        Layout.fillWidth: terminal.wrapLines
                                        Layout.alignment: Qt.AlignTop
                                        topPadding: 3
                                        bottomPadding: 3
                                        readOnly: true
                                        selectByMouse: true
                                        font.family: "Space Mono"
                                        font.pixelSize: terminal.fontSize
                                        wrapMode: terminal.wrapLines ? TextEdit.WrapAnywhere : TextEdit.NoWrap
                                        selectionColor: Theme.primaryContainer
                                        selectedTextColor: Theme.primaryContainerContent
                                        color: {
                                            if (modelData.isStack) return Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.85)
                                            if (lineRow.lv === "error") return Theme.error
                                            if (lineRow.lv === "warn") return terminal.warnColor
                                            if (lineRow.lv === "debug") return Theme.surfaceContentVariant
                                            return Theme.surfaceContent
                                        }
                                        text: modelData.thread.length > 0 ? modelData.message : modelData.text
                                    }
                                }

                                HoverHandler { id: lineHov }

                                // Quick hover copy-line button
                                Rectangle {
                                    visible: lineHov.hovered
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22; height: 22
                                    radius: 5
                                    color: copyLineHov.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                                    border.width: 1
                                    border.color: Theme.outlineVariant

                                    Icon {
                                        anchors.centerIn: parent
                                        path: Icons.copy
                                        width: 11; height: 11
                                        color: Theme.surfaceContentVariant
                                    }

                                    MouseArea {
                                        id: copyLineHov
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            AppController.copyToClipboard(modelData.text)
                                            AppController.toast(qsTr("Line copied"))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Floating "Jump to Latest" pill when scrolled up
                    Rectangle {
                        visible: terminal.filteredLines.length > 0 && !logListView.atYEnd
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 14
                        height: 32
                        implicitWidth: jumpRow.implicitWidth + 20
                        radius: 16
                        color: Theme.primary
                        z: 5

                        RowLayout {
                            id: jumpRow
                            anchors.centerIn: parent
                            spacing: 6

                            Icon {
                                path: Icons.arrowDown
                                width: 13; height: 13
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

                // ========================================================
                // TERMINAL FOOTER STATUS BAR
                // ========================================================
                Rectangle {
                    Layout.fillWidth: true
                    height: 30
                    topLeftRadius: 0
                    topRightRadius: 0
                    bottomLeftRadius: Math.max(0, Theme.radiusMd - 1)
                    bottomRightRadius: Math.max(0, Theme.radiusMd - 1)
                    color: Theme.surfaceContainerHigh

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 1
                        color: Theme.outlineVariant
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 10

                        Rectangle {
                            width: 7; height: 7; radius: 4
                            color: terminal.isLiveMode ? Theme.primary : Theme.surfaceContentVariant
                        }

                        Text {
                            font.family: "Space Mono"
                            font.pixelSize: 11
                            color: Theme.surfaceContentVariant
                            text: (terminal.isLiveMode ? qsTr("LIVE") : qsTr("FILE"))
                                + " • " + terminal.selectedLog
                                + " • " + qsTr("%1 / %2 lines").arg(terminal.filteredLines.length).arg(terminal.parsedLines.length)
                        }

                        Item { Layout.fillWidth: true }

                        // Font size stepper (A- / size / A+)
                        RowLayout {
                            spacing: 4

                            Rectangle {
                                width: 22; height: 20; radius: 4
                                color: decHov.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    font.family: "Space Mono"; font.pixelSize: 11; font.bold: true
                                    color: Theme.surfaceContentVariant
                                    text: "A-"
                                }
                                MouseArea {
                                    id: decHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: terminal.fontSize = Math.max(10, terminal.fontSize - 1)
                                }
                            }

                            Text {
                                font.family: "Space Mono"
                                font.pixelSize: 11
                                color: Theme.surfaceContentVariant
                                text: terminal.fontSize + "px"
                            }

                            Rectangle {
                                width: 22; height: 20; radius: 4
                                color: incHov.containsMouse ? Theme.surfaceContainerHighest : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    font.family: "Space Mono"; font.pixelSize: 11; font.bold: true
                                    color: Theme.surfaceContentVariant
                                    text: "A+"
                                }
                                MouseArea {
                                    id: incHov; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: terminal.fontSize = Math.min(18, terminal.fontSize + 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
