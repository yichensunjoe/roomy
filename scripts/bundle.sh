#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="$(tr -d '[:space:]' < VERSION)"
APP_NAME="Roomy"
BUNDLE_ID="com.yichensunjoe.roomy"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

SWIFT_FLAGS=()
if [[ "${ROOMY_DISABLE_SWIFT_SANDBOX:-0}" == "1" ]]; then
  SWIFT_FLAGS+=(--disable-sandbox)
fi
if [[ -n "${ROOMY_SWIFTPM_CACHE:-}" ]]; then
  SWIFT_FLAGS+=(--cache-path "$ROOMY_SWIFTPM_CACHE")
fi

echo "==> Building ${APP_NAME} ${VERSION} (Release)..."
swift build -c release "${SWIFT_FLAGS[@]}"
BIN_PATH="$(swift build -c release --show-bin-path "${SWIFT_FLAGS[@]}")/${APP_NAME}"

if [[ ! -x "$BIN_PATH" ]]; then
  echo "Error: compiled binary not found at $BIN_PATH" >&2
  exit 1
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/${APP_NAME}"
chmod +x "$MACOS_DIR/${APP_NAME}"

echo "==> Generating vector app icon (Roomy.icns)..."
"$MACOS_DIR/${APP_NAME}" --export-icon "$RESOURCES_DIR/${APP_NAME}.icns"

cat > "$CONTENTS_DIR/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>zh-Hans</string>
        <string>en</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>MIT License · Copyright (c) 2026 krezio &amp; Joe.S</string>
</dict>
</plist>
EOF

echo -n "APPL????" > "$CONTENTS_DIR/PkgInfo"

echo "==> Applying ad-hoc code signature..."
codesign --force --deep --sign - "$APP_BUNDLE"

ARCH="$(uname -m)"
if [[ "${1:-}" == "--package" ]]; then
  ZIP_OUT="$DIST_DIR/${APP_NAME}-${VERSION}-macOS-${ARCH}.zip"
  echo "==> Packaging release archive: $ZIP_OUT"
  rm -f "$ZIP_OUT"
  ditto -c -k --sequesterRsrc --keepParent "$APP_BUNDLE" "$ZIP_OUT"

  if command -v hdiutil >/dev/null 2>&1; then
    DMG_STAGE="$DIST_DIR/dmg-stage"
    DMG_OUT="$DIST_DIR/${APP_NAME}-${VERSION}-macOS-${ARCH}.dmg"
    rm -rf "$DMG_STAGE" "$DMG_OUT"
    mkdir -p "$DMG_STAGE"
    cp -R "$APP_BUNDLE" "$DMG_STAGE/"
    ln -s /Applications "$DMG_STAGE/Applications"
    if hdiutil create -volname "${APP_NAME}" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_OUT" >/dev/null 2>&1; then
      echo "==> Built DMG installer: $DMG_OUT"
    else
      echo "==> Note: hdiutil DMG skipped in headless/sandbox environment; ZIP archive is ready."
    fi
    rm -rf "$DMG_STAGE"
  fi
fi

echo "==> Done: $APP_BUNDLE"
