// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Dialogs
import app.hive

// Accounts Page: Manage Minecraft profiles (Microsoft and offline accounts).
Item {
    id: page
    property bool active: true
    property bool showAddSheet: false
    property string addMode: "online" // "online" or "offline"

    visible: active

    property var accountsList: {
        try {
            return JSON.parse(AppController.accountsJson)
        } catch (e) {
            return []
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: column.implicitHeight + Theme.contentPadding * 2
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: column
            readonly property real maxContentWidth: 1000
            width: Math.min(parent.width - Theme.contentPadding * 2, maxContentWidth)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.contentPadding
            spacing: 20

            // Header Row
            Item {
                width: parent.width
                height: Math.max(headerCol.implicitHeight, headerActions.implicitHeight)

                Column {
                    id: headerCol
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Txt {
                        role: "headline"
                        text: qsTr("Accounts")
                    }
                    Txt {
                        role: "bodySmall"
                        muted: true
                        text: qsTr("Manage your Microsoft and Offline Minecraft accounts")
                    }
                }

                Row {
                    id: headerActions
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Button {
                        variant: page.showAddSheet ? "tonal" : "fill"
                        iconPath: page.showAddSheet ? Icons.close : Icons.plus
                        text: page.showAddSheet ? qsTr("Close") : qsTr("Add Account")
                        onClicked: page.showAddSheet = !page.showAddSheet
                    }
                }
            }

            // ============================================================
            // ADD ACCOUNT SECTION (When opened)
            // ============================================================
            Card {
                width: parent.width
                padding: 20
                visible: page.showAddSheet

                ColumnLayout {
                    width: parent.width
                    spacing: 16

                    Txt {
                        role: "title"
                        text: qsTr("Add New Account")
                    }

                    Segmented {
                        value: page.addMode
                        options: [
                            { value: "online", label: qsTr("Microsoft (Online)") },
                            { value: "offline", label: qsTr("Offline Profile") }
                        ]
                        onPicked: function(val) { page.addMode = val }
                    }

                    // Online flow
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        visible: page.addMode === "online"

                        Txt {
                            role: "bodySmall"
                            muted: true
                            text: qsTr("Sign in with your official Microsoft account to access official multiplayer servers and your player skins.")
                            wrapMode: Text.WordWrap
                        }

                        Button {
                            visible: !AppController.deviceAuthPending
                            variant: "fill"
                            text: qsTr("Sign In with Microsoft")
                            iconPath: Icons.openExternal
                            onClicked: {
                                var url = AppController.loginMicrosoft()
                                if (url && url.length > 0) {
                                    Qt.openUrlExternally(url)
                                }
                            }
                        }
                    }

                    // Offline flow
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        visible: page.addMode === "offline"

                        Txt {
                            role: "bodySmall"
                            muted: true
                            text: qsTr("Offline accounts allow you to play singleplayer worlds and offline LAN servers without internet authentication.")
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Avatar {
                                width: 44; height: 44
                                name: offlineInput.text.trim().length > 0 ? offlineInput.text.trim() : "Player"
                                imageSource: offlineInput.text.trim().length > 0
                                    ? "https://minotar.net/helm/" + offlineInput.text.trim() + "/64.png"
                                    : ""
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 42
                                radius: Theme.radiusSm
                                color: Theme.surfaceContainerHighest
                                border.width: offlineInput.activeFocus ? 2 : 1
                                border.color: offlineInput.activeFocus ? Theme.primary : Theme.outlineVariant

                                TextInput {
                                    id: offlineInput
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    font.pixelSize: 14
                                    color: Theme.surfaceContent
                                    selectByMouse: true
                                    verticalAlignment: TextInput.AlignVCenter
                                }
                            }

                            Button {
                                variant: "fill"
                                text: qsTr("Create Profile")
                                iconPath: Icons.check
                                enabled: offlineInput.text.trim().length >= 3
                                onClicked: {
                                    if (offlineInput.text.trim().length >= 3) {
                                        AppController.addOfflineAccount(offlineInput.text.trim())
                                        offlineInput.text = ""
                                        page.showAddSheet = false
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ============================================================
            // ACTIVE DEVICE AUTH PROGRESS CARD (When Microsoft sign-in is pending)
            // ============================================================
            Card {
                width: parent.width
                padding: 20
                visible: AppController.deviceAuthPending && AppController.deviceAuthUserCode.length > 0

                ColumnLayout {
                    width: parent.width
                    spacing: 14

                    RowLayout {
                        spacing: 12
                        Icon {
                            path: Icons.sparkle
                            width: 22; height: 22
                            color: Theme.primary
                        }
                        Txt {
                            role: "title"
                            text: qsTr("Microsoft Sign-In in Progress")
                        }
                    }

                    Txt {
                        role: "body"
                        text: qsTr("Enter this code in your browser at microsoft.com/link:")
                        color: Theme.surfaceContentVariant
                    }

                    CodeDigits {
                        code: AppController.deviceAuthUserCode
                    }

                    Txt {
                        text: AppController.authStatus
                        role: "caption"
                        color: Theme.primary
                    }

                    RowLayout {
                        spacing: 10
                        Button {
                            id: accCopyCodeBtn
                            variant: "tonal"
                            text: accCopyTimer.running ? qsTr("Copied!") : qsTr("Copy Code")
                            iconPath: accCopyTimer.running ? Icons.check : Icons.copy
                            onClicked: {
                                AppController.copyToClipboard(AppController.deviceAuthUserCode)
                                accCopyTimer.restart()
                                AppController.toast(qsTr("Code copied to clipboard!"))
                            }
                            Timer {
                                id: accCopyTimer
                                interval: 2000
                            }
                        }
                        Button {
                            variant: "tonal"
                            text: qsTr("Open Browser")
                            iconPath: Icons.openExternal
                            onClicked: Qt.openUrlExternally(AppController.deviceAuthUrl.length > 0 ? AppController.deviceAuthUrl : "https://microsoft.com/link")
                        }
                        Button {
                            variant: "text"
                            text: qsTr("Cancel")
                            onClicked: AppController.cancelMicrosoftLogin()
                        }
                    }
                }
            }

            // ============================================================
            // REGISTERED ACCOUNTS LIST
            // ============================================================
            Column {
                width: parent.width
                spacing: 10

                Repeater {
                    model: page.accountsList
                    delegate: Card {
                        required property var modelData
                        width: parent.width
                        padding: 16

                        Item {
                            width: parent.width
                            height: Math.max(avatarRow.implicitHeight, actionRow.implicitHeight)

                            Row {
                                id: avatarRow
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 16

                                Avatar {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: modelData.username
                                    imageSource: modelData.avatar
                                    emphasized: modelData.is_active
                                    width: 48; height: 48
                                }

                                Column {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 4

                                    Row {
                                        spacing: 8
                                        Txt {
                                            role: "title"
                                            text: modelData.username
                                        }
                                        Chip {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.kind === "microsoft" ? qsTr("Microsoft") : qsTr("Offline")
                                        }
                                    }

                                    Txt {
                                        role: "bodySmall"
                                        muted: true
                                        text: modelData.is_active ? qsTr("Active Launch Account") : qsTr("Ready to use")
                                    }
                                }
                            }

                            Row {
                                id: actionRow
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Button {
                                    visible: !modelData.is_active
                                    variant: "tonal"
                                    text: qsTr("Select")
                                    onClicked: AppController.selectAccount(modelData.id)
                                }

                                Chip {
                                    visible: modelData.is_active
                                    text: qsTr("Active")
                                    selected: true
                                }

                                IconButton {
                                    iconPath: Icons.trash
                                    label: qsTr("Remove Account")
                                    onClicked: AppController.removeAccount(modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            // Empty state if no accounts
            Card {
                width: parent.width
                padding: 40
                visible: page.accountsList.length === 0 && !AppController.deviceAuthPending

                ColumnLayout {
                    width: parent.width
                    spacing: 12

                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        path: Icons.person
                        width: 48; height: 48
                        color: Theme.surfaceContentVariant
                    }

                    Txt {
                        Layout.alignment: Qt.AlignHCenter
                        role: "title"
                        text: qsTr("No Accounts Added Yet")
                    }

                    Txt {
                        Layout.alignment: Qt.AlignHCenter
                        role: "bodySmall"
                        muted: true
                        text: qsTr("Add a Microsoft or Offline profile to start playing Minecraft.")
                    }

                    Button {
                        Layout.alignment: Qt.AlignHCenter
                        variant: "fill"
                        iconPath: Icons.plus
                        text: qsTr("Add Account")
                        onClicked: page.showAddSheet = true
                    }
                }
            }

            // Discord Rich Presence toggle (OneClient-style, ON by default)
            Card {
                width: parent.width
                padding: 18

                RowLayout {
                    width: parent.width
                    spacing: 14

                    Rectangle {
                        width: 40; height: 40
                        radius: 12
                        color: Qt.rgba(0.345, 0.396, 0.949, 0.16)
                        border.width: 1
                        border.color: Qt.rgba(0.345, 0.396, 0.949, 0.35)

                        Icon {
                            anchors.centerIn: parent
                            width: 20; height: 20
                            path: Icons.globe
                            color: "#7C86FF"
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Txt {
                            role: "body"
                            font.bold: true
                            text: qsTr("Discord Rich Presence")
                        }

                        Txt {
                            role: "bodySmall"
                            muted: true
                            wrapMode: Text.WordWrap
                            text: qsTr("Show your Hive Launcher and Minecraft activity on Discord.")
                        }
                    }

                    Toggle {
                        checked: Preferences.discordRpc
                        onToggled: function(v) {
                            Preferences.discordRpc = v
                            AppController.setDiscordRpcEnabled(v)
                        }
                    }
                }
            }
        }
    }
}
