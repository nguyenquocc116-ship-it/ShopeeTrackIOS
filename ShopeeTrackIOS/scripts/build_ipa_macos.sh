#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios"
BUILD_DIR="$ROOT_DIR/build_ipa"
DIST_DIR="$ROOT_DIR/dist"

rm -rf "$BUILD_DIR" "$DIST_DIR"
mkdir -p "$BUILD_DIR" "$DIST_DIR"

# Sinh icon nếu chưa có
if [ ! -f "$IOS_DIR/ShopeeTrack/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" ]; then
  python3 "$ROOT_DIR/scripts/generate_icons.py"
fi

# Đồng bộ Xcode project bằng XcodeGen nếu máy có cài xcodegen
if command -v xcodegen >/dev/null 2>&1; then
  echo "[1/4] Generating Xcode project via XcodeGen..."
  (cd "$IOS_DIR" && xcodegen generate)
fi

echo "[2/4] Building Universal iPhone/iPad Release binary (arm64, unsigned)..."
xcodebuild \
  -project "$IOS_DIR/ShopeeTrack.xcodeproj" \
  -scheme ShopeeTrack \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath "$BUILD_DIR/DerivedData" \
  ARCHS="arm64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  AD_HOC_CODE_SIGNING_ALLOWED=YES \
  clean build

APP_PATH="$(find "$BUILD_DIR/DerivedData/Build/Products/Release-iphoneos" -name "ShopeeTrack.app" -type d | head -n 1)"
if [ -z "$APP_PATH" ] || [ ! -d "$APP_PATH" ]; then
  echo "ERROR: ShopeeTrack.app not found after build."
  exit 1
fi

echo "[3/4] Packaging Unsigned IPA (for AltStore / SideStore / Sideloadly / ESign / Feather)..."
mkdir -p "$BUILD_DIR/unsigned/Payload"
cp -R "$APP_PATH" "$BUILD_DIR/unsigned/Payload/ShopeeTrack.app"
(cd "$BUILD_DIR/unsigned" && zip -qry "$DIST_DIR/ShopeeTrack-Universal-Unsigned.ipa" Payload)

echo "[4/4] Packaging Ad-hoc / ldid Signed IPA (for TrollStore permanent install)..."
mkdir -p "$BUILD_DIR/trollstore/Payload"
cp -R "$APP_PATH" "$BUILD_DIR/trollstore/Payload/ShopeeTrack.app"
if command -v ldid >/dev/null 2>&1; then
  ldid -S"$IOS_DIR/ShopeeTrack/ShopeeTrack.entitlements" "$BUILD_DIR/trollstore/Payload/ShopeeTrack.app/ShopeeTrack"
else
  codesign --force --sign - --entitlements "$IOS_DIR/ShopeeTrack/ShopeeTrack.entitlements" --timestamp=none "$BUILD_DIR/trollstore/Payload/ShopeeTrack.app"
fi
(cd "$BUILD_DIR/trollstore" && zip -qry "$DIST_DIR/ShopeeTrack-Universal-TrollStore.ipa" Payload)

echo "DONE! Built IPAs:"
ls -lh "$DIST_DIR"/*.ipa
