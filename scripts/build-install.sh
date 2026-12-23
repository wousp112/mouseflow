#!/bin/bash
# Builds, signs and installs /Applications/MouseFlow.app, then starts it.
set -euo pipefail
cd "$(dirname "$0")/.."

DEST="/Applications/MouseFlow.app"
APP="build/MouseFlow.app"

# Certificate: $SIGN_IDENTITY, else the first Apple Development certificate, else ad-hoc.
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/"Apple Development: / { print $2; exit }')}"
if [ -z "$IDENTITY" ]; then
  IDENTITY="-"
  echo "没有找到 Apple Development 证书，改用 ad-hoc 签名。每次重新构建后都要重新授予辅助功能权限。" >&2
fi

echo "==> 编译与生成图标"
mkdir -p build
swift build -c release --product MouseFlow
if [ ! -f build/AppIcon.icns ] || [ scripts/make-icon.swift -nt build/AppIcon.icns ]; then
  rm -rf build/AppIcon.iconset
  swift scripts/make-icon.swift build/AppIcon.iconset
  iconutil -c icns build/AppIcon.iconset -o build/AppIcon.icns
fi

echo "==> 打包与签名"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/MouseFlow" "$APP/Contents/MacOS/"
cp Resources/Info.plist "$APP/Contents/"
cp build/AppIcon.icns "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --options runtime --timestamp=none --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"

echo "==> 安装"
pkill -x MouseFlow || true
for _ in $(seq 30); do pgrep -x MouseFlow >/dev/null || break; sleep 0.1; done
rm -rf "$DEST"
mv "$APP" "$DEST"   # moved, so Spotlight never finds a second copy
open -g "$DEST"
echo "已安装并启动：$DEST"
