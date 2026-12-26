use std::{fs, io, path::Path};
pub const DRM_MODE: &str = "60x2008";
pub const BACKLIGHT: &str = "228600000.dsi.0";

#[derive(Debug)]
pub struct TouchBar {
    pub connector: String,
    pub input: String,
    pub brightness: u32,
    pub max_brightness: u32,
}

fn has_line(path: &Path, value: &str) -> bool {
    fs::read_to_string(path).is_ok_and(|text| text.lines().any(|line| line.trim() == value))
}

fn node_number(name: &str, prefix: &str) -> bool {
    name.strip_prefix(prefix).is_some_and(|number| {
        !number.is_empty() && number.bytes().all(|byte| byte.is_ascii_digit())
    })
}

fn find_device(
    path: &Path,
    label: &str,
    matches: impl Fn(&str, &Path) -> bool,
) -> io::Result<String> {
    let mut found = None;
    for entry in fs::read_dir(path)? {
        let entry = entry?;
        let name = entry.file_name();
        let Some(name) = name.to_str() else { continue };
        if matches(name, &entry.path()) && found.replace(name.to_owned()).is_some() {
            return Err(io::Error::other(format!("more than one {label} matched")));
        }
    }
    found.ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, format!("no {label} matched")))
}

fn read_level(dir: &Path, name: &str) -> io::Result<u32> {
    let path = dir.join(name);
    fs::read_to_string(&path)?.trim().parse().map_err(|error| {
        io::Error::new(
            io::ErrorKind::InvalidData,
            format!("{}: {error}", path.display()),
        )
    })
}

pub fn probe(sysfs: &Path) -> io::Result<TouchBar> {
    let compatible = fs::read(sysfs.join("firmware/devicetree/base/compatible"))?;
    if !compatible
        .split(|&byte| byte == 0)
        .any(|entry| entry == b"apple,j293")
    {
        return Err(io::Error::new(
            io::ErrorKind::Unsupported,
            "expected Apple J293",
        ));
    }

    let drm = sysfs.join("class/drm");
    let connector = find_device(&drm, "connected J293 Touch Bar display", |name, path| {
        name.strip_suffix("-DSI-1").is_some_and(|card| {
            node_number(card, "card")
                && has_line(&drm.join(card).join("device/uevent"), "DRIVER=adp")
                && has_line(&path.join("status"), "connected")
                && has_line(&path.join("modes"), DRM_MODE)
        })
    })?;
    let input = find_device(
        &sysfs.join("class/input"),
        "J293 Touch Bar input",
        |name, path| {
            node_number(name, "event")
                && has_line(&path.join("device/name"), "MacBookPro17,1 Touch Bar")
                && has_line(&path.join("device/phys"), "apple_z2")
        },
    )?;

    let backlight = sysfs.join("class/backlight").join(BACKLIGHT);
    let max_brightness = read_level(&backlight, "max_brightness")?;
    let brightness = read_level(&backlight, "actual_brightness")?;
    if max_brightness == 0 || brightness > max_brightness {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "invalid OLED brightness range",
        ));
    }

    Ok(TouchBar {
        connector,
        input,
        brightness,
        max_brightness,
    })
}
