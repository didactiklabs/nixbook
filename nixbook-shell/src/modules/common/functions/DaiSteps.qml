pragma Singleton
import Quickshell
import qs.services
import "dai_steps.js" as Steps

/**
 * What DAI is doing, in a few words (dai_steps.js): the line its bubble and
 * the side panel show while it works.
 */
Singleton {
    function toolsIn(name, input) {
        return Steps.toolsIn(name, input)
    }
    function summary(parts) {
        return Steps.summary(parts)
    }
    // `tools`: one call's (toolsIn).
    function label(tools) {
        if ((tools ?? []).length === 0) return Translation.tr("Working…")
        switch (Steps.kindOf(tools[0])) {
        case "screen": return Translation.tr("Looking at the screen…")
        case "mail": return Translation.tr("Going through your mail…")
        case "calendar": return Translation.tr("Checking your calendar…")
        case "tasks": return Translation.tr("Going through your tasks…")
        case "web": return Translation.tr("On the web…")
        case "files": return Translation.tr("Reading files…")
        case "write": return Translation.tr("Writing a file…")
        case "command": return Translation.tr("Running a command…")
        case "memory": return Translation.tr("Checking its memory…")
        case "music": return Translation.tr("On your music…")
        case "notifications": return Translation.tr("Reading your notifications…")
        case "windows": return Translation.tr("On your windows…")
        case "apps": return Translation.tr("Working in your apps…")
        case "draw": return Translation.tr("Drawing…")
        }
        return Translation.tr("Using %1…").arg(Steps.readable(tools[0]))
    }
}
