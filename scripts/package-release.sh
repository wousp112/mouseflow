#!/bin/bash
# Builds the downloadable, universal, ad-hoc signed package:
#   build/release/MouseFlow.dmg and MouseFlow.dmg.sha256
# Never touches /Applications or a running MouseFlow, and never uses a certificate.
# RELEASE_DENY='regex' adds private words that must not appear in the package.
set -euo pipefail
cd "$(dirname "$0")/.."

# Fixed for all public downloads. Changing it makes every user grant access again.
BUNDLE_ID="io.github.wousp112.mouseflow"
DENY='/Users/|/home/|/private/var/folders|[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]{2,}|Apple Development|Developer ID|PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{20}'
[ -z "${RELEASE_DENY:-}" ] || DENY="$DENY|$RELEASE_DENY"

OUT="build/release"
STAGE="$OUT/stage"
APP="$STAGE/MouseFlow.app"
DMG="$OUT/MouseFlow.dmg"   # no version, so the releases/latest link keeps working
rm -rf "$OUT" .build/universal   # always a clean build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "==> 编译（Apple 芯片 + Intel）"
BUILD=(swift build -c release --product MouseFlow --arch arm64 --arch x86_64
       --scratch-path .build/universal -Xswiftc -gnone -Xswiftc -file-prefix-map -Xswiftc "$PWD=.")
"${BUILD[@]}"
cp "$("${BUILD[@]}" --show-bin-path)/MouseFlow" "$APP/Contents/MacOS/"
strip -Sx "$APP/Contents/MacOS/MouseFlow"   # drops debug paths

echo "==> 打包与 ad-hoc 签名"
swift scripts/make-icon.swift "$OUT/AppIcon.iconset"
iconutil -c icns "$OUT/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$APP/Contents/"
plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$APP/Contents/Info.plist"
cp LICENSE "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"
xattr -cr "$APP"
codesign --force --options runtime --timestamp=none --sign - "$APP"

echo "==> 检查"
codesign --verify --deep --strict "$APP"
[[ "$(codesign -dv "$APP" 2>&1)" == *"Signature=adhoc"* ]] || { echo "不是 ad-hoc 签名" >&2; exit 1; }
ARCHS=$(lipo -archs "$APP/Contents/MacOS/MouseFlow")
[[ " $ARCHS " == *" arm64 "* && " $ARCHS " == *" x86_64 "* ]] || { echo "架构不全：$ARCHS" >&2; exit 1; }
while IFS= read -r -d '' file; do
  # Second pass without NUL bytes also catches UTF-16 text.
  found=$({ cat "$file"; LC_ALL=C tr -d '\0' < "$file"; } | { LC_ALL=C grep -aEo "$DENY" || [ $? -eq 1 ]; })
  if [ -n "$found" ]; then
    printf '%s\n' "$found" >&2
    echo "安装包里有不该公开的内容：$file" >&2
    exit 1
  fi
done < <(find "$APP" -type f -print0)

ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname MouseFlow -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
hdiutil verify -quiet "$DMG"
(cd "$OUT" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
rm -rf "$STAGE" "$OUT/AppIcon.iconset"
cat "$DMG.sha256"
