#!/bin/sh
# Puppy Dalgona.app(유니버설)을 만들고 배포용 zip으로 묶는다.
set -eu
cd "$(dirname "$0")/.."

APP="build/Puppy Dalgona.app"
VERSION="0.1.3"
rm -rf build && mkdir -p build/vfs "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp -R Resources/*.lproj Resources/*.png Resources/*.json Resources/AppIcon.icns "$APP/Contents/Resources/"

# Command Line Tools에 남은 옛 module.modulemap이 bridging.modulemap과 충돌하는 환경이 있다.
# 시스템 파일을 지우지 않고 빈 파일로 가려서 컴파일한다.
STALE=/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
OVERLAY=""
if [ -f "$STALE" ] && [ -f "$(dirname "$STALE")/bridging.modulemap" ]; then
  : > build/vfs/empty.modulemap
  printf '{"version":0,"case-sensitive":"false","roots":[{"type":"file","name":"%s","external-contents":"%s"}]}\n' \
    "$STALE" "$PWD/build/vfs/empty.modulemap" > build/vfs/overlay.yaml
  OVERLAY="-vfsoverlay build/vfs/overlay.yaml"
fi

for ARCH in arm64 x86_64; do
  # shellcheck disable=SC2086
  swiftc -O -target "$ARCH-apple-macosx13.0" $OVERLAY Sources/PuppyDalgona/*.swift -o "build/PuppyDalgona-$ARCH"
done
lipo -create build/PuppyDalgona-arm64 build/PuppyDalgona-x86_64 -output "$APP/Contents/MacOS/PuppyDalgona"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleExecutable</key><string>PuppyDalgona</string>
  <key>CFBundleIdentifier</key><string>io.github.wj2kim.PuppyDalgona</string>
  <key>CFBundleName</key><string>Puppy Dalgona</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Paul Kim</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

codesign --force --sign - "$APP"
# 이름에 버전을 넣지 않아야 releases/latest/download/puppy-dalgona.zip 링크가 늘 최신판을 가리킨다
ditto -c -k --keepParent "$APP" build/puppy-dalgona.zip
echo "built: $APP, build/puppy-dalgona.zip"
