"""Render upstream Caelestia GTK styles and publish the active session theme."""

import configparser
import fcntl
import os
import runpy
import subprocess
from io import StringIO
from pathlib import Path

from caelestia.utils.paths import atomic_write, config_dir, data_dir, templates_dir
from caelestia.utils.scheme import get_scheme
from caelestia.utils.theme import gen_replace


BUTTON_LAYOUT = ":maximize,close"
VERSIONS = ("gtk-3.0", "gtk-4.0")
THEMES = ("Asahi-Caelestia-GTK-A", "Asahi-Caelestia-GTK-B")
SYSTEM_THEMES = Path("/usr/share/themes")
GTK4_USER_IMPORT = '@import url("caelestia-palette.css");'


def write_changed(path, content):
    if not matches(path, content):
        atomic_write(path, content)


def matches(path, contents):
    return path.is_file() and path.read_text() == contents


def publish_settings(theme, icons):
    for version in VERSIONS:
        path = config_dir / version / "settings.ini"
        settings = configparser.ConfigParser(interpolation=None)
        settings.read(path)
        if not settings.has_section("Settings"):
            settings.add_section("Settings")
        settings["Settings"].update({
            "gtk-theme-name": theme,
            "gtk-icon-theme-name": icons,
            "gtk-font-name": "Rubik 11",
            "gtk-decoration-layout": BUTTON_LAYOUT,
        })
        contents = StringIO()
        settings.write(contents, space_around_delimiters=False)
        write_changed(path, contents.getvalue())


def retire_generated_user_styles(legacy):
    for version in VERSIONS:
        path = config_dir / version / "gtk.css"
        if not path.is_symlink() and path.is_file() and path.read_text() == legacy:
            backup = path.with_name("gtk.caelestia-static.css")
            if not backup.exists():
                path.rename(backup)
            elif backup.read_text() == legacy:
                path.unlink()


def publish_gtk4_user_palette(palette):
    directory = config_dir / "gtk-4.0"
    entry = directory / "gtk.css"
    # Keep overrides maintained through a symlink under their owner's control.
    if entry.is_symlink():
        return
    custom_css = entry.read_text() if entry.is_file() else ""
    write_changed(directory / "caelestia-palette.css", palette)
    if GTK4_USER_IMPORT not in custom_css.splitlines():
        write_changed(entry, f"{GTK4_USER_IMPORT}\n{custom_css}")


def publish_theme():
    scheme = get_scheme()
    gtk = gen_replace(scheme.colours, templates_dir / "gtk.css", hash=True)
    # CLI 1.1.3 references a GTK color alias that its stylesheet never defines.
    gtk = gtk.replace("theme_selected_fg_color @primary;", "theme_selected_fg_color @accent_color;")
    thunar = gen_replace(scheme.colours, templates_dir / "thunar.css", hash=True)
    thunar += "\n.thunar .sidebar { padding: 0 8px; }\n"
    controls = config_dir / "caelestia" / "window-controls.css"
    if controls.is_file():
        for action, role in {
            "maximize": "primary",
            "close": "error",
            "inactive": "onSurfaceVariant",
        }.items():
            gtk += f"\n@define-color asahi_caption_{action} #{scheme.colours[role]};"
        gtk += controls.read_text()

    mode = "Dark" if scheme.mode == "dark" else "Light"
    base = SYSTEM_THEMES / ("adw-gtk3-dark" if mode == "Dark" else "adw-gtk3")
    icons = f"Papirus-{mode}"
    folder_icons = config_dir / "caelestia" / "folder-icons.py"
    if folder_icons.is_file():
        icons = runpy.run_path(str(folder_icons))["render_folder_icons"](scheme, data_dir / "icons")
    styles = {}
    for version in VERSIONS:
        base_css = base / version / ("gtk-dark.css" if mode == "Dark" else "gtk.css")
        if not base_css.is_file():
            raise FileNotFoundError(base_css)
        styles[version] = f'@import url("{base_css.as_uri()}");\n{gtk}'
    # Modern GTK 4 uses custom properties for several of the stock widgets.
    variables = {
        "accent-color": "primary",
        "accent-bg-color": "primary",
        "accent-fg-color": "onPrimary",
    }
    for widget, bg, fg in (
        ("window", "background", "onBackground"),
        ("view", "surface", "onSurface"),
        ("headerbar", "surfaceDim", "onSurface"),
        ("popover", "surfaceDim", "onSurface"),
        ("card", "surface", "onSurface"),
        ("sidebar", "background", "onBackground"),
    ):
        variables[f"{widget}-bg-color"] = bg
        variables[f"{widget}-fg-color"] = fg
    gtk4_palette = ":root {\n" + "".join(
        f"  --{name}: #{scheme.colours[role]};\n" for name, role in variables.items()
    ) + "}\n"
    styles["gtk-4.0"] += "\n" + gtk4_palette

    settings = configparser.ConfigParser(interpolation=None)
    settings.read(config_dir / "gtk-3.0" / "settings.ini")
    current_theme = settings.get("Settings", "gtk-theme-name", fallback="")
    themes_dir = data_dir / "themes"
    files = {
        Path(version) / filename: contents
        for version, css in styles.items()
        for filename, contents in (("gtk.css", css), ("gtk-dark.css", css), ("thunar.css", thunar))
    }
    if current_theme in THEMES and all(
        matches(themes_dir / current_theme / path, contents) for path, contents in files.items()
    ):
        theme = current_theme
    else:
        theme = THEMES[1] if current_theme == THEMES[0] else THEMES[0]
        for path, contents in files.items():
            write_changed(themes_dir / theme / path, contents)
    retire_generated_user_styles(gtk)
    # Libadwaita supplies its own stylesheet. GTK 4 loads user CSS above it.
    publish_gtk4_user_palette(gtk4_palette)
    publish_settings(theme, icons)

    if os.environ.get("WAYLAND_DISPLAY") and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        # The settings portal reads the user's dconf database, outside this XDG profile.
        portal_environment = {**os.environ, "XDG_CONFIG_HOME": str(Path.home() / ".config")}
        for key, value in {
            "gtk-theme": theme,
            "icon-theme": icons,
            "font-name": "Rubik 11",
            "color-scheme": f"prefer-{scheme.mode}",
        }.items():
            subprocess.run(
                ["gsettings", "set", "org.gnome.desktop.interface", key, value],
                env=portal_environment,
                check=True,
            )


def main():
    lock = config_dir / "caelestia" / ".gtk-theme.lock"
    with lock.open("a") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        publish_theme()


if __name__ == "__main__":
    main()
