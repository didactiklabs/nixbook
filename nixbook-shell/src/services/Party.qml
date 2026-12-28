pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import QtQuick

/**
 * Watching and listening together (media.party): RPCU Party's parties
 * (https://party.rpcu.io), played here in mpv by `party follow` (party.nix),
 * in time with whoever is in it, in a browser or on another desktop. The
 * YouTube and YouTube Music tabs start one from a video or a song (its invite
 * link is copied) or add to the one you are in; widgets/PartyCard.qml shows
 * it. The computer is linked to your account once, in the browser; its token
 * is in ~/.config/rpcu-party.
 */
Singleton {
    id: root

    readonly property string bin: "party"
    readonly property bool enabled: Config.options.media.party.enable && root.server !== ""
    readonly property string server: String(Config.options.media.party.server ?? "").trim().replace(/\/+$/, "")

    // This computer is linked to an account; null until asked.
    property var linked: null
    property string account: ""
    // Your parties with someone in them: [{id, name, media, people, here}].
    property var open: []
    // The party you are in, as the server says it (its `media`, `queue`,
    // `members`, `playing`, `running`); null out of one.
    property var room: null
    readonly property bool active: follower.running
    // A film plays in Jellyfin's own apps: `mine` is where you watch it
    // ({status, want, open: [{name, app}]}); null while something else plays.
    property var films: null
    readonly property var film: root.active && root.room?.media?.kind === "jellyfin" ? root.films?.mine ?? null : null
    // What the page offers; the server takes no other.
    readonly property list<string> reactions: ["😂", "😱", "❤️", "👏", "😢", "🔥"]
    // Someone's, yours too (modules/ii/partyReactions shows it).
    signal reacted(emoji: string, name: string)
    // starting | linking | "" (what is being waited for).
    property string busy: ""
    property string error: ""
    readonly property string invite: root.active ? `${root.server}/p/${follower.party}` : ""
    // Its mpv, for its volume.
    readonly property MprisPlayer player: root.active ? YouTubeMusic.videoPlayer : null
    readonly property var people: {
        const names = [];
        for (const m of root.room?.members ?? [])
            if (!names.includes(m.name)) names.push(m.name);
        return names;
    }
    // Created at startup (shell.qml): its IPC target.
    function load() {}

    // Asked when a tab shows, a minute apart at least.
    property real _asked: 0
    function refresh(force) {
        if (!root.enabled || (!force && Date.now() - root._asked < 60000)) return;
        root._asked = Date.now();
        root.run(["mine"], (ok, text, why) => {
            if (!ok) {
                if (/not linked/.test(why)) root.linked = false;
                return;
            }
            try {
                const me = JSON.parse(text);
                root.linked = true;
                root.account = me.name ?? "";
                root.open = (me.parties ?? []).filter(p => (p.people ?? []).length > 0);
            } catch (e) {}
        });
    }
    // The browser opens on the page where you accept; then(), once done.
    function link(then) {
        if (root.busy === "linking") return;
        root.busy = "linking";
        root.error = "";
        linker.then = then ?? null;
        linker.running = true;
    }
    function cancelLink() {
        linker.then = null;
        linker.running = false;
    }

    // A party's id from its invite link, "" for anything else.
    function idOf(link) {
        const t = String(link ?? "").trim();
        if (!root.enabled || !t.startsWith(root.server + "/p/")) return "";
        return (t.slice(root.server.length + 3).match(/^([A-Za-z0-9]{8,40})\/?(?:[?#].*)?$/) ?? [])[1] ?? "";
    }

    // A video or a song (`kind`: youtube|music) with others: added to the
    // party you are in, else a new one, its invite link copied.
    // then(ok, what: added|started, or why not). `at`: the video already
    // plays here, at that second: its mpv becomes the party's. `after`: the
    // songs that follow it here, queued in a new party.
    function share(videoId, kind, then, at, after) {
        const done = then ?? (() => {});
        if (!root.enabled || !/^[A-Za-z0-9_-]{11}$/.test(String(videoId ?? ""))) return done(false, "");
        const linkOf = id => `https://${kind === "music" ? "music" : "www"}.youtube.com/watch?v=${id}`;
        const link = linkOf(videoId);
        const more = (after ?? []).map(t => String(t?.videoId ?? "")).filter(id => /^[A-Za-z0-9_-]{11}$/.test(id)).slice(0, 50).map(linkOf);
        if (root.active) {
            root.tell(`add ${link}`);
            return done(true, "added");
        }
        if (root.busy !== "") return;
        root.busy = "starting";
        root.error = "";
        root.run(["start", "--play", "--at", String(at ?? 0), link, ...more], (ok, text, why) => {
            root.busy = "";
            if (!ok) {
                // Once linked, what was asked for goes on.
                if (/not linked/.test(why)) return root.link(() => root.share(videoId, kind, then, at, after));
                root.error = why;
                return done(false, why);
            }
            Clipboard.copy(text);
            if (at === undefined) root.join(text);
            else lender.find(videoId, socket => root.join(text, socket));
            done(true, "started");
        });
    }
    // The video playing in mpv, with others, in the same window.
    function shareOpen(then) {
        const p = YouTubeMusic.videoPlayer;
        const id = (String(p?.metadata?.["xesam:url"] ?? "").match(/[?&]v=([A-Za-z0-9_-]{11})/) ?? [])[1] ?? "";
        if (id === "" || !(p.length > 1) || !root.enabled || root.active || root.busy !== "") return false;
        root.share(id, "youtube", then, Math.max(0, p.position ?? 0));
        return true;
    }
    // Into a party (its invite link or id), out of the one you are in.
    // `socket`: the mpv to use, "" for a new one.
    function join(link, socket) {
        const id = root.idOf(link) || (/^[A-Za-z0-9]{8,40}$/.test(String(link)) ? String(link) : "");
        if (id === "" || !root.enabled) return false;
        if (root.active) {
            if (follower.party === id) return true;
            follower.next = id;
            root.leave();
            return true;
        }
        root.error = "";
        // What plays here stops for it.
        if (YouTubeMusic.player?.isPlaying) YouTubeMusic.control("pause");
        if (!socket && YouTubeMusic.videoPlayer?.isPlaying) YouTubeMusic.videoPlayer.pause();
        follower.party = id;
        follower.socket = socket ?? "";
        follower.running = true;
        return true;
    }
    function leave() {
        root.tell("leave");
    }
    function react(emoji) {
        if (root.reactions.includes(emoji)) root.tell(`react ${emoji}`);
    }
    // Reactions as Jellyfin's message to this computer's player ("👏 Ann   🔥 Bob",
    // jellyfin-mpv-shim-message.patch), for a party joined somewhere else: in one
    // joined here they came already. False for any other message.
    function said(text) {
        const all = String(text).split(/ {3,}/).map(t => {
            const emoji = root.reactions.find(e => t.startsWith(e + " "));
            return emoji ? { emoji: emoji, name: t.slice(emoji.length + 1).trim() } : null;
        });
        if (all.includes(null)) return false;
        if (!root.active) all.slice(0, 12).forEach(r => root.reacted(r.emoji, r.name));
        return true;
    }
    // Where a film plays: one of your open Jellyfin apps, "" for none.
    function watchOn(name) {
        root.tell(`screen ${String(name).replace(/[\r\n]/g, " ")}`);
    }
    // play | pause | next | seek SECONDS | add LINK | react EMOJI | screen NAME | leave
    function tell(line) {
        if (root.active) follower.write(line + "\n");
    }
    function toggle() {
        root.tell(root.room?.playing ? "pause" : "play");
    }
    function copyInvite(then) {
        if (root.active) Clipboard.copy(root.invite, then);
    }

    onEnabledChanged: if (!root.enabled) root.leave()

    Process {
        id: follower
        property string party
        // Where to go once out of this one.
        property string next
        property string why
        // The mpv it was lent (the YouTube tab's), kept open after it.
        property string socket
        command: [root.bin, "follow", "--json", "--volume",
            String(Math.round(Math.max(0, Math.min(1, Persistent.states.media.videoVolume ?? 1)) * 100)),
            ...(follower.socket !== "" ? ["--socket", follower.socket] : []), follower.party]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let said = null;
                try {
                    said = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (said.party) root.room = said.party;
                if (said.films) root.films = said.films;
                if (said.react) root.reacted(said.react.emoji ?? "", said.react.name ?? "");
                if (said.error) root.error = said.error;
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (line.startsWith("party: ")) follower.why = line.slice(7);
            }
        }
        onStarted: follower.why = ""
        onExited: code => {
            root.room = null;
            root.films = null;
            if (code !== 0) root.error = follower.why;
            if (/not linked/.test(follower.why)) {
                const id = follower.party;
                root.linked = false;
                root.link(() => root.join(id));
            }
            const next = follower.next;
            follower.next = "";
            if (next !== "") Qt.callLater(() => root.join(next));
            else root.refresh(true);
        }
    }
    // The socket of the mpv `nixbook-ytmusic watch` opened on a video, ""
    // when there is none (another mpv, or closed since): then(socket).
    Process {
        id: lender
        property var then
        function find(videoId, then) {
            lender.then = then;
            lender.command = ["sh", "-c", `for s in $(ls -t "$XDG_RUNTIME_DIR"/nixbook-ytmusic/video-*.sock 2>/dev/null); do
                echo '{"command":["get_property","path"]}' | timeout 2 socat - "$s" 2>/dev/null | grep -qF -- "v=$1" && printf %s "$s" && exit; done`, "sh", videoId];
            lender.running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: lender.then(this.text)
        }
    }
    // An error is shown a while.
    onErrorChanged: if (root.error !== "") errorOff.restart()
    Timer {
        id: errorOff
        interval: 8000
        onTriggered: root.error = ""
    }

    Process {
        id: linker
        property var then
        command: [root.bin, "link", "--server", root.server]
        stderr: StdioCollector {
            id: linkerSaid
        }
        onExited: code => {
            root.busy = "";
            const then = linker.then;
            linker.then = null;
            if (code === 0) {
                root.linked = true;
                root.refresh(true);
                if (then) then();
            } else if (then) {
                root.error = (linkerSaid.text.match(/^party: (.*)$/m) ?? [])[1] ?? Translation.tr("This computer wasn't linked");
            }
        }
    }

    // `party ARGS`; then(ok, output, why not).
    function run(args, then) {
        runner.createObject(root, { then: then, command: [root.bin, ...args] });
    }
    Component {
        id: runner
        Process {
            id: proc
            property var then
            stdout: StdioCollector {
                id: out
            }
            stderr: StdioCollector {
                id: err
            }
            Component.onCompleted: proc.running = true
            onExited: code => {
                const why = (err.text.match(/^party: (.*)$/m) ?? [])[1] ?? "";
                const done = proc.then;
                const text = out.text.trim();
                proc.destroy();
                done(code === 0, text, why || Translation.tr("RPCU Party didn't answer"));
            }
        }
    }

    IpcHandler {
        target: "party"
        function status(): string {
            return JSON.stringify({ linked: root.linked, invite: root.invite, party: root.room, busy: root.busy, error: root.error });
        }
        // A YouTube video (youtube) or song (music) by its id.
        function share(videoId: string, kind: string): string {
            if (!root.enabled || !/^[A-Za-z0-9_-]{11}$/.test(videoId)) return "error: not a YouTube video id, or parties are off";
            root.share(videoId, kind);
            return "ok";
        }
        // The video playing in mpv, from where it is.
        function shareOpen(): string {
            return root.shareOpen() ? "ok" : "error: no YouTube video is playing in mpv, or a party is on";
        }
        function join(link: string): string {
            return root.join(link) ? "ok" : "error: not an invite link";
        }
        function toggle(): void { root.toggle(); }
        function next(): void { root.tell("next"); }
        function react(emoji: string): string {
            if (!root.active || !root.reactions.includes(emoji)) return `error: not in a party, or not one of ${root.reactions.join(" ")}`;
            root.react(emoji);
            return "ok";
        }
        // What Jellyfin told this computer's player: "ok" when it was a reaction.
        function said(text: string): string { return root.said(text) ? "ok" : "no"; }
        function leave(): void { root.leave(); }
    }
}
