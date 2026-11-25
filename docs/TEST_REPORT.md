# P0-013 Test Report

Date: 2026-11-25

## Result

| Target | Tests | Result |
|---|---:|---|
| CoreKit | 180 | PASS |
| TranslationKit | 93 | PASS |
| OCRKit | 33 | PASS |
| **Total** | **306** | **PASS** |

Command:

```bash
bash scripts/verify.sh
```

The script performs a clean Debug build, the full Swift Testing run, a Release
build, `.app` assembly, plist/arch/signature checks, and SHA-256 output. Final
verification exited 0.

## Covered Areas

- Models: Codable round trips, defaults, missing-field decoding, privacy-safe
  `description` values.
- SQLite: schema, migrations, idempotency, rollback, errors, WAL/foreign keys,
  concurrent schema reads, close semantics; no history rows are written.
- Keychain: CRUD, upsert, isolated test services, missing-item errors.
- Hotkeys: key-code mapping, modifier parsing/display/Codable, conflict handling,
  replacement rollback, recorder state machine, injected event sources.
- Selection/capture: AX mock success and failure paths, focus changes, range/value
  fallback, clipboard snapshot completeness, change-count protection, default-off
  clipboard fallback, secure-input and copy-failure paths.
- Panels/UI: position modes, multi-screen/negative/tiny geometry, pin/close/font
  bounds, OCR/translation content, offscreen SwiftUI layout.
- Providers: registry, presets, OpenAI-compatible request/response, SSE,
  errors/redirects/credential handling, local-only validation, Apple Translation
  fake sessions, parallel orchestration/timeout/cancel/partial success.
- OCR: Vision text/bbox conversion, paragraph grouping, mixed CJK/Latin, rotation,
  low contrast, empty images, CER/WER/IoU metrics.
- Settings/diagnostics: UserDefaults persistence, menu lifecycle, permission
  tri-state mapping, bounded redacted log buffer, fail-closed export, offscreen views.

## Not Run

These are deliberately `NOT RUN`, not passes:

- Launching `LingoBar.app`, showing the status item, opening Settings, clicking
  menu items, or interacting with the panel.
- Requesting Accessibility/Screen Recording permission, opening System Settings.
- Registering a real Carbon hotkey, installing a real `NSEvent` monitor.
- Real AX selection acquisition, real `NSPasteboard` fallback, real `CGEvent` copy.
- Real screen capture, window detection through ScreenCaptureKit, real panel display.
- Real Provider calls (no credentials, no billable requests).
- Real paper/scanned PDF/table/vertical-text OCR accuracy.
- Cross-restart settings persistence in a real app process.

## Test Environment Limits

- CLT-only: XCTest/UI testing is unavailable; Swift Testing is used.
- Vision OCR executes in a headless process; the first process-wide call took
  23.3 s due to system model loading, while later cold starts were ~240–263 ms.
- No GUI, keyboard, mouse, screen, permission, Keychain prompt, or network actions
  were performed.
- Mock performance is not a real network/provider measurement.