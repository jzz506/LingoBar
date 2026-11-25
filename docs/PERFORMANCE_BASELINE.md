# Performance Baseline

Date: 2026-11-25

## Method

Executable: `lingobar-perf` (Debug; `Sources/PerformanceProbe/`).

- Synthetic 1600×900 image rendered with Core Text, zh-Hans/en-US text.
- Vision `VNRecognizeTextRequest`, accurate, language correction and automatic
  detection enabled. One cold call plus five warm calls per process.
- Six fresh processes. No network, GUI, permissions, screen capture, or real keys.
- Provider measurements use `MockProvider` with a 2 ms per-chunk delay. These are
  **not** network/provider latency numbers.
- Orchestration: fast (1 ms), slow (25 ms), and deterministic failure, three
  providers, 2 s timeout.
- Large text: 12,000 repetitions of `科研阅读与翻译。` (108,000 characters).
- Peak RSS: `getrusage(RUSAGE_SELF).ru_maxrss`.
- Raw JSON from each run is not committed; the values below are the complete
  aggregate of those runs.

## Results

| Metric | Samples | Result |
|---|---:|---|
| OCR first-ever process call | 1 | 23,262.9 ms (outlier: one-time Vision model load/validation) |
| OCR cold, subsequent processes | 5 | 244.2, 263.4, 262.3, 240.9, 262.9 ms; median **262.3 ms** |
| OCR warm | 30 | median **65.1 ms**, p95 **81.5 ms** |
| Provider first token (Mock) | 30 | median **3.1 ms** |
| Provider completion (Mock) | 30 | median **4.64 ms** |
| 3-provider orchestration | 30 | median **35.02 ms**; 2 success, 1 failure |
| Cancellation return | 6 | **0.069–0.079 ms** |
| Peak RSS | 6 | **116.9–126.5 MB** (includes Vision model) |
| Large text JSON encode | 6 | **1.14 ms** |
| Large text JSON decode | 6 | **0.63 ms** |
| OCR recognized characters | 6 | 135 |

Release bundle: **2.3 MB**, arm64, ad-hoc signed. Executable SHA-256:
`0cfa15c731abbaff3176c1a20e00b4d89c310667e4d6b25cdf28c3213eb1b97f`.

## Interpretation

- The 23.3 s first call is a real first-run cost in this environment but is not a
  stable cold-start figure. It must not be quoted as normal OCR latency.
- Subsequent cold starts (~0.24–0.26 s) include Vision setup; warm OCR is ~65 ms.
- Peak RSS ~117–126 MB is dominated by Vision model/runtime; it is not idle app
  memory and not a leak measurement.
- Mock provider and orchestration timings validate concurrency/cancellation
  mechanics, not real API performance.
- No real network, real screenshot, AX selection, hotkey→panel, or GUI display
  timing was measured. Those remain `NOT RUN`.

## Not Run

- `hotkey_to_panel_visible`: requires a real global hotkey and visible panel.
- `selection_acquisition`: requires a real Accessibility selection.
- Real `provider_first_token` / `provider_completion`: no credentials/network.
- Screen-capture latency and cross-display GUI behavior: no capture/GUI.
- Long-running memory/soak behavior: not measured.