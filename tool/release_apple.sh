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
  archive

echo "==> Exporting macOS PKG"
xcodebuild \
  -exportArchive \
  -archivePath "$MACOS_ARCHIVE" \
  -exportOptionsPlist "$OUT/ExportOptions-macOS.plist" \
  -exportPath "$OUT/macos-export"

PKG_DEST="$OUT/Iron-Freight-${VERSION}-${BUILD}-macOS.pkg"
cp "$OUT/macos-export/Iron Freight.pkg" "$PKG_DEST"

echo "==> Verifying artifacts"
rm -rf /tmp/iron-freight-ipa-check
mkdir -p /tmp/iron-freight-ipa-check
unzip -q "$IPA_DEST" -d /tmp/iron-freight-ipa-check
/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "/tmp/iron-freight-ipa-check/Payload/Runner.app/Info.plist"
/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "/tmp/iron-freight-ipa-check/Payload/Runner.app/Info.plist"
/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "/tmp/iron-freight-ipa-check/Payload/Runner.app/Info.plist"
codesign -dvvv "/tmp/iron-freight-ipa-check/Payload/Runner.app" 2>&1 | grep -E "^(Identifier|Authority|TeamIdentifier)="

echo "==> Checksums"
shasum -a 256 "$IPA_DEST" "$PKG_DEST"

echo "==> Done"
echo "IPA: $IPA_DEST"
echo "PKG: $PKG_DEST"
