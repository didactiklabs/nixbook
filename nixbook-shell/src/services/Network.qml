pragma Singleton
pragma ComponentBehavior: Bound

// Took many bits from https://github.com/caelestia-dots/shell (GPLv3)

import Quickshell
import Quickshell.Io
import QtQuick
import qs.services.network

/**
 * Network service with nmcli.
 */
Singleton {
    id: root

    property bool wifi: true
    property bool ethernet: false

    property bool wifiEnabled: false
    property bool wifiScanning: false
    property WifiAccessPoint wifiConnectTarget
    readonly property list<WifiAccessPoint> wifiNetworks: []
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null
    readonly property list<var> friendlyWifiNetworks: [...wifiNetworks].sort((a, b) => {
        if (a.active && !b.active)
            return -1;
        if (!a.active && b.active)
            return 1;
        return b.strength - a.strength;
    })
    property string wifiStatus: "disconnected"

    property string networkName: ""
    property bool networkNameKnown: false // nmcli answered once
    property int networkStrength
    property string networkInterface: ""
    property string ipAddress: ""
    property string publicIpAddress: ""
    property string gateway: ""
    property string macAddress: ""
    property string materialSymbol: root.ethernet
        ? "lan"
        : (root.wifiEnabled && root.wifiStatus === "connected")
            ? (
                (root.active?.strength ?? 0) > 83 ? "signal_wifi_4_bar" :
                (root.active?.strength ?? 0) > 67 ? "network_wifi" :
                (root.active?.strength ?? 0) > 50 ? "network_wifi_3_bar" :
                (root.active?.strength ?? 0) > 33 ? "network_wifi_2_bar" :
                (root.active?.strength ?? 0) > 17 ? "network_wifi_1_bar" :
                "signal_wifi_0_bar"
            )
            : (root.wifiStatus === "connecting")
                ? "signal_wifi_statusbar_not_connected"
                : (root.wifiStatus === "disconnected")
                    ? "wifi_find"
                    : (root.wifiStatus === "disabled")
                        ? "signal_wifi_off"
                        : "signal_wifi_bad"

    // Control
    function enableWifi(enabled = true): void {
        const cmd = enabled ? "on" : "off";
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd]);
    }

    function toggleWifi(): void {
        enableWifi(!wifiEnabled);
    }

    function rescanWifi(): void {
        wifiScanning = true;
        rescanProcess.running = true;
    }

    function connectToWifiNetwork(accessPoint: WifiAccessPoint): void {
        if (!accessPoint || accessPoint.active || connectProc.running) return;
        accessPoint.askingPassword = false;
        root.wifiConnectTarget = accessPoint;
        connectProc.exec({
            "environment": { "LANG": "C", "LC_ALL": "C", "SSID": accessPoint.ssid },
            "command": ["sh", "-c", accessPoint.isEnterprise
                // `dev wifi connect` can't set up 802.1X: bring up the saved
                // profile, or ask for the credentials (changePassword creates it)
                ? 'if nmcli -g NAME connection show | grep -Fxq -- "$SSID"; then exec nmcli connection up id "$SSID"; fi; echo "Secrets were required" >&2; exit 4'
                // We use this instead of `nmcli connection up SSID` because this also creates a connection profile
                : 'nmcli dev wifi connect "$SSID"']
        });
    }

    function openPublicWifiPortal() {
        AppLaunch.openUrl("https://nmcheck.gnome.org/") // From some StackExchange thread, seems to work
    }

    function changePassword(network: WifiAccessPoint, password: string, username = ""): void {
        if (!network || connectProc.running) return;
        network.askingPassword = false;
        root.wifiConnectTarget = network;
        if (network.isEnterprise) {
            // WPA-Enterprise: a saved profile (possibly set up by hand, e.g. TTLS
            // or a CA certificate in nm-connection-editor) only gets the new
            // credentials; otherwise one is created with PEAP/MSCHAPv2, what
            // eduroam and most corporate networks use.
            connectProc.exec({
                "environment": { "LANG": "C", "LC_ALL": "C", "SSID": network.ssid, "IDENTITY": username, "PASSWORD": password },
                "command": ["sh", "-c", 'if nmcli -g NAME connection show | grep -Fxq -- "$SSID"; then '
                    + 'nmcli connection modify id "$SSID" 802-1x.identity "$IDENTITY" 802-1x.password "$PASSWORD"; '
                    + 'else nmcli connection add type wifi con-name "$SSID" ssid "$SSID" wifi-sec.key-mgmt wpa-eap '
                    + '802-1x.eap peap 802-1x.phase2-auth mschapv2 802-1x.identity "$IDENTITY" 802-1x.password "$PASSWORD"; '
                    + 'fi && nmcli connection up id "$SSID"']
            });
            return;
        }
        // A failed `dev wifi connect` deletes the profile it created, so there is
        // nothing to `connection modify`: connect again with the password (it
        // updates a saved profile's key too).
        connectProc.exec({
            "environment": { "LANG": "C", "LC_ALL": "C", "SSID": network.ssid, "PASSWORD": password },
            "command": ["sh", "-c", 'nmcli dev wifi connect "$SSID" password "$PASSWORD"']
        });
    }

    Process {
        id: enableWifiProc
    }

    Process {
        id: connectProc
        property bool needsSecrets: false
        onRunningChanged: if (running) needsSecrets = false
        stdout: SplitParser {
            onRead: line => {
                getNetworks.running = true
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (/secrets were required|password|encryption key/i.test(line))
                    connectProc.needsSecrets = true;
                else
                    console.warn("[Network] nmcli:", line);
            }
        }
        onExited: (exitCode, exitStatus) => {
            const target = root.wifiConnectTarget;
            root.wifiConnectTarget = null;
            if (target) target.askingPassword = exitCode !== 0 && connectProc.needsSecrets;
            getNetworks.running = true;
        }
    }

    Process {
        id: disconnectProc
        stdout: SplitParser {
            onRead: getNetworks.running = true
        }
    }

    Process {
        id: rescanProcess
        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]
        // On exit, not on the first line: a failed scan prints nothing and
        // left the spinner on.
        onExited: {
            root.wifiScanning = false;
            getNetworks.running = true;
        }
    }

    // Status update
    function update() {
        updateConnectionType.startCheck();
        wifiStatusProcess.running = true
        updateNetworkName.running = true;
        updateNetworkStrength.running = true;
        updateNetworkDetails.running = true; // public IP too, if the connection changed
        getNetworks.running = true; // `active` (the bar's signal icon) comes from it
    }

    // `nmcli monitor` prints bursts of lines (connecting, roaming, resume,
    // connectivity checks), and each update() starts ~6 processes: one
    // update per burst, and only what the lines call for. A state change
    // (a device's, the primary connection, connectivity, any line not
    // known): the whole status. A saved connection edited: the network
    // list. A virtual interface (containers, bridges, VPN tunnels: not
    // shown here, the VPN has its own indicator) or the hostname: nothing.
    // While the screens are off (Idle) nothing shows it: catch up once
    // they're back on.
    property bool updatePending: false
    property bool _statusDue: false
    property bool _listDue: false
    readonly property var _virtualDevice: /^(lo|veth|docker|br-|virbr|vnet|vmnet|tap|tun|tailscale|wg|zt|podman|cni|flannel|vxlan|nm-|ip6tnl|ip_vti|sit|gre|dummy|bond|team)/
    function noteMonitorLine(line) {
        const device = /^([^\s:']+): /.exec(line);
        if (device) {
            if (root._virtualDevice.test(device[1])) return;
            root._statusDue = true;
        } else if (/connection profile (created|changed|removed)\s*$/.test(line)) {
            root._listDue = true;
        } else if (/^Hostname set to /.test(line)) {
            return;
        } else {
            root._statusDue = true;
        }
        updateDebounce.restart();
    }
    function catchUp() {
        if (root._statusDue) root.update();
        else if (root._listDue) getNetworks.running = true;
        root._statusDue = false;
        root._listDue = false;
    }
    Timer {
        id: updateDebounce
        interval: 500
        onTriggered: {
            if (Idle.screensOff) root.updatePending = true;
            else root.catchUp();
        }
    }
    Connections {
        target: Idle
        function onScreensOffChanged() {
            if (!Idle.screensOff && root.updatePending) {
                root.updatePending = false;
                root.catchUp();
            }
        }
    }

    Process {
        id: subscriber
        running: true
        command: ["nmcli", "monitor"]
        // Its lines untranslated, for noteMonitorLine.
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: SplitParser {
            onRead: line => root.noteMonitorLine(line)
        }
    }

    Process {
        id: updateConnectionType
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE d status && nmcli -t -f CONNECTIVITY g"]
        running: true
        function startCheck() {
            updateConnectionType.running = true;
        }
        // One run's whole output: a buffer reset by startCheck() while a run was
        // in flight mixed two runs' lines.
        stdout: StdioCollector {
            onStreamFinished: updateConnectionType.parse(text)
        }
        function parse(text) {
            const lines = text.trim().split('\n');
            const connectivity = lines.pop() // none, limited, full
            let hasEthernet = false;
            let hasWifi = false;
            let wifiStatus = "disconnected";
            lines.forEach(line => {
                // TYPE:STATE; "disconnected" contains "connected", so compare
                // the fields (an unplugged dock port showed as Ethernet).
                const type = line.slice(0, line.indexOf(":"));
                const state = line.slice(line.indexOf(":") + 1);
                if (type === "ethernet" && state === "connected")
                    hasEthernet = true;
                else if (type === "wifi") {
                    if (state.startsWith("disconnected")) {
                        wifiStatus = "disconnected"
                    }
                    else if (state === "connected") {
                        hasWifi = true;
                        wifiStatus = "connected"

                        if (connectivity === "limited") {
                            hasWifi = false;
                            wifiStatus = "limited"
                        }
                    }
                    else if (line.includes("connecting")) {
                        wifiStatus = "connecting"
                    }
                    else if (line.includes("unavailable")) {
                        wifiStatus = "disabled"
                    }
                }
            });
            root.wifiStatus = wifiStatus;
            root.ethernet = hasEthernet;
            root.wifi = hasWifi;
        }
    }

    Process {
        id: updateNetworkName
        // The Wi-Fi or wired connection ("" for none: loopback, VPNs and
        // bridges are active connections too).
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show", "--active"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => /:802-(11-wireless|3-ethernet)$/.test(l));
                root.networkName = (lines[0] ?? "").replace(/:[^:]*$/, "").replace(/\\(.)/g, "$1");
                root.networkNameKnown = true;
            }
        }
    }

    Process {
        id: updateNetworkStrength
        running: true
        // --rescan no: the cached scan results; a status refresh must not
        // trigger a Wi-Fi scan (radio power). rescanProcess scans on request.
        command: ["sh", "-c", "nmcli -f IN-USE,SIGNAL,SSID device wifi list --rescan no | awk '/^\\*/{if (NR!=1) {print $2}}'"]
        stdout: SplitParser {
            onRead: data => {
                root.networkStrength = parseInt(data);
            }
        }
    }

    Process {
        id: updateNetworkDetails
        running: true
        command: ["sh", "-c", "device=$(nmcli -t -f DEVICE,TYPE,STATE device status | awk -F: '$3 == \"connected\" && $2 ~ /^(wifi|ethernet)$/ { print $1; exit }'); if [ -n \"$device\" ]; then nmcli -t -f GENERAL.DEVICE,GENERAL.HWADDR,IP4.ADDRESS,IP4.GATEWAY device show \"$device\"; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                let networkInterface = "";
                let ipAddress = "";
                let gateway = "";
                let macAddress = "";

                for (const line of text.trim().split("\n")) {
                    const separator = line.indexOf(":");
                    if (separator < 0) continue;

                    const key = line.slice(0, separator);
                    const value = line.slice(separator + 1);
                    if (key === "GENERAL.DEVICE")
                        networkInterface = value;
                    else if (key === "GENERAL.HWADDR")
                        macAddress = value;
                    else if (key.startsWith("IP4.ADDRESS") && ipAddress === "")
                        ipAddress = value.split("/")[0];
                    else if (key === "IP4.GATEWAY")
                        gateway = value;
                }

                root.networkInterface = networkInterface;
                root.ipAddress = ipAddress;
                root.gateway = gateway;
                root.macAddress = macAddress;

                // The public IP (a request to api.ipify.org) only changes with
                // the connection: not on every nmcli event (retried while it
                // couldn't be fetched, e.g. offline).
                const connectionKey = [root.networkName, root.wifiStatus, networkInterface, ipAddress, gateway].join("|");
                if (connectionKey !== updatePublicIp.connectionKey || root.publicIpAddress === "") {
                    updatePublicIp.connectionKey = connectionKey;
                    updatePublicIp.running = true;
                }
            }
        }
    }

    Process {
        id: updatePublicIp
        // The connection it was fetched for (updateNetworkDetails).
        property string connectionKey: ""
        command: ["curl", "-fsS", "--max-time", "5", "https://api.ipify.org"]
        stdout: StdioCollector {
            onStreamFinished: {
                const candidate = text.trim();
                root.publicIpAddress = /^[0-9a-fA-F:.]+$/.test(candidate)
                    ? candidate
                    : "";
            }
        }
    }

    Process {
        id: wifiStatusProcess
        command: ["nmcli", "radio", "wifi"]
        Component.onCompleted: running = true
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = text.trim() === "enabled";
            }
        }
    }

    Process {
        id: getNetworks
        running: true
        // --rescan no: refreshed with every status update (see updateNetworkStrength)
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "d", "w", "list", "--rescan", "no"]
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                const PLACEHOLDER = "STRINGWHICHHOPEFULLYWONTBEUSED";
                const rep = new RegExp("\\\\:", "g");
                const rep2 = new RegExp(PLACEHOLDER, "g");

                const allNetworks = text.trim().split("\n").map(n => {
                    const net = n.replace(rep, PLACEHOLDER).split(":");
                    return {
                        active: net[0] === "yes",
                        strength: parseInt(net[1]),
                        frequency: parseInt(net[2]),
                        ssid: net[3]?.replace(rep2, ":"),
                        bssid: net[4]?.replace(rep2, ":") ?? "",
                        security: net[5] || ""
                    };
                }).filter(n => n.ssid && n.ssid.length > 0);

                // Group networks by SSID and prioritize connected ones
                const networkMap = new Map();
                for (const network of allNetworks) {
                    const existing = networkMap.get(network.ssid);
                    if (!existing) {
                        networkMap.set(network.ssid, network);
                    } else {
                        // Prioritize active/connected networks
                        if (network.active && !existing.active) {
                            networkMap.set(network.ssid, network);
                        } else if (!network.active && !existing.active) {
                            // If both are inactive, keep the one with better signal
                            if (network.strength > existing.strength) {
                                networkMap.set(network.ssid, network);
                            }
                        }
                        // If existing is active and new is not, keep existing
                    }
                }

                const wifiNetworks = Array.from(networkMap.values());

                const rNetworks = root.wifiNetworks;

                const destroyed = rNetworks.filter(rn => !wifiNetworks.find(n => n.frequency === rn.frequency && n.ssid === rn.ssid && n.bssid === rn.bssid));
                for (const network of destroyed)
                    rNetworks.splice(rNetworks.indexOf(network), 1).forEach(n => n.destroy());

                for (const network of wifiNetworks) {
                    const match = rNetworks.find(n => n.frequency === network.frequency && n.ssid === network.ssid && n.bssid === network.bssid);
                    if (match) {
                        match.lastIpcObject = network;
                    } else {
                        rNetworks.push(apComp.createObject(root, {
                            lastIpcObject: network
                        }));
                    }
                }
            }
        }
    }

    Component {
        id: apComp

        WifiAccessPoint {}
    }
}
