import CoreKit
import Foundation

/// Runs independent translation providers in parallel with per-provider
/// timeouts. A failure, timeout, or cancellation of one provider never prevents
/// the other providers from completing.
public struct TranslationOrchestrator: Sendable {
    public let registry: ProviderRegistry
    public let configuration: OrchestrationConfiguration

    public init(
        registry: ProviderRegistry,
        configuration: OrchestrationConfiguration = OrchestrationConfiguration()
    ) {
        self.registry = registry
        self.configuration = configuration
    }

    /// A single orchestration pass. The returned `runs` are ordered by
    /// `ProviderConfig.sortOrder` and then configuration ID.
    ///
    /// Cancellation of the calling task cancels all in-flight providers and
    /// returns the completed/cancelled runs rather than leaving detached work
    /// behind. Providers are required to honor Swift task cancellation.
    public func translate(
        _ request: TranslationRequest,
        providers: [ProviderConfig]
    ) async throws -> OrchestrationResult {
        try Task.checkCancellation()

        guard !providers.isEmpty else {
            throw OrchestrationError.noProviders
        }
        guard providers.count <= OrchestrationConfiguration.hardLimit else {
            throw OrchestrationError.tooManyProviders(
                limit: OrchestrationConfiguration.hardLimit
            )
        }

        var seen = Set<String>()
        for provider in providers {
            guard seen.insert(provider.id).inserted else {
                throw OrchestrationError.duplicateConfigurationID(provider.id)
            }
        }

        let ordered = providers.sorted {
            if $0.sortOrder == $1.sortOrder { return $0.id < $1.id }
            return $0.sortOrder < $1.sortOrder
        }

        var runs: [ProviderRun] = []
        let batchSize = configuration.maximumConcurrentlyRunningProviders

        for start in stride(from: 0, to: ordered.count, by: batchSize) {
            let end = min(start + batchSize, ordered.count)
            let batch = Array(ordered[start..<end])

            if Task.isCancelled {
                runs.append(contentsOf: batch.map { cancelledRun(for: $0) })
                continue
            }

            let batchRuns = await withTaskGroup(
                of: ProviderRun.self,
                returning: [ProviderRun].self
            ) { group in
                for provider in batch {
                    group.addTask {
                        await run(provider, request: request)
                    }
                }

                var collected: [ProviderRun] = []
                for await run in group {
                    collected.append(run)
                }
                return collected
            }

            runs.append(contentsOf: batchRuns)
        }

        return OrchestrationResult(runs: runs.sorted(by: Self.isOrderedBefore))
    }

    private func run(
        _ providerConfig: ProviderConfig,
        request: TranslationRequest
    ) async -> ProviderRun {
        let start = ContinuousClock.now

        if Task.isCancelled {
            return cancelledRun(for: providerConfig, startedAt: start)
        }

        do {
            let provider = try registry.resolve(configuration: providerConfig)
            let result = try await withTimeout(configuration.perProviderTimeout) {
                try await provider.translate(request, configuration: providerConfig)
            }
            return ProviderRun(
                id: providerConfig.id,
                providerID: providerConfig.providerTypeID,
                displayName: providerConfig.name,
                sortOrder: providerConfig.sortOrder,
                state: .succeeded,
                result: result,
                duration: start.duration(to: .now)
            )
        } catch is CancellationError {
            return cancelledRun(for: providerConfig, startedAt: start)
        } catch let error as ProviderRunError {
            return failedRun(for: providerConfig, error: error, startedAt: start)
        } catch let error as ProviderError {
            switch error {
            case .cancelled:
                return cancelledRun(for: providerConfig, startedAt: start)
            case .timeout:
                return failedRun(
                    for: providerConfig,
                    error: .timeout,
                    state: .timedOut,
                    startedAt: start
                )
            default:
                return failedRun(
                    for: providerConfig,
                    error: .provider(error),
                    startedAt: start
                )
            }
        } catch {
            return failedRun(
                for: providerConfig,
                error: .provider(.unsupported("provider failed")),
                startedAt: start
            )
        }
    }

    private func withTimeout<T: Sendable>(
        _ duration: Duration,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(for: duration)
                throw ProviderError.timeout
            }

            defer { group.cancelAll() }

            guard let result = try await group.next() else {
                throw ProviderError.emptyResponse
            }
            return result
        }
    }

    private func failedRun(
        for providerConfig: ProviderConfig,
        error: ProviderRunError,
        state: ProviderRunState = .failed,
        startedAt start: ContinuousClock.Instant
    ) -> ProviderRun {
        ProviderRun(
            id: providerConfig.id,
            providerID: providerConfig.providerTypeID,
            displayName: providerConfig.name,
            sortOrder: providerConfig.sortOrder,
            state: state,
            error: error,
            duration: start.duration(to: .now)
        )
    }

    private func cancelledRun(
        for providerConfig: ProviderConfig,
        startedAt start: ContinuousClock.Instant = .now
    ) -> ProviderRun {
        ProviderRun(
            id: providerConfig.id,
            providerID: providerConfig.providerTypeID,
            displayName: providerConfig.name,
            sortOrder: providerConfig.sortOrder,
            state: .cancelled,
            error: .cancelled,
            duration: start.duration(to: .now)
        )
    }

    private static func isOrderedBefore(_ lhs: ProviderRun, _ rhs: ProviderRun) -> Bool {
        if lhs.sortOrder == rhs.sortOrder { return lhs.id < rhs.id }
        return lhs.sortOrder < rhs.sortOrder
    }
}