pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * The party's reactions (services/Party.qml), rising on the right of the
 * screen over whatever plays, full screen included: mpv, Jellyfin's player, a
 * browser. Nothing is asked of the player, clicks go through, and the window
 * exists only while one is on its way.
 */
Scope {
    id: root

    property int count: 0

    ListModel {
        id: flying
    }
    Connections {
        target: Party
        function onReacted(emoji, name) {
            if (flying.count >= 12) flying.remove(0);
            root.count++;
            flying.append({ key: root.count, emoji: emoji, name: name, lane: root.count % 4 });
        }
        function onActiveChanged() {
            if (!Party.active) flying.clear();
        }
    }
    function landed(key) {
        for (let i = 0; i < flying.count; i++)
            if (flying.get(i).key === key) return flying.remove(i);
    }

    LazyLoader {
        active: flying.count > 0
        PanelWindow {
            screen: Quickshell.screens.find(s => s.name === WM.focusedMonitor?.name) ?? Quickshell.screens[0]
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:partyReactions"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors {
                right: true
                bottom: true
            }
            implicitWidth: 340
            implicitHeight: 420
            mask: Region {}

            Repeater {
                model: flying
                delegate: Column {
                    id: one
                    required property int key
                    required property string emoji
                    required property string name
                    required property int lane
                    width: 104
                    x: 8 + one.lane * 74
                    y: 330
                    spacing: 2
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: one.emoji
                        font.family: "Noto Color Emoji"
                        font.pixelSize: 40
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: who.width + 14
                        implicitHeight: who.implicitHeight + 4
                        radius: height / 2
                        color: Appearance.colors.colLayer1
                        StyledText {
                            id: who
                            anchors.centerIn: parent
                            text: one.name
                            width: Math.min(implicitWidth, 90)
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                    ParallelAnimation {
                        running: true
                        onFinished: root.landed(one.key)
                        NumberAnimation {
                            target: one
                            property: "y"
                            to: 40
                            duration: 2800
                            easing.type: Easing.OutQuad
                        }
                        SequentialAnimation {
                            NumberAnimation {
                                target: one
                                property: "opacity"
                                from: 0
                                to: 1
                                duration: 180
                            }
                            PauseAnimation {
                                duration: 1700
                            }
                            NumberAnimation {
                                target: one
                                property: "opacity"
                                to: 0
                                duration: 900
                            }
                        }
                    }
                }
            }
        }
    }
}
