# LingoBar P0-015 App Workflow Report

Version: `Phase 0.1 / P0-015 / 2026-11-25`
Baseline: `abe5f38` (P0-014 acceptance)
Branch: `feature/p0-015-app-wiring`

## 1. Result

The four product workflows now start at App-level actions and are assembled by a
single composition root. The App-level integration suite drives each workflow
from `AppActionDispatcher` (the same target used by the menu bar and hotkey
route), not from isolated unit calls.

| Workflow | App-level evidence | Verdict |
|---|---|---|
| Selection translation | AX fake → `SelectionReader` → orchestrator → provider → panel | **APP-LEVEL PASS** |
| Input translation | menu action → real input controller/model → orchestrator → panel | **APP-LEVEL PASS** |
| Screenshot translation | action → selection/capture fake → OCR → text → orchestrator → panel | **APP-LEVEL PASS** |
| Screenshot OCR | action → selection/capture fake → Vision boundary → OCRSession → OCR panel → writer | **APP-LEVEL PASS** |

These are **APP-LEVEL ENGINEERING VERIFIED**, not **USER GUI VERIFIED**. The App
was not launched during P0-015. No real permission, screenshot, clipboard,
hotkey, AX or network provider was exercised in this report.

> **Post-P0-015 GUI update (2026-11-29):** the user completed one real input
> translation through Command Code. The panel returned `该合金表现出优异的强度和延展性。`
> for `The alloy exhibits excellent strength and ductility.` Therefore only
> **Input Translation** is now **USER GUI VERIFIED**. Selection, screenshot
> translation and screenshot OCR remain **NOT RUN**.
>
> Evidence: [screenshot](evidence/2026-11-29-command-code-input-translation.webp).

## 2. Verification

```text
swift test (via scripts/verify.sh)
  TranslationKit   93 passed
  OCRKit           33 passed
  CoreKit         195 passed
  AcceptanceTests  17 passed
  ---------------------------------
  total           338 passed, 0 failed

Release app: build/LingoBar.app   2.9M
  Info.plist: OK
  architecture: arm64
  codesign: valid on disk / satisfies its Designated Requirement
  executable SHA-256:
  d2e086d9b50703282e43e99fa661a08308797281f5b8b2927452e19d2098fd13
```

`scripts/verify.sh` exits 0. It cleans its own scratch directory, builds Debug
and Release, runs the entire Swift Testing suite, assembles the bundle, checks
plist/Mach-O/lipo/codesign and prints the digest. It does not launch the App.

## 3. What the App-level tests cover

`Tests/CoreKitTests/AppWorkflowTests.swift` (15 tests):

1. selection action → real `SelectionReader` fake → provider → results panel;
2. same via a menu command;
3. input action presents the input entry; submit reaches a provider and panel;
4. empty input is rejected before provider invocation;
5. screenshot translation asserts screen/pixel rect, OCR call and ` · OCR` label;
6. screenshot OCR asserts capture rect, OCR content, auto-copy writer text;
7. silent screenshot OCR writes without showing the panel;
8. no enabled provider returns a retryable panel error;
9. Accessibility denial explains the permission path;
10. shutdown cancels selection and closes the panel;
11. hotkey action dispatches to the same workflow;
12. all eight menu commands are wired, and selection executes;
13. latest request wins over a cancelled earlier request;
14. production graph starts without a panel/window/registration;
15. injected hotkey registrar receives registration and dispatch reaches workflow.

The pre-existing acceptance suite still covers the four data pipelines (17
tests), including partial provider failure, timeout, cancellation, empty OCR,
low-confidence disclosure, auto-copy off, write failure, and 8-way OCR
concurrency. P0-015 does not delete or weaken those tests.

## 4. Failure and lifecycle behavior

- Empty selection/input/OCR produce explicit panel errors; providers are not
  called for empty input or empty OCR.
- Accessibility denial is mapped to a guidance message rather than a crash.
- A provider failure with another success renders successful cards and keeps
  failures out of the result list; all-failure produces a retryable error.
- Starting a new workflow cancels the previous task and invalidates its
  generation. Cancellation closes the panel and does not show stale errors.
- `shutdown()` cancels the workflow, closes panel/input/selection and uninstalls
  the status item.
- Error detail comes from typed/localized errors; request text, provider bodies
  and credentials are not placed in the panel or logs.

## 5. Composition and side-effect audit

- One `TranslationOrchestrator`, one `OCRSession`/`OCRPanelCoordinator`, one
  `TranslationPanelStore`, one panel controller and one input controller are
  created per App composition.
- Production uses real adapters for selection, ScreenCaptureKit, Vision OCR,
  clipboard writing, panel, input and overlay. `NoopHotkeyRegistrar` prevents
  accidental Carbon registration; hotkeys remain configuration only.
- Startup installs the menu bar and main menu. It does not create an NSPanel,
  input window, overlay, screenshot, permission prompt or network request.
- `makeProduction()` registers Mock/Ollama/LM Studio, but Mock is disabled in
  production configuration and local presets are disabled with no model. A
  fabricated mock translation cannot be presented as a real result.

## 6. Remaining product blockers

1. **Provider configuration:** the Settings Providers page is read-only. A
   fresh production profile has no enabled provider, so translation workflows
   display “No translation provider is enabled”. This is a product-level
   blocker for Input/Selection/Screenshot translation; the wiring is proven
   with an injected provider.
2. **Global shortcuts:** no Carbon registration is executed; default combos are
   configuration data and the manager is tested with a recording registrar.
3. **GUI:** menu bar display, settings layout, input window, overlay, NSPanel
   pin/dismiss, permission prompts, ScreenCaptureKit, AX and clipboard behavior
   are all `USER GUI VERIFIED NOT RUN`.
4. **P0-013 coverage:** CoreKit remains `79.31% < 80%` and is still **BLOCKED**;
   this stage did not alter the threshold or exclude system adapters.

## 7. Final adjudication

| Criterion | Status |
|---|---|
| Selection Translation, App-level | **APP-LEVEL ENGINEERING VERIFIED** |
| Input Translation, App-level | **APP-LEVEL ENGINEERING VERIFIED** |
| Input Translation, user GUI | **USER GUI VERIFIED（2026-11-29）** |
| Screenshot Translation, App-level | **APP-LEVEL ENGINEERING VERIFIED** |
| Screenshot OCR, App-level | **APP-LEVEL ENGINEERING VERIFIED** |
| Product-level translation without provider setup | **BLOCKED** |
| User GUI acceptance | **1/4（仅输入翻译 PASS；2026-11-29）** |
| P0-013 CoreKit coverage target | **BLOCKED (79.31%)** |

P0-015 therefore passes its engineering objective (0/4 assembled → 4/4
App-level), but is not a final product acceptance. Human GUI testing and
provider configuration remain required before any “product complete” claim.
