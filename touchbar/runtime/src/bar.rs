mod probe;
use probe::*;
use std::fs::{self, File};
use std::io::{self, Read, Write};
use std::os::fd::AsRawFd;
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::UnixListener;
use std::path::Path;
use std::time::{Duration, Instant};
unsafe extern "C" {
    fn session_peer(fd: i32) -> i32;
    fn panel_power(on: i32) -> i32;
    fn panel_init(fd: i32, touch: i32, axes: *mut i32) -> i32;
    fn panel_frame(pixels: *const u8) -> i32;
    fn panel_wait(sock: i32, touch: i32, kbd: i32, lid: i32, event: *mut i32, timeout: i32) -> i32;
    fn lid_closed(fd: i32) -> i32;
}
#[derive(Clone, Copy, Default)]
struct Contact {
    x: Option<i32>,
    y: Option<i32>,
    active: bool,
    tracking: Option<i32>,
    sent: bool,
    dirty: bool,
}
fn pos(v: i32, min: i32, max: i32, size: i64) -> i64 {
    ((v.clamp(min, max) as i64 - min as i64) * (size - 1)) / (max as i64 - min as i64)
}
struct Input {
    slots: Vec<Contact>,
    current: usize,
    axes: [i32; 5],
}
impl Input {
    fn feed(&mut self, [kind, code, value]: [i32; 3], mut out: impl Write) -> io::Result<()> {
        if kind == 3 {
            if code == 47 {
                self.current = value as usize;
                return Ok(());
            }
            let Some(c) = self.slots.get_mut(self.current) else {
                return Err(io::Error::other("invalid slot"));
            };
            match code {
                53 => c.x = Some(value),
                54 => c.y = Some(value),
                57 => {
                    if value >= 0 && c.sent && c.tracking != Some(value) {
                        writeln!(out, "T {} cancel 0 0", self.current)?;
                        c.sent = false;
                    }
                    c.active = value >= 0;
                    c.tracking = c.active.then_some(value);
                }
                _ => return Ok(()),
            }
            c.dirty = true;
        } else if kind == 0 && code == 0 {
            let [x0, x1, y0, y1, _] = self.axes;
            for (i, c) in self.slots.iter_mut().enumerate() {
                if !c.dirty {
                    continue;
                }
                if let (Some(x), Some(y)) = (c.x, c.y) {
                    if c.active || c.sent {
                        writeln!(
                            out,
                            "T {i} {} {} {}",
                            if !c.active {
                                "up"
                            } else if c.sent {
                                "move"
                            } else {
                                "down"
                            },
                            pos(x, x0, x1, 2008),
                            pos(y, y0, y1, 60)
                        )?;
                        c.sent = c.active;
                    }
                }
                c.dirty = false;
                // Type B can omit unchanged axis values on slot reuse.
            }
        }
        Ok(())
    }
}
fn device(name: &str) -> io::Result<File> {
    for e in fs::read_dir("/sys/class/input")? {
        let e = e?;
        if e.file_name().to_string_lossy().starts_with("event")
            && fs::read_to_string(e.path().join("device/name")).is_ok_and(|s| s.trim() == name)
        {
            return File::open(Path::new("/dev/input").join(e.file_name()));
        }
    }
    Err(io::Error::other("missing input"))
}
fn level(v: u8) -> io::Result<()> {
    fs::write(
        format!("/sys/class/backlight/{BACKLIGHT}/brightness"),
        v.to_string(),
    )
}
fn serve() -> io::Result<()> {
    let p = probe(Path::new("/sys"))?;
    if p.max_brightness != 255 {
        return Err(io::Error::other("unexpected OLED range"));
    }
    eprintln!("Initial OLED level {}", p.brightness);
    let card = File::options().read(true).write(true).open(format!(
        "/dev/dri/{}",
        p.connector.trim_end_matches("-DSI-1")
    ))?;
    let touch = File::open(format!("/dev/input/{}", p.input))?;
    let keyboard = device("Apple SPI Keyboard")?;
    let lid = device("Apple SMC power/lid events")?;
    let mut axes = [0; 5];
    if unsafe { panel_init(card.as_raw_fd(), touch.as_raw_fd(), axes.as_mut_ptr()) } != 0 {
        return Err(io::Error::other(format!(
            "ADP or input initialization failed: {}",
            io::Error::last_os_error()
        )));
    }
    let mut closed = match unsafe { lid_closed(lid.as_raw_fd()) } {
        0 => false,
        1 => true,
        _ => return Err(io::Error::other("lid unavailable")),
    };
    let mut input = Input {
        slots: vec![Contact::default(); axes[4] as usize],
        current: 0,
        axes,
    };
    let trial = std::env::args().nth(1).as_deref() == Some("--trial");
    let dir = Path::new(if trial {
        "/run/caelestia-touch-trial"
    } else {
        "/run/caelestia-bar"
    });
    let sock = dir.join("panel");
    let listener = UnixListener::bind(&sock)?;
    fs::set_permissions(&sock, fs::Permissions::from_mode(0o600))?;
    std::os::unix::fs::chown(&sock, Some(env!("DESKTOP_UID").parse::<u32>().expect("desktop UID")), None)?;
    listener.set_nonblocking(true)?;
    let limit = Instant::now() + Duration::from_secs(8);
    let mut client = loop {
        if Instant::now() >= limit {
            return Err(io::Error::other("no compositor"));
        }
        match listener.accept() {
            Ok((socket, _)) if unsafe { session_peer(socket.as_raw_fd()) } == 1 => break socket,
            Ok(_) => continue,
            Err(e) if e.kind() == io::ErrorKind::WouldBlock => {
                std::thread::sleep(Duration::from_millis(40))
            }
            Err(e) => return Err(e),
        }
    };
    client.set_read_timeout(Some(Duration::from_secs(2)))?;
    client.set_write_timeout(Some(Duration::from_secs(1)))?;
    writeln!(client, "L {}", closed as u8)?;
    writeln!(client, "S {}", axes[4])?;
    let mut frame = vec![0u8; 2008 * 60 * 4];
    let mut last = Instant::now();
    let mut activity = last;
    let mut frame_seen = false;
    let mut ready = false;
    let mut current = None;
    loop {
        let mut event = [0; 3];
        if last.elapsed().as_secs() > 6 {
            return Err(io::Error::other("session timeout"));
        }
        match unsafe {
            panel_wait(
                client.as_raw_fd(),
                touch.as_raw_fd(),
                keyboard.as_raw_fd(),
                lid.as_raw_fd(),
                event.as_mut_ptr(),
                1000,
            )
        } {
            0 => (),
            1 => {
                let mut cmd = [0; 1];
                client.read_exact(&mut cmd)?;
                match cmd[0] {
                    b'F' => {
                        client.read_exact(&mut frame)?;
                        if unsafe { panel_frame(frame.as_ptr()) } != 0 {
                            return Err(io::Error::other(format!(
                                "frame rejected: {}",
                                io::Error::last_os_error()
                            )));
                        }
                        frame_seen = true;
                    }
                    b'B' => {
                        client.read_exact(&mut cmd)?;
                        let v = if closed || !frame_seen { 0 } else { cmd[0] };
                        if current != Some(v) {
                            if v == 0 {
                                level(0)?;
                            }
                            if unsafe { panel_power(i32::from(v > 0)) } != 0 {
                                return Err(io::Error::other("ADP power transition failed"));
                            }
                            if v > 0 {
                                level(v)?;
                            }
                            current = Some(v)
                        }
                        if frame_seen && !ready {
                            fs::write(dir.join("ready"), "1")?;
                            ready = true;
                        }
                    }
                    b'Q' if trial => {
                        client.write_all(b"Q")?;
                        return Ok(());
                    }
                    b'R' => {
                        current = None;
                        if unsafe { panel_power(2) } != 0 {
                            return Err(io::Error::other("ADP restore failed"));
                        }
                    }
                    b'P' => (),
                    _ => return Err(io::Error::other("invalid command")),
                }
                last = Instant::now();
            }
            2 => input.feed(event, &mut client)?,
            3 => {
                if activity.elapsed().as_millis() > 250 {
                    writeln!(client, "A")?;
                    activity = Instant::now()
                }
            }
            k @ (4 | 5) => writeln!(client, "K {}", k - 4)?,
            l @ (6 | 7) => {
                closed = l == 7;
                current = None;
                if closed {
                    level(0)?;
                    if unsafe { panel_power(0) } != 0 {
                        return Err(io::Error::other("ADP suspend failed"));
                    }
                    current = Some(0)
                }
                writeln!(client, "L {}", l - 6)?
            }
            _ => return Err(io::Error::other("device or session disconnected")),
        }
    }
}
fn main() -> io::Result<()> {
    serve()
}
#[test]
fn multitouch() {
    let mut i = Input {
        slots: vec![Contact::default(); 2],
        current: 0,
        axes: [-10, 20, 5, 50, 2],
    };
    let mut log = vec![];
    for ev in [
        [3, 57, 9],
        [3, 53, -10],
        [3, 54, 5],
        [3, 47, 1],
        [3, 57, 10],
        [3, 53, 24],
        [3, 54, 50],
        [0, 0, 0],
        [3, 57, -1],
        [0, 0, 0],
    ] {
        i.feed(ev, &mut log).unwrap()
    }
    assert_eq!(
        String::from_utf8(log).unwrap(),
        "T 0 down 0 0\nT 1 down 2007 59\nT 1 up 2007 59\n"
    );
}
