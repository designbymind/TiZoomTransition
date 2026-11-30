#!/bin/bash
set -euo pipefail
ZOOM_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZOOM_CHECKS="$ZOOM_ROOT/validation/build"
ZOOM_APP="$ZOOM_CHECKS/ZoomChecks.app"
: "${1:?Pass a booted simulator UDID}"
ZOOM_DEVICE="$1"
: "${DEVELOPER_DIR:?Set the selected Xcode Contents/Developer path}"
mkdir -p "$ZOOM_APP"
python3 - "$ZOOM_APP/Info.plist" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'wb') as f:
 plistlib.dump({'CFBundleIdentifier':'com.designbymind.ZoomAppearanceChecks','CFBundleExecutable':'ZoomChecks','CFBundleName':'ZoomChecks','CFBundlePackageType':'APPL','CFBundleVersion':'1','CFBundleShortVersionString':'1.0','MinimumOSVersion':'26.0','LSRequiresIPhoneOS':True,'UILaunchScreen':{},'UIApplicationSceneManifest':{'UIApplicationSupportsMultipleScenes':False}}, f)
PY
ZOOM_SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator clang -fobjc-arc -fmodules -fmodules-cache-path="$ZOOM_CHECKS/ModuleCache" -target arm64-apple-ios26.0-simulator -isysroot "$ZOOM_SDK" -I "$ZOOM_ROOT/ios/Classes" -framework UIKit -framework Foundation "$ZOOM_ROOT/validation/NativeChecks.m" "$ZOOM_ROOT/ios/Classes/TiZoomTransitionAppearanceObserver.m" -o "$ZOOM_APP/ZoomChecks"
codesign --force --sign - "$ZOOM_APP"
xcrun simctl install "$ZOOM_DEVICE" "$ZOOM_APP"
xcrun simctl terminate "$ZOOM_DEVICE" com.designbymind.ZoomAppearanceChecks >/dev/null 2>&1 || true
ZOOM_DATA="$(xcrun simctl get_app_container "$ZOOM_DEVICE" com.designbymind.ZoomAppearanceChecks data)"
rm -f "$ZOOM_DATA/Documents/checks.json"
xcrun simctl launch "$ZOOM_DEVICE" com.designbymind.ZoomAppearanceChecks
python3 - "$ZOOM_DATA/Documents/checks.json" "$ZOOM_CHECKS/results.json" <<'PY'
import json,pathlib,sys,time
source,target=map(pathlib.Path,sys.argv[1:])
for i in range(100):
 if source.exists():
  data=json.loads(source.read_text());target.write_text(json.dumps(data,indent=2)+'\n');fail=[x for x in data if not x['passed']];print(f'{len(data)-len(fail)}/{len(data)} native checks passed');print(json.dumps(fail));sys.exit(bool(fail))
 time.sleep(.25)
raise SystemExit('Timed out waiting for native results')
PY
