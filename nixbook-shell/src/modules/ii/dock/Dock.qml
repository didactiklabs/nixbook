import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Quickshell
import Quickshell.Widgets
import Quickshell.Wayland

Scope {
    id: root
    property bool pinned: Config.options?.dock.pinnedOnStartup ?? false

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: dockRoot
            required property var modelData
            screen: modelData
            visible: !GlobalStates.screenLocked

            property var monitor: WM.monitorFor(modelData)
            property bool fullscreenOnThisMonitor: WM.fullscreenOnMonitor(monitor?.name)

            // Nothing on this monitor's workspace: the dock shows. From
            // niri's windows, not the active toplevel's `activated`: that
            // drops whenever a shell panel takes the keyboard (DAI's bubble
            // on Mod+C, the launcher), which brought the dock up with them.
            readonly property var activeWorkspace: WM.activeWorkspaceForMonitor(monitor?.name)
            readonly property bool workspaceEmpty: activeWorkspace
                ? !WM.windowList.some(w => w.workspaceId === activeWorkspace.id)
                : !ToplevelManager.activeToplevel?.activated

            property bool reveal: {
                if (fullscreenOnThisMonitor)
                    return Config.options?.dock.hoverToReveal && dockMouseArea.containsMouse
                return root.pinned
                    || (Config.options?.dock.hoverToReveal && dockMouseArea.containsMouse)
                    || peekHandle.hovered
                    || activeAppsArea.requestDockShow
                    || GlobalStates.dockPopupsOpen > 0
                    || workspaceEmpty
            }

            exclusiveZone: (root.pinned && !fullscreenOnThisMonitor)
                ? implicitHeight - Appearance.sizes.gapsOut
                  - (Appearance.sizes.elevationMargin - Appearance.sizes.gapsOut)
                : 0

            anchors { bottom: true; left: true; right: true }
            implicitWidth: dockBackground.implicitWidth
            WlrLayershell.namespace: "quickshell:dock"
            color: "transparent"
            // Niri's blur behind its background (NiriConfig.panelBlur). It
            // slides in and out with dockMouseArea: y (unused with an item)
            // follows it so the region is recomputed from where it is.
            BackgroundEffect.blurRegion: NiriConfig.panelBlur && Config.options.dock.showBackground ? blurArea : null
            Region {
                id: blurArea
                item: dockVisualBackground
                radius: dockVisualBackground.radius
                y: dockMouseArea.y
            }

            implicitHeight: (Config.options?.dock.height ?? 70)
                + Appearance.sizes.elevationMargin
                + Appearance.sizes.gapsOut

            mask: Region {
                item: dockMouseArea
                Region { item: peekHandle.active ? peekHandle : null }
            }

            // Peek handle: while the dock is hidden, a small pill at the
            // bottom edge shows where to hover (EdgePill). Its own hit area,
            // taller than the edge strip, also reveals the dock. Declared before dockMouseArea so the dock
            // takes the hover over once it has slid up.
            Item {
                id: peekHandle
                readonly property bool active: (Config.options?.dock.showHandle ?? true)
                    && (Config.options?.dock.hoverToReveal ?? true)
                    && !root.pinned
                    && !dockRoot.fullscreenOnThisMonitor
                readonly property bool shown: active && !dockRoot.reveal
                readonly property bool hovered: active && peekArea.containsMouse

                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(dockMouseArea.width, Math.max(140, dockBackground.implicitWidth * 0.4))
                height: 12

                MouseArea {
                    id: peekArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: peekHandle.active
                    cursorShape: Qt.PointingHandCursor
                }

                EdgePill {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    // Resting pill 3px above the edge; the hovered tab tucks into it
                    anchors.bottomMargin: -2
                    shown: peekHandle.shown
                    hovered: peekHandle.hovered
                    icon: "keyboard_arrow_up"
                }
            }

            MouseArea {
                cursorShape: Qt.PointingHandCursor
                id: dockMouseArea
                height: parent.height
                anchors {
                    top: parent.top
                    topMargin: dockRoot.reveal
                        ? 0
                        : Config.options?.dock.hoverToReveal
                            ? (dockRoot.implicitHeight - Config.options.dock.hoverRegionHeight)
                            : (dockRoot.implicitHeight + 1)
                    horizontalCenter: parent.horizontalCenter
                }
                implicitWidth: dockHoverRegion.implicitWidth + Appearance.sizes.elevationMargin * 2
                hoverEnabled: true

                Behavior on anchors.topMargin {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }

                Item {
                    id: dockHoverRegion
                    anchors.fill: parent
                    implicitWidth: dockBackground.implicitWidth

                    Item {
                        id: dockBackground
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            horizontalCenter: parent.horizontalCenter
                        }
                        implicitWidth: dockRow.implicitWidth + 5 * 2
                        height: parent.height
                            - Appearance.sizes.elevationMargin
                            - Appearance.sizes.gapsOut

                        StyledRectangularShadow {
                            target: dockVisualBackground
                            visible: false
                        }

                        Rectangle {
                            id: dockVisualBackground
                            property real margin: Appearance.sizes.elevationMargin
                            anchors.fill: parent
                            anchors.topMargin:    Appearance.sizes.elevationMargin
                            anchors.bottomMargin: Appearance.sizes.gapsOut
                            color: Config.options.dock.showBackground && !Persona.shapes && !Cyberpunk.frames
                                   ? Appearance.colors.colLayer0 : "transparent"
                            border.width: Config.options.dock.showBackground && !Persona.shapes && !Cyberpunk.frames ? 1 : 0
                            border.color: Appearance.colors.colLayer0Border
                            radius: Appearance.rounding.normal + 6

                            // Persona style: slanted comic-panel frame
                            PersonaFrame {
                                visible: Persona.shapes && Config.options.dock.showBackground
                                anchors.fill: parent
                                z: -1
                                color: Appearance.colors.colLayer0
                                // Quieter than the panels: a hairline, not the
                                // bold (P5: gold) outline, and a short soft shadow.
                                borderWidth: 1
                                borderColor: ColorUtils.transparentize(Persona.frameBorderColor, 0.82)
                                shadowOffset: Math.round(Persona.shadowOffset * 0.5)
                                shadowOpacity: 0.55
                            }
                            // Cyberpunk theme: the HUD frame
                            CyberpunkFrame {
                                visible: Cyberpunk.frames && Config.options.dock.showBackground
                                anchors.fill: parent
                                z: -1
                                color: Appearance.colors.colLayer0
                                cut: 12
                            }
                        }

                        RowLayout {
                            id: dockRow
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 3
                            property real padding: 5
                            property bool hasPinnedApps: (Config.options?.dock.pinnedApps?.length ?? 0) > 0

                            VerticalButtonGroup {
                                Layout.topMargin: 3
                                Layout.leftMargin:  root.pinned
                                    ? Appearance.sizes.gapsOut + 4
                                    : Appearance.sizes.gapsOut
                                Layout.rightMargin: root.pinned
                                    ? Appearance.sizes.gapsOut + 4
                                    : Appearance.sizes.gapsOut

                                GroupButton {
                                    baseWidth: 35; baseHeight: 35
                                    visible: Config.options.dock.showPinButton
                                    clickedWidth: baseWidth; clickedHeight: baseHeight + 20
                                    buttonRadius: Appearance.rounding.normal
                                    toggled: root.pinned
                                    onClicked: root.pinned = !root.pinned
                                    contentItem: MaterialSymbol {
                                        text: "keep"
                                        horizontalAlignment: Text.AlignHCenter
                                        iconSize: Appearance.font.pixelSize.larger
                                        color: root.pinned
                                               ? Appearance.m3colors.m3onPrimary
                                               : Appearance.colors.colOnLayer0
                                    }
                                }
                            }

                            DockSeparator {
                                visible: Config.options.dock.showPinButton
                                    && (dockRow.hasPinnedApps
                                        || !(Config.options.dock.showMedia && dockMedia.shown))
                            }

                            DragApps {
                                id: dragSlots
                                visible: dockRow.hasPinnedApps
                                Layout.fillHeight: false
                                Layout.topMargin: 2
                                Layout.leftMargin: Config.options.dock.showPinButton ? 0 : -18
                                pinnedApps:    Config.options?.dock.pinnedApps ?? []
                                buttonPadding: dockRow.padding
                                btnSize:       46
                                btnSpacing:    1
                            }

                            DockSeparator {
                                visible: dockRow.hasPinnedApps && (activeAppsArea.activeUnpinned.length > 0 || (Config.options.dock.showMedia && MprisController.activePlayer !== null))
                            }

                            Item {
                                id: activeAppsArea
                                Layout.fillHeight: true
                                Layout.topMargin: 0
                                property bool requestDockShow: false

                                property var activeUnpinned: {
                                    return TaskbarApps.apps.filter(
                                        a => !a.pinned
                                          && a.appId !== "SEPARATOR"
                                          && a.toplevels.length > 0
                                    )
                                }
                                property bool hasActiveUnpinned: activeUnpinned.length > 0 || (dockMedia.visible && dockMedia.shown)

                                implicitWidth:  activeRow.implicitWidth
                                implicitHeight: parent.height

                                Behavior on implicitWidth {
                                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                                }

                                RowLayout {
                                    id: activeRow
                                    anchors.fill: parent
                                    Layout.rightMargin: 10
                                    spacing: -4

                                    DockMedia {
                                        id: dockMedia
                                        revealed: dockRoot.reveal
                                        visible: Config.options.dock.showMedia
                                        Layout.fillHeight: true
                                        Layout.topMargin: 12
                                        Layout.bottomMargin: 8
                                        Layout.leftMargin: 0
                                        buttonPadding: dockRow.padding
                                    }

                                    Repeater {
                                        // Keyed by app: TaskbarApps rebuilds its entries on
                                        // every window change, and a plain array recreated
                                        // every button (cutting the launch hop, losing hover).
                                        model: ScriptModel {
                                            values: activeAppsArea.activeUnpinned
                                            objectProp: "appId"
                                        }
                                        delegate: DockAppButton {
                                            required property var modelData
                                            appToplevel: modelData
                                            Layout.fillHeight: true
                                            Layout.topMargin: 2
                                            appListRoot: appListBridge
                                            topInset:    dockRow.padding + 8
                                            bottomInset: dockRow.padding + 8
                                        }
                                    }
                                }

                                QtObject {
                                    id: appListBridge
                                    property Item lastHoveredButton: null
                                    property bool buttonHovered: false
                                }
                            }

                            DockSeparator {
                                visible: Config.options.dock.showAppsButton
                                Layout.leftMargin: Config.options.dock.showAppsButton ? 0 : -3
                            }

                            DockButton {
                                Layout.fillHeight: true
                                Layout.topMargin: 0
                                visible: Config.options.dock.showAppsButton
                                onClicked: GlobalStates.overviewOpen = !GlobalStates.overviewOpen
                                topInset:    dockRow.padding + 10
                                bottomInset: dockRow.padding + 7
                                contentItem: MaterialSymbol {
                                    anchors.fill: parent
                                    horizontalAlignment: Text.AlignHCenter
                                    font.pixelSize: parent.width / 2
                                    text: "apps"
                                    color: Appearance.colors.colOnLayer0
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
