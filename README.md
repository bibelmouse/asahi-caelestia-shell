# Asahi Caelestia Desktop

[Русский](README.ru.md) · [Package list](packages/base.txt) · [Credits and licences](THIRD_PARTY.md)

An independent Hyprland desktop for Asahi Alarm Minimal on M1 laptops. It combines Caelestia Shell and Nexus with Retina display controls, trackpad gestures, Caelestia Media and an optional Touch Bar workspace.

## Quick Start

On the Mac, follow [Asahi Alarm's installer](https://asahi-alarm.org/) from macOS and choose **Asahi Alarm Minimal**. Keep macOS and recovery available. Follow the installer’s instructions through first boot. Do not select the desktop image.

1. At the Linux console, use the [Minimal administrator login](https://github.com/asahi-alarm/asahi-alarm/blob/main/manual-install.md). Change the initial root password and the existing alarm account's password **before connecting to a network**. For a fresh, unmodified Minimal image, grant the desktop user administrator access once. Inspect any existing sudoers policy first.

```sh
passwd
passwd alarm
usermod -aG wheel alarm
visudo -f /etc/sudoers.d/10-wheel
```

Add the line `%wheel ALL=(ALL:ALL) ALL`, save and run `visudo -c`. If you want your own account, create it with `useradd -m -G wheel -s /bin/bash NAME` and set its password with `passwd NAME`. Use a real username instead of NAME. Keep the existing account secured. Run `nmtui` to connect, check the clock and log out.

2. Log in as your chosen **non-root user**. Download the complete source. Minimal already includes curl and bsdtar. Use a new directory each time.

```sh
mkdir -m 700 asahi-desktop && cd asahi-desktop &&
curl -fLSs --retry 3 https://github.com/bibelmouse/asahi-caelestia-shell/archive/refs/tags/v1.0.0.tar.gz -o source.tar.gz &&
bsdtar -xf source.tar.gz --strip-components 1 &&
less install.sh
```

3. Review the [package list](packages/base.txt), [recipes](packages/pkgbuilds/) and [deployment scripts](scripts/). Then run

```sh
bash install.sh --check && bash install.sh
```

The check uses sudo for a disposable copy of pacman's package metadata. Installation performs a full system update, builds locally with two jobs and asks before installing packages. Keep the power supply connected. Read each transaction before accepting. A complete installation ends with **Desktop installed**. Check any pacman hook errors before rebooting. When the checks pass, run `sudo systemctl reboot` to start the new login screen.

## Nexus and Caelestia Touch

![Nexus](docs/nexus.png)

![Caelestia Touch](docs/touch.png)

## First login

Sign in with the account that installed the desktop. Press Super to launch apps or Super + Return for Kitty. Open Nexus from the settings button or run `qs -c caelestia ipc call nexus open` in the session. Set your keyboard layout and English or Russian UI language. Put backgrounds in `~/Wallpapers`. Select a browser in Nexus after installing one.

- **Display and input** include adaptive brightness, scheduled hyprsunset warmth, Bibata pointer effects, inertial scrolling and multitouch workspace switching.
- **Media** opens local photos and videos, with a filmstrip for photos and a queue for video. Screen capture supports regions, files and clipboard output.
- **Touch Bar** on J293 switches between tiny-dfr and caelestia-bar. Launch Caelestia Touch for layouts, gestures and application profiles. Preview does not take control of the device.
- **Audio** uses Asahi DSP and speakersafetyd. The J293 contour checks the protection path. Never bypass it by routing audio to raw speakers.
- **Privacy**. The greeter can show your chosen wallpaper, avatar, palette and weather region. These are shared locally. City searches contact Open-Meteo. The installer does not import user profiles or install a browser or games.

## Compatibility

| Platform | Status |
| --- | --- |
| MacBook Pro 13-inch M1 (J293) | Reference hardware. Desktop components tested on the physical laptop. The clean install was exercised in an isolated ARM64 Minimal filesystem. |
| MacBook Air M1 (J313) | Expected to work without Touch Bar, J293 audio contour or AVD integration. Detection and profile logic only. No physical Air test. |
| Other Apple Silicon models | Untested. This release declines installation. |
| Intel Macs, other Linux distributions, existing desktop managers | Unsupported. |

Use an up-to-date Asahi Alarm aarch64 Minimal system with the default repositories and keys. The installation guard requires 8 GB installed RAM and 12 GiB free on the root and home filesystems (one shared budget on a single volume). Allow 20 GiB free and 16 GB RAM for comfortable builds. These are deployment limits, not measured hardware minima. Use a reliable connection to the distro mirrors, GitHub, codeload and GitHub's raw content service.

Tested baseline: linux-asahi 7.3.9.asahi1-2, Asahi Mesa 26.3.2 and 26.3.3, Hyprland 0.57.2, Qt 6.12.1, Quickshell 0.3.2 and Caelestia Shell 2.5.0. Older drivers are unverified. The Apple DRM driver, connected internal eDP panel and Asahi firmware must already be present. The installer uses the upstream installer’s partitions and boot configuration. No alternate macOS installer or custom boot theme is installed. Physical first boot, suspend and firmware provisioning cannot be tested inside a disposable filesystem.

On J293 with an AVD device, only the known broken avd-fw 0.2 file triggers a local build of [Asahi v0.2.1](https://github.com/AsahiLinux/avd-fw/tree/5fad25b3108017abe77fcc40ece5176bc3c4ed91). The package remains intact. A pacman hook retires the verified override after an upgrade fixes the layout.

## Maintenance and recovery

- Run `bash install.sh` again from the same directory after a failed build or to reinstall missing files. For an update, extract a reviewed newer release to a fresh directory, check it and run `bash install.sh --update`. This rebuilds local packages. Do not mix individual downgraded packages into a rolling system.
- One local user owns the graphical session. The installer records checksums, preserves changed user files and stops on conflicting system files. Review any reported local changes before adopting updated defaults. Your profile is in `~/.local/state/asahi-caelestia/current-desktop`. The build cache is under `~/.cache/asahi-caelestia-shell`.
- If a package version check fails, wait for a compatible release. For signature errors check time, mirror availability and the distribution keyrings. Do not disable signature checking. If the panel is missing, verify the internal display driver before retrying.
- For a failed greeter use Ctrl + Alt + F1 and log in. Inspect `journalctl -b -u asahi-caelestia-greetd` and `journalctl --user -b -u asahi-caelestia-shell`. Disable graphical login on the next boot with `sudo systemctl disable asahi-caelestia-greetd`. Re-enable with `sudo systemctl enable asahi-caelestia-greetd`. For a Touch Bar fallback use `sudo /usr/local/libexec/caelestia-touch/switch tiny-dfr` on J293.
- Media falls back to CPU decoding without compatible hardware and firmware. High frame rate video can still drop frames. External display controls depend on optional DDC support.

## Credits

Thanks to the Caelestia contributors, Quickshell, Hyprland, Asahi Linux, Asahi Alarm, Arch Linux ARM and KDE. Original work is [GPL-3.0-or-later](LICENSE). See [third-party notices](THIRD_PARTY.md) for inherited licences and changes.
