pragma Singleton
pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import QtQuick
import qs.services
import Quickshell
import Quickshell.Io

/**
 * A nice wrapper for date and time strings.
 */
Singleton {
    id: root
    property var clock: SystemClock {
        id: clock
        precision: {
            // Screens off (Idle): nothing shows seconds, don't wake every second.
            if (Idle.screensOff)
            return SystemClock.Minutes;
            if (Config.options.time.secondPrecision || GlobalStates.screenLocked)
            return SystemClock.Seconds;
            return SystemClock.Minutes;
        }
    }

    // Japanese dates from the kanji level up (language.japanese.level 3–4,
    // Translation.locale): a format still at its built-in value is written
    // the Japanese way (11月29日(日)); one the user chose stays theirs.
    readonly property bool japaneseDates: Translation.japaneseLevel >= 3
    function dateFormat(key, builtin, japanese) {
        const chosen = Config.options?.time?.[key] ?? builtin;
        return root.japaneseDates && chosen === builtin ? japanese : chosen;
    }
    property string time: Translation.locale.toString(clock.date, Config.options?.time.format ?? "hh:mm")
    property string shortDate: Translation.locale.toString(clock.date, root.dateFormat("shortDateFormat", "dd/MM", "M/d"))
    property string date: Translation.locale.toString(clock.date, root.dateFormat("dateWithYearFormat", "dd/MM/yyyy", "yyyy/MM/dd"))
    property string longDate: Translation.locale.toString(clock.date, root.dateFormat("dateFormat", "ddd, dd/MM", "M月d日(ddd)"))
    property string collapsedCalendarFormat: Translation.locale.toString(clock.date, root.japaneseDates ? "M月d日 dddd" : "dddd, MMMM dd")
    readonly property bool use12HourFormat: (Config.options?.time.format ?? "hh:mm").toLowerCase().indexOf("ap") !== -1
    readonly property int hour24: clock.date.getHours()
    readonly property int hour12: (hour24 % 12 === 0) ? 12 : hour24 % 12
    readonly property string hourStr: (use12HourFormat ? hour12 : hour24).toString().padStart(2, "0")
    readonly property string minuteStr: Translation.locale.toString(clock.date, "mm")
    readonly property string digitH0: hourStr.charAt(0)
    readonly property string digitH1: hourStr.charAt(1)
    readonly property string digitM0: minuteStr.charAt(0)
    readonly property string digitM1: minuteStr.charAt(1)
    property string uptime: "0h, 0m"

    // Shown to the minute; paused while the screens are off (Idle), refreshed
    // as soon as they're back.
    Timer {
        interval: 60000
        running: !Idle.screensOff
        repeat: true
        triggeredOnStart: true
        onTriggered: fileUptime.reload()
    }

    FileView {
        id: fileUptime
        path: "/proc/uptime"
        // Parsed once loaded: text() right after reload() is the previous read.
        onLoaded: root.formatUptime(fileUptime.text())
    }

    function formatUptime(textUptime) {
        const uptimeSeconds = Number(textUptime.split(" ")[0] ?? 0);

        // Convert seconds to days, hours, and minutes
        const days = Math.floor(uptimeSeconds / 86400);
        const hours = Math.floor((uptimeSeconds % 86400) / 3600);
        const minutes = Math.floor((uptimeSeconds % 3600) / 60);

        // Build the formatted uptime string
        let formatted = "";
        if (days > 0)
            formatted += `${days}d`;
        if (hours > 0)
            formatted += `${formatted ? ", " : ""}${hours}h`;
        if (minutes > 0 || !formatted)
            formatted += `${formatted ? ", " : ""}${minutes}m`;
        root.uptime = formatted;
    }
}