import qs
import qs.services
import qs.modules.common

// The phone (KDE Connect): opens its dialog in the panel.
QuickToggleModel {
    readonly property var device: KdeConnect.primaryDevice
    name: Translation.tr("Phone")
    statusText: device?.reachable ? (device.name ?? Translation.tr("Connected")) : Translation.tr("Not connected")
    toggled: device?.reachable ?? false
    icon: "smartphone"
    available: KdeConnect.available
    mainAction: () => {
        GlobalStates.sidebarRightDialog = "phone";
    }
    tooltipText: Translation.tr("Your phone: find it, send files, pair one")
}
