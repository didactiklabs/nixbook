import qs.modules.common.widgets
import qs.modules.common
import qs.services
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

RowLayout {
    id: root
    // Learning Japanese: what this says, in the Settings window's reading
    // strip while hovered (Translation.hover).
    onHoveredChanged: Translation.hover(root.text, root.hovered)
    // A StyledToolTip inside shows while this is hovered (without a
    // `hovered` it took the row for always hovered: stuck on screen).
    readonly property alias hovered: rowHover.hovered
    HoverHandler {
        id: rowHover
    }

    property string text: ""
    property string description: ""
    property string buttonIcon: ""
    property var model: []
    property string textRole: "displayName"
    property var currentValue: undefined

    property real fieldWidth: 120
    FontMetrics {
        id: optionMetrics
        font: Qt.font({ family: Appearance.font.family.main, pixelSize: Appearance.font.pixelSize.small })
    }
    readonly property real widestOption: Array.from(root.model ?? []).slice(0, 300)
        .reduce((w, o) => Math.max(w, optionMetrics.advanceWidth(String(o?.[root.textRole] ?? "")) + (o?.icon ? 28 : 0)), 0)
    property string configKey: ""
    readonly property bool nixManaged: configKey !== "" && NixManaged.isPinned(configKey)
    // Settings menu "Editable only" filter: locked settings drop out of the
    // list (containers hide once empty, see NixManaged.allFiltered).
    readonly property bool filteredOut: nixManaged && NixManaged.hideLocked
    // Set `shown` (not `visible`) to hide this conditionally from a page: an
    // instance's `visible:` would replace the filter binding below.
    property bool shown: true
    visible: root.shown && !root.filteredOut
    // Pinned by Nix: locked regardless of what the usage site binds to
    // `enabled` (NixManaged also reverts any write to a pinned key).
    Binding on enabled {
        when: root.nixManaged
        value: false
    }

    property alias comboBox: comboBox

    signal selected(var newValue)

    spacing: 10
    Layout.leftMargin: 8
    Layout.rightMargin: 8

    OptionalMaterialSymbol {
        icon: root.buttonIcon
        iconSize: Appearance.font.pixelSize.larger
        opacity: root.enabled ? 1 : 0.4
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        StyledText {
            Layout.fillWidth: true
            text: root.text
            color: Appearance.colors.colOnSecondaryContainer
            opacity: root.enabled ? 1 : 0.4
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.description.length > 0
            text: root.description
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            wrapMode: Text.Wrap
            opacity: root.enabled ? 1 : 0.4
        }
    }

    NixManagedBadge { pinned: root.nixManaged; configKey: root.configKey; label: root.text }
    StyledComboBox {
        id: comboBox
        // Its own width, not a share of the row's: two of them line up.
        Layout.fillWidth: false
        // As wide as its longest option, fieldWidth at least.
        Layout.preferredWidth: Math.max(root.fieldWidth, Math.min(340, root.widestOption + 72))
        Layout.alignment: Qt.AlignVCenter
        enabled: root.enabled
        textRole: root.textRole
        model: root.model

        currentIndex: {
            const index = root.model.findIndex(item => item.value === root.currentValue);
            return index !== -1 ? index : 0;
        }

        onActivated: index => {
            root.selected(comboBox.model[index].value);
        }
    }
}