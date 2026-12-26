# SPDX-License-Identifier: GPL-3.0-or-later
"""Retire only our known local copy after the distribution ships a working layout."""
from pathlib import Path
import hashlib
import subprocess as sp
import struct
import os

if b'apple,j293' not in Path('/proc/device-tree/compatible').read_bytes().split(b'\0'):
    raise SystemExit(0)
fw = Path('/usr/lib/firmware')
stock = fw/'apple/avd-fw-v2-t0.bin'
local = fw/'updates/apple/avd-fw-v2-t0.bin'
if not local.is_file():
    raise SystemExit(0)
if local.resolve() != local or stock.resolve() != stock:
    raise SystemExit('Check redirected firmware paths manually')
if hashlib.sha256(local.read_bytes()).hexdigest() != '09f2c120ac4aaef292c708028fb03f79a9845239f9fcb456639d286ed60cd36e':
    raise SystemExit('Unknown local AVD file preserved')
data = stock.read_bytes()
if len(data) != 0xc000:
    raise SystemExit('Unrecognized firmware size, review the local override')
stack, start = struct.unpack_from('<II',data)
if stack != 0x1000c000 or not 0x500 < start < len(data) or not start & 1 or data[0x400:0x404]!=b'AVDc' or data[0x404]&7!=7:
    raise SystemExit('Keep the local firmware until the package layout is fixed')
if sp.check_output(['/usr/bin/pacman','-Qqo',stock]).strip() != b'avd-fw':
    raise SystemExit('Unexpected firmware owner')
check = sp.run(['/usr/bin/pacman','-Qqo',local],capture_output=True,env=dict(os.environ,LC_ALL='C'))
if check.returncode != 1 or b'No package owns' not in check.stderr:
    raise SystemExit('Cannot confirm a local override, keeping it')
local.unlink()
print('The next load will use the corrected AVD package')
