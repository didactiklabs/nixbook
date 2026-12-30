import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// "Deleted · Undo" (services/Undo.qml), at the bottom of the screen in use:
// built at the first one, it takes no key and no click outside its pill.
Scope {
    id: root
    property bool everShown: false
    Connections {
        target: Undo
        function onCurrentChanged() {
            if (Undo.current) root.everShown = true;
        }
    }

    LazyLoader {
        active: root.everShown
        component: PanelWindow {
            id: window
            readonly property bool open: Undo.current !== null && !GlobalStates.screenLocked && !MakeWay.capture
            property string text: ""
            function follow() {
                if (Undo.current) window.text = Undo.current.text;
            }
            Connections {
                target: Undo
                function onCurrentChanged() { window.follow() }
            }
            Component.onCompleted: window.follow()

            screen: Quickshell.screens.find(s => s.name === WM.focusedMonitor?.name) ?? Quickshell.screens[0]
            color: "transparent"
            anchors.bottom: true
            // Above the dock, or the tray of widgets.
            margins.bottom: GlobalStates.desktopWidgetsGallery ? 250 : (Config.options.dock.enable ? Config.options.dock.height : 0) + 20
            implicitWidth: pill.width + 40
            implicitHeight: pill.height + 40
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:undo"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            property Region noInput: Region {}
            property Region pillInput: Region { item: pill }
            mask: window.open && !MakeWay.active ? window.pillInput : window.noInput

            StyledRectangularShadow {
                target: pill
                rim: false
                opacity: pill.opacity
                visible: pill.visible
            }
            Rectangle {
                id: pill
                anchors.horizontalCenter: parent.horizontalCenter
                y: 20 + (window.open || Appearance.still ? 0 : 14)
                Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                width: Math.min(560, row.implicitWidth + 32)
                height: 46
                radius: Math.min(height / 2, Appearance.rounding.full)
                color: Appearance.m3colors.m3inverseSurface
                opacity: window.open ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    enabled: !MakeWay.capture
                    NumberAnimation { duration: window.open ? 160 : 110 }
                }
                HoverHandler {
                    onHoveredChanged: Undo.hovered = hovered && window.open
                }
                RowLayout {
                    id: row
                    anchors { fill: parent; leftMargin: 18; rightMargin: 8 }
                    spacing: 12
                    StyledText {
                        Layout.fillWidth: true
                        text: window.text
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Appearance.m3colors.m3inverseOnSurface
                    }
                    RippleButton {
                        implicitHeight: 32
                        implicitWidth: undoLabel.implicitWidth + 24
                        buttonRadius: Appearance.rounding.full
                        colBackgroundHover: Qt.alpha(Appearance.m3colors.m3inversePrimary, 0.16)
                        colRipple: Qt.alpha(Appearance.m3colors.m3inversePrimary, 0.28)
                        onClicked: Undo.take()
                        contentItem: StyledText {
                            id: undoLabel
                            horizontalAlignment: Text.AlignHCenter
                            text: Translation.tr("Undo")
                            font.weight: Font.DemiBold
                            color: Appearance.m3colors.m3inversePrimary
                        }
                    }
                }
            }
        }
    }
}
