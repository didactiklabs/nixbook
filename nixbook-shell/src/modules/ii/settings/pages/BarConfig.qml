import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

ContentPage {
    id: page
    forceWidth: true

    property var allWidgets: [
        { id: "leftSidebarButton", name: Translation.tr("DAI's chat button"),    icon: "chat" },
        { id: "workspaces",        name: Translation.tr("Workspaces"),           icon: "steppers" },
        { id: "weatherBar",        name: Translation.tr("Weather"),              icon: "flare" },
        { id: "media",             name: Translation.tr("Media"),                icon: "music_note" },
        { id: "resources",         name: Translation.tr("Resources"),            icon: "empty_dashboard" },
        { id: "systemIcons",       name: Translation.tr("System Icons"),         icon: "info" },
        { id: "notificationButton", name: Translation.tr("Notifications"),       icon: "notifications" },
        { id: "japanesePeek",       name: Translation.tr("Japanese ⇄ my language"), icon: "translate" },
        { id: "networkSpeed",      name: Translation.tr("Network Speed"),        icon: "network_check" },
        { id: "clockWidget",       name: Translation.tr("Clock"),                icon: "schedule" },
        { id: "nextEvent",         name: Translation.tr("Next Event"),           icon: "event_upcoming" },
        { id: "utilButtons",       name: Translation.tr("Util Buttons"),         icon: "toggle_on" },
        { id: "sysTray",           name: Translation.tr("Tray"),                 icon: "inbox" },
        { id: "batteryIndicator",  name: Translation.tr("Battery"),              icon: "battery_android_frame_full" },
        { id: "bluetooth",         name: Translation.tr("Bluetooth"),            icon: "bluetooth" },
        { id: "activeWindow",      name: Translation.tr("Active Window"),        icon: "subtitles" },
        { id: "powerButton",       name: Translation.tr("Power Button"),         icon: "power_settings_new" },
        { id: "updatesCount",      name: Translation.tr("Updates"),              icon: "deployed_code_update" },
        { id: "vpnStatus",         name: Translation.tr("VPN"),                   icon: "vpn_lock" },
        { id: "anthropicUsage",    name: Translation.tr("Claude Usage"),          icon: "data_usage" },
        { id: "desktopControl",    name: Translation.tr("Desktop Control"),       icon: "smart_toy" },
        { id: "kdeConnect",        name: Translation.tr("Phone Connect"),         icon: "devices" },
        { id: "docktoPanel",       name: Translation.tr("Dock to Panel"),        icon: "apps" },
        { id: "visualizer",        name: Translation.tr("Visualizer"),           icon: "graphic_eq" },
        { id: "keyboardLayoutIndicator", name: Translation.tr("Keyboard Layout"), icon: "keyboard" },
        { id: "divisor",            name: Translation.tr("Divider"),             icon: "horizontal_distribute" },
        { id: "launcherButton",     name: Translation.tr("Launcher Button"),     icon: "search" },
        { id: "dynamicIsland",     name: Translation.tr("Dynamic Island"),     icon: "nest_wifi_pro" },
    ]

    function availableFor(section) {
        let used = [
            ...Config.options.bar.layouts.leftLayout,
            ...Config.options.bar.layouts.middleLayout,
            ...Config.options.bar.layouts.rightLayout
        ]
        if (section === "middle" && Config.options.bar.layouts.middleLayout.length > 0) {
            return Config.options.bar.layouts.middleLayout.includes("dynamicIsland") ? [] : allWidgets.filter(w => {
                if (w.id === "dynamicIsland") return false
                if (w.id === "divisor" && Config.options.bar.borderless !== "transparent") return false
                const multipleAllowed = ["visualizer", "divisor"]
                return !used.includes(w.id) || multipleAllowed.includes(w.id)
            })
        }
        const multipleAllowed = ["visualizer", "divisor"]
        return allWidgets.filter(w => {
            if (w.id === "divisor" && Config.options.bar.borderless !== "transparent") return false
            if (w.id === "dynamicIsland" && (Config.options.bar.vertical || section !== "middle")) return false
            return !used.includes(w.id) || multipleAllowed.includes(w.id)
        })
    }

    function getWidgetName(id) {
        const w = allWidgets.find(w => w.id === id)
        return w ? w.name : id
    }

    ColumnLayout {
        id: mainLayout 
        Layout.fillWidth: true   
        Layout.fillHeight: true
        spacing: 20

        ContentSection {
            icon: "monitor"
            shape: MaterialShape.Shape.ClamShell
            shown: Quickshell.screens.length > 1
            title: Translation.tr("Screens")
            ContentSubsection {
                title: Translation.tr("Show bar on")

                ColumnLayout {
                    id: monitorsCol
                    Layout.fillWidth: true
                    spacing: 2

                    Rectangle {
                        id: allRow
                        Layout.fillWidth: true
                        implicitHeight: allSwitchItem.implicitHeight + 16 + 8
                        color: Appearance.colors.colLayer1
                        topLeftRadius: Appearance.rounding.normal
                        topRightRadius: Appearance.rounding.normal
                        bottomLeftRadius: Appearance.rounding.unsharpenmore
                        bottomRightRadius: Appearance.rounding.unsharpenmore

                        ConfigSwitch {
                            configKey: "bar.screenList";
                            enabled: !nixManaged;
                            id: allSwitchItem
                            anchors { fill: parent; margins: 8 }
                            buttonIcon: "tv_displays"
                            text: Translation.tr("All")
                            onCheckedChanged: {
                                if (checked) Config.options.bar.screenList = []
                            }

                            Binding {
                                target: allSwitchItem
                                property: "checked"
                                value: Config.options.bar.screenList.length === 0
                                restoreMode: Binding.RestoreBinding
                            }
                        }
                    }

                    Repeater {
                        model: Quickshell.screens
                        delegate: Rectangle {
                            id: monitorRow
                            required property var modelData
                            required property int index
                            readonly property bool isLast: index === Quickshell.screens.length - 1

                            Layout.fillWidth: true
                            implicitHeight: switchItem.implicitHeight + 16 + 8
                            color: Appearance.colors.colLayer1
                            topLeftRadius:     Appearance.rounding.unsharpenmore
                            topRightRadius:    Appearance.rounding.unsharpenmore
                            bottomLeftRadius:  isLast ? Appearance.rounding.normal : Appearance.rounding.unsharpenmore
                            bottomRightRadius: isLast ? Appearance.rounding.normal : Appearance.rounding.unsharpenmore

                            ConfigSwitch {
                                configKey: "bar.screenList";
                                enabled: !nixManaged;
                                id: switchItem
                                anchors { fill: parent; margins: 8 }
                                buttonIcon: "monitor"
                                text: monitorRow.modelData.name
                                onCheckedChanged: {
                                    const allNames = Quickshell.screens.map(m => m.name)
                                    let list = Config.options.bar.screenList.length === 0 ? allNames.slice() : Config.options.bar.screenList.slice()
                                    if (checked) {
                                        if (!list.includes(monitorRow.modelData.name)) list.push(monitorRow.modelData.name)
                                    } else {
                                        list = list.filter(s => s !== monitorRow.modelData.name)
                                    }
                                    Config.options.bar.screenList = list.length === allNames.length ? [] : list
                                }

                                Binding {
                                    target: switchItem
                                    property: "checked"
                                    value: Config.options.bar.screenList.length === 0 || Config.options.bar.screenList.includes(monitorRow.modelData.name)
                                    restoreMode: Binding.RestoreBinding
                                }
                            }
                        }
                    }
                }
            }
        }

        ContentSection {
            icon: "splitscreen_add"
            shape: MaterialShape.Shape.Cookie6Sided
            title: Translation.tr("Bar layout")

            GroupedList {
                LayoutSection {
                    sectionTitle: Config.options.bar.vertical ? (Config.options.bar.verticalReversed ? Translation.tr("Bottom") : Translation.tr("Top")) : Translation.tr("Left")
                    layout: Config.options.bar.layouts.leftLayout
                    configKey: "bar.layouts.leftLayout"
                    availableWidgets: page.availableFor("left")
                    getWidgetName: page.getWidgetName
                    onUpdate: list => Config.options.bar.layouts.leftLayout = list
                }

                LayoutSection {
                    sectionTitle: Translation.tr("Center")
                    layout: Config.options.bar.layouts.middleLayout
                    configKey: "bar.layouts.middleLayout"
                    availableWidgets: page.availableFor("middle")
                    getWidgetName: page.getWidgetName
                    onUpdate: list => Config.options.bar.layouts.middleLayout = list
                }

                LayoutSection {
                    sectionTitle: Config.options.bar.vertical ? (Config.options.bar.verticalReversed ? Translation.tr("Top") : Translation.tr("Bottom")) : Translation.tr("Right")
                    layout: Config.options.bar.layouts.rightLayout
                    configKey: "bar.layouts.rightLayout"
                    availableWidgets: page.availableFor("right")
                    getWidgetName: page.getWidgetName
                    onUpdate: list => Config.options.bar.layouts.rightLayout = list
                }
            }
        }

        ContentSection {
            icon: "visibility"
            title: Translation.tr("Only when needed")

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Appearance.colors.colSubtext
                text: Translation.tr("These are hidden until they have something to say. Turn one off to keep it always there.")
            }
            GroupedList {
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.media"
                    enabled: !nixManaged
                    buttonIcon: "music_note"
                    text: Translation.tr("What plays")
                    checked: Config.options.bar.onlyWhenNeeded.media
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.media = checked
                }
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.phone"
                    enabled: !nixManaged
                    buttonIcon: "devices"
                    text: Translation.tr("Phone: while connected")
                    checked: Config.options.bar.onlyWhenNeeded.phone
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.phone = checked
                }
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.claudeUsage"
                    enabled: !nixManaged
                    buttonIcon: "data_usage"
                    text: Translation.tr("Claude usage: 25% or less left")
                    checked: Config.options.bar.onlyWhenNeeded.claudeUsage
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.claudeUsage = checked
                }
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.vpn"
                    enabled: !nixManaged
                    buttonIcon: "vpn_lock"
                    text: Translation.tr("VPN: while connected")
                    checked: Config.options.bar.onlyWhenNeeded.vpn
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.vpn = checked
                }
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.microphone"
                    enabled: !nixManaged
                    buttonIcon: "mic"
                    text: Translation.tr("Microphone: while in use")
                    checked: Config.options.bar.onlyWhenNeeded.microphone
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.microphone = checked
                }
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.screenRecord"
                    enabled: !nixManaged
                    buttonIcon: "screen_record"
                    text: Translation.tr("Screen recording: while it runs")
                    checked: Config.options.bar.onlyWhenNeeded.screenRecord
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.screenRecord = checked
                }
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.agentPause"
                    enabled: !nixManaged
                    buttonIcon: "pause"
                    text: Translation.tr("Pause agents: while one acts")
                    checked: Config.options.bar.onlyWhenNeeded.agentPause
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.agentPause = checked
                }
                ConfigSwitch {
                    configKey: "bar.onlyWhenNeeded.updates"
                    enabled: !nixManaged
                    buttonIcon: "deployed_code_update"
                    text: Translation.tr("Updates: one to install, or failed")
                    checked: Config.options.bar.onlyWhenNeeded.updates
                    onCheckedChanged: Config.options.bar.onlyWhenNeeded.updates = checked
                }
            }
        }

        ContentSection {
            icon: "pivot_table_chart"
            shape: MaterialShape.Shape.Gem
            title: Translation.tr("Positioning & Styles")
            GroupedList {
                ConfigSelectionArray {
                    configKey: "bar.bottom";
                    enabled: !nixManaged;
                    text: Translation.tr("Bar position")
                    icon: "swap_vert"
                    currentValue: (Config.options.bar.bottom ? 1 : 0) | (Config.options.bar.vertical ? 2 : 0)
                    onSelected: newValue => {
                        Config.options.bar.bottom = (newValue & 1) !== 0;
                        Config.options.bar.vertical = (newValue & 2) !== 0;
                    }
                    options: [
                        { displayName: Translation.tr("Top"),    icon: "arrow_upward",   value: 0 },
                        { displayName: Translation.tr("Left"),   icon: "arrow_back",     value: 2 },
                        { displayName: Translation.tr("Bottom"), icon: "arrow_downward", value: 1 },
                        { displayName: Translation.tr("Right"),  icon: "arrow_forward",  value: 3 }
                    ]
                }
                ConfigSwitch {
                    configKey: "bar.verticalReversed";
                    shown: Config.options.bar.vertical
                    buttonIcon: "swap_vert"
                    text: Translation.tr("Read the side bar bottom-up (the layout's end on top)")
                    checked: Config.options.bar.verticalReversed
                    onCheckedChanged: { Config.options.bar.verticalReversed = checked; }
                }
                ConfigSelectionArray {
                    configKey: "bar.cornerStyle";
                    enabled: !nixManaged;
                    text: Translation.tr("Bar style")
                    icon: "style"
                    currentValue: Config.options.bar.cornerStyle
                    onSelected: newValue => { Config.options.bar.cornerStyle = newValue; }
                    options: [
                        { displayName: Translation.tr("Hug"),     icon: "line_curve", value: 0 },
                        { displayName: Translation.tr("Float"),   icon: "view_day",   value: 1 },
                        { displayName: Translation.tr("Islands"), icon: "crop_3_2",   value: 2 },
                        { displayName: Translation.tr("M3"), icon: "interests",   value: 3 },
                        { displayName: Translation.tr("Panel"), icon: "toolbar",   value: 4 }
                    ]
                }
                ConfigSelectionArray {
                    configKey: "bar.borderless";
                    enabled: !nixManaged;
                    text: Translation.tr("Group style")
                    icon: "tab_group"
                    currentValue: Config.options.bar.borderless
                    onSelected: newValue => { Config.options.bar.borderless = newValue; }
                    options: [
                        { displayName: Translation.tr(""),          icon: "block",          value: "transparent" },
                        { displayName: Translation.tr("Pills"),     icon: "pill",           value: "pills" },
                        { displayName: Translation.tr("Separated"), icon: "view_column_2",  value: "separated" },
                        { displayName: Translation.tr("Segmented"), icon: "tablet",           value: "segmented" },
                    ]
                }
                ColorSelectionArray {
                    configKey: "bar.groupColor";
                    enabled: !nixManaged;
                    icon: "brush"
                    text: Translation.tr("Group Color")
                    options: ["primaryContainer", "secondaryContainer", "tertiaryContainer", "layer1", "layer0"]
                    currentValue: Config.options.bar.groupColor
                    onSelected: newValue => {
                        Config.options.bar.groupColor = newValue
                    }
                }
                ConfigRow{
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.showBackground";
                        buttonIcon: "variable_insert"
                        text: Translation.tr("Show Background")
                        enabled: (Config.options.bar.cornerStyle === 0 || Config.options.bar.cornerStyle === 1) && !nixManaged
                        checked: Config.options.bar.showBackground
                        onCheckedChanged: { Config.options.bar.showBackground = checked; }
                    }
                    ConfigSelectionArray {
                        configKey: "bar.autoHide.enable";
                        enabled: !nixManaged;
                        text: Translation.tr("Autohide")
                        icon: "preview_off"
                        currentValue: Config.options.bar.autoHide.enable
                        onSelected: newValue => { Config.options.bar.autoHide.enable = newValue; }
                        options: [
                            { displayName: Translation.tr("No"),  icon: "close", value: false },
                            { displayName: Translation.tr("Yes"), icon: "check", value: true }
                        ]
                    }
                }
                ConfigSwitch {
                    configKey: "bar.centerOnlyReserveFrame";
                    buttonIcon: "expand"
                    enabled: (Config.options.bar.showFrame) && !nixManaged
                    text: Translation.tr("Overlap windows when center-only")
                    checked: Config.options.bar.centerOnlyReserveFrame
                    onCheckedChanged: { Config.options.bar.centerOnlyReserveFrame = checked; }
                }
                ConfigRow {
                    ConfigSwitch {
                        configKey: "bar.showFrame";
                        enabled: !nixManaged;
                        buttonIcon: "panorama_wide_angle"
                        text: Translation.tr("Show Frame")
                        checked: Config.options.bar.showFrame

                        property bool switchReady: false
                        Component.onCompleted: Qt.callLater(() => switchReady = true)

                        onCheckedChanged: {
                            if (switchReady && checked) {
                                GlobalStates.refreshBar();
                            }
                            Config.options.bar.showFrame = checked;
                        }
                    }
                    ConfigSwitch {
                        configKey: "bar.followFrameColor";
                        buttonIcon: "colors"
                        enabled: (Config.options.bar.showFrame) && !nixManaged
                        text: Translation.tr("Follow Frame Color")
                        checked: Config.options.bar.followFrameColor
                        onCheckedChanged: { Config.options.bar.followFrameColor = checked; }
                    }
                }
                ConfigSpinBox {
                    configKey: "bar.frameThickness";
                    enabled: !nixManaged;
                    icon: "eraser_size_1"
                    text: Translation.tr("Frame thickness")
                    value: Config.options.bar.frameThickness
                    from: 2
                    to: 10
                    stepSize: 1
                    onValueChanged: {
                        Config.options.bar.frameThickness = value;
                    }
                }
                ColorSelectionArray {
                    configKey: "bar.frameColor";
                    enabled: !nixManaged;
                    icon: "imagesearch_roller"
                    text: Translation.tr("Frame Color")
                    options: ["primaryContainer", "secondaryContainer", "tertiaryContainer", "layer0", "black"] // sorry only solid colors transparency looks bad
                    currentValue: Config.options.bar.frameColor
                    onSelected: newValue => {
                        Config.options.bar.frameColor = newValue
                    }
                }
            }
        }

        ContentSection {
            icon: "nest_wifi_pro"
            shape: MaterialShape.Shape.Cookie4Sided
            title: Translation.tr("Dynamic Island")

            GroupedList {
                ConfigSelectionArray {
                    configKey: "bar.dynamicIsland.leftWidget";
                    enabled: !nixManaged;
                    text: Translation.tr("Left widget")
                    icon: "right_panel_open"
                    currentValue: Config.options.bar.dynamicIsland.leftWidget
                    onSelected: newValue => { Config.options.bar.dynamicIsland.leftWidget = newValue; }
                    options: [
                        { displayName: Translation.tr(""),    icon: "block",        value: "none" },
                        { displayName: Translation.tr("Clock"),   icon: "schedule",     value: "clockWidget" },
                        { displayName: Translation.tr("Weather"), icon: "partly_cloudy_day", value: "weatherBar" },
                        { displayName: Translation.tr("Updates"), icon: "update",       value: "updatesCount" }
                    ]
                }
                ConfigSelectionArray {
                    configKey: "bar.dynamicIsland.rightWidget";
                    enabled: !nixManaged;
                    text: Translation.tr("Right widget")
                    icon: "left_panel_open"
                    currentValue: Config.options.bar.dynamicIsland.rightWidget
                    onSelected: newValue => { Config.options.bar.dynamicIsland.rightWidget = newValue; }
                    options: [
                        { displayName: Translation.tr(""),         icon: "block",        value: "none" },
                        { displayName: Translation.tr("System icons"), icon: "settings",     value: "systemIcons" },
                        { displayName: Translation.tr("Tray"),  icon: "apps",         value: "sysTray" },
                        { displayName: Translation.tr("Util buttons"), icon: "widgets",   value: "utilButtons" }
                    ]
                }
            }

            ContentSubsection {
                Layout.topMargin: 10
                title: Translation.tr("Media")
                GroupedList {
                    ConfigSelectionArray {
                        configKey: "bar.dynamicIsland.visualizerStyle";
                        enabled: !nixManaged;
                        text: Translation.tr("Visualizer style")
                        icon: "graphic_eq"
                        currentValue: Config.options.bar.dynamicIsland.visualizerStyle
                        onSelected: newValue => { Config.options.bar.dynamicIsland.visualizerStyle = newValue; }
                        options: [
                            { displayName: Translation.tr(""),      icon: "block",       value: "none" },
                            { displayName: Translation.tr("Dots"),  icon: "steppers",     value: "dots" },
                            { displayName: Translation.tr("Wave"),  icon: "ssid_chart",   value: "wave" }
                        ]
                    }
                    ConfigSwitch {
                        configKey: "bar.dynamicIsland.showMediaControls";
                        enabled: !nixManaged;
                        buttonIcon: "play_circle"
                        text: Translation.tr("Show media controls")
                        checked: Config.options.bar.dynamicIsland.showMediaControls
                        onCheckedChanged: { Config.options.bar.dynamicIsland.showMediaControls = checked; }
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Square
            icon: "inbox_customize"
            title: Translation.tr("Tray")
            GroupedList {
                ConfigSwitch {
                    configKey: "tray.invertPinnedItems";
                    enabled: !nixManaged;
                    buttonIcon: "keep"; text: Translation.tr("Make icons pinned by default")
                    checked: Config.options.tray.invertPinnedItems
                    onCheckedChanged: { Config.options.tray.invertPinnedItems = checked; }
                }
                ConfigSwitch {
                    configKey: "tray.monochromeIcons";
                    enabled: !nixManaged;
                    buttonIcon: "colors"; text: Translation.tr("Tint icons")
                    checked: Config.options.tray.monochromeIcons
                    onCheckedChanged: { Config.options.tray.monochromeIcons = checked; }
                }
            }
        }

        ContentSection {
            icon: "vertical_align_center"
            shape: MaterialShape.Shape.Diamond
            title: Translation.tr("Divider")

            GroupedList {
                ConfigSelectionArray {
                    configKey: "bar.divider.style";
                    enabled: !nixManaged;
                    text: Translation.tr("Style")
                    icon: "style"
                    currentValue: Config.options.bar.divider.style
                    onSelected: newValue => { Config.options.bar.divider.style = newValue; }
                    options: [
                        { displayName: Translation.tr("Line"),  icon: "more_vert",       value: "rect" },
                        { displayName: Translation.tr("Dot"),   icon: "fiber_manual_record", value: "dot" },
                        { displayName: Translation.tr("Space"), icon: "space_bar",       value: "space" }
                    ]
                }
                ConfigSpinBox {
                    configKey: "bar.divider.spacing";
                    icon: "width"
                    enabled: (Config.options.bar.divider.style === "space") && !nixManaged
                    text: Translation.tr("Space width (px)")
                    value: Config.options.bar.divider.spacing
                    from: 4
                    to: 400
                    stepSize: 2
                    onValueChanged: {
                        Config.options.bar.divider.spacing = value;
                    }
                }
            }
        }

        ContentSection {
            icon: "buttons_alt"
            shape: MaterialShape.Shape.SoftBurst
            title: Translation.tr("Utility buttons")

            GroupedList {
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showScreenSnip";
                        enabled: !nixManaged;
                        buttonIcon: "screenshot_region"
                        text: Translation.tr("Screen snip")
                        checked: Config.options.bar.utilButtons.showScreenSnip
                        onCheckedChanged: { Config.options.bar.utilButtons.showScreenSnip = checked }
                    }
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showColorPicker";
                        enabled: !nixManaged;
                        buttonIcon: "colorize"
                        text: Translation.tr("Color picker")
                        checked: Config.options.bar.utilButtons.showColorPicker
                        onCheckedChanged: { Config.options.bar.utilButtons.showColorPicker = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showKeyboardToggle";
                        enabled: !nixManaged;
                        buttonIcon: "keyboard"
                        text: Translation.tr("Keyboard toggle")
                        checked: Config.options.bar.utilButtons.showKeyboardToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showKeyboardToggle = checked }
                    }
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showMicToggle";
                        enabled: !nixManaged;
                        buttonIcon: "mic"
                        text: Translation.tr("Mic toggle")
                        checked: Config.options.bar.utilButtons.showMicToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showMicToggle = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showDarkModeToggle";
                        enabled: !nixManaged;
                        buttonIcon: "dark_mode"
                        text: Translation.tr("Dark/Light toggle")
                        checked: Config.options.bar.utilButtons.showDarkModeToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showDarkModeToggle = checked }
                    }
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showPerformanceProfileToggle";
                        enabled: !nixManaged;
                        buttonIcon: "speed"
                        text: Translation.tr("Performance Profile")
                        checked: Config.options.bar.utilButtons.showPerformanceProfileToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showPerformanceProfileToggle = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showScreenRecord";
                        enabled: !nixManaged;
                        buttonIcon: "screen_record"
                        text: Translation.tr("Record Screen")
                        checked: Config.options.bar.utilButtons.showScreenRecord
                        onCheckedChanged: { Config.options.bar.utilButtons.showScreenRecord = checked }
                    }
                    ConfigSwitch {
                        configKey: "bar.utilButtons.showWallpaperToggle";
                        enabled: !nixManaged;
                        buttonIcon: "imagesmode"
                        text: Translation.tr("Wallpapers Toggle")
                        checked: Config.options.bar.utilButtons.showWallpaperToggle
                        onCheckedChanged: { Config.options.bar.utilButtons.showWallpaperToggle = checked }
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Cookie12Sided
            icon: "steppers"; title: Translation.tr("Workspaces")
            GroupedList {
                ConfigSwitch {
                    configKey: "bar.workspaces.alwaysShowNumbers";
                    enabled: !nixManaged;
                    buttonIcon: "counter_1"; text: Translation.tr("Always show numbers")
                    checked: Config.options.bar.workspaces.alwaysShowNumbers
                    onCheckedChanged: { Config.options.bar.workspaces.alwaysShowNumbers = checked; }
                }
                ConfigSelectionArray {
                    configKey: "bar.workspaces.numberMap";
                    enabled: !nixManaged;
                    text: Translation.tr("Numbers style")
                    icon: "looks_3"
                    currentValue: JSON.stringify(Config.options.bar.workspaces.numberMap)
                    onSelected: newValue => {
                        Config.options.bar.workspaces.numberMap = JSON.parse(newValue)
                    }
                    options: [
                        { displayName: Translation.tr("Normal"),    icon: "timer_10",        value: '[]' },
                        { displayName: Translation.tr("Han chars"), icon: "glyphs",          value: '["一","二","三","四","五","六","七","八","九","十","十一","十二","十三","十四","十五","十六","十七","十八","十九","二十"]' },
                        { displayName: Translation.tr("Roman"),     icon: "account_balance", value: '["I","II","III","IV","V","VI","VII","VIII","IX","X","XI","XII","XIII","XIV","XV","XVI","XVII","XVIII","XIX","XX"]' }
                    ]
                }
                ConfigSwitch {
                    configKey: "bar.workspaces.showAppIcons";
                    enabled: !nixManaged;
                    buttonIcon: "award_star"; text: Translation.tr("Show app icons")
                    checked: Config.options.bar.workspaces.showAppIcons
                    onCheckedChanged: { Config.options.bar.workspaces.showAppIcons = checked; }
                }
                ConfigSpinBox {
                    configKey: "bar.workspaces.shown";
                    enabled: !nixManaged;
                    icon: "view_column"; text: Translation.tr("Workspaces shown")
                    value: Config.options.bar.workspaces.shown
                    from: 1; to: 30
                    onValueChanged: { Config.options.bar.workspaces.shown = value; }
                }
                ConfigSelectionArray {
                    configKey: "bar.workspaces.indicatorStyle";
                    enabled: !nixManaged;
                    text: Translation.tr("Indicator style")
                    icon: "page_control"
                    currentValue: Config.options.bar.workspaces.indicatorStyle ?? "icon"
                    onSelected: newValue => {
                        Config.options.bar.workspaces.indicatorStyle = newValue
                    }
                    options: [
                        { displayName: Translation.tr("Dots"),  icon: "radio_button_checked",   value: "dot" },
                        { displayName: Translation.tr("Icons"), icon: "interests",              value: "icon" },
                    ]
                }
            }
        }

        ContentSection {
            icon: "empty_dashboard"
            shape: MaterialShape.Shape.Burst
            title: Translation.tr("Resources")

            GroupedList {
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.resources.alwaysShowCpu";
                        enabled: !nixManaged;
                        buttonIcon: "planner_review"
                        text: Translation.tr("CPU")
                        checked: Config.options.bar.resources.alwaysShowCpu
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowCpu = checked }
                    }
                    ConfigSwitch {
                        configKey: "bar.resources.alwaysShowCpuTemp";
                        enabled: !nixManaged;
                        buttonIcon: "thermostat"
                        text: Translation.tr("CPU Temperature")
                        checked: Config.options.bar.resources.alwaysShowCpuTemp
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowCpuTemp = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.resources.alwaysShowRam";
                        enabled: !nixManaged;
                        buttonIcon: "memory"
                        text: Translation.tr("RAM")
                        checked: Config.options.bar.resources.alwaysShowRam
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowRam = checked }
                    }
                    ConfigSwitch {
                        configKey: "bar.resources.alwaysShowDisk";
                        enabled: !nixManaged;
                        buttonIcon: "storage"
                        text: Translation.tr("Disk")
                        checked: Config.options.bar.resources.alwaysShowDisk
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowDisk = checked }
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSwitch {
                        configKey: "bar.resources.alwaysShowSwap";
                        enabled: !nixManaged;
                        buttonIcon: "swap_horiz"
                        text: Translation.tr("Swap")
                        checked: Config.options.bar.resources.alwaysShowSwap
                        onCheckedChanged: { Config.options.bar.resources.alwaysShowSwap = checked }
                    }
                }
                ConfigSelectionArray {
                    configKey: "bar.resources.style";
                    enabled: !nixManaged;
                    text: Translation.tr("Style")
                    icon: "style"
                    currentValue: Config.options.bar.resources.style
                    onSelected: newValue => { Config.options.bar.resources.style = newValue; }
                    options: [
                        { displayName: Translation.tr("Filled"),    icon: "incomplete_circle",  value: "filled" },
                        { displayName: Translation.tr("Outline"),   icon: "circles",            value: "outline" }
                    ]
                }
                ConfigSwitch {
                    configKey: "bar.resources.showValue";
                    enabled: !nixManaged;
                    buttonIcon: "decimal_increase"; text: Translation.tr("Show Percentage")
                    checked: Config.options.bar.resources.showValue
                    onCheckedChanged: { Config.options.bar.resources.showValue = checked; }
                }
                ConfigSpinBox {
                    configKey: "resources.updateInterval";
                    enabled: !nixManaged;
                    icon: "av_timer"
                    text: Translation.tr("Polling interval (ms)")
                    value: Config.options.resources.updateInterval
                    from: 100
                    to: 10000
                    stepSize: 100
                    onValueChanged: {
                        Config.options.resources.updateInterval = value;
                    }
                }
            }
        }

        ContentSection {
            icon: "music_note"
            shape: MaterialShape.Shape.Sunny
            title: Translation.tr("Media")

            GroupedList {
                ConfigTextArea {
                    configKey: "bar.media.preferredPlayer";
                    enabled: !nixManaged;
                    id: preferredPlayerField
                    Layout.fillWidth: true
                    buttonIcon: "play_circle"
                    text: Translation.tr("Preferred Player")
                    placeholderText: Translation.tr("e.g. spotify, firefox")
                    value: Config.options.bar.media.preferredPlayer
                    onValueChanged: {
                        mediaDebounceTimer.restart();
                    }

                    Timer {
                        id: mediaDebounceTimer
                        interval: 600
                        repeat: false
                        onTriggered: {
                            Config.options.bar.media.preferredPlayer = preferredPlayerField.value;
                        }
                    }
                }
                ConfigSwitch {
                    configKey: "bar.media.alwaysVisible";
                    enabled: !nixManaged;
                    buttonIcon: "keep"; text: Translation.tr("Pin media controls")
                    checked: Config.options.bar.media.alwaysVisible
                    onCheckedChanged: { Config.options.bar.media.alwaysVisible = checked; }
                }
                ConfigSwitch {
                    configKey: "bar.media.onlyTitle";
                    enabled: !nixManaged;
                    buttonIcon: "titlecase"; text: Translation.tr("Show only title")
                    checked: Config.options.bar.media.onlyTitle
                    onCheckedChanged: { Config.options.bar.media.onlyTitle = checked; }
                }
                ConfigSpinBox {
                    configKey: "bar.media.maxWidth";
                    enabled: !nixManaged;
                    icon: "width"
                    text: Translation.tr("Max media width")
                    value: Config.options.bar.media.maxWidth
                    from: 100
                    to: 500
                    stepSize: 10
                    onValueChanged: {
                        Config.options.bar.media.maxWidth = value;
                    }
                }
            }
        }

        ContentSection {
            shape: MaterialShape.Shape.Puffy
            icon: "tooltip"; title: Translation.tr("Tooltips")
            GroupedList {
                ConfigSwitch {
                    configKey: "bar.tooltips.enable";
                    enabled: !nixManaged;
                    buttonIcon: "visibility"; text: Translation.tr("Enable")
                    checked: Config.options.bar.tooltips.enable
                    onCheckedChanged: { Config.options.bar.tooltips.enable = checked; }
                }
                ConfigSwitch {
                    configKey: "bar.tooltips.clickToShow";
                    buttonIcon: "ads_click"; text: Translation.tr("Click to show")
                    checked: Config.options.bar.tooltips.clickToShow
                    onCheckedChanged: { Config.options.bar.tooltips.clickToShow = checked; }
                    enabled: (Config.options.bar.tooltips.enable) && !nixManaged
                }
            }
        }
    }
}
