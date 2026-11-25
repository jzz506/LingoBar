# Build and Verification

## Environment

- macOS 27.0 (26A428), arm64
- Swift 6.4 / SwiftPM, Command Line Tools only (`/Library/Developer/CommandLineTools`)
- No Xcode, no developer certificate, no third-party package dependencies
- Deployment target: macOS 14.0; app is an accessory (`LSUIElement`) menu-bar app

CLT-only builds emit two non-fatal linker warnings because the CLT does not ship
`Developer/usr/lib` and `Developer/Library/Frameworks`. They are expected and do
not affect the produced binary.

## Commands

```bash
# Debug build
swift build

# Full test suite (Swift Testing; requires the Testing macro plugin under CLT)
swift test \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xswiftc -load-plugin-library \
  -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib

# Release `.app` bundle; never launches the app
bash scripts/build-app.sh

# Clean, reproducible verification
bash scripts/verify.sh

# Verification plus coverage
bash scripts/verify.sh --coverage
```

`scripts/verify.sh` removes its own scratch directory and the generated bundle,
builds Debug and Release, runs all tests, assembles the app, validates the
plist/architecture/signature, and prints SHA-256. It never launches LingoBar,
requests permissions, registers hotkeys, captures the screen, or uses network.

## Artifacts

| Item | Value |
|---|---|
| Bundle | `build/LingoBar.app` |
| Bundle ID | `com.lingobar.LingoBar` (provisional) |
| Minimum OS | 14.0 |
| Architecture | arm64 |
| Signature | ad-hoc, no notarization |
| Bundle size | 2.3 MB (Release, arm64) |
| Executable SHA-256 | `0cfa15c731abbaff3176c1a20e00b4d89c310667e4d6b25cdf28c3213eb1b97f` |
| Tests | 306 passed |

The app is not distributable yet: it has no Developer ID signature, notarization,
installer, or update channel. Those are P3 items.

## Reproducibility Notes

- Always pass a dedicated `--scratch-path` (verify uses `.build-verify`).
- `CLANG_MODULE_CACHE_PATH` should point inside the scratch area; the default
  cache under `/var/folders` can be blocked in a sandboxed agent.
- Tests use Swift Testing, not XCTest; XCTest is absent from CLT.
- Vision OCR tests use synthetically rendered images. They are not evidence of
  accuracy on real papers, scans, tables, vertical text, or GUI selection.