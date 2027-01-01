import qs.modules.common.widgets
import qs.modules.common
import qs.services
import QtQuick
import QtQuick.Layouts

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
    property string icon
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
    property alias value: spinBoxWidget.value
    property alias stepSize: spinBoxWidget.stepSize
    property alias from: spinBoxWidget.from
    property alias to: spinBoxWidget.to
    spacing: 10
    Layout.leftMargin: 8
    Layout.rightMargin: 8

    RowLayout {
        spacing: 10
        OptionalMaterialSymbol {
            icon: root.icon
            opacity: root.enabled ? 1 : 0.4
        }
        StyledText {
            id: labelWidget
            Layout.fillWidth: true
            // Two spin boxes share a row (Battery): a long label (a
            // translation) is cut, not drawn under the next one's field.
            elide: Text.ElideRight
            text: root.text
            color: Appearance.colors.colOnSecondaryContainer
            opacity: root.enabled ? 1 : 0.4
        }
    }

    NixManagedBadge { pinned: root.nixManaged; configKey: root.configKey; label: root.text }
    StyledSpinBox {
        id: spinBoxWidget
        Layout.fillWidth: false
    }
}
