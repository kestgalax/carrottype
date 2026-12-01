#!/usr/bin/env python3
"""Check the optional Hy-MT3 Translate-only package against the real Debug app.

Usage:
  python3 scripts/verify-hy-translation-app.py --build-log /tmp/hy-build.log \
      --models-root "$SANDBOX/Library/Application Support/carrottype-update-test.hy-mt3.<uuid>/models"

All mutations live in a temporary staging app and a unique defaults domain. The sandbox
`CFFIXED_USER_HOME` keeps the helper path jail, preferences and UserDefaults away from the
owner’s real Application Support. Fixture profiles use their own Application Support folder
(`carrottype-update-test.<name>.<uuid>`), so the helper jail and the host models root agree.
No microphone, clipboard, capsule or installed app is touched.
"""
import argparse
import os
from pathlib import Path
import plistlib
import shlex
import subprocess
import tempfile
import uuid

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--build-log', type=Path, required=True)
parser.add_argument('--products', type=Path, default=Path('macos/.derivedData-hymt/Build/Products/Debug'))
parser.add_argument('--output', type=Path, default=Path('dist/.builds.noindex/Hy-MT3-Checks'))
parser.add_argument('--models-root', type=Path,
                    help='Optional sandboxed …/carrottype-update-test.hy-mt3.<uuid>/models containing cleanup.hy-mt3-1.8b-4bit. '
                         'Without it, catalog/persistence/policy checks still run; snapshot and helper checks are skipped.')
parser.add_argument('--real', action='store_true', help='Also run real RU→EN / EN→RU through the helper')
parser.add_argument('--fixture-download', action='store_true',
                    help='Deterministic loopback Hub: intermediate bytes before EOF, pause, cancel, '
                         'retry and the Verifying phase. No external network.')
parser.add_argument('--real-download-progress', action='store_true',
                    help='Opt-in network test against the real Hy HTTPS snapshot: observe intermediate '
                         'percents and cancel (or HY_MT3_REAL_DOWNLOAD_FULL=1 to finish).')
parser.add_argument('--download-e2e', action='store_true',
                    help='Opt-in network test: cancel mid-download, retry, delete. '
                         'Uses a fresh isolated home and Hub cache; no partial-weight reuse is assumed.')
args = parser.parse_args()

root = Path(__file__).resolve().parents[1]
products = args.products.resolve()
lines = args.build_log.read_text().splitlines()
if not any('BUILD SUCCEEDED' in line for line in lines):
    raise SystemExit('Expected successful Debug build log')
line = next((line for line in lines if 'builtin-SwiftDriver -- ' in line and '-module-name CarrotType ' in line), None)
if line is None:
    raise SystemExit('Build log has no CarrotType compile command; supply the successful non-cached Debug build log')
driver_args = shlex.split(line.split('builtin-SwiftDriver -- ', 1)[1])
flags = []
i = 0
while i < len(driver_args):
    if driver_args[i] in ['-I', '-F', '-Xcc', '-sdk', '-target']:
        flags.extend(driver_args[i:i + 2])
        i += 2
    else:
        i += 1

output = args.output.resolve()
output.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory(prefix='carrottype-hy-mt3-app-') as directory:
    temporary = Path(directory)
    app = temporary / 'CarrotType.app'
    subprocess.run(['ditto', str(products / 'CarrotType.app'), str(app)], check=True)
    info = app / 'Contents/Info.plist'
    metadata = plistlib.loads(info.read_bytes())
    metadata.update(
        CFBundleIdentifier='app.carrottype.macos.update-test.hy-mt3.' + uuid.uuid4().hex,
        SUEnableAutomaticChecks=False,
        SUAutomaticallyUpdate=False,
    )
    info.write_bytes(plistlib.dumps(metadata))
    developer = Path(os.environ.get('DEVELOPER_DIR', '/Applications/Xcode.app/Contents/Developer'))
    subprocess.run([
        str(developer / 'Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc'),
        '-parse-as-library', '-module-name', 'HyMT3AppChecks', '-DDEBUG',
        str(root / 'scripts/tests/HyTranslationChecks.swift'), *flags,
        str(app / 'Contents/MacOS/CarrotType.debug.dylib'),
        '-Xlinker', '-rpath', '-Xlinker', str(app / 'Contents/MacOS'),
        '-Xlinker', '-rpath', '-Xlinker', str(app / 'Contents/Frameworks'),
        '-o', str(app / 'Contents/MacOS/CarrotType')], check=True, cwd=root / 'macos')
    subprocess.run([str(root / 'macos/scripts/sign-app.sh'), str(app), '-'], check=True)
    environment = dict(os.environ)
    if args.fixture_download or args.real_download_progress or args.download_e2e:
        home = Path(directory) / 'download-home'
        (home / 'Library').mkdir(parents=True, exist_ok=True)
    if args.fixture_download:
        environment['HY_MT3_FIXTURE_DOWNLOAD'] = '1'
    if args.real_download_progress:
        environment['HY_MT3_REAL_DOWNLOAD_PROGRESS'] = '1'
    if args.download_e2e:
        environment['HY_MT3_DOWNLOAD_E2E'] = '1'
    if args.models_root is not None and not (
            args.fixture_download or args.real_download_progress or args.download_e2e):
        models_root = args.models_root.resolve()
        # The helper's path jail is derived from the signed fixture identity, not from the
        # environment: Application Support/carrottype-update-test.<name>.<uuid>/models.
        home = models_root
        for _ in range(4):
            home = home.parent
        real_home = Path.home().resolve()
        if home == real_home or str(home).startswith(str(real_home / 'Library')):
            raise SystemExit(f'Refusing to use the real home for CFFIXED_USER_HOME: {home}')
        fixture_component = 'carrottype-' + metadata['CFBundleIdentifier'].removeprefix('app.carrottype.macos.')
        expected = home / 'Library/Application Support' / fixture_component / 'models'
        if expected.resolve() != models_root:
            raise SystemExit(
                f'Models root must be the isolated fixture path for this staged identity: {expected}')
        environment['HY_MT3_MODELS_ROOT'] = str(models_root)
    elif not (args.fixture_download or args.real_download_progress or args.download_e2e):
        home = Path(directory) / 'home'
        (home / 'Library').mkdir(parents=True, exist_ok=True)
    environment['CFFIXED_USER_HOME'] = str(home)
    if args.real:
        environment['HY_MT3_REAL'] = '1'
    result = subprocess.run([str(app / 'Contents/MacOS/CarrotType'), str(output)],
                            check=False, timeout=2400, env=environment,
                            capture_output=True, text=True)
    print(result.stdout)
    if result.returncode != 0:
        print(result.stderr)
        raise SystemExit(f'Hy-MT3 checks failed with exit {result.returncode}')
