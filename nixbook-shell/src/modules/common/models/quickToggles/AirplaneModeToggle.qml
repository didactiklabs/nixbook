import QtQuick
import qs.services
import qs.modules.common

QuickToggleModel {
    name: Translation.tr("Airplane mode")
    statusText: AirplaneMode.active ? Translation.tr("Radios off") : Translation.tr("Off")
    available: AirplaneMode.available
    toggled: AirplaneMode.active
    icon: AirplaneMode.active ? "flight" : "airplanemode_inactive"
    mainAction: () => AirplaneMode.toggle()
    tooltipText: Translation.tr("Airplane mode: Wi-Fi, Bluetooth and mobile off, back as they were after")
    Component.onCompleted: AirplaneMode.refresh()
}
