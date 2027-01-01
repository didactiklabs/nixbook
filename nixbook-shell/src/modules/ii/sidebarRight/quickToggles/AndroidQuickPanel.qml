import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

import qs.modules.ii.sidebarRight.quickToggles.androidStyle

AbstractQuickPanel {
    id: root
    property bool editMode: false
    // Folded: the first row only, icons alone (their name on hover).
    property bool folded: false
    readonly property bool iconsOnly: root.folded && !root.editMode
    Layout.fillWidth: true
    color: "transparent" // the tiles are the cards

    visible: root.editMode || root.toggles.length > 0

    implicitHeight: (editMode ? contentItem.implicitHeight : usedRows.implicitHeight) + root.padding * 2
    Behavior on implicitHeight {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }
    property real spacing: 6
    property real padding: 0
    readonly property real baseCellWidth: {
        const availableWidth = root.width - (root.padding * 2) - (root.spacing * (root.columns))
        return availableWidth / root.columns
    }
    readonly property real baseCellHeight: 56

    readonly property list<string> availableToggleTypes: ["network", "bluetooth", "idleInhibitor", "easyEffects", "nightLight", "darkMode", "cloudflareWarp", "screenSnip", "colorPicker", "onScreenKeyboard", "mic", "audio", "notifications", "powerProfile","echoCancel", "widgetsPeek", "airplaneMode", "vpn", "phone", "updates"]
    readonly property int columns: root.iconsOnly ? Math.max(5, Config.options.sidebar.quickToggles.android.columns) : Config.options.sidebar.quickToggles.android.columns
    readonly property list<var> toggles: {
        if (!Config.ready) return []
        const all = Config.options.sidebar.quickToggles.android.toggles
        const raw = root.iconsOnly ? all.map(t => t ? Object.assign({}, t, { size: 1 }) : t) : all
        // Drop toggles that no longer exist (e.g. from an older config)
        // nor those of what this computer hasn't (but while editing).
        const missing = root.editMode ? [] : [VpnState.tsAvailable || VpnState.nbAvailable ? "" : "vpn", KdeConnect.available ? "" : "phone", UpdateState.repoUrl !== "" ? "" : "updates"]
        return raw.filter(t => !t || root.availableToggleTypes.includes(t.type) && !missing.includes(t.type))
    }
    readonly property list<var> toggleRows: root.editMode ? toggleRowsForList(toggles)
        : filledRows(toggleRowsForList(toggles)).slice(0, root.folded ? 1 : undefined)
    readonly property list<var> unusedToggles: {
        const types = availableToggleTypes.filter(type => !toggles.some(toggle => (toggle && toggle.type === type)))
        return types.map(type => { return { type: type, size: 1 } })
    }
    readonly property list<var> unusedToggleRows: toggleRowsForList(unusedToggles)

    property alias dropIndicator: dropIndicator

    // A row short of tiles (the last one) is filled: its tiles share what is
    // left, the last ones first (not while editing: the sizes are the user's).
    function filledRows(rows) {
        return rows.map(row => {
            let left = root.columns - row.reduce((n, t) => n + t.size, 0);
            if (left <= 0) return row;
            const wide = row.map(t => Object.assign({}, t));
            for (let i = wide.length - 1; left > 0; i = i > 0 ? i - 1 : wide.length - 1, left--) wide[i].size++;
            return wide;
        });
    }
    function toggleRowsForList(togglesList) {
        var rows = [];
        var row = [];
        var totalSize = 0;
        for (var i = 0; i < togglesList.length; i++) {
            if (!togglesList[i]) continue;
            if (totalSize + togglesList[i].size > columns) {
                rows.push(row);
                row = [];
                totalSize = 0;
            }
            row.push(togglesList[i]);
            totalSize += togglesList[i].size;
        }
        if (row.length > 0) rows.push(row);
        return rows;
    }

    Column {
        id: contentItem
        anchors {
            fill: parent
            margins: root.padding
        }
        spacing: 12

        // How it is edited, said where it is.
        StyledText {
            visible: root.editMode
            width: parent.width
            wrapMode: Text.Wrap
            text: Translation.tr("Click a tile to add or remove it, right click for its size, scroll on it or drag it to move it. Escape when done.")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }

        Column {
            id: usedRows
            spacing: root.spacing

            Repeater {
                id: usedRowsRepeater
                model: ScriptModel {
                    values: Array(root.toggleRows.length)
                }
                delegate: ButtonGroup {
                    id: toggleRow
                    required property int index
                    property var modelData: root.toggleRows[index]
                    property int startingIndex: {
                        const rows = root.toggleRows;
                        let sum = 0;
                        for (let i = 0; i < index; i++) sum += rows[i].length;
                        return sum;
                    }
                    spacing: root.spacing

                    Repeater {
                        model: ScriptModel {
                            values: toggleRow?.modelData ?? []
                            objectProp: "type"
                        }
                        delegate: AndroidToggleDelegateChooser {
                            startingIndex: toggleRow.startingIndex
                            editMode: root.editMode
                            gridRef: usedRows
                            dropIndicatorRef: dropIndicator
                            isUnused: false
                            baseCellWidth: root.baseCellWidth
                            baseCellHeight: root.baseCellHeight
                            spacing: root.spacing
                            onOpenAudioOutputDialog: root.openAudioOutputDialog()
                            onOpenAudioInputDialog: root.openAudioInputDialog()
                            onOpenBluetoothDialog: root.openBluetoothDialog()
                            onOpenNightLightDialog: root.openNightLightDialog()
                            onOpenWifiDialog: root.openWifiDialog()
                            onOpenDndDialog: root.openDndDialog()
                        }
                    }
                }
            }

            Rectangle {
                id: dropIndicator
                visible: false
                z: 99
                width: 3
                radius: 2
                color: Appearance.colors.colPrimary

                Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: -4
                    width: 8; height: 8; radius: 4
                    color: Appearance.colors.colPrimary
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -4
                    width: 8; height: 8; radius: 4
                    color: Appearance.colors.colPrimary
                }
            }
        }

        FadeLoader {
            shown: root.editMode
            anchors {
                left: parent.left
                right: parent.right
                leftMargin: root.baseCellHeight / 2
                rightMargin: root.baseCellHeight / 2
            }
            sourceComponent: Rectangle {
                implicitHeight: 1
                color: Appearance.colors.colOutlineVariant
            }
        }

        FadeLoader {
            shown: root.editMode
            sourceComponent: Column {
                id: unusedRows
                spacing: root.spacing

                Repeater {
                    model: ScriptModel {
                        values: Array(root.unusedToggleRows.length)
                    }
                    delegate: ButtonGroup {
                        id: unusedToggleRow
                        required property int index
                        property var modelData: root.unusedToggleRows[index]
                        spacing: root.spacing

                        Repeater {
                            model: ScriptModel {
                                values: unusedToggleRow?.modelData ?? []
                                objectProp: "type"
                            }
                            delegate: AndroidToggleDelegateChooser {
                                startingIndex: -1
                                editMode: root.editMode
                                isUnused: true
                                baseCellWidth: root.baseCellWidth
                                baseCellHeight: root.baseCellHeight
                                spacing: root.spacing
                            }
                        }
                    }
                }
            }
        }

        ConfigSpinBox {
            visible: root.editMode
            width: parent.width 
            enabled: Config.options.sidebar.quickToggles.style === "android"
            icon: "add_column_left"
            text: Translation.tr("Columns")
            value: Config.options.sidebar.quickToggles.android.columns
            from: 1
            to: 8
            stepSize: 1
            onValueChanged: {
                Config.options.sidebar.quickToggles.android.columns = value;
            }
        }
    }
}