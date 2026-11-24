import CoreKit
import Foundation

/// The terminal state of one provider within an orchestration pass.
public enum ProviderRunState: String, Sendable, Equatable {
    case succeeded
    case failed
    case timedOut
    case cancelled
}

/// A typed, privacy-safe failure for a single provider run.
public enum ProviderRunError: Error, Sendable, Equatable {
    case configuration(ProviderError)
    case provider(ProviderError)
    case timeout
    case cancelled

    public var providerError: ProviderError? {
        switch self {
        case let .configuration(error), let .provider(error):
            return error
        case .timeout:
            return .timeout
        case .cancelled:
            return .cancelled
        }
    }
}

extension ProviderRunError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case let .configuration(error):
            return "Provider configuration failed: \(error.localizedDescription)"
        case let .provider(error):
            return error.localizedDescription
        case .timeout:
            return "Provider timed out."
        case .cancelled:
            return "Provider run was cancelled."
        }
    }
}

/// An immutable record of one provider's contribution to an orchestration pass.
/// It never contains credentials, request text, or response text.
public struct ProviderRun: Sendable, Equatable, Identifiable {
    public let id: String
    public let providerID: String
    public let displayName: String
    public let sortOrder: Int
    public let state: ProviderRunState
    public let result: TranslationResult?
    public let error: ProviderRunError?
    public let duration: Duration

    public init(
        id: String,
        providerID: String,
        displayName: String,
        sortOrder: Int,
        state: ProviderRunState,
        result: TranslationResult? = nil,
        error: ProviderRunError? = nil,
        duration: Duration = .zero
    ) {
        self.id = id
        self.providerID = providerID
        self.displayName = displayName
        self.sortOrder = sortOrder
        self.state = state
        self.result = result
        self.error = error
        self.duration = duration
    }

    public var isSuccess: Bool {
        state == .succeeded && result != nil
    }
}

/// Ordered results from a single request fanned out to multiple providers.
public struct OrchestrationResult: Sendable, Equatable {
    public let runs: [ProviderRun]

    public init(runs: [ProviderRun]) {
        self.runs = runs
    }

    public var successfulResults: [TranslationResult] {
        runs.compactMap(\.result)
    }

    public var failures: [ProviderRun] {
        runs.filter { !$0.isSuccess }
    }

    public var hasPartialFailure: Bool {
        !successfulResults.isEmpty && !failures.isEmpty
    }
}

public enum OrchestrationError: Error, Sendable, Equatable {
    case noProviders
    case tooManyProviders(limit: Int)
    case duplicateConfigurationID(String)
}

extension OrchestrationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .noProviders:
            return "At least one provider is required."
        case let .tooManyProviders(limit):
            return "At most \(limit) providers can run in one pass."
        case let .duplicateConfigurationID(id):
            return "Duplicate provider configuration identifier: \(id)"
        }
    }
}

public struct OrchestrationConfiguration: Sendable, Equatable {
    /// Architectural ceiling for one orchestration pass.
    public static let hardLimit = 12

    public var maximumConcurrentlyRunningProviders: Int
    public var perProviderTimeout: Duration

    public init(
        maximumConcurrentlyRunningProviders: Int = OrchestrationConfiguration.hardLimit,
        perProviderTimeout: Duration = .seconds(30)
    ) {
        self.maximumConcurrentlyRunningProviders = min(
            max(1, maximumConcurrentlyRunningProviders),
            OrchestrationConfiguration.hardLimit
        )
        self.perProviderTimeout = perProviderTimeout
    }
}