// The Electron bridge's adapters for Slack
// (electron/slack.js) and YouTube Music (electron/youtube-music.js), each
// run under node against a fake of what its app's page exposes: Slack's localConfig_v2 and Web API;
// YouTube Music's network manager. What each operation asks of the app,
// and that the generic calls never reach the account's own secrets. Run by
// app-adapters.sh.
"use strict";
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const dir = path.join(__dirname, "..", "electron");
let failures = 0;
function ok(cond, what, detail) {
  if (cond) console.log(`ok   - ${what}`);
  else {
    failures++;
    console.log(
      `FAIL - ${what}${detail !== undefined ? "\n       " + JSON.stringify(detail) : ""}`,
    );
  }
}
function load(name, ctx) {
  ctx.globalThis = ctx;
  ctx.console = console;
  vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(path.join(dir, name), "utf8"), ctx);
  return (op, args) => ctx.nixbookApp(op, args);
}

// -- Slack ---------------------------------------------------------------------
function slack() {
  const calls = [];
  const users = [
    { id: "U0000001", name: "me", profile: { display_name: "Me" } },
    {
      id: "U0000002",
      name: "bob",
      profile: { display_name: "Bob", real_name: "Bob Martin" },
    },
  ];
  const chans = [
    { id: "C0000001", name: "general" },
    { id: "D0000001", is_im: true, user: "U0000002" },
  ];
  const answers = {
    "auth.test": { user_id: "U0000001", team: "Acme" },
    "users.list": { members: users },
    "conversations.list": { channels: chans },
    "conversations.history": {
      messages: [
        { ts: "1762600000.000200", user: "U0000002", text: "hi" },
        { ts: "1762600000.000100", user: "U0000001", text: "yo" },
      ],
    },
    "conversations.replies": {
      messages: [
        {
          ts: "1762600000.000100",
          user: "U0000001",
          text: "yo",
          reply_count: 1,
        },
      ],
    },
    "conversations.open": { channel: { id: "D0000001" } },
    "chat.postMessage": { ts: "1762600001.000100", channel: "C0000001" },
    "chat.update": { ts: "1762600000.000100" },
    "search.messages": {
      messages: {
        total: 1,
        matches: [
          {
            ts: "1",
            channel: { id: "C0000001", name: "general" },
            username: "bob",
            text: "deploy",
          },
        ],
      },
    },
    "files.getUploadURLExternal": {
      upload_url: "https://files.slack.test/upload/1",
      file_id: "F0001",
    },
    "conversations.create": { channel: { id: "C0000009", name: "new-one" } },
    "bookmarks.list": { bookmarks: [] },
  };
  const storage = {
    localConfig_v2: JSON.stringify({
      lastActiveTeamId: "T1",
      teams: {
        T1: {
          id: "T1",
          name: "Acme",
          domain: "acme",
          url: "https://acme.slack.com/",
          token: "xoxc-secret",
          user_id: "U0000001",
        },
      },
    }),
  };
  class FormData {
    constructor() {
      this.m = {};
    }
    append(k, v) {
      this.m[k] = v;
    }
  }
  const ctx = {
    localStorage: { getItem: (k) => storage[k] || null },
    FormData,
    Blob: class {
      constructor(p) {
        this.size = p[0].length;
      }
    },
    atob: (s) => Buffer.from(s, "base64").toString("binary"),
    fetch: async (url, init) => {
      if (url.startsWith("https://files.slack.test/")) {
        calls.push(["upload", init.body.size]);
        return { ok: true, status: 200 };
      }
      const method = url.replace("https://acme.slack.com/api/", "");
      calls.push([method, init.body.m, init.credentials]);
      const a = answers[method];
      return {
        status: 200,
        json: async () => (a === undefined ? { ok: true } : { ok: true, ...a }),
      };
    },
  };
  return { run: load("slack.js", ctx), calls };
}

// -- YouTube Music -------------------------------------------------------------
function ytm() {
  const calls = [];
  const item = (title, videoId, setVideoId) => ({
    musicResponsiveListItemRenderer: {
      flexColumns: [
        {
          musicResponsiveListItemFlexColumnRenderer: {
            text: { runs: [{ text: title }] },
          },
        },
        {
          musicResponsiveListItemFlexColumnRenderer: {
            text: { runs: [{ text: "Artist" }] },
          },
        },
      ],
      playlistItemData: { videoId, playlistSetVideoId: setVideoId },
    },
  });
  const pl = (title, id) => ({
    musicTwoRowItemRenderer: {
      title: { runs: [{ text: title }] },
      navigationEndpoint: { browseEndpoint: { browseId: id } },
    },
  });
  const answer = (ep, body) => {
    if (ep === "/browse" && body.browseId === "FEmusic_liked_playlists")
      return {
        contents: [
          pl("Liked Music", "VLLM"),
          pl("Road trip", "VLPLroad1234"),
          pl("Chill", "VLPLchill123"),
        ],
      };
    if (ep === "/browse" && body.browseId === "VLPLroad1234")
      return {
        header: {
          musicResponsiveHeaderRenderer: {
            title: { runs: [{ text: "Road trip" }] },
          },
        },
        contents: [
          item("Song A", "aaaaaaaaaaa", "S1"),
          item("Song B", "bbbbbbbbbbb", "S2"),
        ],
      };
    if (ep === "/playlist/create") return { playlistId: "PLnew12345" };
    return { status: "STATUS_SUCCEEDED" };
  };
  const ctx = {
    document: {
      querySelector: () => ({
        networkManager: {
          fetch: async (ep, body) => (calls.push([ep, body]), answer(ep, body)),
        },
      }),
    },
    ytcfg: { get: (k) => (k === "LOGGED_IN" ? true : undefined) },
  };
  return { run: load("youtube-music.js", ctx), calls };
}

(async () => {
  // Slack.
  let s = slack();
  let r = await s.run("status", {});
  ok(r.signedIn && r.user === "Me" && r.team === "Acme", "slack status", r);
  ok(
    s.calls[0][1].token === "xoxc-secret" && s.calls[0][2] === "include",
    "slack: the app's own session",
    s.calls[0],
  );
  ok(!JSON.stringify(r).includes("xoxc"), "slack: never the token back", r);
  r = await s.run("read", { channel: "#general", limit: 5 });
  ok(
    r.messages.length === 2 &&
      r.messages[0].text === "yo" &&
      r.messages[1].author === "Bob" &&
      r.messages[0].mine,
    "slack read: oldest first, names",
    r,
  );
  r = await s.run("send", { channel: "bob", content: "hello" });
  ok(
    r.sent &&
      s.calls.some(
        (c) => c[0] === "chat.postMessage" && c[1].channel === "D0000001",
      ),
    "slack send: to a person, their DM",
    s.calls.slice(-3),
  );
  r = await s.run("send", { channel: "U0000002", content: "hello" });
  ok(
    s.calls.some(
      (c) => c[0] === "conversations.open" && c[1].users === "U0000002",
    ),
    "slack send: by user id, the DM opened",
    s.calls.slice(-2),
  );
  r = await s.run("edit", {
    channel: "C0000001",
    ts: "1762600000.000100",
    content: "fixed",
  });
  ok(
    r.edited &&
      s.calls.some((c) => c[0] === "chat.update" && c[1].text === "fixed"),
    "slack edit",
    r,
  );
  r = await s.run("delete", { channel: "C0000001", ts: "bad" });
  ok(/ts/.test(r.error || ""), "slack delete: a ts needed", r);
  r = await s.run("react", {
    channel: "C0000001",
    ts: "1762600000.000100",
    emoji: ":thumbsup:",
  });
  ok(
    s.calls.some((c) => c[0] === "reactions.add" && c[1].name === "thumbsup"),
    "slack react",
    r,
  );
  r = await s.run("search", { query: "deploy" });
  ok(r.total === 1 && r.messages[0].where === "#general", "slack search", r);
  r = await s.run("upload", {
    channel: "C0000001",
    name: "a.txt",
    data: Buffer.from("hello").toString("base64"),
  });
  ok(
    r.uploaded === "a.txt" &&
      s.calls.some((c) => c[0] === "upload" && c[1] === 5) &&
      s.calls.some((c) => c[0] === "files.completeUploadExternal"),
    "slack upload: the external upload flow",
    r,
  );
  r = await s.run("profile_status", {
    text: "Lunch",
    emoji: "sandwich",
    minutes: 30,
  });
  ok(
    s.calls.some(
      (c) =>
        c[0] === "users.profile.set" &&
        JSON.parse(c[1].profile).status_emoji === ":sandwich:",
    ),
    "slack profile_status",
    r,
  );
  r = await s.run("channel_create", { name: "New One" });
  ok(r.created && r.created.name === "#new-one", "slack channel_create", r);
  r = await s.run("api", {
    method: "bookmarks.list",
    params: { channel_id: "C0000001" },
  });
  ok(r.method === "bookmarks.list", "slack api: any other method", r);
  for (const m of [
    "auth.revoke",
    "admin.users.remove",
    "apps.uninstall",
    "oauth.v2.access",
  ]) {
    r = await s.run("api", { method: m });
    ok(/refused/.test(r.error || ""), `slack api: ${m} refused`, r);
  }

  // YouTube Music.
  let y = ytm();
  r = await y.run("playlists", {});
  ok(
    r.playlists.length === 3 &&
      r.playlists[1].id === "PLroad1234" &&
      r.playlists[1].title === "Road trip",
    "ytm playlists",
    r,
  );
  r = await y.run("playlist", { playlist: "road trip" });
  ok(
    r.playlist.title === "Road trip" &&
      r.tracks[1].videoId === "bbbbbbbbbbb" &&
      r.tracks[1].setVideoId === "S2",
    "ytm playlist by title: its tracks",
    r,
  );
  r = await y.run("playlist_create", { title: "New", videos: ["aaaaaaaaaaa"] });
  ok(
    r.created.id === "PLnew12345" &&
      y.calls.some(
        (c) => c[0] === "/playlist/create" && c[1].privacyStatus === "PRIVATE",
      ),
    "ytm playlist_create, private by default",
    r,
  );
  r = await y.run("playlist_add", {
    playlist: "chill",
    videos: ["ccccccccccc"],
  });
  ok(
    y.calls.some(
      (c) =>
        c[0] === "/browse/edit_playlist" &&
        c[1].playlistId === "PLchill123" &&
        c[1].actions[0].addedVideoId === "ccccccccccc",
    ),
    "ytm playlist_add",
    r,
  );
  r = await y.run("playlist_remove", {
    playlist: "PLroad1234",
    videos: ["bbbbbbbbbbb"],
  });
  ok(
    y.calls.some(
      (c) =>
        c[0] === "/browse/edit_playlist" && c[1].actions[0].setVideoId === "S2",
    ),
    "ytm playlist_remove: by its setVideoId",
    r,
  );
  r = await y.run("playlist_add", { playlist: "chill", videos: ["short"] });
  ok(/videoIds/.test(r.error || ""), "ytm playlist_add: bad ids refused", r);
  r = await y.run("like", { video: "aaaaaaaaaaa" });
  ok(r.liked && y.calls.some((c) => c[0] === "/like/like"), "ytm like", r);
  r = await y.run("playlist_delete", { playlist: "LM" });
  ok(
    /can't be deleted/.test(r.error || ""),
    "ytm: the liked songs can't be deleted",
    r,
  );
  r = await y.run("innertube", { endpoint: "account/account_menu" });
  ok(
    /refused/.test(r.error || ""),
    "ytm innertube: the account's own refused",
    r,
  );
  r = await y.run("innertube", {
    endpoint: "next",
    body: { videoId: "aaaaaaaaaaa" },
  });
  ok(r.endpoint === "next", "ytm innertube: another call", r);

  if (failures) {
    console.log(`${failures} failure(s)`);
    process.exit(1);
  }
})();
