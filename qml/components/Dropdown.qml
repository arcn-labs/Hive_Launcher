// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

Item {
    id: dropdown
    property var model: []
    property string currentValue: ""
    property string placeholder: qsTr("Select an option")
    signal selected(string value)

    implicitWidth: 260
    implicitHeight: 42

    readonly property string displayText: {
        if (!currentValue || currentValue.length === 0) return placeholder
        return currentValue
    }

    readonly property bool open: popup.opened

    readonly property real desiredPopupHeight: {
        var count = dropdown.model ? dropdown.model.length : 0
        var searchH = (count > 8) ? 44 : 0
        var itemsH = Math.min(count * 36, 170)
        return Math.min(220, Math.max(76, itemsH + searchH + 12))
    }

    function toggle() {
        if (popup.opened) {
            popup.close()
        } else {
            openDropdown()
        }
    }

    function openDropdown() {
        var rootItem = dropdown.Window.window ? dropdown.Window.window.contentItem : null
        var winH = (dropdown.Window.window && dropdown.Window.window.height > 0) ? dropdown.Window.window.height : 640
        var targetH = dropdown.desiredPopupHeight
        popup.height = targetH

        if (rootItem) {
            var pt = dropdown.mapToItem(rootItem, 0, 0)
            var spaceBelow = winH - (pt.y + dropdown.height)
            if (spaceBelow < targetH + 16) {
                // Not enough room below: flip upwards above the field
                popup.y = -targetH - 4
            } else {
                // Plenty of room below: open downwards
                popup.y = dropdown.height + 4
            }
        } else {
            popup.y = dropdown.height + 4
        }
        popup.open()
    }

    Rectangle {
        id: field
        anchors.fill: parent
        radius: Theme.radiusMd
        color: Theme.surfaceContainerHighest
        border.width: dropdown.open ? 2 : 1
        border.color: dropdown.open ? Theme.primary : (fieldMouse.containsMouse ? Theme.outline : Theme.outlineVariant)
        opacity: dropdown.enabled ? 1.0 : 0.45

        Behavior on border.color { ColorAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 120 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 8

            Txt {
                Layout.fillWidth: true
                role: "body"
                font.pixelSize: 14
                elide: Text.ElideRight
                text: dropdown.displayText
                color: dropdown.currentValue.length > 0 ? Theme.surfaceContent : Theme.surfaceContentVariant
            }

            Icon {
                path: Icons.chevronDown
                width: 16; height: 16
                color: dropdown.open ? Theme.primary : Theme.surfaceContentVariant
                rotation: dropdown.open ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            id: fieldMouse
            anchors.fill: parent
            enabled: dropdown.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: dropdown.toggle()
        }
    }

    // Floating Popup Card
    Popup {
        id: popup
        width: dropdown.width
        height: dropdown.desiredPopupHeight
        padding: 6
        modal: true
        dim: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        // 100% solid, fully opaque container in all themes (never transparent!)
        background: Rectangle {
            radius: Theme.radiusMd
            color: Theme.surfaceContainerHighest
            border.width: 1
            border.color: Theme.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: 4

            // Filter field if many items
            Rectangle {
                id: searchBox
                Layout.fillWidth: true
                height: 32
                radius: Theme.radiusSm
                color: Theme.surfaceContainerHigh
                visible: (dropdown.model && dropdown.model.length > 8)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6

                    Icon {
                        path: Icons.search
                        width: 14; height: 14
                        color: Theme.surfaceContentVariant
                    }

                    TextInput {
                        id: filterInput
                        Layout.fillWidth: true
                        color: Theme.surfaceContent
                        font.pixelSize: 13
                        clip: true
                        selectByMouse: true
                        activeFocusOnTab: true
                        Text {
                            anchors.fill: parent
                            text: qsTr("Filter...")
                            color: Theme.surfaceContentVariant
                            opacity: 0.6
                            font: parent.font
                            verticalAlignment: Text.AlignVCenter
                            visible: !parent.text && !parent.activeFocus
                        }
                    }
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                model: {
                    var raw = dropdown.model || []
                    var q = filterInput.text.trim().toLowerCase()
                    if (q.length === 0) return raw
                    return raw.filter(function(v) {
                        return String(v).toLowerCase().indexOf(q) !== -1
                    })
                }

                ScrollBar.vertical: ScrollBar {
                    id: customScroll
                    width: 4
                    policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded
                    contentItem: Rectangle {
                        implicitWidth: 4
                        radius: 2
                        color: customScroll.pressed ? Theme.primary : (customScroll.hovered ? Theme.outline : Qt.rgba(1, 1, 1, 0.25))
                    }
                    background: Item {} // No ugly track line!
                }

                delegate: Rectangle {
                    id: itemRect
                    width: list.width - 6
                    height: 36
                    radius: Theme.radiusSm
                    color: {
                        if (String(modelData) === dropdown.currentValue) return Theme.primaryContainer
                        if (itemMouse.containsMouse) return Theme.surfaceContainerHigh
                        return "transparent"
                    }

                    Behavior on color { ColorAnimation { duration: 100 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 10
                        spacing: 8

                        Txt {
                            Layout.fillWidth: true
                            role: "body"
                            font.pixelSize: 13
                            text: String(modelData)
                            color: (String(modelData) === dropdown.currentValue && Theme.hive)
                                ? Theme.primaryContainerContent
                                : Theme.surfaceContent
                            font.bold: String(modelData) === dropdown.currentValue
                        }

                        Icon {
                            visible: String(modelData) === dropdown.currentValue
                            path: Icons.check
                            width: 14; height: 14
                            color: Theme.primary
                        }
                    }

                    MouseArea {
                        id: itemMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dropdown.currentValue = String(modelData)
                            dropdown.selected(String(modelData))
                            popup.close()
                        }
                    }
                }
            }
        }
    }
}
