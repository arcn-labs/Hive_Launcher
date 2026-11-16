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

    property bool open: false

    Rectangle {
        id: field
        anchors.fill: parent
        radius: Theme.radiusMd
        color: Theme.surfaceContainerHighest
        border.width: dropdown.open ? 2 : 1
        border.color: dropdown.open ? Theme.primary : (fieldHover.hovered ? Theme.outline : Theme.outlineVariant)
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

        HoverHandler { id: fieldHover; enabled: dropdown.enabled }

        MouseArea {
            anchors.fill: parent
            enabled: dropdown.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: dropdown.open = !dropdown.open
        }
    }

    // Floating Popup Card
    Popup {
        id: popup
        visible: dropdown.open
        onVisibleChanged: if (!visible) dropdown.open = false
        y: dropdown.height + 4
        width: dropdown.width
        height: Math.min(230, Math.max(76, list.contentHeight + (searchBox.visible ? 48 : 12)))
        padding: 6
        modal: true
        dim: false
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        background: Rectangle {
            radius: Theme.radiusMd
            color: Theme.cardColor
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
                    width: list.width - 6
                    height: 36
                    radius: Theme.radiusSm
                    color: itemHover.hovered
                        ? Theme.surfaceContainerHighest
                        : (String(modelData) === dropdown.currentValue ? Theme.primaryContainer : "transparent")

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

                    HoverHandler { id: itemHover }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            dropdown.currentValue = String(modelData)
                            dropdown.selected(String(modelData))
                            dropdown.open = false
                        }
                    }
                }
            }
        }
    }
}
