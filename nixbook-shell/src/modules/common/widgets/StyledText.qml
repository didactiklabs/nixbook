import qs.modules.common
import qs.modules.common.functions
import qs.services
import QtQuick

Text {
    id: root
    property bool animateChange: false
    property real animationDistanceX: 0
    property real animationDistanceY: 6

    // Auto-detected markup as before, except a string carrying remote markup
    // (a window/track/event title with <img src="https://…">, a tracking
    // pixel) shows as plain text: no styled view of it fetches anything.
    // The shell's own markup never points anywhere remote. Views that set
    // textFormat themselves sanitise their text (NotificationUtils).
    textFormat: StringUtils.hasRemoteMarkup(root.text) ? Text.PlainText : Text.AutoText
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    property bool shouldUseNumberFont: /^\d+$/.test(root.text)
    property var defaultFont: shouldUseNumberFont ? Appearance.font.family.numbers : Appearance.font.family.main
    
    font {
        hintingPreference: Font.PreferDefaultHinting
        family: defaultFont
        pixelSize: Appearance?.font.pixelSize.small ?? 15
        variableAxes: shouldUseNumberFont ? ({}) : Appearance.font.variableAxes.main
    }
    color: Appearance?.m3colors.m3onBackground ?? "black"
    linkColor: Appearance?.m3colors.m3primary

    // Learning Japanese with romaji on (Translation.readingsOn): any Japanese
    // in this text gets how to read it in small romaji (made only for such a
    // text: off, or nothing Japanese, nothing is added and the text is as it
    // always was):
    // - under it, where its container grows with it or has room for the line
    //   (the text grows by it, and by the romaji's extra width when that is
    //   the wider and the text is neither cut nor wrapped);
    // - beside it, where the container keeps its height (a chip, a tab) and
    //   the text neither wraps nor is cut;
    // - on hover, in a pill over the text, where it sits in a strip that
    //   can't take a second line (the bar, the dock): the layout untouched.
    // Decided once laid out (Translation.fitReading → placeReading).
    readonly property string reading: Translation.readingsOn ? Translation.readingFor(root.text) : ""
    property Item readingItem: null
    // "under" | "beside" | "hover"
    property string readingMode: "under"
    readonly property bool readingSide: root.readingMode === "beside"
    onReadingChanged: root.syncReading()
    function syncReading() {
        if (root.reading.length > 0 && !root.readingItem) {
            root.readingMode = "under";
            root.readingChecks = 0;
            root._readingTries = 0;
            root._readingSizes = "";
            root.readingItem = Translation.readingUnder.createObject(root);
            Translation.fitReading(root);
        } else if (root.reading.length === 0 && root.readingItem) {
            root.readingItem.destroy();
            root.readingItem = null;
            root.readingMode = "under";
        }
    }
    property int readingChecks: 0
    property int _readingTries: 0
    property string _readingSizes: ""
    function placeReading() {
        if (!root.readingItem || root.readingMode === "hover" || !root.visible) return;
        // The containers around it, up to the first one that scrolls (a text
        // scrolled out of view isn't out of place) and at most five up.
        // Layouts (RowLayout, ColumnLayout…) are only arrangements inside a
        // box: sticking out of one but not of the box around it (a button's
        // padding) is fine, so only boxes are measured.
        const around = [];
        let scrolls = false;
        for (let a = root.parent; a && around.length < 5; a = a.parent) {
            if (a.contentY !== undefined && a.contentHeight !== undefined) { scrolls = true; break; }
            around.push(a);
        }
        const boxes = around.filter(a => a.width > 0 && a.height > 0 && a.layoutDirection === undefined);
        // How far it sticks out of them, down/up and sideways.
        let outV = 0, outH = 0;
        for (const a of boxes) {
            const p = root.mapToItem(a, 0, 0);
            outV = Math.max(outV, p.y + root.height - a.height, -p.y);
            outH = Math.max(outH, p.x + root.width - a.width, -p.x);
        }
        // A strip: the text or its containers leave the window (the bar), or
        // a misfit in a thin window (the bar, the dock: under 120 px).
        const win = root.Window.window;
        const leaves = (it) => {
            if (!win || !it || scrolls) return false;
            const p = it.mapToItem(null, 0, 0);
            return p.y < -0.5 || p.y + it.height > win.height + 0.5;
        };
        const misfit = root.readingMode === "under" ? outV > 1 : outH > 1;
        const strip = leaves(root) || leaves(around[0]) || leaves(around[1])
            || (misfit && !scrolls && win && win.height <= 120);
        if (!strip && !misfit) { root.readingChecks = 0; return; }
        // Seen twice a little apart with the containers settled: a layout
        // still growing (an animated button) isn't a misfit.
        const sizes = around.map(a => `${Math.round(a.width)}x${Math.round(a.height)}`).join(",");
        if (sizes !== root._readingSizes) {
            root._readingSizes = sizes;
            root.readingChecks = 0;
        }
        root._readingTries++;
        if (++root.readingChecks < 2 && root._readingTries <= 12) { Translation.fitReading(root); return; }
        // Under doesn't fit: beside, for a text that neither wraps nor is cut
        // (a wrapping or cut one would be squeezed into a column of single
        // characters), looked at again once laid out; beside sticking out
        // sideways (a button of a set width), or a strip: hover, the layout
        // untouched.
        const beside = root.readingMode === "under" && !strip
            && root.wrapMode === Text.NoWrap && root.elide === Text.ElideNone;
        root.readingItem.destroy();
        root.readingChecks = 0;
        root._readingTries = 0;
        root._readingSizes = "";
        root.readingMode = beside ? "beside" : "hover";
        root.readingItem = (beside ? Translation.readingBeside : Translation.readingHover).createObject(root);
        if (beside) Translation.fitReading(root);
    }
    onVisibleChanged: if (root.visible && root.readingItem && root.readingMode !== "hover") Translation.fitReading(root)
    readonly property real readingGap: 6
    readonly property real readingExtra: !root.readingItem || root.readingMode === "hover" ? 0
        : root.readingSide ? root.readingItem.implicitWidth + root.readingGap
        : root.wrapMode === Text.NoWrap && root.elide === Text.ElideNone ? Math.max(0, root.readingItem.implicitWidth - root.contentWidth) : 0
    // The romaji line under the text, and 3 px under it: pinned to the
    // label's bottom, its descenders touched the edge of a box without a
    // margin of its own (a collapsed notification).
    bottomPadding: root.readingItem && root.readingMode === "under" ? Math.ceil(root.readingItem.contentHeight) + 3 : 0
    leftPadding: root.readingExtra === 0 || root.readingSide ? 0
        : root.horizontalAlignment === Text.AlignHCenter ? root.readingExtra / 2
        : root.horizontalAlignment === Text.AlignRight ? root.readingExtra : 0
    rightPadding: root.readingExtra === 0 ? 0
        : root.readingSide ? root.readingExtra
        : root.horizontalAlignment === Text.AlignHCenter ? root.readingExtra / 2
        : root.horizontalAlignment === Text.AlignRight ? 0 : root.readingExtra

    component Anim: NumberAnimation {
        target: root
        duration: 300 / 2
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
    }

    Component.onCompleted: {
        textAnimationBehavior.originalX = root.x;
        textAnimationBehavior.originalY = root.y;
        root.syncReading();
    }

    Behavior on text {
        id: textAnimationBehavior
        property real originalX: root.x
        property real originalY: root.y
        enabled: root.animateChange

        SequentialAnimation {
            alwaysRunToEnd: true
            ParallelAnimation {
                Anim {
                    property: "x"
                    to: textAnimationBehavior.originalX - root.animationDistanceX
                    easing.type: Easing.InSine
                }
                Anim {
                    property: "y"
                    to: textAnimationBehavior.originalY - root.animationDistanceY
                    easing.type: Easing.InSine
                }
                Anim {
                    property: "opacity"
                    to: 0
                    easing.type: Easing.InSine
                }
            }
            PropertyAction {} // Tie the text update to this point (we don't want it to happen during the first slide+fade)
            PropertyAction {
                target: root
                property: "x"
                value: textAnimationBehavior.originalX + root.animationDistanceX
            }
            PropertyAction {
                target: root
                property: "y"
                value: textAnimationBehavior.originalY + root.animationDistanceY
            }
            ParallelAnimation {
                Anim {
                    property: "x"
                    to: textAnimationBehavior.originalX
                    easing.type: Easing.OutSine
                }
                Anim {
                    property: "y"
                    to: textAnimationBehavior.originalY
                    easing.type: Easing.OutSine
                }
                Anim {
                    property: "opacity"
                    to: 1
                    easing.type: Easing.OutSine
                }
            }
        }
    }
}
