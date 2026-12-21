#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

APP="GreasyAdmin"
OUT="GreasyAdmin-unsigned.ipa"
BUILD="build"

rm -rf "$BUILD" "$OUT"
mkdir -p "$BUILD"

echo "==> 编译 Greasy 管理端 (Release, arm64, 不签名)"
xcodebuild \
  -project "AdminApp.xcodeproj" \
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

echo "==> 完成：$(pwd)/$OUT"
