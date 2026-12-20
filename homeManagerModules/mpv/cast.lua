-- Cast what plays to the TV or the phone (cast-to-tv: the TV's YouTube app
-- for a YouTube link, go2tv for the rest; a phone through KDE Connect),
-- from the current position, with the external subtitle shown if there is
-- one; mpv pauses.
--   C, `script-message cast-to-tv`: to the chosen TV (the one found when
--     none was chosen yet)
--   `script-message cast-menu`: the TVs and phones found, in a menu;
--     the one picked is remembered and gets the video
-- modernx's cast button sends both (click, right click) and shows the
-- chosen TV's name from user-data/cast {tv}.
local utils = require("mp.utils")
local input = require("mp.input")

local function state_dir()
    local base = os.getenv("XDG_STATE_HOME")
    if not base or base == "" then
        base = (os.getenv("HOME") or "") .. "/.local/state"
    end
    return base .. "/cast-to-tv"
end

local function publish(name)
    if not name then
        local f = io.open(state_dir() .. "/device.json", "r")
        if f then
            local dev = utils.parse_json(f:read("*a") or "")
            f:close()
            name = dev and dev.name
        end
    end
    mp.set_property_native("user-data/cast", { tv = name })
end

local function cast(tv)
    local path = mp.get_property("path")
    if not path or path == "" then
        mp.osd_message("Nothing to cast")
        return
    end
    if not path:match("^%a[%w+.-]*://") then
        path = utils.join_path(mp.get_property("working-directory", ""), path)
    end
    local args = { "cast-to-tv", "--start", string.format("%d", mp.get_property_number("time-pos", 0)) }
    if tv then
        table.insert(args, "--tv")
        table.insert(args, tv)
    end
    local sub = mp.get_property("current-tracks/sub/external-filename")
    if sub and sub ~= "" and not sub:match("^%a[%w+.-]*://") then
        table.insert(args, "--sub")
        table.insert(args, sub)
    end
    table.insert(args, path)
    mp.command_native_async({ name = "subprocess", args = args, detach = true, playback_only = false }, function() end)
    mp.set_property_bool("pause", true)
    mp.osd_message("Casting to " .. (tv or (mp.get_property_native("user-data/cast") or {}).tv or "the TV") .. "…", 3)
    -- The TV found the first time is remembered by cast-to-tv.
    mp.add_timeout(6, function() publish(tv) end)
end

local function menu()
    mp.osd_message("Looking for TVs and phones…", 5)
    mp.command_native_async({
        name = "subprocess",
        args = { "cast-to-tv", "list", "--json" },
        capture_stdout = true,
        playback_only = false,
    }, function(ok, res)
        mp.osd_message("")
        local found = ok and res.status == 0 and utils.parse_json(res.stdout or "") or nil
        if not found or #found == 0 then
            mp.osd_message("No TV or phone found", 3)
            return
        end
        local items, default = {}, 1
        for i, d in ipairs(found) do
            local kind = ({ chromecast = "Chromecast", phone = "phone, KDE Connect" })[d.kind] or "smart TV"
            items[i] = d.name .. "  (" .. kind .. ")" .. (d.chosen and "  ✓" or "")
            if d.chosen then
                default = i
            end
        end
        input.select({
            prompt = "Cast to:",
            items = items,
            default_item = default,
            submit = function(i)
                publish(found[i].name)
                cast(found[i].name)
            end,
        })
    end)
end

mp.add_key_binding("C", "cast", function() cast() end)
mp.register_script_message("cast-to-tv", function() cast() end)
mp.register_script_message("cast-menu", menu)
publish()
