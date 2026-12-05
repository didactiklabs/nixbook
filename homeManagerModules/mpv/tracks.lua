-- The audio and subtitle menu, with each track's flag (mpvConfig.nix).
--
-- mpv's own track picker (select.lua) is plain text, and libass, which draws
-- mpv's on-screen text, can't draw colour emoji: a flag emoji comes out as
-- two grey boxed letters. libass does draw coloured vector shapes, so the
-- flags come as drawings (flags-to-ass.py, from flag-icons) and this script
-- draws its own menu: flag, language (in English and in its own name), then
-- the track's title, codec, channels and marks.
--
-- Every track gets something: a flag for a language with a country to stand
-- for it (from CLDR: languages-to-lua.py; a track tagged with a region, en-US
-- or pt-BR, gets that region's), else a badge with its code (Esperanto, a
-- language of a people across borders, "und"…).
--
-- Opened by modernx's audio and subtitle buttons (script message
-- "tracks-menu audio|sub"), g-a / g-s (script-binding tracks/audio and
-- tracks/sub). Left and right (or Tab) switch between audio and subtitles,
-- up and down move, Enter or a click picks, Escape, a right click or a click
-- beside it closes. While it is open, user-data/nixbook/menu is true and
-- modernx's bar steps aside (its patch). In Jellyfin's player the list is
-- the player's own (user-data/jellyfin-tracks, below): external subtitles
-- are in it before they are loaded.

local options = require("mp.options")
local utils = require("mp.utils")
local opts = {
    data = "",            -- the folder with languages.lua and flags/
    accent = "#8ab4f8",   -- the current track's mark
}
options.read_options(opts, "tracks")

local languages = { name = {}, native = {}, nativeScript = {}, flag = {}, scriptFlag = {}, alias = {}, territory = {}, script = {} }
do
    local ok, data = pcall(dofile, opts.data .. "/languages.lua")
    if ok and type(data) == "table" then
        languages = data
    else
        mp.msg.warn("no language table: " .. tostring(data))
    end
end

-- "#rrggbb" → ASS's "BBGGRR".
local function bgr(hex)
    hex = hex:gsub("^#", "")
    if #hex ~= 6 then return "FFFFFF" end
    return hex:sub(5, 6) .. hex:sub(3, 4) .. hex:sub(1, 2)
end
local ACCENT = bgr(opts.accent)

-- Flags, read once each: a list of {colour, alpha, drawing}, or false.
local flags = {}
local function flag_layers(code)
    if flags[code] ~= nil then return flags[code] end
    local layers = false
    if code:match("^[%a%-]+$") then
        local file = io.open(opts.data .. "/flags/" .. code .. ".ass", "r")
        if file then
            layers = {}
            for line in file:lines() do
                local color, alpha, drawing = line:match("^(%x+) (%x+) (.*)$")
                if color then layers[#layers + 1] = { color, alpha, drawing } end
            end
            file:close()
            if #layers == 0 then layers = false end
        end
    end
    flags[code] = layers
    return layers
end

-- A track's language tag ("fre", "en-US", "zh-Hant", "pt_BR", "es-419")
-- → its language, script and region.
local function parse(tag)
    local parts = {}
    for part in tostring(tag):lower():gmatch("[^%-_%s]+") do parts[#parts + 1] = part end
    if #parts == 0 then return nil end
    local lang = parts[1]
    local alias = languages.alias[lang]
    local rest = {}
    if alias then
        local first = true
        for part in alias:gmatch("[^%-]+") do
            if first then lang = part; first = false else rest[#rest + 1] = part end
        end
    end
    for i = 2, #parts do rest[#rest + 1] = parts[i] end
    local script, region
    for _, part in ipairs(rest) do
        if #part == 4 and part:match("^%a+$") then
            script = script or part
        elseif (#part == 2 and part:match("^%a+$")) or (#part == 3 and part:match("^%d+$")) then
            region = region or part
        end
    end
    if region == "uk" then region = "gb" end
    return lang, script, region
end

-- What the menu shows for a language tag: {name, native, flag | badge}.
local function describe(tag)
    local lang, script, region = parse(tag or "")
    if not lang or lang == "und" or lang == "zxx" or lang == "mis" or lang:match("^q[a-t][a-z]$") then
        return { badge = "?", name = nil }
    end
    local name = languages.name[lang]
    local out = { native = (script and languages.nativeScript[lang .. "-" .. script]) or languages.native[lang] }
    if name then
        local extra = (region and languages.territory[region]) or (script and languages.script[script])
        out.name = extra and (name .. " (" .. extra .. ")") or name
    else
        out.name = tostring(tag)
    end
    if out.native and out.name and out.native:lower() == out.name:lower() then out.native = nil end
    local code
    if region and region:match("^%a%a$") and flag_layers(region) then
        code = region
    else
        code = languages.scriptFlag[lang .. "-" .. (script or region or "")] or languages.flag[lang]
    end
    if code and flag_layers(code) then
        out.flag = code
    else
        out.badge = lang:upper():sub(1, 3)
    end
    return out
end

-- Track details: title, codec, channels, marks.
local CODECS = {
    aac = "AAC", ac3 = "AC-3", eac3 = "E-AC-3", dts = "DTS", truehd = "TrueHD", opus = "Opus",
    flac = "FLAC", mp3 = "MP3", vorbis = "Vorbis", alac = "ALAC", mp2 = "MP2",
    subrip = "SRT", ass = "ASS", ssa = "SSA", hdmv_pgs_subtitle = "PGS", dvd_subtitle = "VobSub",
    dvb_subtitle = "DVB", webvtt = "WebVTT", mov_text = "Text", arib_caption = "ARIB",
    eia_608 = "CC", hdmv_text_subtitle = "Text",
    -- Jellyfin's names
    pgssub = "PGS", dvdsub = "VobSub", dvbsub = "DVB", srt = "SRT", vtt = "WebVTT",
}
local function codec_name(track)
    local codec = track.codec or ""
    if codec:match("^pcm") then return "PCM" end
    local name = CODECS[codec] or codec:upper()
    local profile = track["codec-profile"]
    if codec == "dts" and type(profile) == "string" and profile:match("^DTS%-HD") then name = profile end
    return name
end
local function channels(track)
    local n = track["demux-channel-count"] or track["audio-channels"]
    if not n then return nil end
    if n == 1 then return "mono" end
    if n == 2 then return "stereo" end
    if n == 6 then return "5.1" end
    if n == 8 then return "7.1" end
    return n .. " ch"
end
-- An external file's title is the end of its file name ("pt-BR.srt").
local function file_title(track)
    return track.external and type(track.title) == "string" and track.title:match("%.%a[%w]*$") ~= nil
end

local function details(track, name)
    local marks = {}
    if track.forced then marks[#marks + 1] = "Forced" end
    if track["hearing-impaired"] then marks[#marks + 1] = "SDH" end
    if track["visual-impaired"] then marks[#marks + 1] = "Audio description" end
    if track.default then marks[#marks + 1] = "Default" end
    if track.external then marks[#marks + 1] = "External" end
    -- Jellyfin: a subtitle the server burns into the picture (a transcode).
    if track.burn then marks[#marks + 1] = "Burned in" end
    local parts = {}
    local title = track.title
    local said = title == nil or title == "" or title == name or title == track.lang or file_title(track)
    for _, mark in ipairs(marks) do
        if not said and title:lower() == mark:lower() then said = true end
    end
    if not said then parts[#parts + 1] = title end
    local codec = codec_name(track)
    if codec ~= "" then parts[#parts + 1] = codec end
    if track.type == "audio" then parts[#parts + 1] = channels(track) end
    for _, mark in ipairs(marks) do parts[#parts + 1] = mark end
    return table.concat(parts, "  ·  ")
end

-- The language of a track: its tag, else for an external file the language
-- its name ends with when mpv didn't read one ("film.es-419.srt").
local function tag_of(track)
    if track.lang and track.lang ~= "" then return track.lang end
    if file_title(track) then
        local stem = track.title:gsub("%.%a[%w]*$", "")
        local last = stem:match("([^%.]+)$")
        local lang = last and parse(last)
        if lang and languages.name[lang] then return last end
    end
    return nil
end

-- The menu ---------------------------------------------------------------

local overlay = mp.create_osd_overlay("ass-events")
overlay.z = 2000
local menu = nil -- {kind, items, counts, cursor, top, layout}
local hide_cursor = nil

local KINDS = { "audio", "sub" }
local TITLES = { audio = "Audio", sub = "Subtitles" }

local function current_id(kind)
    local cur = mp.get_property_native("current-tracks/" .. (kind == "sub" and "sub" or "audio"))
    return cur and cur.id or nil
end

-- Jellyfin's player (jellyfin-mpv-shim, patched in nixbookShellConfig.nix)
-- adds an external subtitle to mpv only once it is picked, and a transcoded
-- file has a single audio track in mpv: its own list of the item's streams
-- is the one to show. It publishes it as JSON in user-data/jellyfin-tracks
-- ({audio, sub: [{id, lang, title, codec, channels, external, forced, hi,
-- default, burn, selected}], subOff}) and takes a choice back as the script
-- message "nixbook-jellyfin-track audio|sub <index>" (-1: no subtitles).
local function jellyfin_tracks()
    local state = mp.get_property_native("user-data/jellyfin-tracks")
    if type(state) == "string" then state = utils.parse_json(state) end
    if type(state) ~= "table" or type(state.audio) ~= "table" or type(state.sub) ~= "table" then return nil end
    return state
end

-- The tracks of a kind, as mpv's track-list entries (Jellyfin's turned into
-- the same shape), each with `selected`; and whether "Off" is selected.
local function tracks_of(kind)
    local jf = jellyfin_tracks()
    local list = {}
    if jf then
        for _, s in ipairs(jf[kind]) do
            list[#list + 1] = {
                id = s.id, type = kind, lang = s.lang, title = s.title, codec = s.codec,
                ["demux-channel-count"] = s.channels, forced = s.forced, ["hearing-impaired"] = s.hi,
                default = s.default, external = s.external, burn = s.burn, selected = s.selected,
            }
        end
        return list, kind == "sub" and jf.subOff == true, true
    end
    local now = current_id(kind)
    for _, track in ipairs(mp.get_property_native("track-list") or {}) do
        if track.type == kind then
            track.selected = track.id == now
            list[#list + 1] = track
        end
    end
    return list, now == nil, false
end

local function items_of(kind)
    local items = {}
    local tracks, off_now, jellyfin = tracks_of(kind)
    for _, track in ipairs(tracks) do
        local d = describe(tag_of(track))
        local name = d.name or (track.title ~= nil and track.title ~= "" and not file_title(track) and track.title)
            or ("Track " .. track.id)
        items[#items + 1] = {
            id = track.id, flag = d.flag, badge = d.badge, name = name, native = d.native,
            details = details(track, name), current = track.selected, jellyfin = jellyfin,
        }
    end
    -- Jellyfin's player can't play without audio: no "No audio" there.
    if kind == "sub" or not jellyfin then
        local off = { id = jellyfin and -1 or "no", off = true, badge = "OFF", name = kind == "sub" and "No subtitles" or "No audio",
            details = "", current = off_now, jellyfin = jellyfin }
        if kind == "sub" then table.insert(items, 1, off) else items[#items + 1] = off end
    end
    return items
end

local function esc(s)
    s = tostring(s or ""):gsub("\\", "\\\239\187\191"):gsub("{", "\\{"):gsub("}", "\\}"):gsub("\n", " ")
    return s
end

local function rounded(w, h, r)
    r = math.min(r, w / 2, h / 2)
    local k = r * 0.4477 -- 1 - 0.5523: the Bézier handle of a quarter circle
    return string.format(
        "m %d 0 l %d 0 b %d 0 %d %d %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d %d %d l %d %d b %d %d %d %d %d %d",
        r, w - r, w - k, w, k, w, r, w, h - r, w, h - k, w - k, h, w - r, h,
        r, h, k, h, 0, h - k, 0, h - r, 0, r, 0, k, k, 0, r, 0)
end

local function rect(ev, x, y, w, h, r, color, alpha)
    ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c&H%s&\\1a&H%s&\\p1}%s{\\p0}",
        x, y, color, alpha, rounded(math.floor(w + 0.5), math.floor(h + 0.5), math.floor(r + 0.5)))
end

local function text(ev, x, y, size, color, alpha, bold, s, an, clip)
    ev[#ev + 1] = string.format("{\\an%d\\pos(%d,%d)%s\\fs%d\\b%d\\bord0\\shad0\\1c&H%s&\\1a&H%s&\\q2}%s",
        an or 4, x, y, clip and string.format("\\clip(%d,%d,%d,%d)", clip[1], clip[2], clip[3], clip[4]) or "",
        size, bold and 1 or 0, color, alpha, esc(s))
end

local function draw_flag(ev, item, x, y, h, fs)
    local w = math.floor(h * 4 / 3 + 0.5)
    local layers = item.flag and flag_layers(item.flag)
    if layers then
        -- A hairline round it: light flags on a light video, dark on dark.
        rect(ev, x - 1, y - 1, w + 2, h + 2, h * 0.075 + 1, "FFFFFF", "C8")
        local scale = 100 * h / 480
        for _, layer in ipairs(layers) do
            ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\fscx%.3f\\fscy%.3f\\bord0\\shad0\\1c&H%s&\\1a&H%s&\\p1}%s{\\p0}",
                x, y, scale, scale, layer[1], layer[2], layer[3])
        end
    else
        rect(ev, x, y, w, h, h * 0.15, "5A5550", "00")
        local label = item.badge or "?"
        text(ev, x + w / 2, y + h / 2, math.floor(fs * (#label >= 3 and 0.52 or 0.62)), "F0F0F0", "00", true, label, 5)
    end
end

local function render()
    if not menu then
        overlay:remove()
        return
    end
    local W, H = mp.get_osd_size()
    if not W or W <= 0 or H <= 0 then return end
    local fs = math.floor(math.max(15, math.min(44, H * 0.025)) + 0.5)
    local pad = math.floor(fs * 0.7)
    local rowH = math.floor(fs * 2.5)
    local headH = math.floor(fs * 2.6)
    local panelW = math.floor(math.min(W - 2 * fs, fs * 30))
    local maxRows = math.max(2, math.floor((H * 0.82 - headH - 2 * pad) / rowH))
    local items = menu.items
    local shown = math.min(#items, maxRows)
    menu.top = math.max(1, math.min(menu.top, #items - shown + 1))
    if menu.cursor < menu.top then menu.top = menu.cursor end
    if menu.cursor >= menu.top + shown then menu.top = menu.cursor - shown + 1 end
    local panelH = headH + shown * rowH + pad
    local x0 = math.floor((W - panelW) / 2)
    local y0 = math.floor((H - panelH) / 2)
    local ev = {}
    rect(ev, x0, y0, panelW, panelH, fs * 0.8, "141210", "18")

    -- Tabs: Audio, Subtitles.
    local tabs = {}
    local tx = x0 + pad + fs * 0.3
    for _, kind in ipairs(KINDS) do
        local label = TITLES[kind]
        local count = menu.counts[kind] or 0
        local tw = math.floor(fs * 0.62 * (#label + 4)) -- an estimate: no text metrics here
        local active = kind == menu.kind
        text(ev, tx, y0 + headH * 0.48, math.floor(fs * 1.05), active and "FFFFFF" or "B0B0B0", active and "00" or "40", active, label .. "  " .. count, 4)
        if active then rect(ev, tx, y0 + headH * 0.48 + fs * 0.8, tw - fs, math.max(2, fs * 0.14), fs * 0.07, ACCENT, "00") end
        tabs[#tabs + 1] = { kind = kind, x1 = tx - fs * 0.3, x2 = tx + tw - fs * 0.6, y1 = y0, y2 = y0 + headH }
        tx = tx + tw + fs
    end
    rect(ev, x0 + pad, y0 + headH - 1, panelW - 2 * pad, 1, 0, "FFFFFF", "D8")

    local rows = {}
    local flagH = math.floor(fs * 1.25)
    local flagW = math.floor(flagH * 4 / 3 + 0.5)
    for slot = 1, shown do
        local i = menu.top + slot - 1
        local item = items[i]
        local ry = y0 + headH + (slot - 1) * rowH
        local rx = x0 + pad * 0.5
        local rw = panelW - pad
        if i == menu.cursor then rect(ev, rx, ry + 2, rw, rowH - 4, fs * 0.5, "FFFFFF", "E4") end
        if item.current then
            rect(ev, rx, ry + 2, rw, rowH - 4, fs * 0.5, ACCENT, "CC")
            rect(ev, rx + fs * 0.25, ry + rowH * 0.3, math.max(3, fs * 0.18), rowH * 0.4, fs * 0.09, ACCENT, "00")
        end
        local fx = rx + fs * 0.9
        draw_flag(ev, item, fx, math.floor(ry + (rowH - flagH) / 2), flagH, fs)
        local lx = fx + flagW + fs * 0.75
        local clip = { lx, ry, rx + rw - fs * 0.6, ry + rowH }
        local nameLine = item.name
        if item.details ~= "" then
            local nameY = ry + rowH * 0.36
            if item.native then
                text(ev, lx, nameY, fs, "FFFFFF", "00", true, item.name, 4, clip)
                -- The own name after the English one, dimmer: placed by an estimate of
                -- the English name's width (no text metrics).
                ev[#ev] = ev[#ev] .. "{\\b0\\1a&H60&}   " .. esc(item.native)
            else
                text(ev, lx, nameY, fs, "FFFFFF", "00", true, nameLine, 4, clip)
            end
            text(ev, lx, ry + rowH * 0.70, math.floor(fs * 0.82), "D8D8D8", "38", false, item.details, 4, clip)
        else
            text(ev, lx, ry + rowH / 2, fs, "FFFFFF", "00", true, nameLine, 4, clip)
            if item.native then ev[#ev] = ev[#ev] .. "{\\b0\\1a&H60&}   " .. esc(item.native) end
        end
        rows[#rows + 1] = { index = i, x1 = rx, x2 = rx + rw, y1 = ry, y2 = ry + rowH }
    end
    -- More above or below: a small triangle at that edge.
    local s = math.floor(fs * 0.5)
    local ax = math.floor(x0 + panelW / 2 - s / 2)
    if menu.top > 1 then
        ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c&HFFFFFF&\\1a&H70&\\p1}m 0 %d l %d 0 %d %d{\\p0}",
            ax, y0 + headH + 1, s / 2, s / 2, s, s / 2)
    end
    if menu.top + shown - 1 < #items then
        ev[#ev + 1] = string.format("{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c&HFFFFFF&\\1a&H70&\\p1}m 0 0 l %d 0 %d %d{\\p0}",
            ax, y0 + panelH - pad + 2, s, s / 2, s / 2)
    end
    menu.layout = { x1 = x0, y1 = y0, x2 = x0 + panelW, y2 = y0 + panelH, tabs = tabs, rows = rows, shown = shown }
    overlay.res_x, overlay.res_y = W, H
    overlay.data = table.concat(ev, "\n")
    overlay:update()
end

local close

local function pick(i)
    local item = menu and menu.items[i]
    if not item then return end
    if item.jellyfin then
        -- Jellyfin's player picks it: it loads an external subtitle, or
        -- restarts a transcode for a burned-in one or another audio track.
        mp.commandv("script-message", "nixbook-jellyfin-track", menu.kind, tostring(item.id))
    else
        mp.set_property(menu.kind == "sub" and "sid" or "aid", tostring(item.id))
    end
    close()
end

local function refresh(kind)
    local items = items_of(kind)
    local cursor = 1
    for i, item in ipairs(items) do
        if item.current then cursor = i end
    end
    -- The tabs' counts, once here: a render comes with each row the mouse
    -- crosses, and each count reads the track list (and parses Jellyfin's).
    local counts = {}
    for _, k in ipairs(KINDS) do counts[k] = #(tracks_of(k)) end
    menu.kind, menu.items, menu.cursor, menu.top, menu.counts = kind, items, cursor, cursor, counts
    render()
end

local function switch(step)
    local i = menu.kind == "sub" and 2 or 1
    refresh(KINDS[(i - 1 + step) % #KINDS + 1])
end

local function move(step)
    local n = #menu.items
    menu.cursor = math.max(1, math.min(n, menu.cursor + step))
    render()
end

local function hit(x, y)
    local l = menu and menu.layout
    if not l then return nil end
    for _, row in ipairs(l.rows) do
        if x >= row.x1 and x <= row.x2 and y >= row.y1 and y < row.y2 then return "row", row.index end
    end
    for _, tab in ipairs(l.tabs) do
        if x >= tab.x1 and x <= tab.x2 and y >= tab.y1 and y < tab.y2 then return "tab", tab.kind end
    end
    if x >= l.x1 and x <= l.x2 and y >= l.y1 and y <= l.y2 then return "panel" end
    return nil
end

local function on_move()
    local x, y = mp.get_mouse_pos()
    local what, value = hit(x, y)
    if what == "row" and value ~= menu.cursor then
        menu.cursor = value
        render()
    end
end

local function on_click()
    local x, y = mp.get_mouse_pos()
    local what, value = hit(x, y)
    if what == "row" then
        pick(value)
    elseif what == "tab" then
        if value ~= menu.kind then refresh(value) end
    elseif what == nil then
        close()
    end
end

local function on_wheel(step)
    menu.top = menu.top + step
    local shown = menu.layout and menu.layout.shown or #menu.items
    menu.top = math.max(1, math.min(menu.top, #menu.items - shown + 1))
    if menu.cursor < menu.top then menu.cursor = menu.top end
    if menu.cursor > menu.top + shown - 1 then menu.cursor = menu.top + shown - 1 end
    render()
end

local SECTION = "nixbook-tracks"
local function bindings()
    local list = {
        { "mouse_move", on_move },
        { "mbtn_left", on_click },
        { "mbtn_left_dbl", function() end },
        { "mbtn_right", function() close() end },
        { "wheel_up", function() on_wheel(-1) end },
        { "wheel_down", function() on_wheel(1) end },
        { "up", function() move(-1) end },
        { "down", function() move(1) end },
        { "pgup", function() move(-(menu.layout and menu.layout.shown or 5)) end },
        { "pgdwn", function() move(menu.layout and menu.layout.shown or 5) end },
        { "home", function() move(-#menu.items) end },
        { "end", function() move(#menu.items) end },
        { "left", function() switch(-1) end },
        { "right", function() switch(1) end },
        { "tab", function() switch(1) end },
        { "shift+tab", function() switch(-1) end },
        { "enter", function() pick(menu.cursor) end },
        { "kp_enter", function() pick(menu.cursor) end },
        { "esc", function() close() end },
        { "q", function() close() end },
    }
    mp.set_key_bindings(list, SECTION, "force")
end

local function open(kind)
    kind = (kind == "sub" or kind == "subtitles" or kind == "sid") and "sub" or "audio"
    if menu and menu.kind == kind then
        close()
        return
    end
    if not menu then
        menu = { top = 1, cursor = 1 }
        bindings()
        mp.enable_key_bindings(SECTION, "exclusive")
        hide_cursor = mp.get_property("cursor-autohide")
        mp.set_property("cursor-autohide", "no")
        mp.set_property_native("user-data/nixbook/menu", true)
    end
    refresh(kind)
end

close = function()
    if not menu then return end
    menu = nil
    mp.disable_key_bindings(SECTION)
    if hide_cursor then mp.set_property("cursor-autohide", hide_cursor) end
    hide_cursor = nil
    mp.set_property_native("user-data/nixbook/menu", false)
    render()
end

mp.register_script_message("tracks-menu", open)
mp.register_script_message("tracks-close", function() close() end)
mp.add_key_binding(nil, "audio", function() open("audio") end)
mp.add_key_binding(nil, "sub", function() open("sub") end)

-- Kept in step with what plays: tracks added (external subtitles), another
-- track picked elsewhere, the window resized; closed when the file ends.
mp.observe_property("track-list", "native", function()
    if menu then refresh(menu.kind) end
end)
-- Another track picked elsewhere (a key, Jellyfin's web page): the mark
-- moves, the list and the cursor stay.
local function mark_current()
    if not menu then return end
    local tracks, off_now = tracks_of(menu.kind)
    local selected = {}
    for _, track in ipairs(tracks) do selected[track.id] = track.selected end
    for _, item in ipairs(menu.items) do
        if item.off then
            item.current = off_now
        else
            item.current = selected[item.id] == true
        end
    end
    render()
end
for _, prop in ipairs({ "aid", "sid" }) do
    mp.observe_property(prop, "native", mark_current)
end
mp.observe_property("user-data/jellyfin-tracks", "native", function()
    if menu then refresh(menu.kind) end
end)
mp.observe_property("osd-dimensions", "native", function() if menu then render() end end)
mp.register_event("end-file", function() close() end)

-- For tests: what the menu shows for a language tag.
mp.register_script_message("tracks-describe", function(tag)
    local d = describe(tag)
    mp.msg.info(string.format("describe %s: name=%s native=%s flag=%s badge=%s",
        tag, tostring(d.name), tostring(d.native), tostring(d.flag), tostring(d.badge)))
end)
