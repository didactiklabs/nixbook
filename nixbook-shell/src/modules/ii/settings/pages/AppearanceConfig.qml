import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

ContentPage {
    id: page
    forceWidth: true

    ColumnLayout {
        id: mainLayout
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 20

        ContentSection {
            icon: "colors"
            title: Translation.tr("Color generation")
            shape: MaterialShape.Shape.VerySunny

            GroupedList {
                ConfigSwitch {
                    configKey: "appearance.wallpaperTheming.enableAppsAndShell";
                    enabled: !nixManaged;
                    buttonIcon: "hardware"
                    text: Translation.tr("Shell & utilities")
                    checked: Config.options.appearance.wallpaperTheming.enableAppsAndShell
                    onCheckedChanged: { Config.options.appearance.wallpaperTheming.enableAppsAndShell = checked }
                }
                ConfigSwitch {
                    configKey: "appearance.wallpaperTheming.enableQtApps";
                    // All the apps below (services/AppTheming.qml); the key
                    // keeps its upstream name.
                    enabled: !nixManaged;
                    buttonIcon: "tv_options_input_settings"
                    text: Translation.tr("Apps")
                    checked: Config.options.appearance.wallpaperTheming.enableQtApps
                    onCheckedChanged: { Config.options.appearance.wallpaperTheming.enableQtApps = checked }
                }
                // Each app: greyed out while "Apps" is off. Switching one off
                // undoes its setup.
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.qt";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "widgets"
                        text: Translation.tr("Qt & KDE")
                        checked: Config.options.appearance.wallpaperTheming.apps.qt
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.qt = checked }
                        StyledToolTip {
                            text: Translation.tr("Qt and KDE apps, live. Qt apps also need programs.nixbook-shell.appTheming.qt")
                        }
                    }
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.dux";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "folder"
                        text: Translation.tr("Files (Dux)")
                        checked: Config.options.appearance.wallpaperTheming.apps.dux
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.dux = checked }
                        StyledToolTip {
                            text: Translation.tr("Live: Dux Files and its open and save dialogs, in the shell's colours and font")
                        }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.vesktop";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "forum"
                        text: Translation.tr("Discord (Vesktop)")
                        checked: Config.options.appearance.wallpaperTheming.apps.vesktop
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.vesktop = checked }
                        StyledToolTip {
                            text: Translation.tr("Live")
                        }
                    }
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.phoenix";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "chat"
                        text: Translation.tr("Discord Phoenix")
                        checked: Config.options.appearance.wallpaperTheming.apps.phoenix
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.phoenix = checked }
                        StyledToolTip {
                            text: Translation.tr("Live: Discord Phoenix in the theme's colours, light or dark")
                        }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.gmail";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "mail"
                        text: Translation.tr("Gmail (Meru)")
                        checked: Config.options.appearance.wallpaperTheming.apps.gmail
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.gmail = checked }
                        StyledToolTip {
                            text: Translation.tr("Live, through Meru's bridge: every account's Gmail in the theme's colours, light or dark")
                        }
                    }
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.youtubeMusic";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "music_note"
                        text: Translation.tr("YouTube Music")
                        checked: Config.options.appearance.wallpaperTheming.apps.youtubeMusic
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.youtubeMusic = checked }
                        StyledToolTip {
                            text: Translation.tr("Live, through its bridge: always dark (the app has no light look), in the theme's colours")
                        }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.zen";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "public"
                        text: Translation.tr("Zen Browser")
                        checked: Config.options.appearance.wallpaperTheming.apps.zen
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.zen = checked }
                        StyledToolTip {
                            text: Translation.tr("Zen reads them when it starts: while it runs, a notification offers to restart it (tabs restored)")
                        }
                    }
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.zenPages";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "web"
                        text: Translation.tr("Websites (Zen)")
                        checked: Config.options.appearance.wallpaperTheming.apps.zenPages
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.zenPages = checked }
                        StyledToolTip {
                            text: Translation.tr("Live: every web page in the theme's colours (Dark Reader's engine, in nixbook's Zen extension). Pages with their own dark mode may look different")
                        }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.anki";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "school"
                        text: Translation.tr("Anki")
                        checked: Config.options.appearance.wallpaperTheming.apps.anki
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.anki = checked }
                        StyledToolTip {
                            text: Translation.tr("Live, through nixbook-shell's Anki add-on: Anki light or dark as the shell is, in the theme's colours")
                        }
                    }
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.ente";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "photo_library"
                        text: Translation.tr("Ente Photos")
                        checked: Config.options.appearance.wallpaperTheming.apps.ente
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.ente = checked }
                        StyledToolTip {
                            text: Translation.tr("Live: the library and its albums in the theme's colours; a photo opened is still seen on black")
                        }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.apps.mangabox";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableQtApps;
                        buttonIcon: "menu_book"
                        text: Translation.tr("MangaBox (Komga)")
                        checked: Config.options.appearance.wallpaperTheming.apps.mangabox
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.apps.mangabox = checked }
                        StyledToolTip {
                            text: Translation.tr("Live: the library and both readers in the theme's colours")
                        }
                    }
                }
                ConfigSwitch {
                    configKey: "appearance.wallpaperTheming.enableTerminal";
                    enabled: !nixManaged;
                    buttonIcon: "terminal"
                    text: Translation.tr("Terminal")
                    checked: Config.options.appearance.wallpaperTheming.enableTerminal
                    onCheckedChanged: { Config.options.appearance.wallpaperTheming.enableTerminal = checked }
                }
                // The terminal options only act on terminal theming: greyed
                // out while it is off.
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode";
                        enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableTerminal;
                        buttonIcon: "dark_mode"
                        text: Translation.tr("Force dark mode in terminal")
                        checked: Config.options.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode
                        onCheckedChanged: { Config.options.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode = checked }
                    }
                }
                ConfigSpinBox {
                    configKey: "appearance.wallpaperTheming.terminalGenerationProps.harmony";
                    enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableTerminal;
                    icon: "invert_colors"
                    text: Translation.tr("Terminal: Harmony (%)")
                    value: Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmony * 100
                    from: 0; to: 100; stepSize: 10
                    onValueChanged: { Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmony = value / 100 }
                }
                ConfigSpinBox {
                    configKey: "appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold";
                    enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableTerminal;
                    icon: "gradient"
                    text: Translation.tr("Terminal: Harmonize threshold")
                    value: Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold
                    from: 0; to: 100; stepSize: 10
                    onValueChanged: { Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold = value }
                }
                ConfigSpinBox {
                    configKey: "appearance.wallpaperTheming.terminalGenerationProps.termFgBoost";
                    enabled: !nixManaged && Config.options.appearance.wallpaperTheming.enableTerminal;
                    icon: "format_color_text"
                    text: Translation.tr("Terminal: Foreground boost (%)")
                    value: Config.options.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost * 100
                    from: 0; to: 100; stepSize: 10
                    onValueChanged: { Config.options.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost = value / 100 }
                }
            }
        }

        ContentSection {
            icon: "rounded_corner"
            shape: MaterialShape.Shape.Cookie6Sided
            title: Translation.tr("Corners")
            GroupedList {
                ConfigSlider {
                    configKey: "appearance.cornerRoundness";
                    buttonIcon: "rounded_corner"
                    text: Translation.tr("Corner roundness")
                    enabled: !nixManaged
                    from: 0; to: 1.5
                    stopIndicatorValues: [1]
                    value: Config.options.appearance.cornerRoundness
                    onValueChanged: {
                        Config.options.appearance.cornerRoundness = value
                    }
                    StyledToolTip {
                        text: Translation.tr("0: square corners, 1: the theme's own; pills and round buttons stay round")
                    }
                }
            }
        }

        ContentSection {
            icon: "accessibility_new"
            shape: MaterialShape.Shape.Cookie6Sided
            title: Translation.tr("Text and motion")
            GroupedList {
                ConfigSelectionArray {
                    configKey: "appearance.textScale";
                    enabled: !nixManaged
                    icon: "format_size"
                    text: Translation.tr("Text size")
                    currentValue: Config.options.appearance.textScale
                    onSelected: newValue => { Config.options.appearance.textScale = newValue }
                    options: [
                        { displayName: Translation.tr("Small"), value: 0.9 },
                        { displayName: Translation.tr("Normal"), value: 1 },
                        { displayName: Translation.tr("Large"), value: 1.12 },
                        { displayName: Translation.tr("Larger"), value: 1.25 }
                    ]
                }
                ConfigSwitch {
                    configKey: "appearance.reduceMotion";
                    enabled: !nixManaged
                    buttonIcon: "animation"
                    text: Translation.tr("Reduce motion")
                    checked: Config.options.appearance.reduceMotion
                    onCheckedChanged: { Config.options.appearance.reduceMotion = checked }
                    StyledToolTip {
                        text: Translation.tr("Things fade in instead of sliding, growing or bouncing; windows and apps that support it too")
                    }
                }
            }
        }

        ContentSection {
            icon: "motion_mode"
            shape: MaterialShape.Shape.Cookie6Sided
            title: Translation.tr("Transparency")
            GroupedList {
                ConfigSwitch {
                    configKey: "appearance.transparency.enable";
                    enabled: !nixManaged;
                    buttonIcon: "check"
                    text: Translation.tr("Enable")
                    checked: Config.options.appearance.transparency.enable
                    onCheckedChanged: { Config.options.appearance.transparency.enable = checked }
                }
                ConfigSwitch {
                    configKey: "appearance.transparency.automatic";
                    buttonIcon: "auto_awesome"
                    text: Translation.tr("Automatic (from wallpaper)")
                    checked: Config.options.appearance.transparency.automatic
                    enabled: (Config.options.appearance.transparency.enable) && !nixManaged
                    onCheckedChanged: { Config.options.appearance.transparency.automatic = checked }
                }
                ConfigSlider {
                    configKey: "appearance.transparency.backgroundTransparency";
                    buttonIcon: "layers"
                    text: Translation.tr("Background")
                    enabled: (Config.options.appearance.transparency.enable) && !nixManaged
                            && !Config.options.appearance.transparency.automatic
                    from: 0; to: 0.6
                    stopIndicatorValues: [0.11]
                    value: Config.options.appearance.transparency.backgroundTransparency
                    onValueChanged: {
                        Config.options.appearance.transparency.backgroundTransparency = value
                    }
                }
                ConfigSlider {
                    configKey: "appearance.transparency.contentTransparency";
                    buttonIcon: "opacity"
                    text: Translation.tr("Content")
                    enabled: (Config.options.appearance.transparency.enable) && !nixManaged
                            && !Config.options.appearance.transparency.automatic
                    from: 0; to: 1
                    stopIndicatorValues: [0.57]
                    value: Config.options.appearance.transparency.contentTransparency
                    onValueChanged: {
                        Config.options.appearance.transparency.contentTransparency = value
                    }
                }
            }
        }

        ContentSection {
            icon: "text_format"
            shape: MaterialShape.Shape.Arrow
            title: Translation.tr("Fonts")

            GroupedList {
                ConfigTextArea {
                    configKey: "appearance.fonts.main";
                    enabled: !nixManaged;
                    id: mainFontField
                    Layout.fillWidth: true
                    buttonIcon: "font_download"
                    text: Translation.tr("Font family name (e.g., Google Sans Flex)")
                    value: Config.options.appearance.fonts.main
                    onValueChanged: {
                        mainFontDebounceTimer.restart();
                    }

                    Timer {
                        id: mainFontDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.appearance.fonts.main = mainFontField.value;
                        }
                    }
                }

                ConfigTextArea {
                    configKey: "appearance.fonts.numbers";
                    enabled: !nixManaged;
                    id: numbersFontField
                    Layout.fillWidth: true
                    buttonIcon: "123"
                    text: Translation.tr("Numbers family name")
                    value: Config.options.appearance.fonts.numbers
                    onValueChanged: {
                        numbersFontDebounceTimer.restart();
                    }

                    Timer {
                        id: numbersFontDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.appearance.fonts.numbers = numbersFontField.value;
                        }
                    }
                }

                ConfigTextArea {
                    configKey: "appearance.fonts.title";
                    enabled: !nixManaged;
                    id: titleFontField
                    Layout.fillWidth: true
                    buttonIcon: "title"
                    text: Translation.tr("Title family name")
                    value: Config.options.appearance.fonts.title
                    onValueChanged: {
                        titleFontDebounceTimer.restart();
                    }

                    Timer {
                        id: titleFontDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.appearance.fonts.title = titleFontField.value;
                        }
                    }
                }

                ConfigTextArea {
                    configKey: "appearance.fonts.monospace";
                    enabled: !nixManaged;
                    id: monospaceFontField
                    Layout.fillWidth: true
                    buttonIcon: "space_bar"
                    text: Translation.tr("Monospace font name (e.g., JetBrains Mono NF)")
                    value: Config.options.appearance.fonts.monospace
                    onValueChanged: {
                        monospaceFontDebounceTimer.restart();
                    }

                    Timer {
                        id: monospaceFontDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.appearance.fonts.monospace = monospaceFontField.value;
                        }
                    }
                }

                ConfigTextArea {
                    configKey: "appearance.fonts.iconNerd";
                    enabled: !nixManaged;
                    id: iconNerdFontField
                    Layout.fillWidth: true
                    buttonIcon: "emoticon"
                    text: Translation.tr("Nerd Fonts Icons (e.g., JetBrains Mono NF)")
                    value: Config.options.appearance.fonts.iconNerd
                    onValueChanged: {
                        iconNerdFontDebounceTimer.restart();
                    }

                    Timer {
                        id: iconNerdFontDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.appearance.fonts.iconNerd = iconNerdFontField.value;
                        }
                    }
                }

                ConfigTextArea {
                    configKey: "appearance.fonts.reading";
                    enabled: !nixManaged;
                    id: readingFontField
                    Layout.fillWidth: true
                    buttonIcon: "book_ribbon"
                    text: Translation.tr("Reading font name (e.g., Readex Pro)")
                    value: Config.options.appearance.fonts.reading
                    onValueChanged: {
                        readingFontDebounceTimer.restart();
                    }

                    Timer {
                        id: readingFontDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.appearance.fonts.reading = readingFontField.value;
                        }
                    }
                }

                ConfigTextArea {
                    configKey: "appearance.fonts.expressive";
                    enabled: !nixManaged;
                    id: expressiveFontField
                    Layout.fillWidth: true
                    buttonIcon: "mood_heart"
                    text: Translation.tr("Expressive font name (e.g., Space Grotesk)")
                    value: Config.options.appearance.fonts.expressive
                    onValueChanged: {
                        expressiveFontDebounceTimer.restart();
                    }

                    Timer {
                        id: expressiveFontDebounceTimer
                        interval: 1000
                        running: false
                        onTriggered: {
                            Config.options.appearance.fonts.expressive = expressiveFontField.value;
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "settings"
            shape: MaterialShape.Shape.SoftBurst
            title: Translation.tr("Settings Panel")
            GroupedList {
                ConfigSelectionArray {
                    configKey: "settings.style";
                    enabled: !nixManaged;
                    text: Translation.tr("Style")
                    icon: "style"
                    currentValue: Config.options.settings.style
                    onSelected: newValue => { Config.options.settings.style = newValue }
                    options: [
                        { displayName: Translation.tr("Default"), icon: "settings_panorama", value: "default" },
                        { displayName: Translation.tr("Minimal"), icon: "settings_heart", value: "minimal" }
                    ]
                }
            }
        }

        // The nixbook-shell-splash user service reads it before it starts.
        ContentSection {
            icon: "hourglass_top"
            shape: MaterialShape.Shape.Pill
            title: Translation.tr("Loading screen")
            ConfigSwitch {
                configKey: "appearance.loadingScreen.early"
                enabled: !nixManaged
                buttonIcon: "login"
                text: Translation.tr("Show the loading screen from the moment you log in, until the shell is up (from the next login)")
                checked: Config.options.appearance.loadingScreen.early
                onCheckedChanged: Config.options.appearance.loadingScreen.early = checked
                StyledToolTip {
                    text: Translation.tr("Off: the screen after the login screen stays the compositor's own colour, then the desktop draws itself, until the shell shows its own loading screen.")
                }
            }
        }
    }
}
