import qs
import qs.services
import qs.modules.common

// The VPNs (Tailscale, NetBird): opens their dialog in the panel.
QuickToggleModel {
    readonly property var on: [VpnState.tsConnected ? "Tailscale" : "", VpnState.nbConnected ? "NetBird" : ""].filter(n => n !== "")
    name: Translation.tr("VPN")
    statusText: VpnState.busy ? Translation.tr("Connecting…") : on.length > 0 ? on.join(", ") : Translation.tr("Off")
    toggled: on.length > 0
    icon: "vpn_lock"
    available: VpnState.tsAvailable || VpnState.nbAvailable
    mainAction: () => {
        GlobalStates.sidebarRightDialog = "vpn";
    }
    tooltipText: Translation.tr("VPN: connect, disconnect, switch")
}
