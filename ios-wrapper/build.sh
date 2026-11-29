#!/bin/bash
set -euxo pipefail
xcodebuild -version
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
APP="build/Payload/Stopword.app"
mkdir -p "$APP/web"
cp index.html version.json stopword.webmanifest *.png *.ico "$APP/web/"
cp -R images sounds relogio "$APP/web/"
cp ios-wrapper/NativeBridge.js "$APP/"
# Use the Stopword artwork supplied by the user.
sips -z 120 120 images/icon.png --out "$APP/AppIcon60x60@2x.png"
sips -z 180 180 images/icon.png --out "$APP/AppIcon60x60@3x.png"
python3 - <<'PY'
import plistlib,json,pathlib
p=pathlib.Path('build/Payload/Stopword.app')
version=json.loads(pathlib.Path('version.json').read_text())['version']
html=p/'web/index.html'
source=html.read_text()
needle='let done=false;\n  const go=()=>{ if(done) return; done=true; NoSleep.enable(); };'
assert source.count(needle)==1, 'Expected web wake lock init not found'
html.write_text(source.replace(needle,'if(window.__stopwordNative)return;\n  '+needle))
d={'CFBundleDevelopmentRegion':'pt_BR','CFBundleDisplayName':'Stopword','CFBundleExecutable':'Stopword','CFBundleIdentifier':'com.demianmax.stopword','CFBundleInfoDictionaryVersion':'6.0','CFBundleName':'Stopword','CFBundlePackageType':'APPL','CFBundleShortVersionString':version,'CFBundleVersion':'211.1','CFBundleSupportedPlatforms':['iPhoneOS'],'LSRequiresIPhoneOS':True,'MinimumOSVersion':'15.0','UIDeviceFamily':[1],'UIRequiredDeviceCapabilities':['arm64'],'UISupportedInterfaceOrientations':['UIInterfaceOrientationPortrait'],'UIViewControllerBasedStatusBarAppearance':True,'UILaunchScreen':{},'CFBundleIcons':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['AppIcon60x60'],'UIPrerenderedIcon':False}}}
with (p/'Info.plist').open('wb') as f:plistlib.dump(d,f)
PY
xcrun --sdk iphoneos clang -arch arm64 -isysroot "$SDK" -miphoneos-version-min=15.0 -fobjc-arc -fblocks -framework UIKit -framework WebKit -framework Foundation -framework MediaPlayer -framework CoreHaptics -Wno-deprecated-declarations ios-wrapper/Main.m -o "$APP/Stopword"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"
file "$APP/Stopword"
otool -l "$APP/Stopword" | grep -A 6 LC_BUILD_VERSION
(cd build && zip -qry ../Stopword-v2.0.11-vibracao.ipa Payload)
unzip -t Stopword-v2.0.11-vibracao.ipa
