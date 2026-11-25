# LingoBar App Architecture (P0-015)

Version: `Phase 0.1 / P0-015 / 2026-11-25`
Scope: composition root and product workflow wiring. This document describes
what is actually assembled in `Sources/LingoBarApp`, not a future design.

## 1. Composition Root

`@MainActor AppComposition` is the only long-lived App graph. It creates each
service once and exposes the workflow, dispatcher, panel store and hotkey
manager to the App delegate and tests.

```text
AppDelegate
  └── AppComposition.makeProduction()
        ├── SettingsModel          (one settings store)
        ├── TranslationPanelStore  (one panel state)
        ├── FloatingPanelController
        ├── InputTranslationPanelController
        ├── AppKitSelectionOverlay
        ├── AppWorkflowCoordinator
        │     ├── TranslationOrchestrator → ProviderRegistry
        │     ├── OCRSession → OCRRecognizing + OCRTextWriting
        │     ├── OCRPanelCoordinator → TranslationPanelStore
        │     └── TranslationPanelPresenting
        ├── AppActionDispatcher
        ├── HotkeyManager (NoopHotkeyRegistrar in production)
        └── MenuBarController (installed after launch)
```

`AppDependencies` is the injection boundary. Every system-touching collaborator
is a protocol there: selection, screen capture, OCR, clipboard writing, panel
presentation, input presentation and region selection. `AppComposition` only
constructs concrete adapters in `makeProduction()`; tests construct the same
graph with fakes.

### Startup side effects

`applicationDidFinishLaunching` performs only:

1. `NSApp.setActivationPolicy(.accessory)` (menu-bar agent);
2. one launch log line;
3. `AppComposition.makeProduction()` (no windows, no screenshot, no provider
   request, no permission prompt, no Carbon hotkey);
4. install the App main menu and one `NSStatusItem`.

`FloatingPanelController` creates its `NSPanel` on first `show()`;
`InputTranslationPanelController` creates its `NSWindow` on first present;
`AppKitSelectionOverlay` creates overlay windows only during `selectRegion()`.
`NoopHotkeyRegistrar` exists so production construction cannot accidentally
register Carbon shortcuts; real shortcut setup remains a later, explicit step.

## 2. Action Entry Points

`AppAction` is the App-level vocabulary:

| Action | Menu | Hotkey | Workflow |
|---|---|---|---|
| `selectionTranslation` | yes | `⌥D` default (not registered) | `startSelectionTranslation()` |
| `inputTranslation` | yes | `⌥A` default (not registered) | `startInputTranslation()` |
| `screenshotTranslation` | yes | `⌥S` default (not registered) | `startScreenshotTranslation()` |
| `screenshotOCR` | yes | `⇧⌥S` default (not registered) | `startScreenshotOCR(silent:false)` |
| `silentScreenshotOCR` | yes | `⌥C` default (not registered) | `startScreenshotOCR(silent:true)` |
| `settings` / `about` / `quit` | yes | — | App callbacks |

`MenuBarController` enables an item only if `AppComposition.menuActions()`
contains a handler; P0-015 installs handlers for all eight commands. The
dispatcher is the common target; the hotkey manager is never auto-registered.
Tests inject a recording registrar and verify registration plus dispatch.

## 3. Four Product Workflows

### A. Selection translation

```text
AppAction.selectionTranslation
 → AppWorkflowCoordinator.startSelectionTranslation()
 → SelectionTextProviding.readSelection()  (production: SelectionReader/AX)
 → trim / empty guard
 → TranslationOrchestrator.translate()
 → ProviderRegistry → enabled Provider
 → TranslationResult[]
 → TranslationPanelStore.results
 → TranslationPanelPresenting.show()
```

Accessibility denial becomes a panel error with the Accessibility path; it does
not crash. Empty selection never invokes a provider.

### B. Input translation

```text
AppAction.inputTranslation
 → InputTranslationPresenting.presentInput()
 → InputTranslationModel + TextEditor
 → onSubmit(trimmed text)
 → submitInput()
 → TranslationOrchestrator.translate()
 → results panel
```

The input window is a real `NSWindow` + SwiftUI `TextEditor`; it is lazily
created. Empty input is rejected before any provider call.

### C. Screenshot translation

```text
AppAction.screenshotTranslation
 → SelectionRegionPresenting.selectRegion()
 → ScreenSelection(screen:rect:pixelRect:)
 → ScreenCapturing.capture(screen:pixelRect:)
 → OCRRecognizing.recognize(image:orientation:)
 → OCRResult.text
 → TranslationOrchestrator.translate()
 → results panel (provider label + " · OCR")
```

The overlay is a borderless full-screen window per display. It converts the
local drag rectangle to Quartz global top-left coordinates and then to a
display pixel rectangle. Production capture uses ScreenCaptureKit; tests use a
recording fake and assert the exact pixel rect.

### D. Screenshot OCR

```text
AppAction.screenshotOCR / silentScreenshotOCR
 → selection + capture
 → OCRPanelCoordinator.recognize()
 → OCRSession
 → VisionOCRProvider → ParagraphBuilder
 → OCRPanelContent
 → OCRResultView
 → OCRTextWriting.write() (auto-copy, default on)
```

Silent mode copies on success and does not show the panel. A failure shows the
panel so the error is visible. Raw OCR and post-processed paragraphs remain
separate modes; neither rewrites recognized characters.

## 4. Cancellation and Concurrency

`AppWorkflowCoordinator` owns one `activeTask` and a generation UUID. Starting a
new workflow cancels the previous task and invalidates its generation. Late
results from an older generation cannot overwrite the panel; the latest request
wins. `cancel()` cancels the task, dismisses input/selection and closes the
panel. `shutdown()` performs the same cleanup and uninstalls the status item.

The orchestrator already enforces ≤12 providers, sorted results, per-provider
timeout and cancellation. OCR sessions are independent; concurrent OCR calls
use separate `OCRSession` values in the acceptance tests.

## 5. Security and Data Boundaries

- Settings are non-secret `AppSettings` in `UserDefaults` JSON; API keys stay in
  Keychain and are not part of `ProviderConfig`.
- `AppWorkflowCoordinator` error details use `LocalizedError` descriptions, not
  raw request text or provider bodies.
- Logs use the existing redactor and private OSLog; no prompt/translation text
  is logged.
- No production provider is enabled by default. The Mock adapter is registered
  for contract tests but disabled in the production configuration; local
  Ollama/LM Studio presets are disabled and have no model. Fabricated mock
  translations are never presented as real results.

## 6. Known Gaps at P0-015

1. Provider configuration UI is read-only; a user cannot yet enable Ollama/LM
   Studio or enter a model from the App. Translation workflows therefore show
   “No translation provider is enabled” in a fresh production profile.
2. No global hotkey is registered; the default combinations remain
   configuration data.
3. Real `NSPanel`, overlay, input window, permission prompts, ScreenCaptureKit,
   AX and clipboard behavior are **USER GUI VERIFIED NOT RUN**.
4. The menu bar status item is not exercised headlessly; its construction and
   action map are unit-tested, not displayed.

These gaps are reported rather than hidden. P0-015 proves App-level wiring with
injected providers; it does not claim final product or GUI acceptance.
