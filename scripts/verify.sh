#!/usr/bin/env bash
#
# Reproducible, headless verification for LingoBar.
# It never launches the app, requests permissions, or uses real network/credentials.

set -euo pipefail

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/.." && pwd)"
readonly SCRATCH="${LINGOBAR_VERIFY_SCRATCH:-$PROJECT_ROOT/.build-verify}"
readonly APP_BUNDLE="$PROJECT_ROOT/build/LingoBar.app"
readonly TEST_LOG="$SCRATCH/verify-test.log"
readonly FRAMEWORKS="/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
readonly TESTING_PLUGIN="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
readonly COVERAGE=0

if [[ "${1:-}" == "--coverage" ]]; then
    COVERAGE=1
elif [[ -n "${1:-}" ]]; then
    printf 'usage: %s [--coverage]\n' "$0" >&2
    exit 2
fi

fail() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

step() {
    printf '\n==> %s\n' "$*"
}

command -v swift >/dev/null 2>&1 || fail "swift is not available"
command -v plutil >/dev/null 2>&1 || fail "plutil is not available"
command -v codesign >/dev/null 2>&1 || fail "codesign is not available"
command -v lipo >/dev/null 2>&1 || fail "lipo is not available"
command -v shasum >/dev/null 2>&1 || fail "shasum is not available"

step "Environment"
swift --version
xcrun --show-sdk-version

step "Clean verification scratch"
rm -rf "$SCRATCH"
rm -rf "$APP_BUNDLE"
mkdir -p "$SCRATCH"

export CLANG_MODULE_CACHE_PATH="$SCRATCH/clang-module-cache"
readonly COMMON_FLAGS=(
    --package-path "$PROJECT_ROOT"
    --cache-path "$SCRATCH/swiftpm-cache"
    --scratch-path "$SCRATCH"
)

step "Debug build"
swift build "${COMMON_FLAGS[@]}"

step "Full test suite (Swift Testing)"
set +e
swift test "${COMMON_FLAGS[@]}" \
    -Xswiftc -F -Xswiftc "$FRAMEWORKS" \
    -Xswiftc -load-plugin-library -Xswiftc "$TESTING_PLUGIN" \
    2>&1 | tee "$TEST_LOG"
test_status=${PIPESTATUS[0]}
set -e
[[ "$test_status" -eq 0 ]] || fail "swift test failed with status $test_status"
grep -q "Test run with" "$TEST_LOG" || fail "no Swift Testing test run found"

step "Release build"
swift build "${COMMON_FLAGS[@]}" -c release

step "Assemble release app bundle"
LINGOBAR_BUILD_CONFIGURATION=release \
LINGOBAR_SCRATCH_PATH="$SCRATCH" \
    bash "$PROJECT_ROOT/scripts/build-app.sh"

step "Bundle integrity"
plutil -lint "$APP_BUNDLE/Contents/Info.plist"
file "$APP_BUNDLE/Contents/MacOS/LingoBar"
[[ "$(lipo -archs "$APP_BUNDLE/Contents/MacOS/LingoBar")" == "arm64" ]] || \
    fail "expected arm64-only executable"
codesign --verify --deep --strict --verbose=2 "$APP_BUNDLE"
codesign -dv --verbose=4 "$APP_BUNDLE" 2>&1 | grep "Signature=adhoc" >/dev/null || \
    fail "expected an ad-hoc signature"
[[ "$(plutil -extract CFBundleIdentifier raw -o - "$APP_BUNDLE/Contents/Info.plist")" == "com.lingobar.LingoBar" ]] || \
    fail "unexpected bundle identifier"

step "Artifact digest"
shasum -a 256 "$APP_BUNDLE/Contents/MacOS/LingoBar" | tee "$SCRATCH/app-sha256.txt"
du -sh "$APP_BUNDLE" | tee "$SCRATCH/app-size.txt"

if [[ "$COVERAGE" -eq 1 ]]; then
    step "Coverage (llvm-cov)"
    rm -rf "$SCRATCH/coverage"
    mkdir -p "$SCRATCH/coverage"
    swift test --enable-code-coverage "${COMMON_FLAGS[@]}" \
        -Xswiftc -F -Xswiftc "$FRAMEWORKS" \
        -Xswiftc -load-plugin-library -Xswiftc "$TESTING_PLUGIN" \
        2>&1 | tee "$SCRATCH/coverage/test.log"
    profile="$(find "$SCRATCH" -path '*codecov/default.profdata' -print -quit)"
    [[ -n "$profile" ]] || fail "coverage profile was not produced"
    printf 'profile: %s\n' "$profile"
    for binary in "$SCRATCH"/out/Products/Debug/*Tests.xctest/Contents/MacOS/*; do
        [[ -x "$binary" ]] || continue
        printf '\n-- %s --\n' "$(basename "$binary")"
        xcrun llvm-cov report "$binary" -instr-profile "$profile" \
            -ignore-filename-regex='Tests/|\.build' | tail -n 2
    done
fi

step "Verification complete"
printf 'test log: %s\n' "$TEST_LOG"
printf 'app: %s\n' "$APP_BUNDLE"