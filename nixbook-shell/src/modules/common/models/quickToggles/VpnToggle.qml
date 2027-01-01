import qs
import qs.services
import qs.modules.common

// The VPNs (Tailscale, NetBird): their panel, in the bar, whose widget is
// hidden while none is connected.
QuickToggleModel {
    readonly property var on: [VpnState.tsConnected ? "Tailscale" : "", VpnState.nbConnected ? "NetBird" : ""].filter(n => n !== "")
    name: Translation.tr("VPN")
    statusText: VpnState.busy ? Translation.tr("Connecting…") : on.length > 0 ? on.join(", ") : Translation.tr("Off")
    toggled: on.length > 0
    icon: "vpn_lock"
    available: VpnState.tsAvailable || VpnState.nbAvailable
    mainAction: () => {
        if (!GlobalStates.sidebarRightPinned) GlobalStates.sidebarRightOpen = false;
        GlobalStates.barPanelAsked("vpn");
    }
    tooltipText: Translation.tr("VPN: connect, disconnect, switch")
}
