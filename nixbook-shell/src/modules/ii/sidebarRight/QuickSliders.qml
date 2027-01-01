import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

// Slim rows: what it is (a click mutes), the slider (the wheel too), how
// much, and which device (its dialog).
ColumnLayout {
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    spacing: 0

    // 5 % a notch, a touchpad's small steps in proportion.
    component RowWheel: WheelHandler {
        id: rowWheel
        signal stepped(real by)
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => rowWheel.stepped(event.angleDelta.y / 120 * 0.05)
    }
    function stepVolume(audio, by) {
        if (audio) audio.volume = Math.max(0, Math.min(Math.max(1, audio.volume), audio.volume + by));
    }

    Loader {
        Layout.fillWidth: true
        visible: active
        active: Config.options.sidebar.quickSliders.showBrightness
        sourceComponent: RowLayout {
            spacing: 10
            // Below the divider the slider dims with gamma, past what the
            // backlight can do.
            readonly property bool usingGamma: NightLightService.gamma !== 100
            RowWheel {
                onStepped: by => {
                    if (NightLightService.gamma !== 100) NightLightService.setGamma(100);
                    root.brightnessMonitor?.setBrightness(Math.max(0.01, Math.min(1, root.brightnessMonitor.brightness + by)));
                }
            }
            RowIcon {
                text: parent.usingGamma ? "wb_twilight" : "brightness_medium"
            }
            QuickSlider {
                stopIndicatorValues: parent.usingGamma && root.brightnessMonitor?.brightness !== 0 ? [0.3 + root.brightnessMonitor?.brightness * 0.7] : []
                dividerValues: [0.3]
                value: !parent.usingGamma ? 0.3 + root.brightnessMonitor?.brightness * 0.7 : (NightLightService.gamma - NightLightService.gammaLowerLimit) / (100 - NightLightService.gammaLowerLimit) * 0.3
                tooltipContent: !parent.usingGamma ? `${Math.round(root.brightnessMonitor?.brightness * 100)}%` : `${Translation.tr("Gamma")} ${NightLightService.gamma}%`
                onMoved: {
                    if (value >= 0.3) {
                        // 0.3 - 1.0 brightness
                        root.brightnessMonitor.setBrightness((value - 0.3) / 0.7);
                        if (NightLightService.gamma !== 100) {
                            NightLightService.setGamma(100);
                        }
                    } else {
                        // 0 - 0.3 gamma
                        if (root.brightnessMonitor.brightness !== 0) {
                            root.brightnessMonitor.setBrightness(0);
                        }
                        NightLightService.setGamma((value / 0.3 * (100 - NightLightService.gammaLowerLimit) + NightLightService.gammaLowerLimit));
                    }
                }
            }
            RowValue {
                text: `${parent.usingGamma ? NightLightService.gamma : Math.round((root.brightnessMonitor?.brightness ?? 0) * 100)}%`
            }
            Item { implicitWidth: 22 } // the device buttons' column
        }
    }

    Loader {
        Layout.fillWidth: true
        visible: active
        active: Config.options.sidebar.quickSliders.showVolume
        sourceComponent: RowLayout {
            spacing: 10
            RowWheel { onStepped: by => root.stepVolume(Audio.sink?.audio, by) }
            RowIcon {
                tip: Audio.sink?.audio?.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                onClicked: Audio.toggleMute()
                text: Audio.sink?.audio?.muted ? "volume_off" : "volume_up"
            }
            QuickSlider {
                value: Audio.sink?.audio?.volume ?? 0
                onMoved: {
                    if (Audio.sink?.audio)
                        Audio.sink.audio.volume = value
                }
            }
            RowValue {
                text: `${Math.round((Audio.sink?.audio?.volume ?? 0) * 100)}%`
            }
            DeviceButton { dialog: "audioOutput"; device: Audio.friendlyDeviceName(Audio.sink) }
        }
    }

    Loader {
        Layout.fillWidth: true
        visible: active
        active: Config.options.sidebar.quickSliders.showMic
        sourceComponent: RowLayout {
            spacing: 10
            RowWheel { onStepped: by => root.stepVolume(Audio.source?.audio, by) }
            RowIcon {
                tip: Audio.micMuted ? Translation.tr("Unmute") : Translation.tr("Mute")
                onClicked: Audio.toggleMicMute()
                text: Audio.micMuted ? "mic_off" : "mic"
            }
            QuickSlider {
                value: Audio.source?.audio?.volume ?? 0
                onMoved: {
                    if (Audio.source?.audio)
                        Audio.source.audio.volume = value
                }
            }
            RowValue {
                text: `${Math.round((Audio.source?.audio?.volume ?? 0) * 100)}%`
            }
            DeviceButton { dialog: "audioInput"; device: Audio.friendlyDeviceName(Audio.source) }
        }
    }

    component QuickSlider: StyledSlider {
        Layout.fillWidth: true
        configuration: StyledSlider.Configuration.S
        handleHeight: 26
        topPadding: 2
        bottomPadding: 2
        stopIndicatorValues: []
    }

    component RowIcon: MaterialSymbol {
        id: rowIcon
        property string tip: ""
        signal clicked()
        Layout.leftMargin: 6
        iconSize: 20
        color: iconMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        MouseArea {
            id: iconMouse
            anchors.fill: parent
            anchors.margins: -5
            enabled: rowIcon.tip.length > 0
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: rowIcon.clicked()
        }
        StyledToolTip {
            text: rowIcon.tip
            extraVisibleCondition: iconMouse.containsMouse
        }
    }

    // Which device: its name, and its dialog to pick another.
    component DeviceButton: MaterialSymbol {
        id: deviceButton
        property string dialog
        property string device
        Layout.rightMargin: 2
        text: "chevron_right"
        iconSize: 20
        color: deviceMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
        MouseArea {
            id: deviceMouse
            anchors.fill: parent
            anchors.margins: -5
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: GlobalStates.sidebarRightDialog = deviceButton.dialog
        }
        StyledToolTip {
            text: deviceButton.device
            extraVisibleCondition: deviceMouse.containsMouse
        }
    }

    component RowValue: StyledText {
        Layout.preferredWidth: 38
        Layout.rightMargin: 4
        horizontalAlignment: Text.AlignRight
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
}
