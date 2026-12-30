pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

/**
 * A look for the day and one for the night (Settings > Themes > Day and
 * night): appearance.dayNight = { enable, day, night }, each "theme:variant",
 * or "material:light" / "material:dark" (the wallpaper's colours). The day is
 * from sunrise to sunset where the weather says them, else 7:00 to 19:00.
 *
 * Only the change of period switches: a theme picked by hand, or by a routine,
 * stays until the next one.
 */
Singleton {
    id: root
    readonly property var options: Config.options?.appearance?.dayNight
    readonly property bool enabled: Config.ready && (root.options?.enable ?? false)
    // Every look there is: { value, name, icon }.
    readonly property var looks: [
        { value: "material:light", name: Translation.tr("Material, light"), icon: "light_mode" },
        { value: "material:dark", name: Translation.tr("Material, dark"), icon: "dark_mode" },
        ...Themes.list.reduce((all, t) => all.concat((t.variants ?? []).map(v => ({
            value: `${t.id}:${v.id}`,
            name: v.name === t.name ? Translation.tr(t.name) : `${Translation.tr(t.name)}: ${Translation.tr(v.name)}`,
            icon: v.icon ?? t.icon,
        }))), []),
    ]
    // "7:42:10 AM" → minutes of the day, or `otherwise`.
    function minutes(text, otherwise) {
        const m = /^(\d+):(\d+)(?::\d+)?\s*(AM|PM)$/i.exec(String(text ?? ""));
        if (!m) return otherwise;
        return (Number(m[1]) % 12 + (/pm/i.test(m[3]) ? 12 : 0)) * 60 + Number(m[2]);
    }
    readonly property int sunrise: root.minutes(Weather.data?.sunrise, 7 * 60)
    readonly property int sunset: root.minutes(Weather.data?.sunset, 19 * 60)
    function timeText(minutes) {
        return `${Math.floor(minutes / 60)}:${String(minutes % 60).padStart(2, "0")}`;
    }

    function periodAt(date) {
        const now = date.getHours() * 60 + date.getMinutes();
        return now >= root.sunrise && now < root.sunset ? "day" : "night";
    }
    // The look the current period should have. False: Nix holds the theme.
    function apply() {
        const period = root.periodAt(new Date());
        const [theme, variant] = String(root.options?.[period] ?? "").split(":");
        Persistent.states.appearance.dayNight = period;
        if (!theme || !Themes.theme(theme) || (theme !== Themes.current && NixManaged.isPinned("appearance.theme"))) return false;
        if (theme === "material") {
            Themes.setTheme("material");
            Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", variant === "dark" ? "dark" : "light", "--noswitch"]);
            return true;
        }
        if (!NixManaged.isPinned(Themes.variantKey(theme))) Themes.setVariant(theme, variant);
        Themes.setTheme(theme);
        return true;
    }
    function check() {
        if (root.enabled && Persistent.ready && root.periodAt(new Date()) !== Persistent.states.appearance.dayNight) root.apply();
    }
    // A minute of the wall clock (a timer doesn't count the sleep).
    Timer {
        interval: 30000
        repeat: true
        running: root.enabled && !Idle.screensOff
        triggeredOnStart: true
        onTriggered: root.check()
    }
    function load() {}
}
