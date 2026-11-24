import CoreKit
import Foundation

/// Deterministic, offline provider used by tests and offline UI development.
/// Its output always carries an explicit MOCK label.
public struct MockProvider: TranslationProvider, @unchecked Sendable {
    public let descriptor: ProviderDescriptor

    private let prefix: String
    private let chunkSize: Int
    private let delayNanoseconds: UInt64
    private let failure: ProviderError?

    public init(
        id: String = "mock",
        displayName: String = "Mock",
        prefix: String = "[MOCK TRANSLATION] ",
        chunkSize: Int = 4,
        delayNanoseconds: UInt64 = 0,
        failure: ProviderError? = nil
    ) {
        self.descriptor = ProviderDescriptor(
            id: id,
            displayName: displayName,
            capabilities: [.nonStreaming, .streaming, .deterministicMock]
        )
        self.prefix = prefix
        self.chunkSize = max(1, chunkSize)
        self.delayNanoseconds = delayNanoseconds
        self.failure = failure
    }

    public func validate(configuration: ProviderConfig) throws {
        guard configuration.kind == .translation else {
            throw ProviderError.invalidConfiguration("provider kind must be translation")
        }
    }

    public func translate(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) async throws -> TranslationResult {
        try validate(configuration: configuration)
        if let failure { throw failure }
        try await delay()
        try Task.checkCancellation()
        return TranslationResult(
            providerID: descriptor.id,
            text: prefix + request.text,
            isStreaming: false
        )
    }

    public func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        try validate(configuration: configuration)
        let state = MockStreamState(
            output: prefix + request.text,
            chunkSize: chunkSize,
            delayNanoseconds: delayNanoseconds,
            failure: failure,
            providerID: descriptor.id
        )
        return AsyncThrowingStream(unfolding: {
            do {
                return try await state.next()
            } catch is CancellationError {
                throw ProviderError.cancelled
            } catch let error as ProviderError {
                throw error
            } catch {
                throw ProviderError.cancelled
            }
        })
    }

    private func delay() async throws {
        try await Self.sleep(delayNanoseconds)
    }

    private static func sleep(_ nanoseconds: UInt64) async throws {
        guard nanoseconds > 0 else { return }
        try await Task.sleep(nanoseconds: nanoseconds)
    }
}

/// Serializes the mock stream so consumer cancellation is observed by the
/// stream's `unfolding` closure rather than by a detached producer task.
private actor MockStreamState {
    private let chunks: [String]
    private let delayNanoseconds: UInt64
    private let failure: ProviderError?
    private let providerID: String

    private var index = 0
    private var didDelay = false
    private var didComplete = false
    private var fullText = ""

    init(
        output: String,
        chunkSize: Int,
        delayNanoseconds: UInt64,
        failure: ProviderError?,
        providerID: String
    ) {
        var chunks: [String] = []
        var current = ""
        for character in output {
            current.append(character)
            if current.count >= max(1, chunkSize) {
                chunks.append(current)
                current.removeAll(keepingCapacity: true)
            }
        }
        if !current.isEmpty {
            chunks.append(current)
        }
        self.chunks = chunks
        self.delayNanoseconds = delayNanoseconds
        self.failure = failure
        self.providerID = providerID
    }

    func next() async throws -> ProviderEvent? {
        try Task.checkCancellation()
        if let failure {
            throw failure
        }
        if !didDelay {
            didDelay = true
            if delayNanoseconds > 0 {
                try await Task.sleep(nanoseconds: delayNanoseconds)
            }
        }
        try Task.checkCancellation()

        if index < chunks.count {
            let chunk = chunks[index]
            index += 1
            fullText += chunk
            return .delta(chunk)
        }
        if !didComplete {
            didComplete = true
            return .completed(TranslationResult(
                providerID: providerID,
                text: fullText,
                isStreaming: true
            ))
        }
        return nil
    }
}