#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="${1:-$ROOT_DIR/dist/Roomy.app}"
BIN="$APP_BUNDLE/Contents/MacOS/Roomy"
PLIST="$APP_BUNDLE/Contents/Info.plist"
ICON="$APP_BUNDLE/Contents/Resources/Roomy.icns"
EXPECTED_VER="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"

echo "==> Verifying Roomy macOS bundle at: $APP_BUNDLE"

# 1. Executable & bundle structure
[[ -x "$BIN" ]] || { echo "FAIL [1/6]: Executable missing at $BIN" >&2; exit 1; }
[[ -f "$ICON" ]] || { echo "FAIL [1/6]: Icon missing at $ICON" >&2; exit 1; }
echo "PASS [1/6]: Bundle layout & icon verified"

# 2. Info.plist syntax & version consistency
plutil -lint "$PLIST" >/dev/null
BUNDLE_VER="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")"
[[ "$BUNDLE_VER" == "$EXPECTED_VER" ]] || { echo "FAIL [2/6]: Info.plist version ($BUNDLE_VER) != VERSION ($EXPECTED_VER)" >&2; exit 1; }
echo "PASS [2/6]: Info.plist valid (version $BUNDLE_VER)"

# 3. Native Mach-O architecture check
ARCH_INFO="$(file "$BIN")"
echo "$ARCH_INFO" | grep -q "Mach-O 64-bit executable" || { echo "FAIL [3/6]: Not a 64-bit Mach-O executable: $ARCH_INFO" >&2; exit 1; }
echo "PASS [3/6]: Mach-O architecture verified ($ARCH_INFO)"

# 4. Code signature check
codesign --verify --deep --strict "$APP_BUNDLE"
echo "PASS [4/6]: Ad-hoc code signature valid"

# 5. Headless icon export self-test
TMP_PNG="$(mktemp -t roomy-icon-check).png"
trap 'rm -f "$TMP_PNG" "${TMP_REPORT:-}"' EXIT
"$BIN" --export-icon "$TMP_PNG"
[[ -s "$TMP_PNG" ]] || { echo "FAIL [5/6]: --export-icon produced empty output" >&2; exit 1; }
echo "PASS [5/6]: Headless vector icon renderer OK"

# 6. Headless real read-only scan report self-test
TMP_REPORT="$(mktemp -t roomy-scan-check).txt"
"$BIN" --scan-report "$TMP_REPORT"
grep -q "Roomy macOS read-only scan report" "$TMP_REPORT" || { echo "FAIL [6/6]: --scan-report header missing" >&2; exit 1; }
echo "PASS [6/6]: Headless read-only macOS scan report OK"
echo "---"
cat "$TMP_REPORT"
