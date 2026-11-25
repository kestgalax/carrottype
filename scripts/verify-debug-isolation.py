#!/usr/bin/env python3
"""Verify the isolation of a signed CarrotType Test.app before it is handed to a tester.

Checks signed metadata, architecture, nested helper/metallib, the real startup resolver and
service factory (via the same executable's early probe), isolated paths, and signed negative
identity copies. Negative copies run only with CFFIXED_USER_HOME pointed at a disposable home;
a production identity is never launched against the real user profile. No TCC prompt, clipboard,
installed application or production data is touched. The manual-test factory probe registers
that copy's normal configured chords, so run this script only in a disposable user/VM session,
never while the owner's working CarrotType or Test copy is in use.
"""
import argparse
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANUAL_ID = 'app.carrottype.macos.manual-test'
PRODUCTION_ID = 'app.carrottype.macos'
PRODUCTION_FEED = 'https://github.com/kestgalax/carrottype/releases/latest/download/appcast.xml'

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--app', required=True, type=Path)
parser.add_argument('--report', type=Path)
parser.add_argument('--release-app', type=Path,
                    help='Optional signed Release+production copy for the positive control.')
parser.add_argument('--run-regressions', action='store_true',
                    help='Also run the fast, model/device-free CI regression scripts.')
parser.add_argument('--skip-negatives', action='store_true')
args = parser.parse_args()

app = args.app.resolve()
report_path = (args.report or app.parent / 'verify-report.json').resolve()
results = []


def check(name, condition, detail=''):
    results.append({'check': name, 'ok': bool(condition), 'detail': detail})
    print(('PASS ' if condition else 'FAIL ') + name + (': ' + detail if detail else ''), flush=True)
    if not condition:
        raise SystemExit(f'Isolation verification failed: {name} {detail}')


def run(cmd, **kwargs):
    return subprocess.run([str(c) for c in cmd], capture_output=True, text=True, **kwargs)


def tree_sha256(path):
    digest = hashlib.sha256()
    for item in sorted(path.rglob('*')):
        rel = item.relative_to(path).as_posix()
        digest.update(rel.encode())
        if item.is_symlink():
            digest.update(b'L' + os.readlink(item).encode())
        elif item.is_file():
            digest.update(b'F')
            with item.open('rb') as stream:
                for chunk in iter(lambda: stream.read(1 << 20), b''):
                    digest.update(chunk)
        elif item.is_dir():
            digest.update(b'D')
    return digest.hexdigest()


def info(app_path):
    return plistlib.loads((app_path / 'Contents/Info.plist').read_bytes())


def probe(app_path, home, extra_env=None, expect=0, mode='factory'):
    env = dict(os.environ)
    env['CFFIXED_USER_HOME'] = str(home)
    env['CARROTTYPE_RUNTIME_PROBE'] = mode
    if extra_env:
        env.update(extra_env)
    result = subprocess.run(
        [str(app_path / 'Contents/MacOS/CarrotType')],
        capture_output=True, text=True, timeout=90, env=env,
    )
    if result.returncode != expect:
        raise SystemExit(
            f'Probe of {app_path.name} exited {result.returncode}, expected {expect}\n'
            f'stdout={result.stdout}\nstderr={result.stderr}')
    payload = None
    for line in result.stdout.splitlines():
        line = line.strip()
        if line.startswith('{'):
            try:
                payload = json.loads(line)
            except json.JSONDecodeError:
                pass
    return result, payload


def resign(copy):
    result = run([ROOT / 'macos/scripts/sign-app.sh', copy, '-'])
    if result.returncode != 0:
        raise SystemExit(f'Failed to re-sign negative fixture {copy}: {result.stderr}')


def negative_copy(base, destination, updates):
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(base, destination, symlinks=True)
    plist_path = destination / 'Contents/Info.plist'
    metadata = plistlib.loads(plist_path.read_bytes())
    for key, value in updates.items():
        if value is None:
            metadata.pop(key, None)
        else:
            metadata[key] = value
    plist_path.write_bytes(plistlib.dumps(metadata))
    resign(destination)
    return destination


# --------------------------------------------------------------------------- signed copy
check('bundle is an app directory', app.is_dir() and app.suffix == '.app', str(app))
metadata = info(app)
check('manual-test bundle identifier', metadata.get('CFBundleIdentifier') == MANUAL_ID,
      str(metadata.get('CFBundleIdentifier')))
check('debug build flavor in signed plist', metadata.get('CarrotTypeBuildFlavor') == 'debug',
      str(metadata.get('CarrotTypeBuildFlavor')))
check('display name is CarrotType Test', metadata.get('CFBundleDisplayName') == 'CarrotType Test',
      str(metadata.get('CFBundleDisplayName')))
check('no production update feed', not metadata.get('SUFeedURL'),
      str(metadata.get('SUFeedURL')))
check('no production public update key', not metadata.get('SUPublicEDKey'))
check('version preserved', metadata.get('CFBundleShortVersionString') == '0.12.0',
      str(metadata.get('CFBundleShortVersionString')))
check('build preserved', metadata.get('CFBundleVersion') == '37',
      str(metadata.get('CFBundleVersion')))

verify = run(['codesign', '--verify', '--deep', '--strict', '--verbose=2', app])
check('codesign --verify --deep --strict', verify.returncode == 0, verify.stderr.strip())
designated = run(['codesign', '-d', '-r-', app])
check('codesign -d -r- returns a requirement', designated.returncode == 0,
      (designated.stdout + designated.stderr).strip()[:400])
# `Authority=` is only printed at verbosity 2+; without it a Developer/self-signed copy
# looked "unsigned" in the report even though --verify passed.
details = run(['codesign', '-dv', '--verbose=4', app])
signature_line = next((line for line in (details.stdout + details.stderr).splitlines()
                       if line.startswith('Signature=')), 'Signature=signed')
identity_line = next((line for line in (details.stdout + details.stderr).splitlines()
                      if line.startswith('Authority=')), 'Authority=missing')

archs = run(['lipo', '-archs', app / 'Contents/MacOS/CarrotType']).stdout.strip()
check('host executable is arm64', 'arm64' in archs, archs)
check('Debug dylib preserved for harnesses',
      (app / 'Contents/MacOS/CarrotType.debug.dylib').is_file())

helper = app / 'Contents/MacOS/CarrotTypeCleanupHelper'
check('nested helper present and executable', helper.is_file() and os.access(helper, os.X_OK))
helper_verify = run(['codesign', '--verify', '--strict', helper])
check('nested helper signature', helper_verify.returncode == 0, helper_verify.stderr.strip())
metallib = app / 'Contents/Resources/mlx-swift_Cmlx.bundle/Contents/Resources/default.metallib'
check('nested MLX metallib present', metallib.is_file(), str(metallib))
check('Sparkle framework present', (app / 'Contents/Frameworks/Sparkle.framework').is_dir())

tree_sha = tree_sha256(app)

# --------------------------------------------------------------------------- real probe
real_manual_preferences = Path.home() / 'Library/Preferences' / (MANUAL_ID + '.plist')
real_production_preferences = Path.home() / 'Library/Preferences' / (PRODUCTION_ID + '.plist')


def preference_fingerprint(path):
    if not path.exists():
        return None
    stat = path.stat()
    return (stat.st_mtime_ns, stat.st_size, hashlib.sha256(path.read_bytes()).hexdigest())


production_preferences_before = preference_fingerprint(real_production_preferences)

with tempfile.TemporaryDirectory(prefix='carrottype-isolation-positive-') as folder:
    home = Path(folder)
    (home / 'Library').mkdir(parents=True)
    result, payload = probe(app, home)
    check('probe emitted JSON', payload is not None, result.stdout[:400])
    check('probe resolved manual-test profile', payload.get('flavor') == 'manual-test',
          str(payload.get('flavor')))
    check('probe used the signed bundle identifier',
          payload.get('bundleIdentifier') == MANUAL_ID)
    check('probe reports the Test display name', payload.get('displayName') == 'CarrotType Test')
    check('probe reports isolated support root',
          Path(payload['supportRoot']) == home / 'Library/Application Support' / MANUAL_ID,
          payload['supportRoot'])
    check('probe reports isolated models root',
          Path(payload['modelsRoot']) == Path(payload['supportRoot']) / 'models')
    check('probe reports isolated statistics file',
          Path(payload['statsFile']) == Path(payload['supportRoot']) / 'stats' / 'daily.json')
    check('probe reports isolated Hub cache',
          str(payload['hubCacheRoot']).startswith(str(home / 'Library/Caches')), payload['hubCacheRoot'])
    check('probe reports isolated temp directory',
          str(payload['temporaryRoot']).startswith(str(home / 'Library/Caches')), payload['temporaryRoot'])
    check('probe allows normal manual-test global hotkeys',
          payload.get('registersGlobalHotkeys') is True)
    check('probe has no Sparkle updater', payload.get('updaterAvailable') is False)
    check('probe has no login item client', payload.get('loginAvailable') is False)
    check('probe finds the nested helper', payload.get('helperPresent') is True)
    check('probe created the isolated models directory', Path(payload['modelsRoot']).is_dir())
    check('probe did not create a production support folder',
          not (home / 'Library/Application Support' / 'carrottype').exists())

    # Decoy production data + inherited HF cache must be ignored.
    production = home / 'Library/Application Support/carrottype'
    (production / 'models/fixture').mkdir(parents=True)
    decoy = production / 'models/fixture/payload.bin'
    decoy.write_bytes(b'production decoy; must not be read')
    stats_decoy = production / 'stats'
    stats_decoy.mkdir(parents=True)
    (stats_decoy / 'daily.json').write_text('{"decoy": true}')
    hf_decoy = home / 'decoy-hf-cache'
    hf_decoy.mkdir()
    before = {p: (p.read_bytes(), p.stat().st_mtime_ns)
              for p in [decoy, stats_decoy / 'daily.json']}
    _, payload2 = probe(app, home, extra_env={'HF_HOME': str(hf_decoy),
                                             'HF_HUB_CACHE': str(hf_decoy),
                                             'HF_ENDPOINT': 'https://example.invalid'})
    check('inherited HF_HOME did not replace the fixed cache',
          Path(payload2['hubCacheRoot']) != hf_decoy, payload2['hubCacheRoot'])
    for path, (data, mtime) in before.items():
        check(f'production decoy unchanged: {path.name}',
              path.read_bytes() == data and path.stat().st_mtime_ns == mtime)
    check('probe used the manual-test defaults domain', payload.get('defaultsDomain') == MANUAL_ID,
          str(payload.get('defaultsDomain')))
    check('probe wrote the isolated manual-test preferences domain',
          real_manual_preferences.is_file(), str(real_manual_preferences))
    check('probe left production preferences unchanged',
          preference_fingerprint(real_production_preferences) == production_preferences_before)

# --------------------------------------------------------------------------- negatives
if not args.skip_negatives:
    with tempfile.TemporaryDirectory(prefix='carrottype-isolation-negatives-') as folder:
        base = Path(folder)
        cases = [
            ('debug-production-id',
             {'CFBundleIdentifier': PRODUCTION_ID},
             'Debug build must not use the production identity'),
            ('unknown-id',
             {'CFBundleIdentifier': 'app.carrottype.macos.unknown-profile'},
             'unknown bundle identifier'),
            ('missing-id',
             {'CFBundleIdentifier': None},
             'bundle identifier is missing'),
            ('manual-test-production-marker',
             {'CarrotTypeRuntimeProfile': 'production'},
             'production identity carries a test marker'),
            ('manual-test-production-feed',
             {'SUFeedURL': PRODUCTION_FEED},
             'manual-test bundle still references a production update feed'),
            ('manual-test-staging-marker',
             {'CarrotTypeRuntimeProfile': 'update-staging', 'SUFeedURL': 'http://127.0.0.1:9/appcast.xml'},
             'unsupported runtime marker'),
            ('release-flavor-on-debug-binary',
             {'CarrotTypeBuildFlavor': 'release'},
             'build flavor mismatch'),
            ('staging-production-feed',
             {'CFBundleIdentifier': 'app.carrottype.macos.update-test.negative',
              'CarrotTypeRuntimeProfile': 'update-staging',
              'SUFeedURL': PRODUCTION_FEED},
             'staging bundle must use a loopback update feed'),
            ('fixture-production-marker',
             {'CFBundleIdentifier': 'app.carrottype.macos.update-test.negative',
              'CarrotTypeRuntimeProfile': 'production'},
             'production identity carries a test marker'),
        ]
        for name, updates, expected in cases:
            copy = negative_copy(app, base / name / 'CarrotType Test.app', updates)
            home = base / name / 'home'
            (home / 'Library').mkdir(parents=True)
            result, payload = probe(copy, home, expect=78)
            check(f'negative {name}: rejected before services',
                  payload is None and expected in result.stderr,
                  result.stderr.strip()[:300])
            check(f'negative {name}: no isolated profile data created',
                  not (home / 'Library/Application Support').exists())
            check(f'negative {name}: production preferences unchanged',
                  preference_fingerprint(real_production_preferences) == production_preferences_before)

        # Relocated/renamed helper must be rejected without reading a model directory.
        relocated = base / 'relocated-helper'
        shutil.copy2(helper, relocated)
        request = json.dumps({
            'v': 4, 'text': 'hello', 'mode': 'smart', 'modelDirectory': '/tmp',
            'operation': 'dictation', 'specializedModelID': None,
            'targetCode': None, 'instructions': None, 'dictationRules': None,
        })
        relocated_result = subprocess.run([str(relocated)], input=request, capture_output=True,
                                          text=True, env={**os.environ,
                                                          'CFFIXED_USER_HOME': str(base / 'relocated-home')})
        check('relocated helper rejected before model access',
              relocated_result.returncode == 78 and '"runtimeProfileRejected"' in relocated_result.stdout,
              relocated_result.stdout.strip())

# --------------------------------------------------------------------------- helper jail
def helper_request(app_path, home, body, extra_env=None):
    env = dict(os.environ)
    env['CFFIXED_USER_HOME'] = str(home)
    if extra_env:
        env.update(extra_env)
    return subprocess.run(
        [str(app_path / 'Contents/MacOS/CarrotTypeCleanupHelper')],
        input=json.dumps(body), capture_output=True, text=True, env=env, timeout=90,
    )


def base_request(model_directory, **overrides):
    body = {
        'v': 4, 'text': 'Hello', 'mode': 'smart', 'modelDirectory': str(model_directory),
        'operation': 'dictation', 'specializedModelID': None,
        'targetCode': None, 'instructions': None, 'dictationRules': None,
    }
    body.update(overrides)
    return body


with tempfile.TemporaryDirectory(prefix='carrottype-isolation-jail-') as folder:
    home = Path(folder)
    fixture = home / 'Library/Application Support' / MANUAL_ID / 'models'
    production = home / 'Library/Application Support/carrottype/models'
    (fixture / 'cleanup.smart').mkdir(parents=True)
    (fixture / 'cleanup.smart/config.json').write_text('{}')
    (production / 'cleanup.smart').mkdir(parents=True)
    (production / 'cleanup.smart/config.json').write_text('{}')

    outside = helper_request(app, home, base_request('/tmp'))
    check('helper rejects a path outside the profile',
          '"modelPathRejected"' in outside.stdout, outside.stdout.strip())
    sibling = helper_request(app, home, base_request(production / 'cleanup.smart'))
    check('helper rejects the neighbouring production folder',
          '"modelPathRejected"' in sibling.stdout, sibling.stdout.strip())
    traversal = helper_request(
        app, home,
        base_request(fixture / 'cleanup.smart/../../carrottype/models/cleanup.smart'))
    check('helper rejects ../ traversal into production',
          '"modelPathRejected"' in traversal.stdout, traversal.stdout.strip())
    missing = helper_request(app, home, base_request(fixture / 'cleanup.smart-absent'))
    check('helper reports modelMissing for an absent allowed package directory',
          '"modelMissing"' in missing.stdout, missing.stdout.strip())
    absent_config = fixture / 'cleanup.empty'
    absent_config.mkdir()
    missing_config = helper_request(app, home, base_request(absent_config))
    check('helper reports modelMissing without weights/config',
          '"modelMissing"' in missing_config.stdout, missing_config.stdout.strip())
    bad_version = helper_request(app, home, base_request(fixture / 'cleanup.smart', v=3))
    check('helper rejects an incompatible protocol version',
          bad_version.returncode == 2 and '"invalidRequest"' in bad_version.stdout,
          bad_version.stdout.strip())
    hf_override = helper_request(
        app, home, base_request('/tmp'),
        extra_env={'HF_HOME': str(home / 'decoy-hf'), 'HF_HUB_CACHE': str(home / 'decoy-hf')})
    check('helper ignores inherited HF overrides for confinement',
          '"modelPathRejected"' in hf_override.stdout, hf_override.stdout.strip())

    # A symlinked profile root must be rejected by the resolver, not followed.
    link_home = Path(folder) / 'link-home'
    (link_home / 'Library/Application Support').mkdir(parents=True)
    (link_home / 'Library/Application Support' / MANUAL_ID).symlink_to(production.parent)
    symlinked = helper_request(app, link_home, base_request('/tmp'))
    check('helper rejects a symlinked profile root',
          symlinked.returncode == 78 and '"runtimeProfileRejected"' in symlinked.stdout,
          symlinked.stdout.strip())

# --------------------------------------------------------------------------- positive Release
if args.release_app:
    release = args.release_app.resolve()
    release_metadata = info(release)
    check('release control has production identity',
          release_metadata.get('CFBundleIdentifier') == PRODUCTION_ID)
    check('release control has release build flavor',
          release_metadata.get('CarrotTypeBuildFlavor') == 'release')
    with tempfile.TemporaryDirectory(prefix='carrottype-isolation-release-') as folder:
        home = Path(folder)
        (home / 'Library').mkdir(parents=True)
        _, payload = probe(release, home, mode='profile')
        check('release control probes without constructing production services',
              payload.get('probeMode') == 'profile')
        check('release control resolves production profile', payload.get('flavor') == 'production')
        check('release control keeps production support root',
              Path(payload['supportRoot']) == home / 'Library/Application Support/carrottype')
        check('release control keeps global hotkeys', payload.get('registersGlobalHotkeys') is True)
        check('release control keeps the updater', payload.get('updaterAvailable') is True)
        check('release control keeps the login item client',
              payload.get('loginAvailable') is True)
        check('release control did not create production preferences',
              preference_fingerprint(real_production_preferences) == production_preferences_before)
        check('release control did not create production support data',
              not (home / 'Library/Application Support/carrottype/models').exists())

        # A real Release binary that was re-identified as a Test copy must be rejected.
        test_home = Path(folder) / 'release-test-identity'
        (test_home / 'Library').mkdir(parents=True)
        forged = negative_copy(release, test_home / 'CarrotType Test.app',
                               {'CFBundleIdentifier': MANUAL_ID})
        forged_result, forged_payload = probe(forged, test_home, expect=78)
        check('release binary with a test identity is rejected',
              forged_payload is None and 'Release build must not use test identity' in forged_result.stderr,
              forged_result.stderr.strip()[:300])

# --------------------------------------------------------------------------- regressions
regressions = []
if args.run_regressions:
    commands = [
        ['bash', 'scripts/verify-setup-formatting.sh'],
        ['bash', 'scripts/verify-formatting-rules.sh'],
        ['bash', 'scripts/verify-launch-at-login.sh'],
        ['bash', 'scripts/verify-release-notes.sh'],
        ['bash', 'scripts/verify-ultra-models.sh'],
        ['bash', 'scripts/verify-smart-mic-priority.sh'],
        ['bash', 'scripts/verify-app-updates.sh'],
        ['python3', 'scripts/verify-model-catalog-streaming.py'],
        ['python3', 'scripts/test_release_notes.py'],
        ['python3', 'scripts/test_update_assets.py'],
    ]
    for command in commands:
        result = run(command, cwd=ROOT,
                     env={**os.environ,
                          'DEVELOPER_DIR': os.environ.get('DEVELOPER_DIR',
                                                          '/Applications/Xcode.app/Contents/Developer')})
        ok = result.returncode == 0
        regressions.append({'command': ' '.join(command), 'ok': ok,
                            'tail': (result.stdout + result.stderr).strip().splitlines()[-5:]})
        check('regression: ' + ' '.join(command), ok,
              '' if ok else (result.stdout + result.stderr)[-800:])

report = {
    'app': str(app),
    'tree_sha256': tree_sha,
    'signature': signature_line,
    'authority': identity_line,
    'bundle': {key: metadata.get(key) for key in [
        'CFBundleIdentifier', 'CFBundleDisplayName', 'CFBundleShortVersionString',
        'CFBundleVersion', 'CarrotTypeBuildFlavor', 'SUFeedURL', 'SUPublicEDKey',
    ]},
    'checks': results,
    'regressions': regressions,
    'not_verified': [
        'Interactive GUI launch with a real home, TCC prompts, microphone capture and caret paste.',
        'Full production service instantiation (Sparkle/login) in a clean profile; only the production resolver was probed so real preferences are never touched.',
        'Real helper inference with downloaded weights (no test weights were present); offline smoke open.',
        'Sparkle A/B staging run on this candidate (verified by the existing script separately).',
        'Synthetic integration of neighbouring production data with two fixed-UUID bindings and a file trace.',
    ],
    'limits': [
        'Negative identity copies ran only with CFFIXED_USER_HOME disposable homes.',
        'No installed CarrotType.app, production defaults, production models or TCC state was touched.',
    ],
}
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + '\n')
markdown = report_path.with_suffix('.md')
lines = [
    '# CarrotType Test isolation verification',
    '',
    f'- App: `{app}`',
    f'- Bundle: `{metadata.get("CFBundleIdentifier")}` v{metadata.get("CFBundleShortVersionString")} ({metadata.get("CFBundleVersion")})',
    f'- Tree SHA-256: `{tree_sha}`',
    f'- Signature: `{signature_line}`; `{identity_line}`',
    f'- Checks: {sum(1 for r in results if r["ok"])}/{len(results)} passed',
    '',
    '## Checks',
]
lines += [f'- [{"x" if r["ok"] else " "}] {r["check"]}' + (f' — {r["detail"]}' if r["detail"] else '')
          for r in results]
lines += ['', '## Not verified / gaps', '']
lines += [f'- {item}' for item in report['not_verified']]
lines += ['', '## Limits', '']
lines += [f'- {item}' for item in report['limits']]
markdown.write_text('\n'.join(lines) + '\n')
print(f'Wrote {report_path} and {markdown}')
print('NO CUPS OR TCC STATE WAS TOUCHED; no app was installed and nothing was published.')
