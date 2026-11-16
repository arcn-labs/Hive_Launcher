// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import app.nectar

// Modrinth-style Right-Click Instance Context Menu
Popup {
    id: menu
    property var instanceData: null
    signal playRequested(string id)
    signal toggleFavoriteRequested(string id)
    signal viewInstanceRequested(string id)
    signal duplicateRequested(string id)
    signal openFolderRequested(string id)
    signal copyPathRequested(string path)
    signal editIconRequested(var instanceData)
    signal deleteRequested(string id)

    width: 220
    padding: 0
    modal: true
    dim: false
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    property int menuTransformOrigin: Item.TopLeft

    enter: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"
                from: 0.0
                to: 1.0
                duration: 130
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: menuCard
                property: "scale"
                from: 0.95
                to: 1.0
                duration: 130
                easing.type: Easing.OutCubic
            }
        }
    }

    exit: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"
                from: 1.0
                to: 0.0
                duration: 80
                easing.type: Easing.InQuad
            }
            NumberAnimation {
                target: menuCard
                property: "scale"
                from: 1.0
                to: 0.97
                duration: 80
                easing.type: Easing.InQuad
            }
        }
    }

    function showAt(parentItem, targetItem, mouseX, mouseY) {
        if (parentItem) {
            menu.parent = parentItem
        }
        var pItem = menu.parent
        if (!pItem) return

        var pt = targetItem ? targetItem.mapToItem(pItem, mouseX, mouseY) : Qt.point(mouseX, mouseY)
        var parentW = pItem.width
        var parentH = pItem.height
        var menuW = 220
        var menuH = 310

        var targetX = pt.x
        var targetY = pt.y

        var originY = "Top"
        var originX = "Left"

        // If overflowing bottom of parent, flip upwards
        if (targetY + menuH > parentH - 12) {
            targetY = Math.max(12, pt.y - menuH)
            originY = "Bottom"
        }

        // If overflowing right of parent, flip leftwards
        if (targetX + menuW > parentW - 12) {
            targetX = Math.max(12, parentW - menuW - 12)
            originX = "Right"
        }

        if (originY === "Top" && originX === "Left") menu.menuTransformOrigin = Item.TopLeft
        else if (originY === "Top" && originX === "Right") menu.menuTransformOrigin = Item.TopRight
        else if (originY === "Bottom" && originX === "Left") menu.menuTransformOrigin = Item.BottomLeft
        else if (originY === "Bottom" && originX === "Right") menu.menuTransformOrigin = Item.BottomRight

        if (menu.opened) {
            menu.close()
        }

        menu.x = targetX
        menu.y = targetY
        menu.open()
    }

    background: Item {}

    contentItem: Rectangle {
        id: menuCard
        implicitWidth: 220
        implicitHeight: contentColumn.implicitHeight + 12
        radius: Theme.radiusMd
        color: Theme.surfaceContainerHighest
        border.width: 1
        border.color: Theme.outlineVariant
        transformOrigin: menu.menuTransformOrigin
        scale: 1.0

        // Subtle drop shadow effect via second outer hairline
        Rectangle {
            anchors.fill: parent
            anchors.margins: -1
            radius: parent.radius + 1
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, Theme.dark ? 0.35 : 0.10)
            z: -1
        }

        Column {
            id: contentColumn
            width: parent.width - 12
            x: 6
            y: 6
            spacing: 2

            // 1. Play Action (Highlighted)
            Rectangle {
                width: parent.width
                height: 36
                radius: Theme.radiusSm
                color: playHover.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.play
                        width: 16; height: 16
                        color: Theme.primary
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        font.bold: true
                        size: 13
                        text: qsTr("Play")
                        color: Theme.primary
                    }
                }

                MouseArea {
                    id: playHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData) menu.playRequested(menu.instanceData.id)
                    }
                }
            }

            // 2. Add to Favorites
            Rectangle {
                width: parent.width
                height: 34
                radius: Theme.radiusSm
                color: favHover.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.star
                        width: 16; height: 16
                        color: (menu.instanceData && menu.instanceData.favorite) ? Theme.warning : Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        size: 13
                        text: (menu.instanceData && menu.instanceData.favorite) ? qsTr("Remove favorite") : qsTr("Add to favorites")
                        color: Theme.surfaceContent
                    }
                }

                MouseArea {
                    id: favHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData) menu.toggleFavoriteRequested(menu.instanceData.id)
                    }
                }
            }

            Item {
                width: parent.width
                height: 7
                Divider {
                    anchors.centerIn: parent
                    width: parent.width - 4
                    height: 1
                }
            }

            // 3. View Instance (Opens Detail Page)
            Rectangle {
                width: parent.width
                height: 34
                radius: Theme.radiusSm
                color: viewHover.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.eye
                        width: 16; height: 16
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        size: 13
                        text: qsTr("View instance")
                        color: Theme.surfaceContent
                    }
                }

                MouseArea {
                    id: viewHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData) menu.viewInstanceRequested(menu.instanceData.id)
                    }
                }
            }

            // 4. Duplicate Instance
            Rectangle {
                width: parent.width
                height: 34
                radius: Theme.radiusSm
                color: dupHover.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.copy
                        width: 16; height: 16
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        size: 13
                        text: qsTr("Duplicate instance")
                        color: Theme.surfaceContent
                    }
                }

                MouseArea {
                    id: dupHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData) menu.duplicateRequested(menu.instanceData.id)
                    }
                }
            }

            // 5. Open Folder
            Rectangle {
                width: parent.width
                height: 34
                radius: Theme.radiusSm
                color: folderHover.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.folder
                        width: 16; height: 16
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        size: 13
                        text: qsTr("Open folder")
                        color: Theme.surfaceContent
                    }
                }

                MouseArea {
                    id: folderHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData) menu.openFolderRequested(menu.instanceData.id)
                    }
                }
            }

            // 6. Copy Path
            Rectangle {
                width: parent.width
                height: 34
                radius: Theme.radiusSm
                color: pathHover.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.link
                        width: 16; height: 16
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        size: 13
                        text: qsTr("Copy path")
                        color: Theme.surfaceContent
                    }
                }

                MouseArea {
                    id: pathHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData && menu.instanceData.game_dir) menu.copyPathRequested(menu.instanceData.game_dir)
                    }
                }
            }

            // 7. Edit Icon
            Rectangle {
                width: parent.width
                height: 34
                radius: Theme.radiusSm
                color: editHover.containsMouse ? Theme.surfaceContainerHigh : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.edit
                        width: 16; height: 16
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        size: 13
                        text: qsTr("Edit icon")
                        color: Theme.surfaceContent
                    }

                    Icon {
                        path: Icons.chevronDown
                        rotation: 270
                        width: 12; height: 12
                        color: Theme.surfaceContentVariant
                    }
                }

                MouseArea {
                    id: editHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData) menu.editIconRequested(menu.instanceData)
                    }
                }
            }

            Item {
                width: parent.width
                height: 7
                Divider {
                    anchors.centerIn: parent
                    width: parent.width - 4
                    height: 1
                }
            }

            // 8. Delete Instance
            Rectangle {
                width: parent.width
                height: 34
                radius: Theme.radiusSm
                color: delHover.containsMouse ? Qt.rgba(Theme.error.r, Theme.error.g, Theme.error.b, 0.15) : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10

                    Icon {
                        path: Icons.trash
                        width: 16; height: 16
                        color: Theme.error
                    }

                    Txt {
                        Layout.fillWidth: true
                        role: "body"
                        size: 13
                        text: qsTr("Delete")
                        color: Theme.error
                    }
                }

                MouseArea {
                    id: delHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        menu.close()
                        if (menu.instanceData) menu.deleteRequested(menu.instanceData.id)
                    }
                }
            }
        }
    }
}
