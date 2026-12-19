#!/usr/bin/env python3
"""Validate the actual exported IPA before it can be uploaded."""
import pathlib, plistlib, subprocess, sys, tempfile, zipfile
release = pathlib.Path(sys.argv[1]).resolve()
ipas = list((release / 'export').glob('*.ipa'))
assert len(ipas) == 1, 'Expected one IPA'
ipa = ipas[0]
with tempfile.TemporaryDirectory(prefix='studi0gen-distribution-') as temporary:
    root = pathlib.Path(temporary)
    with zipfile.ZipFile(ipa) as archive:
        for entry in archive.infolist():
            assert (root / entry.filename).resolve().is_relative_to(root.resolve())
        archive.extractall(root)
    app, = (root / 'Payload').glob('*.app')
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
    signed = plistlib.loads(subprocess.run(['codesign', '-d', '--entitlements', '-', '--xml', str(app)], capture_output=True, check=True).stdout)
    pairing_group = 'B7VLZJMQAL.design.timothynice.reach.pairing'
    assert pairing_group in signed.get('keychain-access-groups', []), 'Reach pairing group missing from app signature'
    assert signed.get('get-task-allow') is False
    assert signed['application-identifier'] == 'B7VLZJMQAL.design.timothynice.stud0gen.ios'
    info = plistlib.loads((app / 'Info.plist').read_bytes())
    assert info['CFBundleDisplayName'] == 'Studi0Gen'
    assert info['CFBundleVersion'] == sys.argv[2]
    assert info['DTPlatformName'] == 'iphoneos'
    revision = (release / 'source-revision.txt').read_text().strip()
    subprocess.run(['git', 'cat-file', '-e', revision + '^{commit}'], check=True)
    assert info['Studi0GenSourceRevision'] == revision, 'Source revision does not match the release checkout'
    assert info['ITSAppUsesNonExemptEncryption'] is False
    profile = plistlib.loads(subprocess.run(['security', 'cms', '-D', '-i', str(app / 'embedded.mobileprovision')], capture_output=True, check=True).stdout)
    assert not profile.get('ProvisionedDevices') and not profile.get('ProvisionsAllDevices')
    assert profile['Entitlements'].get('get-task-allow') is False
    assert profile['TeamIdentifier'] == ['B7VLZJMQAL']
    assert any(item in {pairing_group, 'B7VLZJMQAL.*'}
               for item in profile['Entitlements'].get('keychain-access-groups', [])), 'Profile does not allow shared Reach pairing'
    manifest = plistlib.loads((app / 'PrivacyInfo.xcprivacy').read_bytes())
    reasons = {item['NSPrivacyAccessedAPIType']: item['NSPrivacyAccessedAPITypeReasons'] for item in manifest['NSPrivacyAccessedAPITypes']}
    assert 'CA92.1' in reasons['NSPrivacyAccessedAPICategoryUserDefaults']
    assert '35F9.1' in reasons['NSPrivacyAccessedAPICategorySystemBootTime']
    assert 'C617.1' in reasons['NSPrivacyAccessedAPICategoryFileTimestamp']
    for font in ['Poppins-Regular.ttf', 'Poppins-Medium.ttf', 'Poppins-SemiBold.ttf', 'Poppins-Bold.ttf']:
        assert (app / font).is_file(), f'Missing {font}'
    assert (app / 'Assets.car').is_file()
    assert not (app / 'PlugIns').exists(), 'Test bundle leaked into distribution'
    executable = app / info['CFBundleExecutable']
    product_bytes = executable.read_bytes()
    assert b'workspaceManualDisconnect' in product_bytes, 'Expected the standalone workspace executable'
    assert b'design.timothynice.reach.shared-pairing' in product_bytes, 'Shared pairing is missing from the executable'
    for binary in [executable] + list(app.glob('*.dylib')):
        data = binary.read_bytes()
        for forbidden in [b'--integration-review', b'review-pairing.txt', b'STUDIO_REVIEW_PORT', b'--ui-preview', b'STUDIO_REVIEW_REFERENCE_CATALOG', b'STUDIO_REVIEW_QUEUE', b'Stud0Gen integration test.']:
            assert forbidden not in data, f'Debug hook or integration harness found in {binary.name}'
    print(f"Verified {info['CFBundleDisplayName']} {info['CFBundleShortVersionString']} ({info['CFBundleVersion']})")
    print('App Store provisioning, shared pairing, standalone workspace, signature, privacy manifest and resources passed.')
(release / 'verified-ipa.txt').write_text(str(ipa) + '\n')
print(f'IPA: {ipa}')
