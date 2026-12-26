# Sources and licence boundaries

Original code in Asahi Caelestia Desktop is offered under [GPL-3.0-or-later](LICENSE). Existing files and adaptations retain upstream terms. Distribution of the combined GPLv3-only shell adaptations is under GPLv3. This independent integration is not an official release of any upstream project.

| Material | Source and terms | Changes in this distribution, December 2026 |
| --- | --- | --- |
| Desktop and greeter QML, translations | [Caelestia Shell 2.5.0](https://github.com/caelestia-dots/shell/tree/d999d4878ee4cec134168e60d913714566a8cfa6), GPLv3 | Selected overrides for login, Nexus, panel, power, gestures, languages and media. Both overlays retain the upstream licence. |
| Hyprland, terminal and Fish configuration | [Caelestia dotfiles](https://github.com/caelestia-dots/caelestia/tree/66125ba4c71072fe1a290f40c9656b7917b7a8c9), GPLv3 | Session, keyboard, gestures, application launch and display adaptation. The bundled rxi json.lua retains its MIT notice. |
| Ambient brightness | [KWin 6.8.4](https://invent.kde.org/plasma/kwin/-/tree/v6.8.4/src), GPL-2.0-or-later | Python adaptation of output, workspace and compositor logic. Copyright credits in [source](profile/config/caelestia/ambient-brightness.py) and [licence](profile/config/caelestia/ambient-brightness.COPYING). |

## Fetched at installation

The [native package recipes](packages/pkgbuilds/) identify exact sources, checksums and licences. Caelestia CLI (GPLv3), Quickshell (LGPLv3), M3Shapes (Apache-2.0), libcava and materialyoucolor (MIT) and Rubik (OFL-1.1) are built locally. The Quickshell recipe uses the pinned mirror revision and Clang threading flags. The shell recipe adds English and Russian translations.

[Asahi Linux](https://asahilinux.org/), [Asahi Alarm](https://asahi-alarm.org/), [Arch Linux ARM](https://archlinuxarm.org/) and [Hyprland](https://hypr.land/) provide the underlying system. Distribution packages retain their licences. The [Asahi VA driver](https://github.com/AsahiLinux/asahi-va-driver/tree/60e1558f1585ebc9519843cb753e957a7cbb1373) and [Bibata cursors](https://github.com/ful1e5/Bibata_Cursor/releases/tag/v2.0.7) are fetched separately and their licence files installed alongside them. The Bibata helper generates two additional cursors from the upstream bitmaps. [hypr-kinetic-scroll](https://github.com/savonovv/hypr-kinetic-scroll/tree/657a8a7cb1cc0a24a06e2dc0947df3e8f4e729ca) is fetched for local compilation with a Hyprland ABI check, API changes and lock-screen guard. Its source and binary are not redistributed here. No licence grant for that upstream project is implied.

Weather search and forecasts use [Open-Meteo](https://open-meteo.com/) after the user selects a location. No artwork, account data or operating system image from a reference machine is bundled.
