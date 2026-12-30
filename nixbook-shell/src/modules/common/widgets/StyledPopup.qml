import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: root
    property Item hoverTarget
    default property Item contentItem
    property real popupBackgroundMargin: 0
    // Extra slack around the popup that still counts as hovering it (and
    // takes pointer input), capped at the window's own shadow padding.
    property real hoverMargin: 0
    readonly property bool hovered: root.item?.hovered ?? false
    // Whether it should be up: while its widget is hovered, unless the widget
    // says otherwise (a panel with controls: HoverPanel, whose `open` it is).
    property bool shown: root.hoverTarget && root.hoverTarget.containsMouse && Config.options.bar.tooltips.enable
    // A hover card waits a moment, so crossing the bar flashes none; none when
    // one just went (reading along the bar). HoverPanel has its own wait: a
    // panel sets 0.
    property int openDelay: 120
    // The widget was clicked: its hover card has said what it had to, and what
    // the click opened (a dialog of the right panel…) comes up right there,
    // under it. Not again until the pointer left and came back.
    property bool dismissed: false
    readonly property bool _pressed: root.hoverTarget?.pressed === true || root.hoverTarget?.down === true
    on_PressedChanged: if (root._pressed && root.openDelay > 0) root.dismissed = true
    readonly property bool _hovered: root.hoverTarget?.containsMouse ?? false
    on_HoveredChanged: if (!root._hovered) root.dismissed = false
    onDismissedChanged: root._follow()
    // Built from `shown` until its fade out has ended.
    property bool _up: false
    property bool closing: false
    active: root._up
    onShownChanged: root._follow()
    Component.onCompleted: root._follow()
    function _follow() {
        if (root.shown && !root.dismissed) {
            if (root._up || root.openDelay <= 0 || Date.now() - GlobalStates.barHintClosedAt < 300) root._open();
            else root._openTimer.restart();
            return;
        }
        root._openTimer.stop();
        if (!root._up || root.closing) return;
        root.closing = true;
        if (root.openDelay > 0) GlobalStates.barHintClosedAt = Date.now();
        root._closeTimer.restart();
    }
    function _open() {
        root._closeTimer.stop();
        root.closing = false;
        root._up = true;
        GlobalStates.barPopupOpened(root.hoverTarget);
    }
    property Timer _openTimer: Timer {
        interval: root.openDelay
        onTriggered: if (root.shown && !root.dismissed) root._open()
    }
    property Timer _closeTimer: Timer {
        interval: 110 // the fade out, and a frame
        onTriggered: {
            root._up = false;
            root.closing = false;
        }
    }
    // Another widget's comes up: no fade under it.
    property Connections _others: Connections {
        target: GlobalStates
        function onBarPopupOpened(hoverTarget) {
            if (hoverTarget === root.hoverTarget || !root.closing) return;
            root._closeTimer.stop();
            root._up = false;
            root.closing = false;
        }
    }

    readonly property bool barVertical: Config.options.bar.vertical
    readonly property string barEdge: {
        if (!barVertical) return Config.options.bar.bottom ? "bottom" : "top"
        return Config.options.bar.bottom ? "right" : "left"
    }
    readonly property real barThickness: barVertical ? Appearance.sizes.verticalBarWidth : Appearance.sizes.barHeight

    // The widget's hover cue (BarPointerCue: the notch, and the state layer
    // on a clickable one). `hoverTint: false` for a target that already
    // shows its own hover state, `hoverCue: false` for none (a second popup
    // on the same target).
    property bool hoverCue: true
    property bool hoverTint: root.hoverTarget?.cursorShape === Qt.PointingHandCursor
    property Item _cue: BarPointerCue {
        target: root.hoverTarget
        popup: true
        tint: root.hoverTint
        active: root.hoverCue && Config.options.bar.tooltips.enable
    }

    component: PanelWindow {
        id: popupWindow

        // Bring contentItem reference into this scope
        property Item innerContent: root.contentItem

        color: "transparent"
        anchors.left: root.barEdge !== "right"
        anchors.right: root.barEdge === "right"
        anchors.top: root.barEdge !== "bottom"
        anchors.bottom: root.barEdge === "bottom"

        implicitWidth: popupBackground.implicitWidth + Appearance.sizes.elevationMargin * 2 + root.popupBackgroundMargin
        implicitHeight: popupBackground.implicitHeight + Appearance.sizes.elevationMargin * 2 + root.popupBackgroundMargin

        readonly property real centerOffsetX: {
            const base = root.QsWindow?.mapFromItem(
                root.hoverTarget,
                (root.hoverTarget.width - popupBackground.implicitWidth) / 2, 0
            ).x ?? 0
            const margin = Appearance.sizes.elevationMargin
            const maxLeft = popupWindow.screen.width - popupBackground.implicitWidth - margin - 10
            return Math.max(margin, Math.min(base, maxLeft))
        }
        readonly property real centerOffsetY: {
            const base = root.QsWindow?.mapFromItem(
                root.hoverTarget,
                0, (root.hoverTarget.height - popupBackground.implicitHeight) / 2
            ).y ?? 0
            const margin = Appearance.sizes.elevationMargin
            const maxTop = popupWindow.screen.height - popupBackground.implicitHeight - margin - 15
            return Math.max(margin, Math.min(base, maxTop))
        }

        readonly property bool hovered: popupHover.hovered

        // On its way out it takes no pointer: what is under it is free.
        mask: Region {
            item: root.closing ? null : hoverArea
        }
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0

        margins {
            left: {
                if (root.barEdge === "right") return 0
                if (root.barEdge === "left") return root.barThickness
                return centerOffsetX 
            }
            top: {
                if (root.barEdge === "bottom") return 0
                if (root.barEdge === "top") return root.barThickness
                return centerOffsetY
            }
            right: root.barEdge === "right" ? root.barThickness : 0
            bottom: root.barEdge === "bottom" ? root.barThickness : 0
        }
        WlrLayershell.namespace: "quickshell:popup"
        WlrLayershell.layer: WlrLayer.Overlay

        // Persona style: the whole popup "slams" in (scale) each time it opens; the window is created per
        // open by the LazyLoader, so onCompleted is the open moment.
        Item {
            id: slamLayer
            anchors.fill: parent
            property real t: Persona.motion ? 0 : 1
            // The other styles: the same, calmer.
            property real rise: Persona.motion ? 1 : 0
            NumberAnimation on rise {
                running: !Persona.motion
                to: 1
                duration: 190
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
            // Input only arrives inside the mask, so this is hover over hoverArea.
            HoverHandler {
                id: popupHover
            }
            Component.onCompleted: if (Persona.motion) slamAnim.start()
            NumberAnimation {
                id: slamAnim
                target: slamLayer
                property: "t"
                from: 0
                to: 1
                duration: 180
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Persona.curves.slam
            }
            property real leave: root.closing ? 0 : 1
            Behavior on leave {
                NumberAnimation {
                    duration: root.closing ? 100 : 60
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.closing ? Appearance.animationCurves.exit : Appearance.animationCurves.emphasizedDecel
                }
            }
            opacity: Math.min(1, slamLayer.t * 2.5, slamLayer.rise * 1.6) * slamLayer.leave
            // It grows out of its widget, from where that is along the bar.
            readonly property real along: {
                const w = root.hoverTarget;
                const at = w ? root.QsWindow?.mapFromItem(w, w.width / 2, w.height / 2) : null;
                if (!at) return (root.barVertical ? height : width) / 2;
                return root.barVertical ? at.y - popupWindow.centerOffsetY : at.x - popupWindow.centerOffsetX;
            }
            readonly property real grown: Appearance.still ? 1 : Math.min(slamLayer.t, slamLayer.rise)
            transform: Scale {
                origin.x: root.barEdge === "left" ? 0 : root.barEdge === "right" ? slamLayer.width : slamLayer.along
                origin.y: root.barEdge === "top" ? 0 : root.barEdge === "bottom" ? slamLayer.height : slamLayer.along
                xScale: 0.86 + 0.14 * slamLayer.grown
                yScale: 0.86 + 0.14 * slamLayer.grown
            }

        Item {
            id: hoverArea
            anchors.fill: popupBackground
            anchors.margins: -Math.min(root.hoverMargin, Appearance.sizes.elevationMargin)
        }

        StyledRectangularShadow {
            visible: !Persona.shapes && !Cyberpunk.frames
            target: popupBackground
        }

        CyberpunkFrame {
            visible: Cyberpunk.frames && !Persona.shapes
            anchors.fill: popupBackground
            color: Appearance.colors.colLayer1Base
            cut: 10
        }

        PersonaFrame {
            visible: Persona.shapes
            anchors.fill: popupBackground
        }

        Rectangle {
            id: popupBackground
            readonly property real margin: 8
            readonly property real hMargin: Persona.shapes ? 12 : 8

            anchors {
                fill: parent
                leftMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.left)
                rightMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.right)
                topMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.top)
                bottomMargin: Appearance.sizes.elevationMargin + root.popupBackgroundMargin * (!popupWindow.anchors.bottom)
            }

            // Use local reference instead of crossing LazyLoader scope boundary
            implicitWidth: (popupWindow.innerContent?.implicitWidth ?? 0) + hMargin * 2
            implicitHeight: (popupWindow.innerContent?.implicitHeight ?? 0) + margin * 2

            color: Persona.shapes || Cyberpunk.frames ? "transparent" : Appearance.colors.colLayer1Base
            radius: Appearance.rounding.normal + 4
            // Liquid Glass: the shadow's GlassRim draws the edge.
            border.width: Persona.shapes || Cyberpunk.frames || Appearance.glass.enabled ? 0 : 1
            border.color: Appearance.colors.colLayer0Border

            // Reparent content here once the window is ready
            Component.onCompleted: {
                if (popupWindow.innerContent) {
                    popupWindow.innerContent.parent = popupBackground
                    popupWindow.innerContent.anchors.centerIn = popupBackground
                }
            }
        }
        } // slamLayer
    }
}