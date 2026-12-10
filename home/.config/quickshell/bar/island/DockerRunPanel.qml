// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   D O C K E R   R U N   P A N E L                                        │
// │   run an image · name, ports, environment and command                    │
// │                                                                          │
// │   github.com/andreumassanet/impasto                                      │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../../theme"
import "../../services"
import "../../components"

// The Images tab's play opens this: a small form for `docker run -d`, with
// the image read from the row. The command is assembled in `servers.py`, so
// nothing here reaches a shell.
ColumnLayout {
    id: root

    signal closed()
    signal started()

    spacing: 14

    readonly property string target: ServersService.runTarget

    Component.onCompleted: {
        ServersService.inspectImage(root.target)
        nameField.forceActiveFocus()
    }

    Connections {
        target: ServersService

        function onImageStarted(): void {
            root.started()
        }
    }

    function submit(): void {
        ServersService.startImage({
            image: root.target,
            name: nameField.text,
            ports: portsField.text,
            env: envField.text,
            command: commandField.text
        })
    }

    // ── TITLE ───────────────────────────────────────────────────────────────

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        Text {
            text: root.glyphs.image
            font.family: Theme.fontMono
            font.pixelSize: 20
            color: Theme.accent
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.target
            font.family: Theme.fontMono
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Bold
            color: Theme.text
        }

        PillButton {
            text: Tr.t("Cancel")
            onClicked: root.closed()
        }
    }

    // ── FIELDS ──────────────────────────────────────────────────────────────

    component Field: ColumnLayout {
        id: field

        property string label: ""
        property string placeholder: ""
        property alias text: input.text

        Layout.fillWidth: true
        spacing: 4

        Text {
            text: field.label
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.textMuted
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: Theme.radiusSmall
            color: Theme.island
            border.color: input.activeFocus ? Theme.accent : Theme.borderIn(QsWindow.window)
            border.width: 1

            TextInput {
                id: input

                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeRegular
                color: Theme.text
                clip: true
                selectByMouse: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                onAccepted: root.submit()

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text === ""
                    text: field.placeholder
                    font: input.font
                    color: Theme.textMuted
                }
            }
        }
    }

    Field {
        id: nameField
        label: Tr.t("Name · empty for an automatic one")
        placeholder: Tr.t("impasto-app")
    }

    Field {
        id: portsField
        label: Tr.t("Ports · host:container, comma separated, empty for none")
        placeholder: ServersService.runPortsHint.length > 0
            ? ServersService.runPortsHint.join(", ") : "3000 or 8080:3000"
    }

    Field {
        id: envField
        label: Tr.t("Environment · KEY=value, semicolon separated, empty for none")
        placeholder: "NODE_ENV=production; APP_URL=http://localhost:3000"
    }

    Field {
        id: commandField
        label: Tr.t("Command · overrides the image's, empty for its own")
        placeholder: Tr.t("sleep 60")
    }

    // ── STATUS AND RUN ──────────────────────────────────────────────────────

    Text {
        Layout.fillWidth: true
        visible: ServersService.runError !== ""
        text: ServersService.runError
        wrapMode: Text.WordWrap
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.indicatorBad
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Item { Layout.fillWidth: true }

        PillButton {
            text: ServersService.runningImage ? Tr.t("Running…") : Tr.t("Run")
            active: true
            enabled: !ServersService.runningImage && root.target !== ""
            onClicked: root.submit()
        }
    }

    readonly property var glyphs: ({ image: "󰋩" })
}
