#!/usr/bin/env bash
# Build the App Store Connect release artifacts for iOS (IPA) and macOS (PKG).
#
# Usage:
#   tool/release_apple.sh [VERSION] [BUILD]
#
# Defaults: VERSION=1.0.0 BUILD=1
# Output:   build/release/<VERSION>-<BUILD>/
set -euo pipefail

VERSION="${1:-1.0.0}"
BUILD="${2:-1}"

TEAM_ID="27LSZPF3J7"
IOS_BUNDLE_ID="space.kiishi.meridian"
MACOS_BUNDLE_ID="space.kiishi.meridian"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT="build/release/${VERSION}-${BUILD}"
mkdir -p "$OUT"

echo "==> Iron Freight ${VERSION} (${BUILD})"
echo "==> Output: $OUT"

echo "==> Fetching dependencies"
flutter pub get

write_export_options() {
  local dest="$1"
  cat > "$dest" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>destination</key>
	<string>export</string>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
	<key>method</key>
	<string>app-store-connect</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>TEAM_ID_PLACEHOLDER</string>
	<key>uploadSymbols</key>
	<true/>
</dict>
</plist>
PLIST
  sed -i '' "s/TEAM_ID_PLACEHOLDER/${TEAM_ID}/" "$dest"
}

write_export_options "$OUT/ExportOptions-iOS.plist"
write_export_options "$OUT/ExportOptions-macOS.plist"

echo "==> Building iOS archive + IPA"
flutter build ipa \
  --release \
  --build-name "$VERSION" \
  --build-number "$BUILD" \
  --export-options-plist "$OUT/ExportOptions-iOS.plist"

IPA_SRC="build/ios/ipa/Iron Freight.ipa"
IPA_DEST="$OUT/Iron-Freight-${VERSION}-${BUILD}-iOS.ipa"
cp "$IPA_SRC" "$IPA_DEST"

echo "==> Building macOS release app"
flutter build macos --release --build-name "$VERSION" --build-number "$BUILD"

MACOS_ARCHIVE="$OUT/Iron Freight macOS Store.xcarchive"
rm -rf "$MACOS_ARCHIVE" "$OUT/macos-export"

echo "==> Archiving macOS app for App Store"
xcodebuild \
  -workspace macos/Runner.xcworkspace \
  -scheme Runner \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -archivePath "$MACOS_ARCHIVE" \
  PRODUCT_BUNDLE_IDENTIFIER="$MACOS_BUNDLE_ID" \
  -allowProvisioningUpdates \
  archive

echo "==> Signing embedded plugin bundles"
APP_IN_ARCHIVE="$MACOS_ARCHIVE/Products/Applications/Iron Freight.app"
SIGN_ID=$(security find-identity -v -p codesigning | grep -m1 "Apple Distribution" | sed -E 's/.*"([^"]+)".*/\1/' || true)
if [ -z "${SIGN_ID:-}" ]; then
  echo "ERROR: no 'Apple Distribution' identity found in the keychain." >&2
  echo "       Install the certificate + private key, then re-run." >&2
  exit 1
fi
echo "    identity: $SIGN_ID"
shopt -s nullglob
for bundle in "$APP_IN_ARCHIVE/Contents/Resources/"*.bundle; do
  echo "    signing $(basename "$bundle")"
  codesign --force --timestamp --sign "$SIGN_ID" "$bundle"
done
shopt -u nullglob
codesign --force --timestamp --sign "$SIGN_ID" "$APP_IN_ARCHIVE"
echo "==> Verifying macOS app signature"
codesign --verify --deep --strict --verbose=2 "$APP_IN_ARCHIVE"

# App Store Connect rejects nested code that is unsigned or ad-hoc signed
# (ITMS-90284), and ingest still accepts the upload, so nothing surfaces
# until testers cannot install the build. Fail here instead.
shopt -s nullglob
for bundle in "$APP_IN_ARCHIVE/Contents/Resources/"*.bundle; do
  if ! codesign --verify --strict "$bundle" >/dev/null 2>&1; then
    echo "ERROR: $(basename "$bundle") is not validly signed." >&2
    exit 1
  fi
  if ! codesign -dvvv "$bundle" 2>&1 | grep -q "Authority=Apple Distribution"; then
    echo "ERROR: $(basename "$bundle") is not signed with 'Apple Distribution'." >&2
    exit 1
  fi
done
shopt -u nullglob

echo "==> Exporting macOS PKG"
xcodebuild \
  -exportArchive \
  -archivePath "$MACOS_ARCHIVE" \
  -exportOptionsPlist "$OUT/ExportOptions-macOS.plist" \
  -exportPath "$OUT/macos-export" \
  -allowProvisioningUpdates

PKG_DEST="$OUT/Iron-Freight-${VERSION}-${BUILD}-macOS.pkg"
cp "$OUT/macos-export/Iron Freight.pkg" "$PKG_DEST"

echo "==> Verifying macOS PKG signature"
pkgutil --check-signature "$PKG_DEST"

echo "==> Verifying artifacts"
rm -rf /tmp/iron-freight-ipa-check
mkdir -p /tmp/iron-freight-ipa-check
unzip -q "$IPA_DEST" -d /tmp/iron-freight-ipa-check
/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "/tmp/iron-freight-ipa-check/Payload/Runner.app/Info.plist"
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "/tmp/iron-freight-ipa-check/Payload/Runner.app/Info.plist"
/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "/tmp/iron-freight-ipa-check/Payload/Runner.app/Info.plist"
codesign -dvvv "/tmp/iron-freight-ipa-check/Payload/Runner.app" 2>&1 | grep -E "^(Identifier|Authority|TeamIdentifier)="

# iOS builds die all at once when the certificate that signed them is
# revoked, and a build signed ad-hoc or with a development identity can
# still pass export and upload. Assert the distribution identity here.
codesign --verify --deep --strict --verbose=2 "/tmp/iron-freight-ipa-check/Payload/Runner.app"
if ! codesign -dvv "/tmp/iron-freight-ipa-check/Payload/Runner.app" 2>&1 | grep -q "Authority=Apple Distribution"; then
  echo "ERROR: iOS app is not signed with 'Apple Distribution'." >&2
  echo "       Builds signed with another identity can be revoked en masse." >&2
  exit 1
fi

echo "==> Checksums"
shasum -a 256 "$IPA_DEST" "$PKG_DEST"

echo "==> Done"
echo "IPA: $IPA_DEST"
echo "PKG: $PKG_DEST"
