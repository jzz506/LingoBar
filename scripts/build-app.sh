#!/usr/bin/env bash
#
# Build the LingoBar executable with SwiftPM and assemble a local .app bundle.
# The script never launches the application.

set -euo pipefail

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
readonly APP_NAME="LingoBar"
readonly BUILD_DIR="$PROJECT_ROOT/build"
readonly APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
readonly INFO_PLIST="$PROJECT_ROOT/Resources/Info.plist"
readonly CONFIGURATION="${LINGOBAR_BUILD_CONFIGURATION:-release}"
readonly SCRATCH_PATH="${LINGOBAR_SCRATCH_PATH:-$PROJECT_ROOT/.build}"
readonly EXPECTED_BUNDLE_ID="com.lingobar.LingoBar"
readonly SIGNING_MODE="${LINGOBAR_SIGNING_MODE:-adhoc}"
readonly STABLE_REQUIREMENT='=designated => identifier "com.lingobar.LingoBar"'

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

log() {
    printf '==> %s\n' "$*"
}

command -v swift >/dev/null 2>&1 || fail "swift is not available"
command -v plutil >/dev/null 2>&1 || fail "plutil is not available"
command -v codesign >/dev/null 2>&1 || fail "codesign is not available"
command -v lipo >/dev/null 2>&1 || fail "lipo is not available"

case "$SIGNING_MODE" in
    adhoc)
        ;;
    stable-local)
        # Stable identifier-only DR for local development. This weakens the
        # code identity check; see docs/P0-018-R2_SIGNING_IDENTITY_EXPERIMENT.md.
        ;;
    *)
        fail "LINGOBAR_SIGNING_MODE must be 'adhoc' or 'stable-local'"
        ;;
esac

[[ -f "$INFO_PLIST" ]] || fail "missing Info.plist: $INFO_PLIST"
[[ -d "$PROJECT_ROOT/Sources/LingoBarApp" ]] || fail "missing application sources"
plutil -lint "$INFO_PLIST" >/dev/null || fail "Resources/Info.plist is not a valid plist"

plist_value() {
    plutil -extract "$1" raw -o - "$INFO_PLIST"
}

[[ "$(plist_value CFBundleIdentifier)" == "$EXPECTED_BUNDLE_ID" ]] || \
    fail "unexpected CFBundleIdentifier"
[[ "$(plist_value CFBundleExecutable)" == "$APP_NAME" ]] || \
    fail "CFBundleExecutable must be $APP_NAME"
[[ "$(plist_value CFBundlePackageType)" == "APPL" ]] || \
    fail "CFBundlePackageType must be APPL"
[[ "$(plist_value LSMinimumSystemVersion)" == "14.0" ]] || \
    fail "LSMinimumSystemVersion must be 14.0"
[[ "$(plist_value LSUIElement)" == "true" ]] || \
    fail "LSUIElement must be true"

if [[ -e "$BUILD_DIR" && ! -d "$BUILD_DIR" ]]; then
    fail "build path exists but is not a directory: $BUILD_DIR"
fi
mkdir -p "$BUILD_DIR"

log "Building $APP_NAME ($CONFIGURATION)"
swift build \
    --package-path "$PROJECT_ROOT" \
    --scratch-path "$SCRATCH_PATH" \
    -c "$CONFIGURATION" \
    --product "$APP_NAME"

BIN_PATH="$(swift build \
    --package-path "$PROJECT_ROOT" \
    --scratch-path "$SCRATCH_PATH" \
    -c "$CONFIGURATION" \
    --show-bin-path)"

EXECUTABLE_NAME="$(plutil -extract CFBundleExecutable raw -o - "$INFO_PLIST")"
[[ "$EXECUTABLE_NAME" == "$APP_NAME" ]] || fail "CFBundleExecutable must be $APP_NAME"
EXECUTABLE_PATH="$BIN_PATH/$EXECUTABLE_NAME"
[[ -f "$EXECUTABLE_PATH" ]] || fail "SwiftPM did not produce $EXECUTABLE_PATH"

if [[ -e "$APP_BUNDLE" ]]; then
    [[ -d "$APP_BUNDLE" ]] || fail "existing app path is not a directory: $APP_BUNDLE"
    existing_id="$(plutil -extract CFBundleIdentifier raw -o - \
        "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || true)"
    [[ "$existing_id" == "$EXPECTED_BUNDLE_ID" ]] || \
        fail "refusing to replace an app bundle with an unknown identifier: $APP_BUNDLE"
fi

TMP_BUNDLE="$(mktemp -d "$BUILD_DIR/.${APP_NAME}.app.XXXXXX")"
cleanup() {
    rm -rf "$TMP_BUNDLE"
}
trap cleanup EXIT

mkdir -p "$TMP_BUNDLE/Contents/MacOS" "$TMP_BUNDLE/Contents/Resources"
cp "$INFO_PLIST" "$TMP_BUNDLE/Contents/Info.plist"
cp "$EXECUTABLE_PATH" "$TMP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
chmod 755 "$TMP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"

plutil -lint "$TMP_BUNDLE/Contents/Info.plist" >/dev/null || \
    fail "assembled Info.plist is invalid"

ARCHS="$(lipo -archs "$TMP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME")"
case " $ARCHS " in
    *" arm64 "*) ;;
    *) fail "expected an arm64 executable, found: $ARCHS" ;;
esac

if [[ "$SIGNING_MODE" == "stable-local" ]]; then
    log "Applying stable local ad-hoc signature (identifier-only DR)"
    codesign --force --sign - --timestamp=none \
        --requirements "$STABLE_REQUIREMENT" "$TMP_BUNDLE" >/dev/null
    ACTUAL_REQUIREMENT="$(codesign -d -r- "$TMP_BUNDLE" 2>&1 || true)"
    [[ "$ACTUAL_REQUIREMENT" == *"identifier \"$EXPECTED_BUNDLE_ID\""* ]] || \
        fail "stable local signature does not carry the expected designated requirement"
else
    log "Applying ad-hoc signature (CDHash-bound DR)"
    codesign --force --sign - --timestamp=none "$TMP_BUNDLE" >/dev/null
fi
codesign --verify --deep --strict "$TMP_BUNDLE"

if [[ -e "$APP_BUNDLE" ]]; then
    rm -rf "$APP_BUNDLE"
fi
mv "$TMP_BUNDLE" "$APP_BUNDLE"
trap - EXIT

plutil -lint "$APP_BUNDLE/Contents/Info.plist" >/dev/null
codesign --verify --deep --strict "$APP_BUNDLE"
lipo -archs "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME" >/dev/null

log "Built $APP_BUNDLE"
printf '    executable: %s\n' "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME"
printf '    architectures: %s\n' "$(lipo -archs "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE_NAME")"
