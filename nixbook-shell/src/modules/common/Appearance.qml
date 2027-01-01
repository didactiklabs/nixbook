import QtQuick
import Quickshell
import qs.modules.common.functions
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    property QtObject m3colors
    property QtObject animation
    property QtObject animationCurves
    property QtObject colors
    property QtObject rounding
    property QtObject font
    property QtObject sizes
    property string syntaxHighlightingTheme
    // Material 3 tonal elevation in the Material style: surfaces are told
    // apart by their tone (and a thin outline where they float over windows),
    // never by a shadow — less to draw on an iGPU driving several screens.
    // The Persona style keeps its hard, unblurred accent shadows (cheap:
    // an offset rectangle, no blur pass).
    readonly property bool tonal: !Persona.shapes

    // Liquid Glass (macOS Tahoe) surfaces: the floating panels (whatever
    // declares a StyledRectangularShadow) and the bar's group capsules get a
    // specular rim (GlassRim: a hairline, a light inner edge, a glint along
    // the top and a faint sheen) and a soft SDF shadow. All static items: no
    // layer, no blur pass, nothing animated, so a still screen costs nothing
    // more. Tuned per theme (themes.json style.glass, Themes.glass); the
    // Persona style keeps its comic frames and hard shadows instead.
    property QtObject glass: QtObject {
        id: glassTokens
        readonly property var spec: Themes.glass ?? ({})
        readonly property bool enabled: !Persona.shapes && Themes.glass !== null
        readonly property bool dark: root.m3colors.darkmode
        function resolve(value, fallback) {
            if (typeof value !== "string" || value.length === 0)
                return fallback;
            if (value.startsWith("#"))
                return value;
            const p = Themes.palette?.[value];
            if (p)
                return p;
            const m3 = root.m3colors["m3" + value.charAt(0).toUpperCase() + value.slice(1)];
            return m3 ?? fallback;
        }
        function num(key, darkValue, lightValue) {
            const v = glassTokens.spec[key];
            return typeof v === "number" ? v : (glassTokens.dark ? darkValue : lightValue);
        }
        readonly property color rimColor: glassTokens.resolve(glassTokens.spec.rimColor, "#ffffff")
        // The glint along the top edge, the inner edge all around, the outer
        // hairline (black), the sheen over the top.
        readonly property real rim: glassTokens.num("rim", 0.32, 0.9)
        readonly property real edge: glassTokens.num("edge", 0.07, 0.55)
        readonly property real hairline: glassTokens.num("hairline", 0.45, 0.1)
        readonly property real sheen: glassTokens.num("sheen", 0.045, 0.06)
        readonly property color shadowColor: glassTokens.resolve(glassTokens.spec.shadowColor, "#000000")
        readonly property real shadowAlpha: glassTokens.num("shadowAlpha", 0.42, 0.17)
    }

    // Transparency. The quadratic functions were derived from analysis of hand-picked transparency values.
    ColorQuantizer {
        id: wallColorQuant
        property string wallpaperPath: Config.options.background.wallpaperPath
        property bool wallpaperIsVideo: wallpaperPath.endsWith(".mp4") || wallpaperPath.endsWith(".webm") || wallpaperPath.endsWith(".mkv") || wallpaperPath.endsWith(".avi") || wallpaperPath.endsWith(".mov")
        source: Qt.resolvedUrl(wallpaperIsVideo ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath)
        depth: 0 // 2^0 = 1 color
        rescaleSize: 10
    }
    property real wallpaperVibrancy: (wallColorQuant.colors[0]?.hslSaturation + wallColorQuant.colors[0]?.hslLightness) / 2
    property real autoBackgroundTransparency: { // y = 0.5768x^2 - 0.759x + 0.2896
        let x = wallpaperVibrancy
        let y = 0.5768 * (x * x) - 0.759 * (x) + 0.2896
        return Math.max(0, Math.min(0.22, y)) - 0.12 * (m3colors.darkmode ? 0 : 1)
    }
    property real autoContentTransparency: 0.9
    property real backgroundTransparency: Config?.options.appearance.transparency.enable ? Config?.options.appearance.transparency.automatic ? autoBackgroundTransparency : Config?.options.appearance.transparency.backgroundTransparency : 0
    property real contentTransparency: Config?.options.appearance.transparency.automatic ? autoContentTransparency : Config?.options.appearance.transparency.contentTransparency
    
    function getColorFromName(name) {
        switch (name) {
            case "primary":            return colors.colPrimary
            case "secondary":          return colors.colSecondary
            case "tertiary":           return colors.colTertiary
            case "primaryContainer":   return colors.colPrimaryContainer
            case "secondaryContainer": return colors.colSecondaryContainer
            case "tertiaryContainer":  return colors.colTertiaryContainer
            case "layer0":             return colors.colLayer0
            case "layer1":             return colors.colLayer1
            case "layer0Border":       return colors.colLayer0Border
            case "black":              return "black"
            default:                   return colors.colPrimaryContainer
        }
    }

    // The Material palette. Palettes are swapped as a whole (a new instance
    // assigned to m3colors) rather than role by role: setting ~60 roles one
    // at a time re-derived every `colors` entry and re-evaluated every
    // consumer many times over (≈0.6–0.9 s of stalls per palette change).
    // See MaterialThemeLoader.flushPalette().
    component M3Palette: QtObject {
        property bool dynamicInstance: false
        property bool darkmode: true
        property bool transparent: false
        property color m3background: "#141313"
        property color m3onBackground: "#e6e1e1"
        property color m3surface: "#141313"
        property color m3surfaceDim: "#141313"
        property color m3surfaceBright: "#3a3939"
        property color m3surfaceContainerLowest: "#0f0e0e"
        property color m3surfaceContainerLow: "#1c1b1c"
        property color m3surfaceContainer: "#201f20"
        property color m3surfaceContainerHigh: "#2b2a2a"
        property color m3surfaceContainerHighest: "#363435"
        property color m3onSurface: "#e6e1e1"
        property color m3surfaceVariant: "#49464a"
        property color m3onSurfaceVariant: "#cbc5ca"
        property color m3inverseSurface: "#e6e1e1"
        property color m3inverseOnSurface: "#313030"
        property color m3outline: "#948f94"
        property color m3outlineVariant: "#49464a"
        property color m3shadow: "#000000"
        property color m3scrim: "#000000"
        property color m3surfaceTint: "#cbc4cb"
        property color m3primary: "#cbc4cb"
        property color m3onPrimary: "#322f34"
        property color m3primaryContainer: "#2d2a2f"
        property color m3onPrimaryContainer: "#bcb6bc"
        property color m3inversePrimary: "#615d63"
        property color m3secondary: "#cac5c8"
        property color m3onSecondary: "#323032"
        property color m3secondaryContainer: "#4d4b4d"
        property color m3onSecondaryContainer: "#ece6e9"
        property color m3tertiary: "#d1c3c6"
        property color m3onTertiary: "#372e30"
        property color m3tertiaryContainer: "#31292b"
        property color m3onTertiaryContainer: "#c1b4b7"
        property color m3error: "#ffb4ab"
        property color m3onError: "#690005"
        property color m3errorContainer: "#93000a"
        property color m3onErrorContainer: "#ffdad6"
        property color m3primaryFixed: "#e7e0e7"
        property color m3primaryFixedDim: "#cbc4cb"
        property color m3onPrimaryFixed: "#1d1b1f"
        property color m3onPrimaryFixedVariant: "#49454b"
        property color m3secondaryFixed: "#e6e1e4"
        property color m3secondaryFixedDim: "#cac5c8"
        property color m3onSecondaryFixed: "#1d1b1d"
        property color m3onSecondaryFixedVariant: "#484648"
        property color m3tertiaryFixed: "#eddfe1"
        property color m3tertiaryFixedDim: "#d1c3c6"
        property color m3onTertiaryFixed: "#211a1c"
        property color m3onTertiaryFixedVariant: "#4e4447"
        property color m3success: "#B5CCBA"
        property color m3onSuccess: "#213528"
        property color m3successContainer: "#374B3E"
        property color m3onSuccessContainer: "#D1E9D6"
        property color term0: "#EDE4E4"
        property color term1: "#B52755"
        property color term2: "#A97363"
        property color term3: "#AF535D"
        property color term4: "#A67F7C"
        property color term5: "#B2416B"
        property color term6: "#8D76AD"
        property color term7: "#272022"
        property color term8: "#0E0D0D"
        property color term9: "#B52755"
        property color term10: "#A97363"
        property color term11: "#AF535D"
        property color term12: "#A67F7C"
        property color term13: "#B2416B"
        property color term14: "#8D76AD"
        property color term15: "#221A1A"
    }
    Component {
        id: m3PaletteComponent
        M3Palette {}
    }
    function newPalette(values) {
        return m3PaletteComponent.createObject(root, Object.assign({ dynamicInstance: true }, values));
    }
    m3colors: M3Palette {}

    colors: QtObject {
        // outline, pulled toward onSurface where it would read below 5:1 on
        // the highest (least contrasting) surface: some wallpaper palettes put
        // it at ~3:1 there. Small text everywhere, so a little more than 4.5.
        property color colSubtext: ColorUtils.ensureContrast(m3colors.m3outline, colLayer4Base, 5, m3colors.m3onSurface)
        // Layer 0
        property color colLayer0Base: ColorUtils.mix(m3colors.m3background, m3colors.m3primary, Config.options.appearance.extraBackgroundTint ? 0.99 : 1)
        property color colLayer0: ColorUtils.transparentize(colLayer0Base, root.backgroundTransparency)
        property color colOnLayer0: m3colors.m3onBackground
        // The shell's own app windows (Settings, Calendar, Notes, Tasks…):
        // read for long, so nearly solid. A third of the panels' transparency
        // (niri draws these windows with no opacity of its own).
        property color colWindow: ColorUtils.transparentize(colLayer0Base, Math.max(0, root.backgroundTransparency) / 3)
        property color colLayer0Border: ColorUtils.mix(root.m3colors.m3outlineVariant, colLayer0, 0.4)
        // Layer 1
        // Each level is told from the one under it: some palettes set them
        // 3 % apart and cards melted into the window.
        property color colLayer1Base: ColorUtils.ensureContrast(m3colors.m3surfaceContainerLow, colLayer0Base, 1.1, m3colors.m3onSurface)
        property color colLayer1: ColorUtils.solveOverlayColor(colLayer0Base, colLayer1Base, 1 - root.contentTransparency);
        property color colOnLayer1: m3colors.m3onSurfaceVariant;
        property color colOnLayer1Inactive: ColorUtils.mix(colOnLayer1, colLayer1, 0.45);
        // Hover of a solid colLayer1Base card: solid too (blending it with
        // colLayer1Hover, a light veil, flashed on the way).
        property color colLayer1BaseHover: ColorUtils.mix(colLayer1Base, colOnLayer1, 0.93)
        property color colLayer1Hover: ColorUtils.transparentize(ColorUtils.mix(colLayer1, colOnLayer1, 0.92), root.contentTransparency)
        property color colLayer1Active: ColorUtils.transparentize(ColorUtils.mix(colLayer1, colOnLayer1, 0.85), root.contentTransparency);
        // Layer 2
        property color colLayer2Base: ColorUtils.ensureContrast(m3colors.m3surfaceContainer, colLayer1Base, 1.08, m3colors.m3onSurface)
        property color colLayer2: ColorUtils.solveOverlayColor(colLayer1Base, colLayer2Base, 1 - root.contentTransparency)
        property color colLayer2Hover: ColorUtils.solveOverlayColor(colLayer1Base, ColorUtils.mix(colLayer2Base, colOnLayer2, 0.90), 1 - root.contentTransparency)
        property color colLayer2Active: ColorUtils.solveOverlayColor(colLayer1Base, ColorUtils.mix(colLayer2Base, colOnLayer2, 0.80), 1 - root.contentTransparency);
        // A notification over other windows, with no blur of its own: nearly
        // solid, or what is under it reads through its text.
        property color colPopup: ColorUtils.transparentize(colLayer2Base, Math.max(0, root.backgroundTransparency) / 4)
        property color colOnLayer2: m3colors.m3onSurface;
        property color colOnLayer2Disabled: ColorUtils.mix(colOnLayer2, m3colors.m3background, 0.4);
        // Layer 3
        property color colLayer3Base: ColorUtils.ensureContrast(m3colors.m3surfaceContainerHigh, colLayer2Base, 1.08, m3colors.m3onSurface)
        property color colLayer3: ColorUtils.solveOverlayColor(colLayer2Base, colLayer3Base, 1 - root.contentTransparency)
        property color colLayer3Hover: ColorUtils.solveOverlayColor(colLayer2Base, ColorUtils.mix(colLayer3Base, colOnLayer3, 0.90), 1 - root.contentTransparency)
        property color colLayer3Active: ColorUtils.solveOverlayColor(colLayer2Base, ColorUtils.mix(colLayer3Base, colOnLayer3, 0.80), 1 - root.contentTransparency);
        property color colOnLayer3: m3colors.m3onSurface;
        // Layer 4
        property color colLayer4Base: ColorUtils.ensureContrast(m3colors.m3surfaceContainerHighest, colLayer3Base, 1.08, m3colors.m3onSurface)
        property color colLayer4: ColorUtils.solveOverlayColor(colLayer3Base, colLayer4Base, 1 - root.contentTransparency)
        property color colLayer4Hover: ColorUtils.solveOverlayColor(colLayer3Base, ColorUtils.mix(colLayer4Base, colOnLayer4, 0.90), 1 - root.contentTransparency)
        property color colLayer4Active: ColorUtils.solveOverlayColor(colLayer3Base, ColorUtils.mix(colLayer4Base, colOnLayer4, 0.80), 1 - root.contentTransparency);
        property color colOnLayer4: m3colors.m3onSurface;
        // Primary
        property color colPrimary: m3colors.m3primary
        property color colOnPrimary: m3colors.m3onPrimary
        property color colPrimaryHover: ColorUtils.mix(colors.colPrimary, colLayer1Hover, 0.87)
        property color colPrimaryActive: ColorUtils.mix(colors.colPrimary, colLayer1Active, 0.7)
        property color colPrimaryContainer: m3colors.m3primaryContainer
        // Desktop widget card background (background.widgets.cardOpacity).
        property color colWidgetCard: ColorUtils.transparentize(m3colors.m3primaryContainer, 1 - Math.max(0, Math.min(1, Config.options?.background?.widgets?.cardOpacity ?? 1)))
        property color colPrimaryContainerHover: ColorUtils.mix(colors.colPrimaryContainer, colors.colOnPrimaryContainer, 0.9)
        property color colPrimaryContainerActive: ColorUtils.mix(colors.colPrimaryContainer, colors.colOnPrimaryContainer, 0.8)
        property color colOnPrimaryContainer: m3colors.m3onPrimaryContainer
        // Secondary
        property color colSecondary: m3colors.m3secondary
        property color colSecondaryHover: ColorUtils.mix(m3colors.m3secondary, colLayer1Hover, 0.85)
        property color colSecondaryActive: ColorUtils.mix(m3colors.m3secondary, colLayer1Active, 0.4)
        property color colOnSecondary: m3colors.m3onSecondary
        // What is selected in a list: told from the card it is on (a pale theme's
        // melted into it).
        property color colSecondaryContainer: ColorUtils.ensureContrast(m3colors.m3secondaryContainer, colLayer1Base, 1.18, m3colors.m3secondary)
        property color colSecondaryContainerHover: ColorUtils.mix(colSecondaryContainer, m3colors.m3onSecondaryContainer, 0.90)
        property color colSecondaryContainerActive: ColorUtils.mix(colSecondaryContainer, m3colors.m3onSecondaryContainer, 0.54)
        property color colOnSecondaryContainer: m3colors.m3onSecondaryContainer
        // Tertiary
        property color colTertiary: m3colors.m3tertiary
        property color colTertiaryContainer: m3colors.m3tertiaryContainer
        property color colTertiaryContainerHover: ColorUtils.mix(m3colors.m3tertiaryContainer, m3colors.m3onTertiaryContainer, 0.90)
        property color colTertiaryContainerActive: ColorUtils.mix(m3colors.m3tertiaryContainer, colLayer1Active, 0.54)
        property color colOnTertiary: m3colors.m3onTertiary
        property color colOnTertiaryContainer: m3colors.m3onTertiaryContainer
        // Surface
        property color colBackgroundSurfaceContainer: ColorUtils.transparentize(colLayer2Base, root.backgroundTransparency)
        property color colSurfaceContainerLow: ColorUtils.solveOverlayColor(m3colors.m3background, colLayer1Base, 1 - root.contentTransparency)
        property color colSurfaceContainer: ColorUtils.solveOverlayColor(colLayer1Base, colLayer2Base, 1 - root.contentTransparency)
        property color colSurfaceContainerHigh: ColorUtils.solveOverlayColor(colLayer2Base, colLayer3Base, 1 - root.contentTransparency)
        property color colSurfaceContainerHighest: ColorUtils.solveOverlayColor(colLayer3Base, colLayer4Base, 1 - root.contentTransparency)
        property color colSurfaceContainerHighestHover: ColorUtils.mix(colLayer4Base, m3colors.m3onSurface, 0.95)
        property color colSurfaceContainerHighestActive: ColorUtils.mix(colLayer4Base, m3colors.m3onSurface, 0.85)
        property color colOnSurface: m3colors.m3onSurface
        property color colOnSurfaceVariant: m3colors.m3onSurfaceVariant
        // Misc
        property color colTooltip: m3colors.m3inverseSurface
        property color colOnTooltip: m3colors.m3inverseOnSurface
        property color colScrim: ColorUtils.transparentize(m3colors.m3scrim, 0.5)
        property color colShadow: ColorUtils.transparentize(m3colors.m3shadow, 0.7)
        property color colOutline: m3colors.m3outline
        property color colOutlineVariant: m3colors.m3outlineVariant
        property color colError: m3colors.m3error
        property color colErrorHover: ColorUtils.mix(m3colors.m3error, colLayer1Hover, 0.85)
        property color colErrorActive: ColorUtils.mix(m3colors.m3error, colLayer1Active, 0.7)
        property color colOnError: m3colors.m3onError
        property color colErrorContainer: m3colors.m3errorContainer
        property color colErrorContainerHover: ColorUtils.mix(m3colors.m3errorContainer, m3colors.m3onErrorContainer, 0.90)
        property color colErrorContainerActive: ColorUtils.mix(m3colors.m3errorContainer, m3colors.m3onErrorContainer, 0.70)
        property color colOnErrorContainer: m3colors.m3onErrorContainer
    }

    // Persona style: near-sharp corners everywhere, buttons too
    // (`full`) and the tiny `unsharpen` radii. Other themes may scale the
    // Material radii (Themes.roundingScale).
    rounding: QtObject {
        readonly property bool sharp: Persona.shapes
        property int unsharpen: 2
        // Tahoe's concentric corners: a little rounder than Material's.
        property int unsharpenmore: sharp ? Persona.corner : Themes.rounded(7)
        property int verysmall: sharp ? Persona.corner : Themes.rounded(9)
        property int small: sharp ? Persona.corner : Themes.rounded(12)
        property int normal: sharp ? Persona.corner : Themes.rounded(18)
        property int large: sharp ? Persona.corner : Themes.rounded(24)
        property int verylarge: sharp ? Persona.corner : Themes.rounded(30)
        property int full: sharp ? Persona.corner : Themes.pillRadius
        property int screenRounding: large
        property int windowRounding: sharp ? Persona.corner : Themes.rounded(22)
    }

    font: QtObject {
        property QtObject family: QtObject {
            property string main: Themes.fonts.main ?? Config.options.appearance.fonts.main
            property string numbers: Persona.fonts ? Persona.titleFont : (Themes.fonts.numbers ?? Config.options.appearance.fonts.numbers)
            property string title: Persona.fonts ? Persona.titleFont : (Themes.fonts.title ?? Config.options.appearance.fonts.title)
            property string iconMaterial: "Material Symbols Rounded"
            property string iconNerd: Config.options.appearance.fonts.iconNerd
            property string monospace: Config.options.appearance.fonts.monospace
            property string reading: Config.options.appearance.fonts.reading
            property string expressive: Config.options.appearance.fonts.expressive
        }
        property QtObject variableAxes: QtObject {
            property var main: ({
                "wght": 450,
                "wdth": 100,
            })
            property var numbers: ({
                "wght": 450,
            })
            property var title: ({ // Semibold titles, as on macOS
                "wght": 600,
            })
        }
        property QtObject pixelSize: QtObject {
            property int smallest: Math.round(10 * root.textScale)
            property int smaller: Math.round(12 * root.textScale)
            property int smallie: Math.round(13 * root.textScale)
            property int small: Math.round(15 * root.textScale)
            property int normal: Math.round(16 * root.textScale)
            property int large: Math.round(17 * root.textScale)
            property int larger: Math.round(19 * root.textScale)
            property int huge: Math.round(22 * root.textScale)
            property int hugeass: Math.round(23 * root.textScale)
            property int title: huge
        }
    }

    animationCurves: QtObject {
        // Fluid springs in the macOS manner: a slight settle, not Material
        // Expressive's big overshoot, and shorter (fewer frames to draw).
        readonly property list<real> expressiveFastSpatial: [0.3, 1.16, 0.4, 1.00, 1, 1] // Default, 320ms
        readonly property list<real> expressiveDefaultSpatial: [0.28, 1.08, 0.36, 1.00, 1, 1] // Default, 420ms
        readonly property list<real> expressiveEffects: [0.3, 0.8, 0.3, 1.00, 1, 1] // Default, 180ms
        readonly property list<real> emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
        readonly property list<real> emphasizedAccel: [0.3, 0, 0.8, 0.15, 1, 1]
        readonly property list<real> emphasizedDecel: [0.16, 1, 0.3, 1, 1, 1]
        readonly property list<real> standard: [0.2, 0, 0, 1, 1, 1]
        readonly property list<real> standardAccel: [0.3, 0, 1, 1, 1, 1]
        readonly property list<real> standardDecel: [0, 0, 0, 1, 1, 1]
        // Leaving: under way at once (an accelerating curve starts slow, and
        // a panel seemed to wait before it went).
        readonly property list<real> exit: [0.4, 0, 0.7, 1, 1, 1]
        readonly property real expressiveFastSpatialDuration: 260
        readonly property real expressiveDefaultSpatialDuration: 340
        readonly property real expressiveEffectsDuration: 150
    }

    // Settings > Appearance > Text and motion.
    readonly property real textScale: Math.max(0.8, Math.min(1.5, Config.options?.appearance?.textScale ?? 1))
    readonly property bool still: Config.options?.appearance?.reduceMotion ?? false
    animation: QtObject {
        property QtObject elementMove: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 420 : (animationCurves.expressiveDefaultSpatialDuration))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.slam : (Themes.curves?.slam ?? animationCurves.expressiveDefaultSpatial)
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    duration: root.animation.elementMove.duration
                    easing.type: root.animation.elementMove.type
                    easing.bezierCurve: root.animation.elementMove.bezierCurve
                }
            }
        }

        property QtObject elementMoveSmall: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 300 : (animationCurves.expressiveFastSpatialDuration))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.snap : (Themes.curves?.snap ?? animationCurves.expressiveFastSpatial)
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    duration: root.animation.elementMoveSmall.duration
                    easing.type: root.animation.elementMoveSmall.type
                    easing.bezierCurve: root.animation.elementMoveSmall.bezierCurve
                }
            }
        }

        property QtObject elementMoveEnter: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 380 : (300))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.slam : (Themes.curves?.slam ?? animationCurves.emphasizedDecel)
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.elementMoveEnter.duration
                    easing.type: root.animation.elementMoveEnter.type
                    easing.bezierCurve: root.animation.elementMoveEnter.bezierCurve
                }
            }
        }

        property QtObject elementMoveExit: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 150 : (150))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.exit : (Themes.curves?.exit ?? animationCurves.exit)
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.elementMoveExit.duration
                    easing.type: root.animation.elementMoveExit.type
                    easing.bezierCurve: root.animation.elementMoveExit.bezierCurve
                }
            }
        }

        property QtObject elementMoveFast: QtObject {
            property int duration: root.still ? 100 : (Persona.motion ? 170 : (animationCurves.expressiveEffectsDuration))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.quick : (Themes.curves?.quick ?? animationCurves.expressiveEffects)
            property int velocity: 850
            property Component colorAnimation: Component { ColorAnimation {
                duration: root.animation.elementMoveFast.duration
                easing.type: root.animation.elementMoveFast.type
                easing.bezierCurve: root.animation.elementMoveFast.bezierCurve
            }}
            property Component numberAnimation: Component { NumberAnimation {
                alwaysRunToEnd: true
                duration: root.animation.elementMoveFast.duration
                easing.type: root.animation.elementMoveFast.type
                easing.bezierCurve: root.animation.elementMoveFast.bezierCurve
            }}
        }

        property QtObject elementResize: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 280 : (240))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.snap : (Themes.curves?.snap ?? animationCurves.emphasizedDecel)
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.elementResize.duration
                    easing.type: root.animation.elementResize.type
                    easing.bezierCurve: root.animation.elementResize.bezierCurve
                }
            }
        }

        property QtObject clickBounce: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 420 : (320))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.slam : (Themes.curves?.slam ?? animationCurves.expressiveDefaultSpatial)
            property int velocity: 850
            property Component numberAnimation: Component { NumberAnimation {
                alwaysRunToEnd: true
                duration: root.animation.clickBounce.duration
                easing.type: root.animation.clickBounce.type
                easing.bezierCurve: root.animation.clickBounce.bezierCurve
            }}
        }
        
        property QtObject scroll: QtObject {
            property int duration: root.still ? 1 : (200)
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: root.animationCurves.standardDecel
        }

        property QtObject sidebarSlideEnter: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 360 : (280))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.slam : (Themes.curves?.slam ?? animationCurves.emphasizedDecel)
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.sidebarSlideEnter.duration
                    easing.type: root.animation.sidebarSlideEnter.type
                    easing.bezierCurve: root.animation.sidebarSlideEnter.bezierCurve
                }
            }
        }

        property QtObject sidebarSlideExit: QtObject {
            property int duration: root.still ? 1 : (Persona.motion ? 180 : (170))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: Persona.motion ? Persona.curves.exit : (Themes.curves?.exit ?? animationCurves.exit)
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.sidebarSlideExit.duration
                    easing.type: root.animation.sidebarSlideExit.type
                    easing.bezierCurve: root.animation.sidebarSlideExit.bezierCurve
                }
            }
        }
    }

    

    sizes: QtObject {
        property real baseBarHeight: 40
        property real barHeight: Config.options.bar.cornerStyle === 1 ? 
            (baseBarHeight + root.sizes.gapsOut * 2) : Config.options.bar.cornerStyle === 4 ? baseBarHeight + 4 : baseBarHeight
        property real barCenterSideModuleWidth: Config.options?.bar.verbose ? 360 : 140
        property real barCenterSideModuleWidthShortened: 280
        property real barCenterSideModuleWidthHellaShortened: 190
        property real barShortenScreenWidthThreshold: 1200 // Shorten if screen width is at most this value
        property real barHellaShortenScreenWidthThreshold: 1000 // Shorten even more...
        property real elevationMargin: 12 // room for the soft shadow
        property real gapsOut: 5
        property real mediaControlsWidth: 440
        property real mediaControlsHeight: 160
        property real notificationPopupWidth: 410
        property real osdWidth: 180
        // The launcher keeps one size while it's open: a fixed width, fixed
        // result rows and a fixed results area (it used to follow the text).
        property real searchWidth: 680
        property real searchResultHeight: 64
        property real searchResultsHeight: 552 // 8 rows + the list's margins
        property real sidebarWidth: 460
        // The right panel pinned beside the windows: it stays, so it takes less.
        property real sidebarWidthSlim: 340 * Math.max(1, root.textScale)
        property real leftSidebarWidth: 540 // the AI chat panel: room for answers
        property real sidebarWidthExtended: 750
        property real baseVerticalBarWidth: 46
        property real verticalBarWidth: Config.options.bar.cornerStyle === 1 ? 
            (baseVerticalBarWidth + root.sizes.gapsOut * 2) : baseVerticalBarWidth
        property real wallpaperSelectorWidth: 1200
        property real wallpaperSelectorHeight: 690
        property real wallpaperSelectorItemMargins: 8
        property real wallpaperSelectorItemPadding: 6
    }

    syntaxHighlightingTheme: root.m3colors.darkmode ? "Monokai" : "ayu Light"
}
