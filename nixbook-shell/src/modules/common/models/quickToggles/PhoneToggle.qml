import qs
import qs.services
import qs.modules.common

// The phone (KDE Connect): its panel, in the bar, whose widget is hidden
// while no phone is connected.
QuickToggleModel {
    readonly property var device: KdeConnect.primaryDevice
    name: Translation.tr("Phone")
    statusText: device?.reachable ? (device.name ?? Translation.tr("Connected")) : Translation.tr("Not connected")
    toggled: device?.reachable ?? false
    icon: "smartphone"
    available: KdeConnect.available
    mainAction: () => {
        if (!GlobalStates.sidebarRightPinned) GlobalStates.sidebarRightOpen = false;
        GlobalStates.barPanelAsked("phone");
    }
    tooltipText: Translation.tr("Your phone: find it, send files, pair one")
}
