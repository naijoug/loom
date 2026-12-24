#!/bin/bash
# Build a Release Loom.app (arm64 + x86_64), sign it inside-out with Developer ID and the
# Hardened Runtime, optionally notarize and staple it, then package a DMG for people and a
# zip plus signed appcast.xml for Sparkle. Output: .build/release/dist/Loom-<version>-<build>/.
#
#   scripts/release.sh                 signed, not notarized: for local checks and update tests
#   scripts/release.sh --notarize      the real thing: notarize and staple the app and the DMG
#
# Test-only overrides (never for a published release):
#   --feed URL            SUFeedURL baked into the app (e.g. http://127.0.0.1:8765/appcast.xml)
#   --download-prefix URL where the appcast says the zip lives
#   --bundle-id ID        another bundle identifier, so a test copy never touches the installed Loom
#   --out DIR             output folder instead of .build/release/dist/Loom-<version>-<build>
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
source scripts/release-config.sh

NOTARIZE=0 FEED="" PREFIX="" BUNDLE_ID="" OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --notarize) NOTARIZE=1 ;;
    --feed) FEED="$2"; shift ;;
    --download-prefix) PREFIX="$2"; shift ;;
    --bundle-id) BUNDLE_ID="$2"; shift ;;
    --out) OUT="$2"; shift ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
if [ "$NOTARIZE" = 1 ] && [ -n "$FEED$BUNDLE_ID$PREFIX" ]; then
  echo "test overrides cannot be notarized as a release" >&2; exit 2
fi

# One version everywhere (scripts/set-version.sh keeps these in step).
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(sed -n 's/.*CURRENT_PROJECT_VERSION: "\([0-9]*\)".*/\1/p' src/macOS/project.yml)"
grep -q "marketing: \"$VERSION\", build: $BUILD)" src/Core/LoomCore/Release/LoomVersion.swift \
  || { echo "VERSION, project.yml and LoomVersion.swift disagree; run scripts/set-version.sh" >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "release versions are X.Y.Z" >&2; exit 1; }

BIN="$ROOT/.build/release/SourcePackages/artifacts/sparkle/Sparkle/bin"
DERIVED="$ROOT/.build/release"
APP="$DERIVED/Build/Products/Release/Loom.app"
OUT="${OUT:-$DERIVED/dist/Loom-$VERSION-$BUILD}"
IDENTITY="$DEVELOPER_ID_APPLICATION"
[ -n "$IDENTITY" ] && [ -n "$DEVELOPMENT_TEAM" ] \
  || { echo "signing identity/team not configured; set APPLE_RELEASE_CONFIG or ~/.config/naijoug/apple-release.env" >&2; exit 1; }
security find-identity -v -p codesigning | grep -qF "\"$IDENTITY\"" \
  || { echo "signing identity not in the keychain: $IDENTITY" >&2; exit 1; }
if [ "$NOTARIZE" = 1 ]; then
  [ -n "$NOTARY_PROFILE" ] \
    || { echo "NOTARY_PROFILE is not set; set APPLE_RELEASE_CONFIG or ~/.config/naijoug/apple-release.env" >&2; exit 1; }
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" > /dev/null \
    || { echo "notary profile $NOTARY_PROFILE does not work; see the release plan" >&2; exit 1; }
fi

echo "==> Building Loom $VERSION ($BUILD)"
ARGS=(-project src/macOS/LoomDesktop.xcodeproj -scheme Loom -configuration Release
  -derivedDataPath "$DERIVED" -destination "generic/platform=macOS"
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO
  # Xcode signs nothing; everything is signed below, inside-out, never with --deep.
  CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM")
[ -n "$FEED" ] && ARGS+=(LOOM_UPDATE_FEED="$FEED")
[ -n "$BUNDLE_ID" ] && ARGS+=(PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE_ID")
rm -rf "$APP"
xcodebuild -quiet "${ARGS[@]}" build

PLIST="$APP/Contents/Info.plist"
[ "$(plutil -extract CFBundleShortVersionString raw "$PLIST")" = "$VERSION" ] || exit 1
[ "$(plutil -extract CFBundleVersion raw "$PLIST")" = "$BUILD" ] || exit 1
KEY="$("$BIN/generate_keys" --account "$SPARKLE_KEY_ACCOUNT" -p)"
[ "$(plutil -extract SUPublicEDKey raw "$PLIST")" = "$KEY" ] \
  || { echo "SUPublicEDKey does not match the Sparkle key in the keychain" >&2; exit 1; }
if [ -z "$FEED" ]; then
  [ "$(plutil -extract SUFeedURL raw "$PLIST")" = \
    "https://github.com/$LOOM_RELEASE_REPOSITORY/releases/latest/download/appcast.xml" ] || exit 1
fi

echo "==> Signing with $IDENTITY"
sign() { codesign --force --sign "$IDENTITY" --options runtime --timestamp "$@"; }
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
sign "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
sign "$SPARKLE/Versions/B/Autoupdate"
sign "$SPARKLE/Versions/B/Updater.app"
sign "$SPARKLE"
sign --identifier com.naijoug.loom.loomd "$APP/Contents/Library/LaunchServices/loomd"
sign --identifier com.naijoug.loom.cli "$APP/Contents/Helpers/loom"
sign "$APP"

echo "==> Verifying"
codesign --verify --deep --strict "$APP"
for code in "$APP" "$APP/Contents/Library/LaunchServices/loomd" "$APP/Contents/Helpers/loom" "$SPARKLE"; do
  info="$(codesign -dv --verbose=4 "$code" 2>&1)"
  grep -q "^TeamIdentifier=$DEVELOPMENT_TEAM$" <<< "$info" || { echo "wrong team: $code" >&2; exit 1; }
  grep -q '^Timestamp=' <<< "$info" || { echo "no secure timestamp: $code" >&2; exit 1; }
  grep -q 'flags=.*runtime' <<< "$info" || { echo "no hardened runtime: $code" >&2; exit 1; }
done
if codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q get-task-allow; then
  echo "release app must not allow task attachment" >&2; exit 1
fi
for exe in "$APP/Contents/MacOS/Loom" "$APP/Contents/Library/LaunchServices/loomd" "$APP/Contents/Helpers/loom"; do
  archs=" $(lipo -archs "$exe") "
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || { echo "not universal: $exe" >&2; exit 1; }
done
# Launch both helpers under the Hardened Runtime.
[ "$("$APP/Contents/Helpers/loom" --version)" = "loom $VERSION ($BUILD)" ] || exit 1
[ "$("$APP/Contents/Library/LaunchServices/loomd" --version)" = "loomd $VERSION ($BUILD)" ] || exit 1

notarize() { # Submit, keep the submission ID, then wait: a lost wait never loses the ID.
  local file="$1" submission="$2" evidence="$OUT/notary"
  mkdir -p "$evidence"
  xcrun notarytool submit "$submission" --keychain-profile "$NOTARY_PROFILE" --no-wait \
    --output-format json > "$evidence/$(basename "$file").submit.json"
  local id; id="$(plutil -extract id raw "$evidence/$(basename "$file").submit.json")"
  echo "    notary submission $id"
  local status=0
  xcrun notarytool wait "$id" --keychain-profile "$NOTARY_PROFILE" --timeout 30m \
    --output-format json > "$evidence/$(basename "$file").status.json" || status=$?
  if [ "$status" != 0 ] || [ "$(plutil -extract status raw "$evidence/$(basename "$file").status.json")" != Accepted ]; then
    xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" "$evidence/$(basename "$file").log.json" || true
    echo "notarization not accepted: $id (see $evidence)" >&2; exit 1
  fi
  xcrun stapler staple "$file"
  xcrun stapler validate "$file"
}

rm -rf "$OUT"; mkdir -p "$OUT/updates"
if [ "$NOTARIZE" = 1 ]; then
  echo "==> Notarizing the app"
  ditto -c -k --keepParent "$APP" "$OUT/notary-app.zip"
  notarize "$APP" "$OUT/notary-app.zip"
  rm "$OUT/notary-app.zip"
  spctl -a -vv -t execute "$APP"
fi

echo "==> Packaging"
ZIP="$OUT/updates/Loom-$VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"
NOTES="docs/releases/$VERSION.md"
[ -f "$NOTES" ] && cp "$NOTES" "$OUT/updates/Loom-$VERSION.md"

STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Loom.app"
ln -s /Applications "$STAGE/Applications"
DMG="$OUT/Loom-$VERSION.dmg"
hdiutil create -quiet -volname "Loom" -srcfolder "$STAGE" -fs HFS+ -format UDZO \
  -imagekey zlib-level=9 "$DMG"
codesign --force --sign "$IDENTITY" --timestamp "$DMG"
if [ "$NOTARIZE" = 1 ]; then
  echo "==> Notarizing the DMG"
  notarize "$DMG" "$DMG"
  spctl -a -vv -t open --context context:primary-signature "$DMG"
fi

echo "==> Signing the update feed"
PREFIX="${PREFIX:-https://github.com/$LOOM_RELEASE_REPOSITORY/releases/download/v$VERSION/}"
"$BIN/generate_appcast" --account "$SPARKLE_KEY_ACCOUNT" --maximum-deltas 0 \
  --embed-release-notes --download-url-prefix "$PREFIX" -o "$OUT/appcast.xml" "$OUT/updates"
"$BIN/sign_update" --account "$SPARKLE_KEY_ACCOUNT" --verify "$OUT/appcast.xml"
mv "$ZIP" "$OUT/"; rm -rf "$OUT/updates"

( cd "$OUT" && shasum -a 256 Loom-"$VERSION".dmg Loom-"$VERSION".zip appcast.xml > SHA256SUMS )
{
  echo "version=$VERSION"; echo "build=$BUILD"
  echo "commit=$(git rev-parse HEAD)"
  echo "dirty=$([ -z "$(git status --porcelain -- src scripts VERSION)" ] && echo no || echo yes)"
  echo "notarized=$([ "$NOTARIZE" = 1 ] && echo yes || echo no)"
  echo "feed=$(plutil -extract SUFeedURL raw "$PLIST")"
  echo "bundle=$(plutil -extract CFBundleIdentifier raw "$PLIST")"
} > "$OUT/release-metadata.txt"
echo "==> Done: $OUT"
ls -1 "$OUT"
