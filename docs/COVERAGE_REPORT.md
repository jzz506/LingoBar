# Coverage Report

Date: 2026-11-25

## Method

```bash
xcrun swift test --enable-code-coverage \
  --scratch-path .build-p0-013-cov \
  -Xswiftc -F -Xswiftc /Library/Developer/CommandLineTools/Library/Developer/Frameworks \
  -Xswiftc -load-plugin-library \
  -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib
```

`llvm-cov export -format=lcov` was run for each test binary. Line coverage was
merged by taking the maximum hit count per source line. Tests and build products
are excluded. No coverage number is inferred from test counts.

## Results

| Module | Covered / Lines | Line coverage | Target | Status |
|---|---:|---:|---:|---|
| CoreKit | 1806 / 2277 | **79.31%** | ≥80% | **NOT MET** |
| TranslationKit | 1169 / 1307 | **89.44%** | ≥85% | MET |
| OCRKit | 510 / 541 | **94.27%** | ≥75% | MET |
| LingoBarApp | 908 / 1587 | 57.21% | no line target | INFO |
| Provider contract files | 679 / 748 | **90.78%** | ≥90% | MET |

## Interpretation

CoreKit is 16 covered lines short of the 80% target. The remaining uncovered
majority is not ordinary model logic:

- `ScreenCaptureService` (system ScreenCaptureKit calls)
- `SelectionReader` system AX client and `PasteboardSnapshot` system pasteboard
- `CGEventCopyCommandSender`, Carbon hotkey registration, AppKit event monitor
- `WindowDetector` ScreenCaptureKit provider and OSLog paths

These require a real GUI session, permissions, screen/window access, or real
keyboard/clipboard events. P0-013 explicitly forbids those actions. Adding mock
branches would exercise tests but not the untested production adapters, and
excluding them from the denominator would lower the acceptance bar. Therefore
the raw CoreKit result is reported as **NOT MET**, not adjusted away.

Provider contract coverage crossed 90% only with adapter edge tests (Apple fake
session, local streaming, 4xx/429 HTTP-date, SSE usage); those tests use injected
transports/sessions and make no network calls.

## P0-013 Acceptance Status

- Test suite: PASS (306 tests)
- Release/app/signature: PASS
- Provider contract ≥90%: PASS (90.78%)
- TranslationKit ≥85%: PASS (89.44%)
- OCRKit ≥75%: PASS (94.27%)
- CoreKit ≥80%: **BLOCKED at 79.31%** by untestable system adapters under the
  headless/no-permission constraint. This is a coverage-acceptance gap, not a
  known functional failure.

The appropriate next step is either a user-approved GUI/permission test session
for the system adapters, or an explicit decision to change the CoreKit target.
Neither is taken in P0-013.

## P0-016 update (2026-11-26)

P0-016 adds two Provider adapters and settings/config code, so the denominator
changed. Re-measured with the same lcov union method on 381 tests:

| Module | Covered / Lines | Line coverage | Target | Status |
|---|---:|---:|---:|---|
| CoreKit | 1935 / 2454 | **78.85%** | ≥80% | **NOT MET** |
| TranslationKit | 2395 / 2652 | **90.31%** | ≥85% | MET |
| OCRKit | 577 / 610 | **94.59%** | ≥75% | MET |
| LingoBarApp | 2466 / 4374 | 56.38% | no line target | INFO |
| Provider files | 1737 / 1919 | **90.52%** | ≥90% | MET |

CoreKit remains **BLOCKED**; the same system adapters account for the gap. No
files were excluded, no threshold was lowered, and no Mock was counted as a
production adapter. P0-016 did not claim CoreKit acceptance.