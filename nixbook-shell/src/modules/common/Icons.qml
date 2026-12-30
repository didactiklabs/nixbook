pragma Singleton
// From https://github.com/caelestia-dots/shell (GPLv3)
import Quickshell
import QtQml

Singleton {
    id: root

    function getBluetoothDeviceMaterialSymbol(systemIconName: string): string {
        const iconName = (systemIconName || "").toLowerCase();

        if (iconName.includes("earbud") || iconName.includes("earphone") || iconName.includes("in-ear"))
            return "earbuds";
        if (iconName.includes("headset") || iconName.includes("headphones"))
            return "headphones";
        if (iconName.includes("speaker") || iconName.includes("audio"))
            return "speaker";
        if (iconName.includes("gamepad") || iconName.includes("gaming") || iconName.includes("joystick") || iconName.includes("controller"))
            return "gamepad";
        if (iconName.includes("phone"))
            return "phone";
        if (iconName.includes("tablet"))
            return "tablet";
        if (iconName.includes("computer") || iconName.includes("laptop"))
            return "computer";
        if (iconName.includes("printer"))
            return "printer";
        if (iconName.includes("mouse"))
            return "mouse";
        if (iconName.includes("keyboard"))
            return "keyboard";
        return "bluetooth";
    }

    function isNight(): bool {
        const hour = new Date().getHours();
        return hour < 6 || hour >= 20;
    }

    // OpenWeather's condition codes (services/Weather.qml):
    // https://openweathermap.org/weather-conditions
    function getWeatherIcon(code): string {
        const c = Number(code) || 0;
        if (c >= 200 && c < 300) return "thunderstorm";
        if (c === 511 || (c >= 611 && c <= 616)) return "weather_mix"; // freezing rain, sleet
        if (c >= 502 && c <= 504 || c === 522) return "rainy_heavy";
        if (c >= 300 && c < 600) return "rainy";
        if (c === 602 || c === 622) return "snowing_heavy";
        if (c >= 600 && c < 700) return "cloudy_snowing";
        if (c === 771) return "air"; // squalls
        if (c === 781) return "tornado";
        if (c >= 700 && c < 800) return "foggy";
        if (c === 800) return isNight() ? "clear_night" : "clear_day";
        if (c === 801 || c === 802) return isNight() ? "partly_cloudy_night" : "partly_cloudy_day";
        return "cloud"; // overcast, or not known yet
    }
}
