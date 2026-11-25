import CoreKit
import Foundation
import ImageIO
import OCRKit
import TranslationKit

@main
struct PerformanceProbe {
    struct Report: Codable {
        let environment: [String: String]
        let samples: [String: [Double]]
        let metrics: [String: Double]
        let notes: [String: String]
        let notRun: [String]
    }

    static func main() async throws {
        let ocrImage = ProbeSupport.makeOCRImage()
        let ocrProvider = VisionOCRProvider()
        var ocrCold: [Double] = []
        var ocrWarm: [Double] = []
        var textLength = 0

        for run in 0..<6 {
            let started = ContinuousClock.now
            let result = try await ocrProvider.recognize(image: ocrImage, orientation: .up)
            let elapsed = ProbeSupport.milliseconds(since: started)
            textLength = result.text.count
            if run == 0 {
                ocrCold.append(elapsed)
            } else {
                ocrWarm.append(elapsed)
            }
        }

        let provider = MockProvider(
            id: "perf-mock",
            chunkSize: 4,
            delayNanoseconds: 2_000_000
        )
        let providerConfig = ProviderConfig(id: "perf-mock", name: "Perf Mock")
        let request = TranslationRequest(
            text: String(repeating: "Performance baseline. ", count: 40),
            target: Locale.Language(identifier: "zh-Hans")
        )

        var firstToken: [Double] = []
        var completion: [Double] = []
        for _ in 0..<5 {
            let started = ContinuousClock.now
            let stream = try provider.stream(request, configuration: providerConfig)
            for try await event in stream {
                if case .delta = event {
                    firstToken.append(ProbeSupport.milliseconds(since: started))
                    break
                }
            }

            let completionStart = ContinuousClock.now
            let fullStream = try provider.stream(request, configuration: providerConfig)
            for try await _ in fullStream {}
            completion.append(ProbeSupport.milliseconds(since: completionStart))
        }

        let registry = ProviderRegistry()
        try registry.register(MockProvider(id: "fast", delayNanoseconds: 1_000_000))
        try registry.register(MockProvider(id: "slow", delayNanoseconds: 25_000_000))
        try registry.register(MockProvider(
            id: "fail",
            failure: .server(status: 500, requestID: nil)
        ))
        let configurations = [
            ProviderConfig(id: "fast", name: "Fast", sortOrder: 0),
            ProviderConfig(id: "slow", name: "Slow", sortOrder: 1),
            ProviderConfig(id: "fail", name: "Fail", sortOrder: 2)
        ]
        let orchestrator = TranslationOrchestrator(
            registry: registry,
            configuration: OrchestrationConfiguration(
                maximumConcurrentlyRunningProviders: 3,
                perProviderTimeout: .seconds(2)
            )
        )

        var orchestration: [Double] = []
        var successes = 0
        var failures = 0
        for _ in 0..<5 {
            let started = ContinuousClock.now
            let result = try await orchestrator.translate(request, providers: configurations)
            orchestration.append(ProbeSupport.milliseconds(since: started))
            successes = result.successfulResults.count
            failures = result.failures.count
        }

        let cancellationTask = Task {
            try await orchestrator.translate(request, providers: configurations)
        }
        try await Task.sleep(for: .milliseconds(5))
        let cancelStarted = ContinuousClock.now
        cancellationTask.cancel()
        _ = try await cancellationTask.value
        let cancellation = ProbeSupport.milliseconds(since: cancelStarted)

        let largeText = String(repeating: "科研阅读与翻译。", count: 12_000)
        let largeRequest = TranslationRequest(
            text: largeText,
            target: Locale.Language(identifier: "en")
        )
        let encodeStarted = ContinuousClock.now
        let encoded = try JSONEncoder().encode(largeRequest)
        let encode = ProbeSupport.milliseconds(since: encodeStarted)
        let decodeStarted = ContinuousClock.now
        _ = try JSONDecoder().decode(TranslationRequest.self, from: encoded)
        let decode = ProbeSupport.milliseconds(since: decodeStarted)

        let report = Report(
            environment: [
                "os": ProcessInfo.processInfo.operatingSystemVersionString,
                "arch": ProbeSupport.machineArchitecture(),
                "swift": "6.4",
                "build": "debug",
                "ocr_image": "1600x900 synthetic, zh-Hans/en-US",
                "provider": "MockProvider, 2ms simulated delay, no network"
            ],
            samples: [
                "ocr_cold_ms": ocrCold,
                "ocr_warm_ms": ocrWarm,
                "provider_first_token_ms": firstToken,
                "provider_completion_ms": completion,
                "orchestration_total_ms": orchestration,
                "large_text_encode_ms": [encode],
                "large_text_decode_ms": [decode]
            ],
            metrics: [
                "ocr_recognized_characters": Double(textLength),
                "orchestration_successes": Double(successes),
                "orchestration_failures": Double(failures),
                "orchestration_cancel_return_ms": cancellation,
                "peak_resident_bytes": Double(ProbeSupport.peakResidentBytes())
            ],
            notes: [
                "ocr": "Cold is the first process-wide Vision call; warm excludes it. Synthetic image only.",
                "provider": "Mock streaming, not a real network measurement.",
                "orchestration": "Three providers: one fast, one 25ms slow, one deterministic failure.",
                "coverage": "Performance numbers are engineering baselines, not app GUI acceptance."
            ],
            notRun: [
                "hotkey_to_panel_visible (requires a real global hotkey and visible panel)",
                "selection_acquisition (requires a real Accessibility selection)",
                "real_provider_first_token and real_provider_completion (no network/credentials)",
                "window display, cross-space pinning, click-outside dismissal (GUI)"
            ]
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(report)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
    }
}