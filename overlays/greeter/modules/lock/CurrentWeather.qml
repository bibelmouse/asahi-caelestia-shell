pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import qs.services

Item {
    id: root
    property real temp: NaN
    property string icon: "cloud_off"
    readonly property string temperature: {
        if (!Number.isFinite(temp)) return "";
        const unit = LockStrings.weatherUnit;
        if (unit === "Kelvin") return Math.round(temp + 273.15) + " K";
        if (unit === "Fahrenheit")
            return Math.round(temp * 1.8 + 32) + " °F";
        return Math.round(temp) + " °C";
    }
    function refresh(): void {
        const c = LockStrings.coordinates;
        if (c.length !== 2) { temp = NaN; return; }
        if (request.running) return;
        request.location = c.join(",");
        request.command = ["/usr/bin/curl", "-q", "--fail", "--silent", "--max-time", "8", "--proto", "=https",
            "https://api.open-meteo.com/v1/forecast?latitude=" + c[0] + "&longitude=" + c[1] + "&current=temperature_2m,weather_code"];
        request.running = true;
    }
    Connections {
        target: LockStrings
        function onCoordinatesChanged(): void { root.temp = NaN; root.refresh(); }
    }
    Process {
        id: request
        property string location
        stdout: StdioCollector { id: data }
        onExited: code => {
            if (location !== LockStrings.coordinates.join(",")) { root.refresh(); return; }
            root.temp = NaN;
            if (code !== 0) return;
            try {
                const current = JSON.parse(data.text).current;
                const w = current.weather_code;
                if (!Number.isFinite(current.temperature_2m) || !Number.isInteger(w)) return;
                root.temp = current.temperature_2m;
                root.icon = w === 0 ? "clear_day" : w <= 3 ? "cloud" : w === 45 || w === 48 ? "foggy"
                    : (w >= 71 && w <= 77) || w === 85 || w === 86 ? "weather_snowy" : w >= 95 ? "thunderstorm" : "rainy";
            } catch (_) { root.temp = NaN; }
        }
    }
    Timer { interval: 900000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
