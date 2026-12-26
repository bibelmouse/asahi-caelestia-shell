pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import "RegionFormat.js" as Format

Singleton {
    id: root
    property string selection
    readonly property string language: Format.language(selection, Qt.locale().name)
    readonly property var locale: Qt.locale(language)
    property string clock: "Auto"
    property string weather: "Auto"
    property var coordinates: []
    // The language of the labels can differ from the system clock format.
    readonly property bool twelve: clock === "Auto" ? Units.twelveHourClock : clock === "TwelveHour"
    readonly property string weatherUnit: Format.temperature(weather,
        locale.measurementSystem === Locale.ImperialUSSystem || locale.measurementSystem === Locale.ImperialUKSystem)
    readonly property int index: Math.max(0, ["en_US", "ru_RU", "es", "pt_BR"].indexOf(language))
    readonly property string prompt: ["Enter your password", "Введите пароль", "Introduce tu contraseña", "Digite sua senha"][index]
    readonly property string checking: ["Checking…", "Проверка…", "Verificando…", "Verificando…"][index]
    readonly property string unavailable: ["Sign-in service unavailable", "Служба входа недоступна", "Servicio de acceso no disponible", "Serviço de login indisponível"][index]
    readonly property string denied: ["Incorrect password. Try again.", "Неверный пароль. Повторите попытку.", "Contraseña incorrecta. Inténtalo de nuevo.", "Senha incorreta. Tente novamente."][index]
    readonly property string error: ["Press Enter to retry sign-in.", "Нажмите Enter, чтобы повторить вход.", "Pulsa Intro para reintentar el acceso.", "Pressione Enter para tentar entrar novamente."][index]

    FileView {
        path: "/var/lib/asahi-caelestia-greeter/display/region.json"
        watchChanges: true
        printErrors: false
        blockLoading: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text());
                root.selection = typeof data.language === "string" ? data.language : "";
                root.clock = data.clock || "Auto";
                root.weather = data.weather || "Auto";
                const c = data.coordinates;
                root.coordinates = Array.isArray(c) && c.length === 2 && c.every(Number.isFinite)
                    && Math.abs(c[0]) <= 90 && Math.abs(c[1]) <= 180 ? c : [];
            } catch (_) { root.coordinates = []; }
        }
    }
}
