// ╭──────────────────────────────────────────────────────────────────────────╮
// │                                                                          │
// │   S E R V E R S   P A N E L                                              │
// │   development servers · a row per port, opened, copied or stopped        │
// │                                                                          │
// │   github.com/andreumassanet/impasto                                      │
// │                                                                          │
// ╰──────────────────────────────────────────────────────────────────────────╯

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell

import "../../theme"
import "../../services"
import "../../components"

// A row per listening port: the project it was started in, what runs it and
// for how long, the port, and whether more than this machine can reach it.
// The row opens the page; its rounds copy the address or stop the server.
ColumnLayout {
    id: root

    signal closed()
    // Asked for by the Images tab: the island opens the run form.
    signal runRequested(string image)

    // The island's Servers panel shows every row; the Docker panel the same
    // list without the native servers.
    property bool containersOnly: false

    spacing: 14

    Component.onCompleted: {
        ServersService.subscribe()
        if (root.containersOnly)
            ServersService.dockerOpen = true
    }

    Component.onDestruction: {
        ServersService.release()
        if (root.containersOnly)
            ServersService.dockerOpen = false
    }

    readonly property var glyphs: ({
        node: "󰎙", deno: "󰛦", python: "󰌠", rust: "󱘗", go: "󰟓",
        ruby: "󰴭", php: "󰌟", java: "󰬷", docker: "\ue7b0",
        image: "󰋩", volume: "󰋊", other: "󰒋"
    })

    // The line under the list: every row in the Servers panel, Docker only in
    // the Docker panel.
    readonly property string status: {
        if (ServersService.error !== "")
            return ServersService.error
        if (root.containersOnly) {
            if (ServersService.dockerTab === "images")
                return `${ServersService.images.length} ${Tr.t("images")}`
            if (ServersService.dockerTab === "volumes")
                return `${ServersService.volumes.length} ${Tr.t("volumes")}`
            if (ServersService.containers.length === 0)
                return Tr.t("No containers")
            return `${ServersService.dockerListening} ${Tr.t("listening")}`
                + (ServersService.stopped > 0
                    ? ` · ${ServersService.stopped} ${Tr.t("stopped")}` : "")
                + (ServersService.containersExposed > 0
                    ? ` · ${ServersService.containersExposed} ${Tr.t("open to the network")}` : "")
        }
        if (ServersService.servers.length === 0)
            return Tr.t("None listening")
        return `${ServersService.listening} ${Tr.t("listening")}`
            + (ServersService.stopped > 0
                ? ` · ${ServersService.stopped} ${Tr.t("stopped")}` : "")
            + (ServersService.exposed > 0
                ? ` · ${ServersService.exposed} ${Tr.t("open to the network")}` : "")
    }

    // A round answer: its glyph, lit under the pointer.
    component Round: Rectangle {
        id: round

        property string glyph: ""
        property bool danger: false
        property bool live: true
        signal pressed()

        implicitWidth: 34
        implicitHeight: 34
        radius: width / 2
        opacity: round.live ? 1 : 0.35
        color: press.containsMouse && round.live ? Theme.islandSurfaceHover : Theme.island

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }

        Text {
            anchors.centerIn: parent
            text: round.glyph
            font.family: Theme.fontMono
            font.pixelSize: 15
            color: round.danger ? Theme.indicatorBad : Theme.text
        }

        MouseArea {
            id: press

            anchors.fill: parent
            enabled: round.live
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: round.pressed()
        }
    }

    // ── TABS ────────────────────────────────────────────────────────────────
    //
    // The Docker panel's three lists; the Servers panel has none.

    SegmentedControl {
        visible: root.containersOnly
        Layout.fillWidth: true
        stretch: true
        labelled: true
        current: ServersService.dockerTab
        options: [
            { id: "containers", label: `${Tr.t("Containers")} · ${ServersService.containers.length}`, icon: "󰏗" },
            { id: "images", label: `${Tr.t("Images")} · ${ServersService.images.length}`, icon: "󰋩" },
            { id: "volumes", label: `${Tr.t("Volumes")} · ${ServersService.volumes.length}`, icon: "󰋊" }
        ]
        onSelected: id => ServersService.dockerTab = id
    }

    // ── SERVERS ─────────────────────────────────────────────────────────────

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: !root.containersOnly || ServersService.dockerTab === "containers"

        Text {
            anchors.centerIn: parent
            visible: ServersService.loaded && (root.containersOnly
                ? ServersService.containers.length === 0
                : ServersService.servers.length === 0)
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.containersOnly
                ? Tr.t("No containers. Start one with docker run or Compose.")
                : Tr.t("Start a server inside a project, or a container, and its port appears here.")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeRegular
            color: Theme.textMuted
        }

        ListView {
            id: serverList

            anchors.fill: parent
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds

            // By key, so a row outlives the list being read again.
            model: ScriptModel {
                values: root.containersOnly
                    ? ServersService.visibleContainers : ServersService.visibleServers
                objectProp: "key"
            }

            delegate: Rectangle {
                id: server

                required property var modelData

                readonly property bool busy: ServersService.busy === server.modelData.key
                readonly property bool running: server.modelData.running
                readonly property var ports: server.modelData.ports ?? []
                readonly property bool openable: running && ports.length > 0
                // A Compose project's application row, with the services
                // inside it folded under it.
                readonly property bool child: (server.modelData.depth ?? 0) > 0
                readonly property int children: server.modelData.children ?? 0
                readonly property bool grouped: server.modelData.main === true
                    && server.children > 0
                readonly property bool collapsed: server.grouped
                    && ServersService.isCollapsed(server.modelData.parent)
                readonly property int indent: server.child || server.grouped ? 12 : 0

                width: serverList.width
                height: ServersService.rowHeight
                radius: 20
                color: open.containsMouse ? Theme.islandSurfaceHover : Theme.islandSurface
                opacity: server.busy ? 0.5 : server.running ? 1 : 0.82

                Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                MouseArea {
                    id: open

                    anchors.fill: parent
                    enabled: server.openable
                    hoverEnabled: true
                    cursorShape: server.openable ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        ServersService.open(server.ports[0])
                        root.closed()
                    }
                }

                // The fold: a chevron on the application row, a branch on the
                // services inside it.
                Text {
                    x: 4
                    width: 14
                    anchors.verticalCenter: parent.verticalCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: server.grouped
                        ? (server.collapsed ? "▸" : "▾")
                        : server.child ? "└" : ""
                    font.family: Theme.fontMono
                    font.pixelSize: server.child ? 13 : 11
                    color: server.grouped ? Theme.text : Theme.textMuted
                    opacity: server.child ? 0.55 : 1
                }

                MouseArea {
                    x: 0
                    width: 24
                    height: parent.height
                    visible: server.grouped
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ServersService.toggleCollapsed(server.modelData.parent)
                }

                Rectangle {
                    x: 12 + server.indent
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    height: 52
                    radius: 15
                    color: Theme.island

                    Text {
                        anchors.centerIn: parent
                        text: root.glyphs[server.modelData.kind] ?? root.glyphs.other
                        font.family: Theme.fontMono
                        font.pixelSize: 26
                        color: Theme.text
                    }
                }

                Column {
                    x: 78 + server.indent
                    anchors.verticalCenter: parent.verticalCenter
                    width: 230 - server.indent
                    spacing: 3

                    Row {
                        width: parent.width
                        spacing: 6

                        Rectangle {
                            id: mainBadge

                            visible: server.grouped
                            implicitWidth: mainLabel.implicitWidth + 12
                            implicitHeight: 16
                            radius: 8
                            color: Theme.island
                            border.color: Theme.islandBorder
                            border.width: 1

                            Text {
                                id: mainLabel

                                anchors.centerIn: parent
                                text: Tr.t("MAIN")
                                font.family: Theme.fontMono
                                font.pixelSize: 9
                                font.weight: Font.Bold
                                color: Theme.textMuted
                            }
                        }

                        Text {
                            width: parent.width - (mainBadge.visible
                                ? mainBadge.width + parent.spacing : 0)
                            elide: Text.ElideRight
                            text: server.child && (server.modelData.service ?? "") !== ""
                                ? server.modelData.service : server.modelData.project
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeMedium
                            font.weight: Font.Bold
                            color: Theme.text
                        }
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: server.busy
                            ? Tr.t(server.running ? "Stopping" : "Starting")
                            : [server.modelData.runner,
                               server.modelData.since
                                   || ServersService.uptime(server.modelData.started),
                               server.collapsed
                                   ? `${server.children} ${Tr.t("inside")}` : ""]
                                .filter(part => part !== "").join(" · ")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.textMuted
                    }
                }

                Column {
                    x: 320
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        width: 150
                        elide: Text.ElideRight
                        text: server.ports.length > 0
                            ? server.ports.map(port => `:${port}`).join("  ")
                            : "—"
                        font.family: Theme.fontMono
                        font.pixelSize: server.ports.length > 1 ? 16 : 22
                        font.weight: Font.Bold
                        color: server.running ? Theme.accent : Theme.textMuted
                    }

                    Text {
                        visible: server.running && server.ports.length > 0
                        text: Tr.t(server.modelData.network ? "the network too" : "this machine")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLabel
                        color: server.modelData.network ? Theme.indicatorWarn : Theme.textMuted
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Round {
                        visible: server.running
                        glyph: "󰖟"
                        live: !server.busy && server.openable
                        onPressed: {
                            ServersService.open(server.ports[0])
                            root.closed()
                        }
                    }

                    Round {
                        visible: server.running
                        glyph: "󰆏"
                        live: !server.busy && server.openable
                        onPressed: {
                            ServersService.copy(server.ports[0])
                            OsdService.requested("󰆏", ServersService.url(server.ports[0]), -1)
                        }
                    }

                    Round {
                        visible: server.running
                        glyph: "󰓛"
                        danger: true
                        live: !server.busy
                        onPressed: server.modelData.kind === "docker"
                            ? ServersService.stopContainer(server.modelData.container,
                                                           server.modelData.key)
                            : ServersService.stop(server.modelData.pid,
                                                  server.modelData.port,
                                                  server.modelData.key)
                    }

                    // A stopped container starts again, and a Compose one
                    // brings its project with it.
                    Round {
                        visible: !server.running
                        glyph: "󰐊"
                        live: !server.busy
                        onPressed: ServersService.startContainer(
                            server.modelData.container, server.modelData.key)
                    }
                }
            }
        }
    }

    // ── IMAGES ──────────────────────────────────────────────────────────────

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.containersOnly && ServersService.dockerTab === "images"

        Text {
            anchors.centerIn: parent
            visible: ServersService.imagesLoaded && ServersService.images.length === 0
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: Tr.t("No images.")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeRegular
            color: Theme.textMuted
        }

        ListView {
            id: imageList

            anchors.fill: parent
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds

            model: ScriptModel {
                values: ServersService.images
                objectProp: "key"
            }

            delegate: Rectangle {
                id: image

                required property var modelData

                width: imageList.width
                height: ServersService.rowHeight
                radius: 20
                color: imageHover.containsMouse ? Theme.islandSurfaceHover : Theme.islandSurface

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                MouseArea {
                    id: imageHover
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Rectangle {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    height: 52
                    radius: 15
                    color: Theme.island

                    Text {
                        anchors.centerIn: parent
                        text: root.glyphs.image
                        font.family: Theme.fontMono
                        font.pixelSize: 26
                        color: Theme.text
                    }
                }

                Column {
                    x: 78
                    anchors.verticalCenter: parent.verticalCenter
                    width: 300
                    spacing: 3

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: image.modelData.reference
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.text
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: [image.modelData.id, image.modelData.size,
                               image.modelData.created,
                               image.modelData.containers > 0
                                   ? `${image.modelData.containers} ${Tr.t("containers")}` : ""]
                                .filter(part => part !== "").join(" · ")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.textMuted
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Round {
                        glyph: "󰆏"
                        onPressed: {
                            ServersService.copyText(image.modelData.reference)
                            OsdService.requested("󰆏", image.modelData.reference, -1)
                        }
                    }

                    Round {
                        glyph: "󰐊"
                        onPressed: root.runRequested(image.modelData.reference)
                    }
                }
            }
        }
    }

    // ── VOLUMES ─────────────────────────────────────────────────────────────

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.containersOnly && ServersService.dockerTab === "volumes"

        Text {
            anchors.centerIn: parent
            visible: ServersService.volumesLoaded && ServersService.volumes.length === 0
            width: parent.width * 0.8
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: Tr.t("No volumes.")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeRegular
            color: Theme.textMuted
        }

        ListView {
            id: volumeList

            anchors.fill: parent
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds

            model: ScriptModel {
                values: ServersService.volumes
                objectProp: "key"
            }

            delegate: Rectangle {
                id: volume

                required property var modelData

                width: volumeList.width
                height: ServersService.rowHeight
                radius: 20
                color: volumeHover.containsMouse ? Theme.islandSurfaceHover : Theme.islandSurface

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }

                MouseArea {
                    id: volumeHover
                    anchors.fill: parent
                    hoverEnabled: true
                }

                Rectangle {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    height: 52
                    radius: 15
                    color: Theme.island

                    Text {
                        anchors.centerIn: parent
                        text: root.glyphs.volume
                        font.family: Theme.fontMono
                        font.pixelSize: 26
                        color: Theme.text
                    }
                }

                Column {
                    x: 78
                    anchors.verticalCenter: parent.verticalCenter
                    width: 380
                    spacing: 3

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: volume.modelData.name
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.Bold
                        color: Theme.text
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: [volume.modelData.driver,
                               volume.modelData.project,
                               volume.modelData.mountpoint]
                                .filter(part => part !== "").join(" · ")
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.textMuted
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Round {
                        glyph: "󰆏"
                        onPressed: {
                            const path = volume.modelData.mountpoint !== ""
                                ? volume.modelData.mountpoint : volume.modelData.name
                            ServersService.copyText(path)
                            OsdService.requested("󰆏", path, -1)
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Theme.borderIn(QsWindow.window)
    }

    // ── STATUS LINE ─────────────────────────────────────────────────────────

    Text {
        Layout.fillWidth: true
        Layout.preferredHeight: 20
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: root.status
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: ServersService.error !== "" ? Theme.indicatorBad : Theme.textMuted
    }
}
