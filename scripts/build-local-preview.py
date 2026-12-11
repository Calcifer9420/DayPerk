from pathlib import Path
import argparse
import json
import plistlib
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.parse_args()
branch = subprocess.check_output(['git', 'branch', '--show-current'], cwd=root, text=True).strip()
expected = 'master'
if branch != expected:
    parser.error('请在 ' + expected + ' 构建对应的本地测试版')
seed = root / 'LocalPreview/seed.json'
if not seed.is_file():
    parser.error('缺少本地虚构数据 LocalPreview/seed.json')
identifier = 'app.dayperk.local-preview'
name = 'DayPerk Preview'
build_name = 'LocalTestUnlocked'
conditions = 'DAYPERK_LOCAL_PREVIEW'
derived = root / 'LocalPreview/Builds.noindex' / build_name
log_path = root / 'LocalPreview' / (build_name + '.log')
with log_path.open('w') as log:
    subprocess.run(['xcodebuild', 'build', '-project', 'DayPerk/DayPerk.xcodeproj', '-scheme', 'DayPerk',
                    '-configuration', 'Release', '-destination', 'platform=macOS,arch=arm64',
                    '-derivedDataPath', str(derived), 'DAYPERK_BUNDLE_IDENTIFIER=' + identifier,
                    'SWIFT_ACTIVE_COMPILATION_CONDITIONS=' + conditions,
                    'INFOPLIST_KEY_CFBundleDisplayName=' + name, 'INFOPLIST_KEY_CFBundleName=' + name,
                    'CODE_SIGNING_ALLOWED=NO', 'ARCHS=arm64'], cwd=root, stdout=log, stderr=subprocess.STDOUT, check=True)
app = derived / 'Build/Products/Release/DayPerk.app'
info_path = app / 'Contents/Info.plist'
info = plistlib.loads(info_path.read_bytes())
assert info['CFBundleIdentifier'] == identifier
info['CFBundleName'] = name
info['CFBundleDisplayName'] = name
info_path.write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
resources = app / 'Contents/Resources'
local = resources / 'LocalPreview'
local.mkdir(exist_ok=True)
shutil.copy2(seed, local / 'seed.json')
for folder in resources.glob('*.lproj'):
    localized_name = name
    if folder.name == 'zh-Hans.lproj':
        localized_name = '偷闲测试版'
    elif folder.name == 'zh-Hant.lproj':
        localized_name = '偷閒測試版'
    (folder / 'InfoPlist.strings').write_text('"CFBundleDisplayName" = "' + localized_name + '";\n"CFBundleName" = "' + localized_name + '";\n')
subprocess.run(['codesign', '--force', '--deep', '--sign', '-', '--entitlements',
                str(root / 'DayPerk/Sources/DayPerk.entitlements'), str(app)], check=True, capture_output=True)
subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True, capture_output=True)
receipt = {'branch': branch, 'commit': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip(),
           'workingTreeDirty': bool(subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=no'], cwd=root, text=True).strip()),
           'bundleIdentifier': identifier, 'app': str(app), 'conditions': conditions, 'log': str(log_path)}
(root / 'LocalPreview' / (build_name + '.json')).write_text(json.dumps(receipt, ensure_ascii=False, indent=2))
print(json.dumps(receipt, ensure_ascii=False))
