#!/usr/bin/env python3
"""Package Bibata's upstream Person and Pin bitmaps as Xcursor images."""

import io
import struct
import sys
import zipfile
from pathlib import Path

from PIL import Image


def write_cursor(source: Image.Image, target: Path) -> None:
    sizes = (16, 24, 32, 48, 64, 96, 128, 160, 192)
    image_type = 0xFFFD0002
    header = bytearray(struct.pack("<4sIII", b"Xcur", 16, 0x10000, len(sizes)))
    images = bytearray()
    for size in sizes:
        offset = 16 + len(sizes) * 12 + len(images)
        header.extend(struct.pack("<III", image_type, size, offset))
        # Bibata's pinned normal Windows recipe specifies the same hotspot for Person and Pin.
        hot_x, hot_y = (int(point * size / 256 + 0.5) for point in (55, 17))
        images.extend(struct.pack("<9I", 36, image_type, size, 1, size, size, hot_x, hot_y, 0))
        pixels = bytearray(source.resize((size, size), Image.Resampling.LANCZOS).convert("RGBa").tobytes())
        pixels[0::4], pixels[2::4] = pixels[2::4], pixels[0::4]
        images.extend(pixels)
    target.write_bytes(header + images)


def main() -> None:
    archive_path, source_name, theme_dir = sys.argv[1:]
    cursors = Path(theme_dir) / "cursors"
    with zipfile.ZipFile(archive_path) as archive:
        for name, alias in (("person", "person-select"), ("pin", "location-select")):
            data = archive.read(f"bitmaps/{source_name}/{name}.png")
            with Image.open(io.BytesIO(data)) as source:
                write_cursor(source.convert("RGBA"), cursors / name)
            (cursors / alias).symlink_to(name)


if __name__ == "__main__":
    main()
