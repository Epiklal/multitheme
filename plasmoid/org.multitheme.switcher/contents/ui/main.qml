import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // Das Skript liegt im Widget-Paket selbst – keine separate Installation nötig
    readonly property string tool: "python3 " + quote(decodeURIComponent(
        Qt.resolvedUrl("../code/multitheme").toString().replace(/^file:\/\//, "")))

    property var worlds: []
    property string activeWorld: ""
    property string busyText: ""

    Plasmoid.icon: "preferences-desktop-theme-global"
    toolTipMainText: "Multitheme"
    toolTipSubText: activeWorld ? i18n("Active world: %1", activeWorld) : i18n("No world created yet")

    function quote(s) {
        return "'" + s.replace(/'/g, "'\\''") + "'"
    }

    // ---- Befehle ausführen ------------------------------------------------

    property var callbacks: ({})

    P5Support.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            const cb = root.callbacks[source]
            delete root.callbacks[source]
            disconnectSource(source)
            if (cb) {
                cb(data["exit code"], data["stdout"], data["stderr"])
            }
        }
    }

    function exec(cmd, cb) {
        // Gleiche Befehle direkt hintereinander würden sonst zusammengelegt
        const source = cmd + " #" + Date.now() + Math.random()
        callbacks[source] = cb || null
        executable.connectSource(source)
    }

    // Wechseln/Anlegen startet die Plasma-Shell neu – und damit auch dieses
    // Widget. Darum außerhalb der Shell laufen lassen.
    function detached(args, text) {
        busyText = text
        const cmd = tool + " " + args
        // Ohne systemd-Benutzersitzung reicht eine eigene Sitzung
        exec("systemd-run --user --collect --quiet " + cmd + " || setsid -f " + cmd + " >/dev/null 2>&1",
             () => busyWatch.restart())
    }

    // Klappt der Wechsel, startet die Shell neu und das Widget mit ihr. Bricht er
    // vorher ab (Welt fehlt, schon ein Wechsel aktiv, …), passiert das nie – also
    // nachsehen, ob noch einer läuft, und sonst wieder freigeben.
    Timer {
        id: busyWatch
        interval: 1500
        repeat: true
        property int idle: 0
        onRunningChanged: if (running) idle = 0
        onTriggered: root.exec(root.tool + " running", (code) => {
            if (!root.busyText) {
                busyWatch.stop()
            } else if (code === 0) {
                busyWatch.idle = 0
            } else if (++busyWatch.idle >= 2) {
                // Zweimal hintereinander nichts – auch ein träger Start ist dann durch
                busyWatch.stop()
                root.busyText = ""
                root.refresh()
            }
        })
    }

    function refresh() {
        exec(tool + " list", (code, out) => {
            const list = []
            let active = ""
            for (const line of out.split("\n")) {
                if (!line.trim()) continue
                const name = line.substring(2)
                if (line.startsWith("* ")) active = name
                list.push(name)
            }
            worlds = list
            activeWorld = active
        })
    }

    function switchTo(name) {
        if (name === activeWorld || busyText) return
        detached("switch " + quote(name), i18n("Switching to “%1” …", name))
    }

    function create(name, fresh) {
        name = name.trim()
        if (!name || busyText) return false
        if (worlds.length === 0) {
            // Erster Start: der jetzige Desktop wird zur ersten Welt. Ohne
            // Shell-Neustart, also direkt ausführen und danach neu laden.
            busyText = i18n("Saving current desktop as “%1” …", name)
            exec(tool + " init " + quote(name), () => {
                busyText = ""
                refresh()
            })
            return true
        }
        detached("new " + quote(name) + (fresh ? " --fresh" : ""), i18n("Creating “%1” …", name))
        return true
    }

    function rename(oldName, newName) {
        newName = newName.trim()
        if (!newName || newName === oldName) return
        exec(tool + " rename " + quote(oldName) + " " + quote(newName), () => refresh())
    }

    Component.onCompleted: refresh()
    onExpandedChanged: if (root.expanded) refresh()

    // ---- Oberfläche -------------------------------------------------------

    fullRepresentation: PlasmaExtras.Representation {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 18
        Layout.preferredHeight: Kirigami.Units.gridUnit * 20
        Layout.minimumWidth: Kirigami.Units.gridUnit * 14
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12

        header: PlasmaExtras.PlasmoidHeading {
            RowLayout {
                anchors.fill: parent
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 1
                    text: i18n("Worlds")
                }
                PlasmaComponents3.ToolButton {
                    icon.name: "view-refresh"
                    onClicked: root.refresh()
                    PlasmaComponents3.ToolTip { text: i18n("Reload") }
                }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: list
                    model: root.worlds
                    clip: true
                    spacing: Kirigami.Units.smallSpacing

                    delegate: PlasmaComponents3.ItemDelegate {
                        id: row
                        required property string modelData
                        readonly property bool active: modelData === root.activeWorld
                        property bool editing: false

                        width: ListView.view.width
                        highlighted: active
                        enabled: !root.busyText
                        onClicked: if (!editing) root.switchTo(modelData)

                        contentItem: RowLayout {
                            spacing: Kirigami.Units.smallSpacing

                            Kirigami.Icon {
                                source: row.active ? "checkmark" : "preferences-desktop-theme-global"
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            }

                            PlasmaComponents3.Label {
                                visible: !row.editing
                                Layout.fillWidth: true
                                text: row.modelData
                                font.bold: row.active
                                elide: Text.ElideRight
                            }

                            PlasmaComponents3.TextField {
                                id: renameField
                                visible: row.editing
                                Layout.fillWidth: true
                                text: row.modelData
                                onAccepted: {
                                    root.rename(row.modelData, text)
                                    row.editing = false
                                }
                                Keys.onEscapePressed: row.editing = false
                            }

                            PlasmaComponents3.ToolButton {
                                icon.name: row.editing ? "dialog-ok-apply" : "edit-rename"
                                onClicked: {
                                    if (row.editing) {
                                        root.rename(row.modelData, renameField.text)
                                        row.editing = false
                                    } else {
                                        renameField.text = row.modelData
                                        row.editing = true
                                        renameField.forceActiveFocus()
                                        renameField.selectAll()
                                    }
                                }
                                PlasmaComponents3.ToolTip { text: row.editing ? i18n("Apply") : i18n("Rename") }
                            }
                        }
                    }

                    PlasmaExtras.PlaceholderMessage {
                        anchors.centerIn: parent
                        width: parent.width - Kirigami.Units.gridUnit * 2
                        visible: list.count === 0
                        iconName: "preferences-desktop-theme-global"
                        text: i18n("No worlds yet")
                        explanation: i18n("Enter a name below – your current desktop becomes the first world.")
                    }
                }
            }

            PlasmaComponents3.Label {
                visible: root.busyText !== ""
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.busyText
                opacity: 0.8
            }

            Kirigami.Separator { Layout.fillWidth: true }

            PlasmaComponents3.TextField {
                id: newName
                Layout.fillWidth: true
                placeholderText: root.worlds.length ? i18n("Name of the new world") : i18n("Name for your current desktop")
                enabled: !root.busyText
                onAccepted: if (root.create(text, false)) text = ""
            }

            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents3.Button {
                    Layout.fillWidth: true
                    icon.name: root.worlds.length ? "edit-copy" : "document-save"
                    text: root.worlds.length ? i18n("Copy") : i18n("Save as first world")
                    enabled: newName.text.trim() !== "" && !root.busyText
                    onClicked: if (root.create(newName.text, false)) newName.text = ""
                    PlasmaComponents3.ToolTip {
                        text: root.worlds.length ? i18n("New world as a copy of the current one") : i18n("Your current desktop becomes your first world")
                    }
                }
                PlasmaComponents3.Button {
                    Layout.fillWidth: true
                    visible: root.worlds.length > 0
                    icon.name: "list-add"
                    text: i18n("Fresh")
                    enabled: newName.text.trim() !== "" && !root.busyText
                    onClicked: if (root.create(newName.text, true)) newName.text = ""
                    PlasmaComponents3.ToolTip { text: i18n("New world with a fresh default Plasma") }
                }
            }
        }
    }
}
