-- C: cast what plays to the TV (cast-to-tv: the TV's YouTube app for a
-- YouTube link, go2tv for the rest), from the current position, with the
-- external subtitle shown if there is one; mpv pauses.
local utils = require("mp.utils")

local function cast()
    local path = mp.get_property("path")
    if not path or path == "" then
        mp.osd_message("Nothing to cast")
        return
    end
    if not path:match("^%a[%w+.-]*://") then
        path = utils.join_path(mp.get_property("working-directory", ""), path)
    end
    local args = { "cast-to-tv", "--start", string.format("%d", mp.get_property_number("time-pos", 0)) }
    local sub = mp.get_property("current-tracks/sub/external-filename")
    if sub and sub ~= "" and not sub:match("^%a[%w+.-]*://") then
        table.insert(args, "--sub")
        table.insert(args, sub)
    end
    table.insert(args, path)
    mp.command_native_async({ name = "subprocess", args = args, detach = true, playback_only = false }, function() end)
    mp.set_property_bool("pause", true)
    mp.osd_message("Casting to the TV…", 3)
end

mp.add_key_binding("C", "cast", cast)
