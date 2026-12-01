#!/usr/bin/env bash
# Build the isolated, manually shareable CarrotType Test.app.
#
# The normal Debug product stays at Build/Products/Debug (with CarrotType.debug.dylib) so the
# existing CI/app-check harnesses keep working. Only the delivered copy is renamed, stripped of
# the production update feed and signed. An installed CarrotType.app is never touched.
#
# Usage:
#   ./macos/scripts/build-isolated-debug.sh
#
# Optional env:
#   BUILD=/path                 DerivedData (wiped by default)
#   KEEP_BUILD=1                Reuse DerivedData instead of a clean build
#   SIGN_IDENTITY="Name"        Defaults to "CarrotType Development"
#   OUT=/path                   Defaults to dist/.builds.noindex/Isolated-Debug-<sha>
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
MACOS="$ROOT/macos"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
SIGN_IDENTITY="${SIGN_IDENTITY:-CarrotType Development}"
SOURCE_SHA="$(git -C "$ROOT" rev-parse --short=12 HEAD)"
BUILD="${BUILD:-$MACOS/.derivedData-isolated-debug}"
OUT="${OUT:-$ROOT/dist/.builds.noindex/Isolated-Debug-$SOURCE_SHA}"

if [[ ! -d "$DEVELOPER_DIR" ]]; then
  echo "ERROR: Xcode not found at $DEVELOPER_DIR" >&2
  exit 1
fi
if [[ -e "$OUT" ]]; then
  echo "ERROR: $OUT already exists; use a fresh OUT so an earlier artifact is preserved" >&2
  exit 1
fi
mkdir -p "$OUT"
LOG="$OUT/build.log"

if [[ "${KEEP_BUILD:-0}" != "1" ]]; then
  echo "==> Clean derived data: $BUILD"
  rm -rf "$BUILD"
fi
mkdir -p "$BUILD"

echo "==> Building Debug (arm64, unsigned) from $SOURCE_SHA"
set -o pipefail
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild \
  -project "$MACOS/CarrotType.xcodeproj" \
  -scheme CarrotType \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$BUILD" \
  -onlyUsePackageVersionsFromResolvedFile \
  -skipPackagePluginValidation \
  -skipMacroValidation \
  CODE_SIGNING_ALLOWED=NO \
  COMPILER_INDEX_STORE_ENABLE=NO \
  build | tee "$LOG"

PRODUCT="$BUILD/Build/Products/Debug/CarrotType.app"
if [[ ! -d "$PRODUCT" ]]; then
  echo "ERROR: missing $PRODUCT" >&2
  exit 1
fi
if [[ ! -f "$PRODUCT/Contents/MacOS/CarrotType.debug.dylib" ]]; then
  echo "ERROR: Debug product has no CarrotType.debug.dylib; CI harnesses need it" >&2
  exit 1
fi

DIST_APP="$OUT/CarrotType Test.app"
echo "==> Copying to $DIST_APP"
ditto "$PRODUCT" "$DIST_APP"

INFO="$DIST_APP/Contents/Info.plist"
# A manual-test copy must not carry the production update feed or public key.
/usr/libexec/PlistBuddy -c "Delete :SUFeedURL" "$INFO" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Delete :SUPublicEDKey" "$INFO" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Set :SUEnableAutomaticChecks false" "$INFO" 2>/dev/null || true
/usr/libexec/PlistBuddy -c "Set :SUAutomaticallyUpdate false" "$INFO" 2>/dev/null || true

# Re-assert the isolated identity in the delivered copy, independent of XcodeGen defaults.
IDENTIFIER="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INFO")"
if [[ "$IDENTIFIER" != "app.carrottype.macos.manual-test" ]]; then
  echo "ERROR: expected manual-test identifier, got $IDENTIFIER" >&2
  exit 1
fi
if [[ "$(/usr/libexec/PlistBuddy -c 'Print :CarrotTypeBuildFlavor' "$INFO")" != "debug" ]]; then
  echo "ERROR: expected debug build flavor" >&2
  exit 1
fi

echo "==> Signing delivered copy with: $SIGN_IDENTITY"
"$MACOS/scripts/sign-app.sh" "$DIST_APP" "$SIGN_IDENTITY"

echo "==> Verifying signature"
codesign --verify --deep --strict --verbose=2 "$DIST_APP"
ARCHS="$(lipo -archs "$DIST_APP/Contents/MacOS/CarrotType")"
if [[ "$ARCHS" != *arm64* ]]; then
  echo "ERROR: host executable is not arm64: $ARCHS" >&2
  exit 1
fi

ZIP="$OUT/CarrotType-Test-$SOURCE_SHA.zip"
ditto -c -k --sequesterRsrc --keepParent "$DIST_APP" "$ZIP"
APP_SHA="$(shasum -a 256 "$ZIP" | awk '{print $1}')"
SOURCE_TREE_SHA="$(git -C "$ROOT" status --porcelain | shasum -a 256 | awk '{print $1}')"

cat > "$OUT/MANIFEST.txt" <<EOF
source_head=$(git -C "$ROOT" rev-parse HEAD)
source_short=$SOURCE_SHA
source_dirty_fingerprint=$SOURCE_TREE_SHA
bundle_identifier=$IDENTIFIER
display_name=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$INFO")
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO")
build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$INFO")
zip_sha256=$APP_SHA
archs=$ARCHS
identity=$SIGN_IDENTITY
built_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
xcode=$(DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild -version | tr '\n' ' ')
swift=$(DEVELOPER_DIR="$DEVELOPER_DIR" xcrun swift --version | tail -1)
EOF

echo
echo "OK: $DIST_APP"
echo "ZIP: $ZIP"
echo "SHA256: $APP_SHA"
echo "Manifest: $OUT/MANIFEST.txt"
echo "No installed app was replaced and nothing was published."
