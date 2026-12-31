#!/usr/bin/env bash
# 一键构建 动漫共和国 未签名 IPA（macOS + Xcode 15/16，无需开发者账号）
set -euo pipefail
cd "$(dirname "$0")"

APP="AnimeRepublic"
OUT="AnimeRepublic-unsigned.ipa"
BUILD="build"

rm -rf "$BUILD" "$OUT"
mkdir -p "$BUILD"

echo "==> 编译 (Release, arm64, 不签名)"
xcodebuild \
  -project "$APP.xcodeproj" \
  -scheme "$APP" \
  -derivedDataPath "$BUILD/DerivedData" \
  -resolvePackageDependencies

# 修复 libshaderc_combined.framework 可能存在的非法 CFBundleIdentifier（含下划线），
# 否则 Xcode 26 的 Validate 阶段会以 "invalid CFBundleIdentifier" 直接判定构建失败。
for SCAN_DIR in "$BUILD/DerivedData" "$HOME/Library/Developer/Xcode/DerivedData"; do
  [ -d "$SCAN_DIR" ] || continue
  find "$SCAN_DIR" -ipath "*libshaderc_combined.framework/Info.plist" -print0 2>/dev/null | while IFS= read -r -d '' plist; do
    chmod u+w "$plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.mpvkit.libshaderc.combined" "$plist" 2>/dev/null || true
  done || true
done

xcodebuild \
  -project "$APP.xcodeproj" \
  -scheme "$APP" \
  -configuration Release \
  -sdk iphoneos \
  -arch arm64 \
  -derivedDataPath "$BUILD/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

APP_PATH="$BUILD/DerivedData/Build/Products/Release-iphoneos/$APP.app"
if [ ! -d "$APP_PATH" ]; then
  echo "!! 没找到产物 $APP_PATH"
  exit 1
fi

mkdir -p "$BUILD/ipa/Payload"
cp -R "$APP_PATH" "$BUILD/ipa/Payload/"
rm -rf "$BUILD/ipa/Payload/$APP.app/_CodeSignature"

echo "==> 打包"
(cd "$BUILD/ipa" && zip -qry "$(cd ../.. && pwd)/$OUT" Payload)

SIZE=$(du -h "$OUT" | cut -f1)
echo "==> 完成：$(pwd)/$OUT ($SIZE)"
