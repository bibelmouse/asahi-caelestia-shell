// Shared by the private desktop and the public greetd surface.
function language(tag, system) {
    if (["en_US", "ru_RU", "pt_BR", "es"].includes(tag)) return tag;
    const base = (system || "").split(/[_-]/)[0].toLowerCase();
    return ({ru: "ru_RU", pt: "pt_BR", es: "es"})[base] || "en_US";
}

function twelveHour(selection, shortFormat) {
    return selection === "Auto" ? /ap/i.test(shortFormat) : selection === "TwelveHour";
}

function temperature(selection, imperial) {
    if (selection === "Fahrenheit" || selection === "Kelvin" || selection === "Celsius")
        return selection;
    return imperial ? "Fahrenheit" : "Celsius";
}
