pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * A scratchpad for niri, which has none: windows put aside and called over
 * whatever is in front, then put aside again (Mod+S; Mod+Shift+S puts the
 * focused window in or takes it out for good). As Dux Shell does it: they
 * wait on a workspace named "scratchpad", which exists only while it holds
 * some, and float over the workspace in use while called.
 */
Singleton {
    id: root

    readonly property string padName: "scratchpad"
    // Its windows, parked or called: id -> the width each had in the tiles
    // before it was put aside (0: it floated already), which it goes back to
    // when taken out for good. Dropped with the window.
    property var members: ({})
    readonly property var pad: WM.workspaces.find(ws => ws.name === root.padName) ?? null
    readonly property int parkedCount: root.pad ? WM.windowList.filter(w => w.workspaceId === root.pad.id).length : 0

    function load() {}

    function send(name, args) {
        socket.write(JSON.stringify({ Action: { [name]: args } }) + "\n");
        socket.flush();
    }

    // The windows of the scratchpad, wherever they are now.
    function ownWindows() {
        return WM.windowList.filter(w => w.id in root.members || (root.pad && w.workspaceId === root.pad.id));
    }
    function setMember(id, width) {
        const next = {};
        for (const w of WM.windowList) if (w.id in root.members) next[w.id] = root.members[w.id];
        if (width === null) delete next[id];
        else next[id] = width;
        root.members = next;
    }

    // The empty workspace niri keeps last, given the name: niri then adds
    // another empty one after it. False while there is none to take.
    function ensurePad() {
        if (root.pad) return true;
        const here = WM.workspaces.filter(ws => ws.output === WM.activeWorkspace?.output);
        const last = here[here.length - 1];
        if (!last || last.is_active) return false;
        root.send("SetWorkspaceName", { name: root.padName, workspace: { Id: last.id } });
        return true;
    }
    function park(windows) {
        for (const w of windows)
            root.send("MoveWindowToWorkspace", { window_id: Number(w.id), reference: { Name: root.padName }, focus: false });
    }
    // An empty scratchpad would stay a stop between the workspaces.
    function dropPad() {
        if (root.pad) root.send("UnsetWorkspaceName", { reference: { Id: root.pad.id } });
    }

    // Calls the windows over the workspace in use, or puts them back.
    function toggle(): string {
        const here = WM.activeWorkspace;
        if (!here || !socket.connected) return "error: niri isn't there";
        if (root.pad && here.id === root.pad.id) {
            root.send("FocusWorkspacePrevious", {});
            return "ok: left";
        }
        const own = root.ownWindows();
        if (own.length === 0) {
            root.dropPad();
            return "empty";
        }
        const out = own.filter(w => w.workspaceId === here.id);
        if (out.length > 0) {
            if (!root.ensurePad()) return "error: no empty workspace to use";
            root.park(own.filter(w => w.workspaceId !== root.pad?.id));
            return "ok: hidden";
        }
        for (const w of own) {
            if (!(w.id in root.members)) root.setMember(w.id, 0);
            root.send("MoveWindowToWorkspace", { window_id: Number(w.id), reference: { Id: here.id }, focus: false });
        }
        // The one used last on top.
        const latest = own.reduce((a, b) => b.focusedAt > a.focusedAt ? b : a);
        root.send("FocusWindow", { id: Number(latest.id) });
        root.dropPad();
        return "ok: shown";
    }

    // The focused window into the scratchpad, or out of it for good when it
    // is one of its windows.
    function move(): string {
        const w = WM.windowList.find(win => win.focused);
        if (!w || !socket.connected) return "error: no focused window";
        const id = Number(w.id);
        if (w.id in root.members) {
            if (root.members[w.id] > 0) {
                root.send("MoveWindowToTiling", { id: id });
                root.send("SetWindowWidth", { id: id, change: { SetFixed: root.members[w.id] } });
            }
            root.setMember(w.id, null);
            return "ok: taken out";
        }
        if (root.pad && w.workspaceId === root.pad.id) return "error: go to another workspace first";
        if (!root.ensurePad()) return "error: no empty workspace to use";
        root.setMember(w.id, w.floating ? 0 : Math.max(1, w.width));
        if (!w.floating) {
            root.send("MoveWindowToFloating", { id: id });
            root.send("SetWindowWidth", { id: id, change: { SetProportion: 60 } });
            root.send("SetWindowHeight", { id: id, change: { SetProportion: 70 } });
            root.send("CenterWindow", { id: id });
        }
        root.park([w]);
        return "ok: put aside";
    }

    Socket {
        id: socket
        path: Quickshell.env("NIRI_SOCKET") ?? ""
        connected: path !== ""
        parser: SplitParser {
            onRead: line => {
                if (line.startsWith('{"Err"')) console.warn("[Scratchpad] niri:", line);
            }
        }
    }

    IpcHandler {
        target: "scratchpad"
        function toggle(): string { return root.toggle(); }
        function move(): string { return root.move(); }
        function status(): string {
            return JSON.stringify({ parked: root.parkedCount, windows: root.ownWindows().map(w => w.title) });
        }
    }
}
