pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Shared Tailscale + NetBird state behind the bar VPN widget.
 *
 * The bar is instantiated once per monitor, so keeping the polling here instead
 * of in the widget means a multi-monitor machine runs one set of probes rather
 * than one per screen.
 *
 * Polling policy (battery): status only, at 15 s while nothing is on screen and
 * 4 s while the panel is open or a command is in flight. The account and
 * profile lists are cached and only refreshed on demand — panel open, or right
 * after a mutation — never on a timer.
 *
 * Process starts go through kick(), which queues a rerun instead of silently
 * doing nothing when the process is already in flight. The old widget set
 * `running = true` unconditionally, so whenever the poll happened to be running
 * at the moment a Tailscale switch finished, the refresh was dropped and the
 * panel kept showing the previous account.
 */
Singleton {
    id: root

    // -------------------------------------------------------------- Tailscale
    property bool tsAvailable: false
    property bool tsConnected: false
    property string tsStatusText: "Disconnected"
    property string tsIp: ""
    property var tsNetworks: []
    property string tsSelectedNetwork: ""
    property var tsExitNodes: []
    property string tsExitNode: ""
    property real tsNetworksFetchedAt: 0

    // ---------------------------------------------------------------- NetBird
    property bool nbAvailable: false
    property bool nbConnected: false
    property string nbStatusText: "Disconnected"
    property string nbIp: ""
    property string nbPeerCount: "0"
    property var nbProfiles: []
    property string nbSelectedProfile: ""
    property real nbProfilesFetchedAt: 0

    // --------------------------------------------------------- operation state
    property string op: "" // "", "tsToggle" | "tsSwitch" | "tsExit" | "nbToggle" | "nbSelect"
    property string opTarget: ""
    property string opError: ""
    property string tsPrevSelected: ""
    property string tsPrevExit: ""
    property string nbPrevProfile: ""
    signal operationFinished(kind: string, ok: bool)

    property bool probeDone: false
    // Each installed one answered once: before, "not connected" is a guess.
    property bool tsKnown: false
    property bool nbKnown: false
    readonly property bool known: root.probeDone && (!root.tsAvailable || root.tsKnown) && (!root.nbAvailable || root.nbKnown)
    property int openPanels: 0
    property bool fastPoll: false
    readonly property bool busy: op !== ""

    function panelOpened() {
        root.openPanels += 1
        if (root.openPanels === 1) {
            root.refreshStatus()
            root.refreshLists(false)
        }
        root.updatePollRate()
    }

    function panelClosed() {
        root.openPanels = Math.max(0, root.openPanels - 1)
        root.updatePollRate()
    }

    function updatePollRate() {
        const want = root.openPanels > 0 || root.busy
        const interval = want ? 4000 : 15000
        if (want === root.fastPoll && pollTimer.interval === interval) return
        root.fastPoll = want
        pollTimer.interval = interval
        pollTimer.restart()
    }

    onBusyChanged: root.updatePollRate()

    function refreshStatus() {
        if (root.tsAvailable) root.kick(tsStatusProc)
        if (root.nbAvailable) root.kick(nbStatusProc)
    }

    function refreshLists(force = false) {
        const now = Date.now()
        if (root.tsAvailable && (force || now - root.tsNetworksFetchedAt > 30000))
            root.kick(tsNetworksProc)
        if (root.nbAvailable && (force || now - root.nbProfilesFetchedAt > 30000))
            root.kick(nbProfilesProc)
    }

    function refresh() {
        root.refreshStatus()
        root.refreshLists(true)
    }

    // Setting `running = true` on an in-flight Process is a no-op, which is how
    // refreshes used to get dropped. Queue one rerun instead.
    function kick(p) {
        if (p.running) {
            p.pending = true
            return
        }
        p.running = true
    }

    function settle(p) {
        if (p.pending) {
            p.pending = false
            p.running = true
        }
    }

    function describeError(code, stderr) {
        const line = (stderr || "").split("\n").map(s => s.trim()).filter(s => s.length > 0)[0]
        if (line) return line
        return `Command failed (${code})`
    }

    function beginOp(kind, target) {
        if (root.busy) return false
        root.opError = ""
        root.op = kind
        root.opTarget = target
        root.updatePollRate()
        return true
    }

    function finishOp(ok, message = "") {
        const kind = root.op
        root.opError = ok ? "" : (message || root.opError)
        root.op = ""
        root.opTarget = ""
        root.updatePollRate()
        root.operationFinished(kind, ok)
    }

    // The process an operation runs.
    function opProc(kind) {
        return ({ tsToggle: tsToggleProc, tsSwitch: tsSwitchProc, tsExit: tsExitProc,
            nbToggle: nbToggleProc, nbSelect: nbSelectProc })[kind] ?? null
    }
    // A connect can wait on a sign-in in the browser (`tailscale up`,
    // `netbird up` print a login link and wait): longer than the rest.
    readonly property bool opMayLogin: (root.op === "tsToggle" || root.op === "nbToggle") && root.opTarget === "up"
        || root.op === "tsSwitch" || root.op === "nbSelect"

    // Stops the running operation: its command ended, and a connect's login
    // left waiting dropped (`netbird down` / `tailscale down`), so the next
    // try starts a fresh sign-in (signed in with the wrong account, in
    // another browser workspace…).
    function cancelOp(message) {
        if (!root.busy) return
        const kind = root.op
        const login = root.opMayLogin
        const p = root.opProc(kind)
        root.finishOp(false, message ?? Translation.tr("Cancelled"))
        if (p && p.running) {
            p.cancelled = true
            p.running = false
        }
        if (login && kind.startsWith("nb")) Quickshell.execDetached(["netbird", "down"])
        else if (login && kind.startsWith("ts")) Quickshell.execDetached(["tailscale", "down"])
        root.refreshStatus()
        root.refreshLists(true)
    }

    // Starts an operation's process; one still running from a cancelled or
    // timed-out try is ended first, and this one starts once it has.
    function startProc(p) {
        if (p.running) {
            p.cancelled = true
            p.startAfter = true
            p.running = false
            return
        }
        p.running = true
    }
    function procExited(p) {
        if (p.startAfter) {
            p.startAfter = false
            p.cancelled = false
            p.running = true
            return true
        }
        if (p.cancelled) {
            p.cancelled = false
            return true
        }
        return false
    }

    // `nixbook-shell ipc call vpn status|toggle tailscale|netbird|cancel`.
    IpcHandler {
        target: "vpn"
        function status(): string {
            return JSON.stringify({ op: root.op, target: root.opTarget, error: root.opError,
                tailscale: { available: root.tsAvailable, connected: root.tsConnected, status: root.tsStatusText },
                netbird: { available: root.nbAvailable, connected: root.nbConnected, status: root.nbStatusText } });
        }
        function toggle(which: string): string {
            if (root.busy) return "error: busy (" + root.op + "): cancel first"
            if (which === "tailscale") root.tsToggle()
            else if (which === "netbird") root.nbToggle()
            else return "error: tailscale or netbird"
            return "ok"
        }
        function cancel(): string {
            if (!root.busy) return "nothing to cancel"
            root.cancelOp()
            return "ok"
        }
    }

    Timer {
        id: opTimeout
        interval: root.opMayLogin ? 180000 : 20000
        onTriggered: {
            if (!root.busy) return
            console.log(`[VpnState] ${root.op} timed out`)
            root.cancelOp(Translation.tr("Timed out"))
        }
    }

    onOpChanged: {
        if (root.busy) opTimeout.restart()
        else opTimeout.stop()
    }

    // Binary presence probe: when a backend is not installed we never poll it,
    // instead of spawning a failing command forever.
    Process {
        id: probeProc
        running: true
        command: ["bash", "-c", "command -v tailscale >/dev/null 2>&1 && echo ts; command -v netbird >/dev/null 2>&1 && echo nb"]
        stdout: StdioCollector {
            id: probeOut
            onStreamFinished: {
                const found = (probeOut.text || "").split(/\s+/)
                root.tsAvailable = found.includes("ts")
                root.nbAvailable = found.includes("nb")
                root.probeDone = true
                if (root.tsAvailable || root.nbAvailable) {
                    root.refreshStatus()
                    root.refreshLists(true)
                    root.updatePollRate()
                }
            }
        }
    }

    Timer {
        id: pollTimer
        interval: 15000
        repeat: true
        // Paused while the screens are off (Idle); refreshed when they're back.
        running: root.probeDone && (root.tsAvailable || root.nbAvailable) && !Idle.screensOff
        onTriggered: root.refreshStatus()
        onRunningChanged: if (running) root.refreshStatus()
    }

    // ------------------------------------------------------------- Tailscale

    Process {
        id: tsStatusProc
        property bool pending: false
        // StdioCollector gathers the output natively. The former SplitParser +
        // `buffer += line` built hundreds of ever-longer QML strings per poll
        // (the JSON is pretty-printed), and that garbage forced a full V4 GC
        // over the whole shell: a ~200 ms GUI stall every poll.
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            id: tsStatusCollector
        }
        onExited: (code) => {
            if (code === 0 || tsStatusCollector.text.length > 0)
                root.tsParseStatus(tsStatusCollector.text)
            else
                root.tsReset()
            root.tsKnown = true
            root.settle(tsStatusProc)
        }
    }

    function tsReset() {
        tsConnected = false
        tsStatusText = "Disconnected"
        tsIp = ""
        tsExitNodes = []
        tsExitNode = ""
    }

    function tsParseStatus(output) {
        try {
            const data = JSON.parse(output)
            const state = data.BackendState || "Stopped"
            tsConnected = state === "Running"
            if (tsConnected) {
                const ips = data.TailscaleIPs || []
                tsIp = ips.length > 0 ? ips[0] : ""
                tsStatusText = "Connected"
                const nodes = []
                let curExit = ""
                const peers = data.Peer || {}
                for (const key in peers) {
                    const peer = peers[key]
                    if (peer.ExitNodeOption) {
                        nodes.push({
                            hostname: peer.HostName || "",
                            ip: (peer.TailscaleIPs && peer.TailscaleIPs.length > 0) ? peer.TailscaleIPs[0] : "",
                            online: peer.Online || false,
                            active: peer.ExitNode || false,
                            country: (peer.Location && peer.Location.Country) ? peer.Location.Country : "",
                            city: (peer.Location && peer.Location.City) ? peer.Location.City : ""
                        })
                        if (peer.ExitNode) curExit = peer.HostName || ""
                    }
                }
                tsExitNodes = nodes
                tsExitNode = curExit
            } else {
                tsIp = ""
                tsExitNodes = []
                tsExitNode = ""
                tsStatusText = state !== "Stopped" ? state : "Disconnected"
            }
        } catch (e) {
            console.log("VpnState: tailscale status parse error: " + e)
        }
    }

    Process {
        id: tsNetworksProc
        property bool pending: false
        property var rows: []
        command: ["tailscale", "switch", "--list"]
        onStarted: rows = []
        stdout: SplitParser {
            onRead: line => root.tsParseNetworkLine(line)
        }
        onExited: (code) => {
            if (code === 0) {
                root.tsNetworks = rows
                root.tsNetworksFetchedAt = Date.now()
            }
            root.settle(tsNetworksProc)
        }
    }

    function tsParseNetworkLine(line) {
        const trimmed = line.trim()
        if (!trimmed || trimmed.startsWith("ID") || trimmed.startsWith("---")) return
        const parts = trimmed.split(/\s+/)
        if (parts.length < 3) return
        let account = parts[2]
        let selected = false
        if (account.endsWith("*")) {
            selected = true
            account = account.slice(0, -1)
            root.tsSelectedNetwork = parts[1]
        }
        tsNetworksProc.rows.push({ id: parts[0], name: parts[1], account: account, selected: selected })
    }

    function tsToggle() {
        if (!root.tsAvailable) return
        if (!root.beginOp("tsToggle", root.tsConnected ? "down" : "up")) return
        tsStatusText = root.tsConnected ? "Disconnected" : "Connecting…"
        tsToggleProc.command = ["tailscale", root.opTarget]
        tsToggleProc.err = ""
        root.startProc(tsToggleProc)
    }

    Process {
        id: tsToggleProc
        property string err: ""
        property bool cancelled: false
        property bool startAfter: false
        stderr: StdioCollector {
            id: tsToggleErr
            onStreamFinished: tsToggleProc.err = tsToggleErr.text
        }
        onExited: (code) => {
            if (root.procExited(tsToggleProc)) return
            const ok = code === 0
            if (root.op === "tsToggle")
                root.finishOp(ok, ok ? "" : root.describeError(code, tsToggleProc.err))
            tsToggleProc.err = ""
            root.refreshStatus()
        }
    }

    function tsSwitchNetwork(name) {
        if (!root.tsAvailable) return
        if (root.busy || !name) return
        if (name === root.tsSelectedNetwork && root.opError === "") return
        if (!root.beginOp("tsSwitch", name)) return
        tsPrevSelected = tsSelectedNetwork
        tsSelectedNetwork = name
        tsSwitchProc.command = ["tailscale", "switch", name]
        tsSwitchProc.err = ""
        root.startProc(tsSwitchProc)
    }

    Process {
        id: tsSwitchProc
        property string err: ""
        property bool cancelled: false
        property bool startAfter: false
        stderr: StdioCollector {
            id: tsSwitchErr
            onStreamFinished: tsSwitchProc.err = tsSwitchErr.text
        }
        onExited: (code) => {
            if (root.procExited(tsSwitchProc)) return
            const ok = code === 0
            if (root.op === "tsSwitch") {
                if (!ok) root.tsSelectedNetwork = root.tsPrevSelected
                root.finishOp(ok, ok ? "" : root.describeError(code, tsSwitchProc.err))
            }
            tsSwitchProc.err = ""
            root.kick(tsStatusProc)
            root.kick(tsNetworksProc)
        }
    }

    function tsSetExitNode(hostname) {
        if (!root.tsAvailable) return
        if (!root.beginOp("tsExit", hostname ?? "")) return
        tsPrevExit = tsExitNode
        tsExitNode = opTarget
        tsExitProc.command = ["tailscale", "set", "--exit-node=" + opTarget]
        tsExitProc.err = ""
        root.startProc(tsExitProc)
    }

    function tsClearExitNode() {
        if (!root.tsAvailable) return
        if (!root.beginOp("tsExit", "")) return
        tsPrevExit = tsExitNode
        tsExitNode = ""
        tsExitProc.command = ["tailscale", "set", "--exit-node="]
        tsExitProc.err = ""
        root.startProc(tsExitProc)
    }

    Process {
        id: tsExitProc
        property string err: ""
        property bool cancelled: false
        property bool startAfter: false
        stderr: StdioCollector {
            id: tsExitErr
            onStreamFinished: tsExitProc.err = tsExitErr.text
        }
        onExited: (code) => {
            if (root.procExited(tsExitProc)) return
            const ok = code === 0
            if (root.op === "tsExit") {
                if (!ok) root.tsExitNode = root.tsPrevExit
                root.finishOp(ok, ok ? "" : root.describeError(code, tsExitProc.err))
            }
            tsExitProc.err = ""
            root.kick(tsStatusProc)
        }
    }

    // ---------------------------------------------------------------- NetBird

    Process {
        id: nbStatusProc
        property bool pending: false
        // StdioCollector gathers the output natively. The former SplitParser +
        // `buffer += line` built hundreds of ever-longer QML strings per poll
        // (the JSON is pretty-printed), and that garbage forced a full V4 GC
        // over the whole shell: a ~200 ms GUI stall every poll.
        command: ["netbird", "status", "--json"]
        stdout: StdioCollector {
            id: nbStatusCollector
        }
        onExited: (code) => {
            if (code === 0 && nbStatusCollector.text.trim())
                root.nbParseStatus(nbStatusCollector.text)
            else
                root.nbReset()
            root.nbKnown = true
            root.settle(nbStatusProc)
        }
    }

    function nbReset() {
        nbConnected = false
        nbStatusText = "Disconnected"
        nbPeerCount = "0"
        nbIp = ""
    }

    function nbParseStatus(output) {
        try {
            const data = JSON.parse(output)
            const connectedPeers = data.peers?.connected ?? 0
            if (data.profileName) nbSelectedProfile = data.profileName
            nbConnected = connectedPeers > 0 || (data.management?.connected ?? false)
            if (nbConnected) {
                nbStatusText = connectedPeers > 0 ? "Connected (" + connectedPeers + ")" : "Connecting"
                nbPeerCount = connectedPeers.toString()
                nbIp = data.netbirdIp || ""
            } else {
                nbReset()
            }
        } catch (e) {
            nbReset()
        }
    }

    Process {
        id: nbProfilesProc
        property bool pending: false
        property var rows: []
        command: ["netbird", "profile", "list"]
        onStarted: rows = []
        stdout: SplitParser {
            onRead: line => root.nbParseProfileLine(line)
        }
        onExited: (code) => {
            if (code === 0) {
                root.nbProfiles = rows
                root.nbProfilesFetchedAt = Date.now()
                let found = ""
                for (let i = 0; i < rows.length; i++) {
                    if (rows[i].selected) {
                        found = rows[i].name
                        break
                    }
                }
                root.nbSelectedProfile = found
            }
            root.settle(nbProfilesProc)
        }
    }

    function nbParseProfileLine(line) {
        const trimmed = line.trim()
        if (!trimmed || trimmed.startsWith("Found")) return
        // Header row: "NAME     ACTIVE"
        if (/^NAME\s+ACTIVE$/.test(trimmed)) return
        // Marker is a trailing "✓" on the active row (may be padded), not a prefix.
        const selected = /✓\s*$/.test(trimmed)
        const name = trimmed.replace(/\s*[✓✗]\s*$/, "").trim()
        if (!name || name === "NAME") return
        nbProfilesProc.rows.push({ id: name, name: name, selected: selected })
    }

    function nbToggle() {
        if (!root.nbAvailable) return
        if (!root.beginOp("nbToggle", root.nbConnected ? "down" : "up")) return
        nbStatusText = root.nbConnected ? "Disconnected" : "Connecting…"
        nbToggleProc.command = ["netbird", root.opTarget]
        nbToggleProc.err = ""
        root.startProc(nbToggleProc)
    }

    Process {
        id: nbToggleProc
        property string err: ""
        property bool cancelled: false
        property bool startAfter: false
        stderr: StdioCollector {
            id: nbToggleErr
            onStreamFinished: nbToggleProc.err = nbToggleErr.text
        }
        onExited: (code) => {
            if (root.procExited(nbToggleProc)) return
            const ok = code === 0
            if (root.op === "nbToggle")
                root.finishOp(ok, ok ? "" : root.describeError(code, nbToggleProc.err))
            nbToggleProc.err = ""
            root.refreshStatus()
        }
    }

    function nbSelectProfile(name) {
        if (!root.nbAvailable) return
        if (root.busy || !name) return
        if (name === root.nbSelectedProfile && root.opError === "") return
        if (!root.beginOp("nbSelect", name)) return
        nbPrevProfile = nbSelectedProfile
        nbSelectedProfile = name
        nbSelectProc.command = ["netbird", "profile", "select", name]
        nbSelectProc.err = ""
        root.startProc(nbSelectProc)
    }

    Process {
        id: nbSelectProc
        property string err: ""
        property bool cancelled: false
        property bool startAfter: false
        stderr: StdioCollector {
            id: nbSelectErr
            onStreamFinished: nbSelectProc.err = nbSelectErr.text
        }
        onExited: (code) => {
            if (root.procExited(nbSelectProc)) return
            const ok = code === 0
            if (root.op === "nbSelect") {
                if (!ok) root.nbSelectedProfile = root.nbPrevProfile
                root.finishOp(ok, ok ? "" : root.describeError(code, nbSelectProc.err))
            }
            nbSelectProc.err = ""
            root.kick(nbStatusProc)
            root.kick(nbProfilesProc)
        }
    }
}
