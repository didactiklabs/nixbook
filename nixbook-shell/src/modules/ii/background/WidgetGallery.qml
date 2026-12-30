pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * The widgets that aren't on this monitor's desktop, as they really look, in a
 * tray at the bottom of the peek (WidgetsPeek; GlobalStates.openWidgetGallery):
 * drag one out to where it should be, or click it to put it in the middle.
 *
 * Each preview is the widget itself, scaled down and taking no input, built
 * one after the other and gone with the tray.
 */
Item {
    id: root
    // The WidgetsLoader of this window: it knows how to build each widget.
    required property var loader
    required property string screenName
    // The canvas they are on: each gets an × while the tray is open.
    required property var canvas
    signal closed()

    readonly property var all: [
        { key: "weather", name: Translation.tr("Weather") },
        { key: "clock", name: Translation.tr("Clock") },
        { key: "worldClock", name: Translation.tr("World Clock") },
        { key: "calendar", name: Translation.tr("Calendar") },
        { key: "nextEvent", name: Translation.tr("Next Event") },
        { key: "todo", name: Translation.tr("To-Do") },
        { key: "notes", name: Translation.tr("Notes") },
        { key: "media", name: Translation.tr("Media") },
        { key: "resources", name: Translation.tr("Resources") },
        { key: "timers", name: Translation.tr("Timers") },
        { key: "screenTime", name: Translation.tr("Screen time") },
        { key: "contacts", name: Translation.tr("Contacts") },
        { key: "activity", name: Translation.tr("Activity") },
        { key: "nutrition", name: Translation.tr("Nutrition") },
        { key: "anki", name: "Anki" },
        { key: "userCard", name: Translation.tr("User Card") },
        { key: "customImage", name: Translation.tr("Custom Image") },
        { key: "sticker", name: Translation.tr("Sticker") },
        { key: "images", name: Translation.tr("Image Converter") },
    ]
    readonly property var missing: root.all.filter(w => !DesktopWidgets.enabledOn(w.key, root.screenName))

    function place(key, x, y, width, height) {
        const snap = v => Math.round(v / 12) * 12;
        const entry = DesktopWidgets.entry(key);
        // Put there by hand: not where the wallpaper is the least busy.
        if (entry?.placementStrategy !== undefined && entry.placementStrategy !== "free")
            DesktopWidgets.setEntry(key, { placementStrategy: "free" });
        DesktopWidgets.setValues(key, root.screenName, {
            enable: true,
            x: snap(Math.max(0, Math.min(x, root.width - width))),
            y: snap(Math.max(0, Math.min(y, root.height - height))),
        });
    }

    Repeater {
        model: ScriptModel {
            values: Array.from(root.canvas.registeredWidgets).filter(w => (w?.configEntryName ?? "") !== "" && !w.pinnedBottom)
        }
        delegate: RippleButton {
            id: badge
            required property var modelData
            visible: badge.modelData.opacity > 0 && badge.modelData.width > 0
            x: Math.max(2, badge.modelData.x - 9)
            y: Math.max(2, badge.modelData.y - 9)
            implicitWidth: 26
            implicitHeight: 26
            buttonRadius: Appearance.rounding.full
            colBackground: Appearance.m3colors.m3inverseSurface
            colBackgroundHover: Appearance.m3colors.m3error
            onClicked: badge.modelData.requestDelete()
            contentItem: MaterialSymbol {
                horizontalAlignment: Text.AlignHCenter
                text: "close"
                iconSize: 16
                color: badge.hovered ? Appearance.m3colors.m3onError : Appearance.m3colors.m3inverseOnSurface
            }
        }
    }

    StyledRectangularShadow {
        target: tray
        opacity: tray.opacity
    }
    Rectangle {
        id: tray
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 48, 1280)
        height: 226
        y: parent.height - height - 20 + (tray.t < 1 && !Appearance.still ? (1 - tray.t) * 40 : 0)
        radius: Appearance.rounding.windowRounding
        color: Appearance.colors.colWindow
        property real t: 0
        opacity: tray.t
        NumberAnimation on t {
            to: 1
            duration: 240
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
        // A click in the tray isn't one on the desktop (which ends the peek).
        MouseArea { anchors.fill: parent }

        RowLayout {
            id: header
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; leftMargin: 18 }
            StyledText {
                text: Translation.tr("Add widgets")
                font.pixelSize: Appearance.font.pixelSize.large
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                elide: Text.ElideRight
                text: root.missing.length > 0
                    ? Translation.tr("Drag one onto the desktop, × takes one off it")
                    : Translation.tr("They are all on the desktop, × takes one off it")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            RippleButtonWithIcon {
                materialIcon: "check"
                mainText: Translation.tr("Done")
                onClicked: root.closed()
            }
        }

        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 14; topMargin: 10 }
            orientation: ListView.Horizontal
            spacing: 12
            clip: true
            // Dragging takes a widget out: the wheel scrolls.
            interactive: false
            model: ScriptModel { values: root.missing; objectProp: "key" }
            Behavior on contentX {
                NumberAnimation { duration: Appearance.still ? 1 : 200; easing.type: Easing.OutCubic }
            }
            property real aim: 0
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const by = event.angleDelta.x !== 0 ? event.angleDelta.x : event.angleDelta.y;
                    list.aim = Math.max(0, Math.min(list.contentWidth - list.width, list.aim - by * 1.4));
                    list.contentX = list.aim;
                }
            }
            delegate: MouseArea {
                id: tile
                required property var modelData
                required property int index
                width: 168
                height: list.height
                hoverEnabled: true
                preventStealing: true
                cursorShape: tile.drag ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property bool drag: false
                property point from
                readonly property Item widget: preview.item
                onPressed: mouse => tile.from = Qt.point(mouse.x, mouse.y)
                onPositionChanged: mouse => {
                    if (!tile.pressed || !tile.widget) return;
                    if (!tile.drag && Math.hypot(mouse.x - tile.from.x, mouse.y - tile.from.y) > 8) {
                        tile.drag = true;
                        ghost.source = tile.widget;
                    }
                    if (tile.drag) {
                        const at = tile.mapToItem(root, mouse.x, mouse.y);
                        ghost.x = at.x - ghost.width / 2;
                        ghost.y = at.y - ghost.height / 2;
                    }
                }
                onReleased: mouse => {
                    if (!tile.widget) return;
                    const w = tile.widget.width, h = tile.widget.height, key = tile.modelData.key;
                    if (!tile.drag) {
                        root.place(key, (root.width - w) / 2, (tray.y - h) / 2, w, h);
                        return;
                    }
                    const at = tile.mapToItem(root, mouse.x, mouse.y);
                    tile.drag = false;
                    const x = ghost.x, y = ghost.y;
                    ghost.source = null;
                    // Dropped back in the tray: nothing.
                    if (at.y < tray.y) root.place(key, x, y, w, h);
                }
                onCanceled: {
                    tile.drag = false;
                    ghost.source = null;
                }

                Rectangle {
                    anchors { fill: parent; bottomMargin: 26 }
                    radius: Appearance.rounding.normal
                    clip: true
                    color: tile.containsMouse ? Appearance.colors.colLayer1BaseHover : Appearance.colors.colLayer1Base
                    Behavior on color { ColorAnimation { duration: 120 } }
                    Item {
                        id: frame
                        anchors { fill: parent; margins: 12 }
                        readonly property real k: tile.widget
                            ? Math.min(1, frame.width / Math.max(1, tile.widget.width), frame.height / Math.max(1, tile.widget.height)) : 1
                        Item {
                            // The widget at its own size, drawn smaller; not to be touched.
                            enabled: false
                            transformOrigin: Item.TopLeft
                            scale: frame.k
                            x: (frame.width - (tile.widget?.width ?? 0) * frame.k) / 2
                            y: (frame.height - (tile.widget?.height ?? 0) * frame.k) / 2
                            opacity: tile.drag ? 0.25 : preview.status === Loader.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            Loader {
                                id: preview
                                active: false
                                sourceComponent: root.loader.componentFor(tile.modelData.key)
                                // Wherever its settings put it on the desktop.
                                x: -(preview.item?.x ?? 0)
                                y: -(preview.item?.y ?? 0)
                            }
                            Timer {
                                interval: 60 + tile.index * 70
                                running: true
                                onTriggered: preview.active = true
                            }
                        }
                    }
                }
                StyledText {
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    width: Math.min(implicitWidth, parent.width)
                    elide: Text.ElideRight
                    text: tile.modelData.name
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer1
                }
            }
        }
    }

    // What is dragged, at the size it will have.
    ShaderEffectSource {
        id: ghost
        property Item source: null
        sourceItem: ghost.source
        visible: ghost.source !== null
        width: ghost.source?.width ?? 0
        height: ghost.source?.height ?? 0
        opacity: 0.92
        z: 100
    }
}
