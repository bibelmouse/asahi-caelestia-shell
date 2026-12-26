#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Stage and publish a per-user profile, retaining local changes on upgrades."""
import hashlib
import json
import os
from pathlib import Path
import pwd
import shutil
import stat
import subprocess as sp
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
phase = sys.argv[1]
admin = phase in ('system','enable')
if admin != (os.geteuid()==0):
    raise SystemExit('Wrong privilege level')
account = pwd.getpwuid(int(sys.argv[3]) if admin else os.getuid())
home = Path(account.pw_dir)
state = home/'.local/state/asahi-caelestia'
profile = state/'desktop.managed'
current = state/'current-desktop'
marker = Path('/var/lib/asahi-caelestia-shell')
owner = marker/'owner'
if admin:
    if account.pw_name != sys.argv[4] or account.pw_uid == 0 or int(os.environ['SUDO_UID']) != account.pw_uid:
        raise SystemExit('Account mismatch')
if owner.exists() and owner.read_text().strip() != account.pw_name:
    raise SystemExit('Graphical login is managed for another user')
if current.is_symlink() and current.resolve() != profile:
    raise SystemExit('A different desktop profile is active. Preserve or migrate it first.')
if current.exists() and not current.is_symlink():
    raise SystemExit('The profile link is occupied')
if phase=='preflight':
    if profile.is_symlink() or state.is_symlink():
        raise SystemExit('Refusing redirected profile directory')
    if not owner.exists() and any(p.exists() for p in (profile,Path('/etc/greetd/asahi-caelestia'),Path('/usr/local/lib/asahi-caelestia'))):
        raise SystemExit('Existing unmanaged installation. No files replaced.')
    sys.exit(0)
stage = Path(sys.argv[2] if admin else os.environ['STAGE']).resolve(strict=True)
if stage.parent != home/'.cache/asahi-caelestia-shell' or stage.stat().st_uid != account.pw_uid:
    raise SystemExit('Unexpected build directory')
base = Path('/etc/xdg/quickshell/caelestia')
greeter = Path('etc/greetd/asahi-caelestia')

def atomic(path, data, mode=0o644):
    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
        f.write(data)
        f.flush()
        os.fchmod(f.fileno(),mode)
        os.fsync(f.fileno())
    os.replace(f.name,path)

def prepare():
    touch = bool(os.environ['STRIP'])
    pro = os.environ['MODEL']=='apple,j293'
    dst = stage/'user'
    config = stage/'profile/config'
    desktop = config/'quickshell/caelestia'
    login = stage/'system'/greeter
    for name in ('system','user','profile'):
        shutil.copytree(root/name,stage/name,dirs_exist_ok=True)
    for target, overlay in [(desktop,'desktop'),(login/'quickshell','greeter')]:
        shutil.copytree(base,target)
        shutil.copytree(root/'overlays'/overlay,target,dirs_exist_ok=True)
    if not touch:
        for folder in (stage/'system',dst):
            for file in list(folder.rglob('*')):
                if file.is_file() and any(part.startswith(('caelestia-touch','caelestia-bar','tiny-dfr.service.d')) for part in file.parts):
                    file.unlink()
        (desktop/'modules/TouchSession.qml').unlink()
        power = desktop/'services/PowerPolicy.qml'
        power.write_text(power.read_text().replace('watchTouchBar = off && !lidClosed && !testMode;', 'watchTouchBar = false;'))
        nexus = desktop/'modules/nexus'
        (nexus/'pages/TouchBarPage.qml').unlink()
        shell = desktop/'shell.qml'
        shell.write_text(shell.read_text().replace('    TouchSession {}',''))
        for name,control in [('PageRegistry','{\n            label: "Touch Bar",'),('PageCompRegistry','Component {\n            TouchBarPage {}')]:
            path = nexus/(name+'.qml')
            text = path.read_text()
            start = text.index(',\n        '+control)
            path.write_text(text[:start]+text[text.index('\n    ]',start):])
    if not pro:
        (stage/'system/etc/pacman.d/hooks/95-caelestia-avd.hook').unlink()
        (stage/'system/usr/local/lib/asahi-caelestia/avd-package.py').unlink()
        for file in list(dst.rglob('*')):
            if file.is_file() and ('j293' in file.name or file.name=='caelestia-contour.service'):
                file.unlink()
    tools = config/'caelestia/bin'
    for name in ('hyprsunset','slurp','wf-recorder','wl-copy','wl-paste'):
        tool = Path('/usr/bin')/name
        if not tool.is_file():
            raise SystemExit(f'Missing {tool}')
        (tools/name).symlink_to(tool)
    if touch:
        for tool in (dst/'.local/bin').glob('caelestia-touch*'):
            shutil.copyfile(tool,tools/tool.name)
    schemes = config/'caelestia/schemes'
    schemes.mkdir(exist_ok=True)
    from caelestia.utils.paths import scheme_data_dir
    source = Path(scheme_data_dir)
    for folder in source.iterdir():
        if folder.is_dir() and not (schemes/folder.name).exists():
            (schemes/folder.name).symlink_to(folder)
    apps = dst/'.local/share/applications'
    for app in Path('/usr/share/applications').glob('thunar*.desktop'):
        (apps/app.name).write_text(app.read_text().replace('Exec=thunar ', 'Exec=/usr/bin/python "@PROFILE@/config/caelestia/desktop-language.py" run /usr/bin/thunar '))
    mime = next(x for x in (apps/'caelestia-photos.desktop').read_text().splitlines() if x.startswith('MimeType='))
    defaults = '[Default Applications]\n'+''.join(x+'=caelestia-photos.desktop\n' for x in mime[9:].split(';') if x.startswith(('image/','video/')))
    defaults += 'inode/directory=thunar.desktop\n'
    for path in (config,dst/'.config'):
        (path/'mimeapps.list').write_text(defaults)
    units = dst/'.config/systemd/user'
    wants = units/'default.target.wants'
    wants.mkdir(exist_ok=True)
    for service in [*units.glob('*.path'),units/'caelestia-contour.service',units/'asahi-caelestia-palette.service',units/'asahi-caelestia-wallpaper.service']:
        if service.is_file():
            (wants/service.name).symlink_to('../'+service.name)
    variables = {'HOME':str(home),'USER':account.pw_name,'PROFILE':str(profile),'UID':str(account.pw_uid),
                 'PANEL':os.environ['PANEL'],'STRIP':os.environ['STRIP']}
    for directory in (stage/'profile',dst,stage/'system'):
        for file in directory.rglob('*'):
            if file.is_symlink() or not file.is_file():
                continue
            data = file.read_bytes()
            if b'\0' in data:
                continue
            if not touch and b'@STRIP@' in data:
                data = b''.join(line for line in data.splitlines(keepends=True) if b'@STRIP@' not in line)
            for name,value in variables.items():
                data = data.replace(('@'+name+'@').encode(),value.encode())
            if file.read_bytes()!=data:
                file.write_bytes(data)
    for folder in (dst/'.local/share/icons').glob('Asahi-Bibata-*'):
        # Greeter files must work before the user's home is mounted.
        shutil.copytree(folder,login/'cursor-themes'/folder.name)
    for path in (desktop/'shell.qml',login/'quickshell/shell.qml',config/'hypr/hyprland.lua',config/'caelestia/shell.json'):
        if not path.is_file():
            raise SystemExit(f'Missing {path}')
    json.loads((config/'caelestia/shell.json').read_text())
    for path in (dst/'.local/lib').rglob('*'):
        if path.name in ('caelestia-photos','caelestia-touch') and path.is_file():
            libs = sp.check_output(['ldd',path],text=True)
            if 'not found' in libs:
                raise SystemExit(f'Missing library for {path}')
    sp.run(['desktop-file-validate',*apps.glob('caelestia-*.desktop')],check=True)

def directory(base,relative):
    for part in relative.parts:
        base = base/part
        if base.is_symlink() or (base.exists() and not base.is_dir()):
            raise SystemExit(f'Refusing redirected path: {base}')
        base.mkdir(mode=0o755 if admin else 0o700,exist_ok=True)
        if base.stat().st_uid != os.geteuid() and admin:
            raise SystemExit(f'Untrusted parent: {base}')

def digest(path):
    if path.is_symlink():
        return 'link:'+os.readlink(path)
    if not path.exists():
        return None
    if not path.is_file():
        raise SystemExit(f'Not a regular file: {path}')
    return hashlib.sha256(path.read_bytes()).hexdigest()

def deploy():
    target = Path('/') if admin else home
    metadata = marker if admin else state
    directory(target,metadata.relative_to(target))
    manifest = metadata/'managed.json'
    if manifest.is_symlink():
        raise SystemExit('Refusing redirected manifest')
    known = json.loads(manifest.read_text()) if manifest.exists() else {}
    if admin:
        if not owner.exists():
            atomic(owner,(account.pw_name+'\n').encode())
        trees = [('system',target)]
    else:
        trees = [('profile',profile),('user',target)]
    plan = []
    for src,destination in trees:
        for item in sorted((stage/src).rglob('*')):
            if not item.is_symlink() and item.is_dir():
                continue
            path = destination/item.relative_to(stage/src)
            name = path.relative_to(target).as_posix()
            if admin:
                allowed = (root/'system'/name).is_file() or path.is_relative_to(target/greeter) or name=='usr/local/libexec/caelestia-touch/caelestia-bar'
                if name == 'usr/lib/firmware/updates/apple/avd-fw-v2-t0.bin':
                    allowed = (b'apple,j293' in Path('/proc/device-tree/compatible').read_bytes().split(b'\0')
                               and digest(Path('/usr/lib/firmware/apple/avd-fw-v2-t0.bin'))=='7e9cea7987e2239acf4f6a0c4e10a1459639a036d7c1cc728f771f05923a029b'
                               and digest(item)=='09f2c120ac4aaef292c708028fb03f79a9845239f9fcb456639d286ed60cd36e')
                if name == 'usr/local/share/licenses/caelestia-avd-fw/LICENSE':
                    allowed = True
                if not allowed or item.is_symlink() or not stat.S_ISREG(item.lstat().st_mode):
                    raise SystemExit(f'Unexpected system file: {name}')
            directory(target,path.parent.relative_to(target))
            before,after = digest(path),digest(item)
            if before is not None and before!=after and before!=known.get(name):
                if admin:
                    raise SystemExit(f'Locally modified system file: {path}. Review before updating.')
                print('Keeping local file:',path)
                continue
            exe = item.suffix in ('.sh','.py') or item.parent.name=='bin' or item.name in ('caelestia-bar','caelestia-photos','video-thumbnail','caelestia-touch','switch','wrap_term_launch.sh')
            mode = (0o755 if exe else 0o644) if admin else (0o700 if exe else 0o600)
            if before!=after or (not item.is_symlink() and stat.S_IMODE(path.stat().st_mode)!=mode):
                plan.append((item,path,mode))
            known[name] = after
    for item,path,mode in plan:
        if item.is_symlink():
            with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
                link = Path(tmp)/'link'
                link.symlink_to(os.readlink(item))
                os.replace(link,path)
        else:
            atomic(path,item.read_bytes(),mode)
    atomic(manifest,json.dumps(known,sort_keys=True,indent=2).encode(),0o600)
    print(f'{len(plan)} changed files in {target}')

def finish():
    if not owner.exists():
        raise SystemExit('Install system files first')
    for path in (current/'config/hypr/hyprland.lua',current/'config/quickshell/caelestia/shell.qml',home/'.local/lib/caelestia-media/caelestia-photos'):
        if not path.is_file() or path.stat().st_uid!=account.pw_uid:
            raise SystemExit(f'Check ownership and installation of {path}')
    for locale in ('en_US','ru_RU'):
        if not Path('/usr/lib/locale',locale+'.utf8').exists():
            sp.run(['localedef','--no-archive','-i',locale,'-f','UTF-8',locale+'.UTF-8'],check=True)
    units = ['NetworkManager.service','bluetooth.service','speakersafetyd.service']
    if (stage/'system/etc/systemd/system/caelestia-touch-login.path').exists():
        directory(Path('/'),Path('var/lib/caelestia-touch'))
        preference = Path('/var/lib/caelestia-touch/preferred')
        if not preference.exists():
            atomic(preference,b'caelestia-bar\n')
        units.append('caelestia-touch-login.path')
    units.append('asahi-caelestia-greetd.service')
    for unit in units:
        sp.run(['systemctl','--root=/','enable',unit],check=True)
        sp.run(['systemctl','--root=/','is-enabled',unit],check=True)
    if not Path('/etc/systemd/system/display-manager.service').samefile('/etc/systemd/system/asahi-caelestia-greetd.service'):
        raise SystemExit('Display manager was not registered')

if phase=='prepare':
    prepare()
elif phase=='system':
    deploy()
    directory(Path('/'),Path('var/lib/asahi-caelestia-greeter'))
    display = Path('/var/lib/asahi-caelestia-greeter/display')
    if not display.exists():
        display.mkdir(mode=0o755)
        os.chown(display,account.pw_uid,account.pw_gid,follow_symlinks=False)
    if display.is_symlink() or display.stat().st_uid!=account.pw_uid:
        raise SystemExit('Greeter settings belong to a different user')
elif phase=='user':
    deploy()
    for path in (profile/'state',profile/'wallpapers',profile/'cache',home/'Wallpapers'):
        path.mkdir(mode=0o700,exist_ok=True)
    if not current.is_symlink():
        current.symlink_to(profile.name)
    shared = Path('/var/lib/asahi-caelestia-greeter/display')
    if not (shared/'wallpaper.jpg').exists():
        sp.run(['/usr/bin/python','-IB',home/'.local/share/asahi-caelestia/session-wallpaper.py'],check=True)
    sp.run(['update-desktop-database',home/'.local/share/applications'],check=True)
elif phase=='enable':
    finish()
else:
    raise SystemExit('Unknown phase')
