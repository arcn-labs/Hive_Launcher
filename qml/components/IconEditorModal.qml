// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Modrinth-style Custom Instance Icon Editor Modal Dialog
Item {
    id: modal
    anchors.fill: parent
    visible: false
    z: 1000

    property string currentSymbol: "crafting-table"
    property string currentBgType: "gradient" // "gradient" or "solid"
    property string currentColor1: "#FF7E47"
    property string currentColor2: "#631F00"
    property string activeTab: "symbols" // "symbols" or "background"
    property string symbolSearch: ""
    property string selectedCategory: "All"

    signal applied(string symbol, string bgType, string color1, string color2)
    signal cancelled

    function open(symbol, bgType, color1, color2) {
        if (symbol && symbol.length > 0) currentSymbol = symbol
        if (bgType && bgType.length > 0) {
            var clean = bgType.toLowerCase()
            if (clean === "color" || clean === "solid") currentBgType = "solid"
            else currentBgType = "gradient"
        } else {
            currentBgType = "gradient"
        }
        if (color1 && color1.length > 0) currentColor1 = color1
        if (color2 && color2.length > 0) currentColor2 = color2
        symbolSearch = ""
        selectedCategory = "All"
        activeTab = "symbols"
        visible = true
    }

    function close() {
        visible = false
        cancelled()
    }

    readonly property var allSymbols: {
        try {
            return JSON.parse(AppController.symbolsJson)
        } catch(e) {
            return []
        }
    }

    readonly property var allPresets: {
        try {
            return JSON.parse(AppController.iconPresetsJson)
        } catch(e) {
            return { gradients: [], solids: [] }
        }
    }

    readonly property var filteredSymbols: {
        var list = allSymbols
        var query = symbolSearch.trim().toLowerCase()
        var cat = selectedCategory
        return list.filter(function(item) {
            var matchesCategory = (cat === "All") || (item.category === cat)
            var matchesQuery = (query.length === 0)
                || (item.name && item.name.toLowerCase().indexOf(query) !== -1)
                || (item.id && item.id.toLowerCase().indexOf(query) !== -1)
            return matchesCategory && matchesQuery
        })
    }

    function randomize() {
        if (allSymbols.length === 0) return
        var randSymIdx = Math.floor(Math.random() * allSymbols.length)
        currentSymbol = allSymbols[randSymIdx].id

        var grads = allPresets.gradients || []
        if (grads.length > 0) {
            var randGrad = grads[Math.floor(Math.random() * grads.length)]
            currentBgType = "gradient"
            currentColor1 = randGrad.top
            currentColor2 = randGrad.bottom
        }
    }

    // Scrim / Backdrop with corner curvature matching the main page container
    Rectangle {
        id: scrim
        anchors.fill: parent
        topLeftRadius: Theme.fluent ? 8 : 18
        color: Qt.rgba(0, 0, 0, 0.65)
        opacity: modal.visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 180 } }

        MouseArea {
            anchors.fill: parent
            onClicked: modal.close()
        }
    }

    // Modal Dialog Card (100% solid, fully opaque in all themes)
    Rectangle {
        id: dialogCard
        width: Math.min(parent.width - 32, 660)
        height: Math.min(parent.height - 40, 620)
        anchors.centerIn: parent
        radius: Theme.radiusLg
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant
        clip: true

        // Background click-catcher: absorbs clicks on empty dialog space so backdrop never triggers
        MouseArea {
            anchors.fill: parent
            onClicked: {} // Absorb click
        }

        // Close Button in top right corner of card
        IconButton {
            id: closeBtn
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 16
            anchors.rightMargin: 16
            iconPath: Icons.close
            iconSize: 16
            label: qsTr("Close")
            z: 100
            onClicked: modal.close()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            anchors.topMargin: 16
            anchors.bottomMargin: 18
            spacing: 14

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Txt {
                        role: "title"
                        text: qsTr("Customize Instance Icon")
                    }
                    Txt {
                        role: "caption"
                        muted: true
                        text: qsTr("Choose from 49 3D Minecraft icons and custom gradients")
                    }
                }

                Item { width: 36 } // Spacer for top-right closeBtn
            }

            Divider { Layout.fillWidth: true }

            // Live Preview Card & Randomizer
            Rectangle {
                Layout.fillWidth: true
                height: 96
                radius: Theme.radiusMd
                color: Theme.surfaceContainerHighest
                border.width: 1
                border.color: Theme.outlineVariant

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 16

                    // Live Composite Icon Preview
                    Item {
                        width: 72; height: 72

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radiusMd
                            clip: true
                            color: modal.currentBgType === "solid" ? modal.currentColor1 : "transparent"

                            gradient: modal.currentBgType === "gradient" ? prevGrad : null

                            Gradient {
                                id: prevGrad
                                GradientStop { position: 0.0; color: modal.currentColor1 }
                                GradientStop { position: 1.0; color: modal.currentColor2 }
                            }

                            Image {
                                anchors.fill: parent
                                source: "qrc:/instance-icons/" + modal.currentSymbol + ".png"
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            border.width: 1
                            border.color: Theme.outlineVariant
                        }
                    }

                    // Metadata preview
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Txt {
                            role: "headline"
                            text: {
                                for (var i = 0; i < modal.allSymbols.length; i++) {
                                    if (modal.allSymbols[i].id === modal.currentSymbol) return modal.allSymbols[i].name
                                }
                                return modal.currentSymbol
                            }
                        }

                        Txt {
                            role: "caption"
                            muted: true
                            text: modal.currentBgType === "gradient"
                                ? qsTr("Gradient: %1 → %2").arg(modal.currentColor1).arg(modal.currentColor2)
                                : qsTr("Solid: %1").arg(modal.currentColor1)
                        }
                    }

                    // Randomize Button
                    Button {
                        variant: "tonal"
                        iconPath: Icons.sparkle
                        text: qsTr("Randomize")
                        onClicked: modal.randomize()
                    }
                }
            }

            // Compact Mode Selector Tabs (Centered, sleek)
            Segmented {
                Layout.alignment: Qt.AlignHCenter
                trackColor: Theme.graphite ? "transparent" : (Theme.dark ? Qt.rgba(0, 0, 0, 0.32) : Qt.rgba(0, 0, 0, 0.08))
                value: modal.activeTab
                options: [
                    { value: "symbols", label: qsTr("3D Symbols (%1)").arg(modal.allSymbols.length) },
                    { value: "background", label: qsTr("Background Color") }
                ]
                onPicked: function(val) { modal.activeTab = val }
            }

            // ========================================================
            // TAB 1: 3D SYMBOLS SELECTION
            // ========================================================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10
                visible: modal.activeTab === "symbols"

                // Search & Filter Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Search input
                    Rectangle {
                        Layout.fillWidth: true
                        height: 36
                        radius: Theme.radiusSm
                        color: Theme.surfaceContainerHighest
                        border.width: symSearchInput.activeFocus ? 2 : 1
                        border.color: symSearchInput.activeFocus ? Theme.primary : Theme.outlineVariant

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Icon {
                                path: Icons.search
                                width: 14; height: 14
                                color: Theme.surfaceContentVariant
                            }

                            TextInput {
                                id: symSearchInput
                                Layout.fillWidth: true
                                font.pixelSize: 13
                                color: Theme.surfaceContent
                                selectByMouse: true
                                verticalAlignment: TextInput.AlignVCenter
                                onTextChanged: modal.symbolSearch = text

                                Text {
                                    anchors.fill: parent
                                    text: qsTr("Search symbols (e.g. grass, sword, fabric)...")
                                    color: Theme.surfaceContentVariant
                                    opacity: 0.6
                                    font: parent.font
                                    verticalAlignment: Text.AlignVCenter
                                    visible: !symSearchInput.text && !symSearchInput.activeFocus
                                }
                            }

                            IconButton {
                                visible: symSearchInput.text.length > 0
                                iconPath: Icons.close
                                onClicked: symSearchInput.text = ""
                            }
                        }
                    }
                }

                // Category Chips
                Row {
                    spacing: 6

                    Repeater {
                        model: ["All", "Blocks", "Items", "Tech", "Loaders"]

                        Chip {
                            text: modelData
                            selected: modal.selectedCategory === modelData
                            interactive: true
                            onClicked: modal.selectedCategory = modelData
                        }
                    }
                }

                // Virtualized 3D Symbols Grid
                GridView {
                    id: symbolsGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    cellWidth: 62
                    cellHeight: 62
                    model: modal.filteredSymbols

                    ScrollBar.vertical: ScrollBar {
                        id: symScroll
                        width: 4
                        policy: symbolsGrid.contentHeight > symbolsGrid.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded
                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 2
                            color: symScroll.pressed ? Theme.primary : (symScroll.hovered ? Theme.outline : Qt.rgba(1, 1, 1, 0.25))
                        }
                        background: Item {}
                    }

                    delegate: Item {
                        width: symbolsGrid.cellWidth
                        height: symbolsGrid.cellHeight

                        Rectangle {
                            anchors.centerIn: parent
                            width: 56; height: 56
                            radius: Theme.radiusSm
                            color: modal.currentSymbol === modelData.id
                                ? Theme.primaryContainer
                                : (symHover.hovered ? Theme.surfaceContainerHighest : "transparent")

                            border.width: modal.currentSymbol === modelData.id ? 2 : 1
                            border.color: modal.currentSymbol === modelData.id
                                ? Theme.primary
                                : (symHover.hovered ? Theme.outline : "transparent")

                            Behavior on color { ColorAnimation { duration: 100 } }
                            Behavior on border.color { ColorAnimation { duration: 100 } }

                            Image {
                                anchors.centerIn: parent
                                width: 44; height: 44
                                source: "qrc:/instance-icons/" + modelData.id + ".png"
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                            }

                            HoverHandler { id: symHover }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: modal.currentSymbol = modelData.id
                            }
                        }
                    }
                }
            }

            // ========================================================
            // TAB 2: BACKGROUND STYLE (GRADIENTS & SOLIDS)
            // ========================================================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12
                visible: modal.activeTab === "background"

                // Compact Sub-tab Selector
                Segmented {
                    Layout.alignment: Qt.AlignHCenter
                    trackColor: Theme.graphite ? "transparent" : (Theme.dark ? Qt.rgba(0, 0, 0, 0.32) : Qt.rgba(0, 0, 0, 0.08))
                    value: modal.currentBgType
                    options: [
                        { value: "gradient", label: qsTr("Linear Gradient") },
                        { value: "solid", label: qsTr("Solid Color") }
                    ]
                    onPicked: function(val) { modal.currentBgType = val }
                }

                // Gradients Presets Grid (3 equal columns)
                GridView {
                    id: gradGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    visible: modal.currentBgType === "gradient"
                    boundsBehavior: Flickable.StopAtBounds

                    cellWidth: Math.floor(width / 3)
                    cellHeight: 66
                    model: modal.allPresets.gradients || []

                    ScrollBar.vertical: ScrollBar {
                        id: gradScroll
                        width: 4
                        policy: gradGrid.contentHeight > gradGrid.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded
                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 2
                            color: gradScroll.pressed ? Theme.primary : (gradScroll.hovered ? Theme.outline : Qt.rgba(1, 1, 1, 0.25))
                        }
                        background: Item {}
                    }

                    delegate: Item {
                        width: gradGrid.cellWidth
                        height: gradGrid.cellHeight

                        Rectangle {
                            id: gradCard
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: Theme.radiusSm
                            clip: true
                            border.width: (modal.currentColor1 === modelData.top && modal.currentColor2 === modelData.bottom) ? 2 : 1
                            border.color: (modal.currentColor1 === modelData.top && modal.currentColor2 === modelData.bottom)
                                ? Theme.primary : Theme.outlineVariant

                            gradient: Gradient {
                                GradientStop { position: 0.0; color: modelData.top }
                                GradientStop { position: 1.0; color: modelData.bottom }
                            }

                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 24
                                color: Qt.rgba(0, 0, 0, 0.65)
                                bottomLeftRadius: gradCard.radius
                                bottomRightRadius: gradCard.radius

                                Txt {
                                    anchors.centerIn: parent
                                    role: "caption"
                                    font.pixelSize: 11
                                    text: modelData.name
                                    color: "#ffffff"
                                }
                            }

                            HoverHandler { id: gradHover }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    modal.currentBgType = "gradient"
                                    modal.currentColor1 = modelData.top
                                    modal.currentColor2 = modelData.bottom
                                }
                            }
                        }
                    }
                }

                // Solid Colors Grid
                GridView {
                    id: solidGrid
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    visible: modal.currentBgType === "solid"
                    boundsBehavior: Flickable.StopAtBounds

                    cellWidth: 68
                    cellHeight: 68
                    model: modal.allPresets.solids || []

                    ScrollBar.vertical: ScrollBar {
                        id: solidScroll
                        width: 4
                        policy: solidGrid.contentHeight > solidGrid.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded
                        contentItem: Rectangle {
                            implicitWidth: 4
                            radius: 2
                            color: solidScroll.pressed ? Theme.primary : (solidScroll.hovered ? Theme.outline : Qt.rgba(1, 1, 1, 0.25))
                        }
                        background: Item {}
                    }

                    delegate: Item {
                        width: solidGrid.cellWidth
                        height: solidGrid.cellHeight

                        Rectangle {
                            anchors.centerIn: parent
                            width: 52; height: 52
                            radius: Theme.radiusMd
                            color: modelData
                            border.width: modal.currentColor1 === modelData ? 3 : 1
                            border.color: modal.currentColor1 === modelData ? Theme.primary : Theme.outlineVariant

                            Icon {
                                anchors.centerIn: parent
                                visible: modal.currentColor1 === modelData
                                path: Icons.check
                                width: 18; height: 18
                                color: "#ffffff"
                            }

                            HoverHandler { id: solidHover }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    modal.currentBgType = "solid"
                                    modal.currentColor1 = modelData
                                }
                            }
                        }
                    }
                }
            }

            Divider { Layout.fillWidth: true }

            // Footer Actions
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Item { Layout.fillWidth: true }

                Button {
                    variant: "text"
                    text: qsTr("Cancel")
                    onClicked: modal.close()
                }

                Button {
                    variant: "fill"
                    iconPath: Icons.check
                    text: qsTr("Apply Icon")
                    onClicked: {
                        modal.applied(modal.currentSymbol, modal.currentBgType, modal.currentColor1, modal.currentColor2)
                        modal.visible = false
                    }
                }
            }
        }
    }
}
