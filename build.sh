#!/usr/bin/env bash
# 一键构建 动漫共和国 未签名 IPA（macOS + Xcode 15/16，无需开发者账号）
set -euo pipefail
cd "$(dirname "$0")"

APP="AnimeRepublic"
OUT="AnimeRepublic-unsigned.ipa"
BUILD="build"

rm -rf "$BUILD" "$OUT"

echo "==> 编译 (Release, arm64, 不签名)"
xcodebuild \
  -project "$APP.xcodeproj" \
  -target "$APP" \
  -configuration Release \
  -sdk iphoneos \
  -arch arm64 \
  SYMROOT="$BUILD" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build

APP_PATH="$BUILD/Release-iphoneos/$APP.app"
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
