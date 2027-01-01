import QtQuick
import qs.modules.common
import qs.services

// Beside a setting: a lock when it is set in Nix; else, once changed from its
// built-in default, a way back to it (with `configKey`; `label` names it).
MaterialSymbol {
    id: root
    property bool pinned: false
    property string configKey: ""
    property string label: ""
    readonly property bool changed: !root.pinned && root.configKey !== "" && ConfigDefaults.changed(root.configKey)
    visible: root.pinned || root.changed
    text: root.pinned ? "lock" : "undo"
    fill: 0
    iconSize: root.pinned ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.normal
    color: root.pinned ? Appearance.m3colors.m3error
        : resetMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext

    MouseArea {
        id: resetMouse
        anchors.fill: parent
        anchors.margins: -6
        enabled: root.changed
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ConfigDefaults.reset(root.configKey, root.label)
    }
    StyledToolTip {
        text: root.pinned ? Translation.tr("Set in Nix") : root.changed
            ? Translation.tr("Changed. Click to go back to the default: %1").arg(ConfigDefaults.text(root.configKey)) : ""
        extraVisibleCondition: resetMouse.containsMouse
    }
}
