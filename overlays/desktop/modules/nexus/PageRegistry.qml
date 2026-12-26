pragma Singleton

import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    readonly property list<var> pages: [
        // Appearance
        {
            label: Tr.tr("Wallpaper & style"),
            icon: "palette",
            description: Tr.tr("Wallpaper, fonts, colours"),
            category: "appearance"
        },

        // Connectivity
        // TODO
        // {
        //     label: Tr.tr("Display"),
        //     icon: "monitor",
        //     description: Tr.tr("Output configuration"),
        //     category: "connectivity"
        // },
        {
            label: Tr.tr("Network"),
            icon: "wifi",
            description: Tr.tr("Wi-Fi, ethernet, VPN"),
            category: "connectivity"
        },
        {
            label: Tr.tr("Connected devices"),
            icon: "devices_other",
            description: Tr.tr("Bluetooth, pairing"),
            category: "connectivity",
            noFill: true
        },
        {
            label: Tr.tr("Audio"),
            icon: "volume_up",
            description: Tr.tr("App volumes, sound devices"),
            category: "connectivity"
        },

        // System
        {
            label: Tr.tr("Updates"),
            icon: "update",
            description: Tr.tr("System updates"),
            category: "system"
        },
        {
            label: Tr.tr("Plugins"),
            icon: "extension",
            description: Tr.tr("Plugin availability"),
            category: "system"
        },

        {
            label: ({ru_RU: "Питание", es: "Energía", pt_BR: "Energia"})[Tr.language] ?? "Power",
            icon: "battery_charging_full",
            description: ({ru_RU: "Сон, крышка и экран", es: "Suspensión, tapa y pantalla", pt_BR: "Suspensão, tampa e tela"})[Tr.language] ?? "Sleep, lid and display",
            category: "system"
        },

        // Shell
        {
            label: Tr.tr("Panels"),
            icon: "dock_to_bottom",
            description: Tr.tr("Dashboard, taskbar, launcher, sidebar"),
            category: "shell"
        },
        {
            label: Tr.tr("Apps"),
            icon: "apps",
            description: Tr.tr("Default apps, favourites, hidden apps"),
            category: "shell"
        },
        {
            label: Tr.tr("Services"),
            icon: "build",
            description: Tr.tr("Poll intervals, lyrics backend"),
            category: "shell"
        },
        {
            label: Tr.tr("Language & region"),
            icon: "globe",
            description: Tr.tr("UI language, weather location, display units"),
            category: "shell"
        },

        // About
        {
            label: Tr.tr("About"),
            icon: "info",
            description: Tr.tr("System information, credits"),
            category: "about"
        },
        {
            label: Tr.tr("Display"),
            icon: "monitor",
            description: Tr.tr("Retina scale"),
            category: "display"
        },
        {
            label: Tr.tr("Trackpad"),
            icon: "touchpad_mouse",
            description: Tr.tr("Pointer, scrolling and clicks"),
            category: "display"
        },
        {
            label: Tr.language === "ru_RU" ? "Указатель" : "Pointer",
            icon: "ads_click",
            description: Tr.language === "ru_RU" ? "Тема, вращение и подсветка" : "Theme, rotation and glow",
            category: "display"
        },
        {
            label: Tr.language === "ru_RU" ? "Сочетания клавиш" : "Keyboard shortcuts",
            icon: "keyboard",
            description: Tr.language === "ru_RU" ? "Действия Hyprland и Caelestia" : "Hyprland and Caelestia actions",
            category: "shell"
        },
        {
            label: "Touch Bar",
            icon: "space_bar",
            description: Tr.language === "ru_RU" ? "Выбор режима, Caelestia Touch" : "Backend, Caelestia Touch",
            category: "system"
        }
    ]
}
