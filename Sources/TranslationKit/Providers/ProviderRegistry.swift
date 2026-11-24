import CoreKit
import Foundation

public struct ResolvedProvider: @unchecked Sendable {
    public let provider: any TranslationProvider
    public let configuration: ProviderConfig

    public init(provider: any TranslationProvider, configuration: ProviderConfig) {
        self.provider = provider
        self.configuration = configuration
    }
}

/// Thread-safe registry keyed by stable provider type ID. Configuration IDs may
/// differ from the type ID when `options["providerType"]` is present.
public final class ProviderRegistry: @unchecked Sendable {
    private let lock = NSLock()
    private var providers: [String: any TranslationProvider] = [:]

    public init() {}

    public func register(_ provider: any TranslationProvider) throws {
        let id = provider.descriptor.id
        lock.lock()
        defer { lock.unlock() }
        guard providers[id] == nil else {
            throw ProviderError.duplicateProvider(id)
        }
        providers[id] = provider
    }

    public func provider(id: String) -> (any TranslationProvider)? {
        lock.lock()
        defer { lock.unlock() }
        return providers[id]
    }

    public var descriptors: [ProviderDescriptor] {
        lock.lock()
        defer { lock.unlock() }
        return providers.values.map(\.descriptor).sorted { $0.id < $1.id }
    }

    public func capabilities(for id: String) -> ProviderCapabilities? {
        provider(id: id)?.descriptor.capabilities
    }

    /// Validates registration, enabled state, kind and adapter configuration.
    public func resolve(configuration: ProviderConfig) throws -> any TranslationProvider {
        guard configuration.isEnabled else {
            throw ProviderError.providerDisabled(configuration.id)
        }
        guard let provider = provider(id: configuration.providerTypeID) else {
            throw ProviderError.unknownProvider(configuration.providerTypeID)
        }
        try provider.validate(configuration: configuration)
        return provider
    }

    public func validate(configuration: ProviderConfig) throws -> ProviderDescriptor {
        guard let provider = provider(id: configuration.providerTypeID) else {
            throw ProviderError.unknownProvider(configuration.providerTypeID)
        }
        try provider.validate(configuration: configuration)
        return provider.descriptor
    }

    /// Returns enabled, validated configurations in deterministic order.
    public func resolvedProviders(
        configurations: [ProviderConfig]
    ) throws -> [ResolvedProvider] {
        var seen = Set<String>()
        for configuration in configurations {
            guard seen.insert(configuration.id).inserted else {
                throw ProviderError.invalidConfiguration("duplicate configuration id \(configuration.id)")
            }
        }

        let enabled = configurations
            .filter(\.isEnabled)
            .sorted {
                if $0.sortOrder == $1.sortOrder { return $0.id < $1.id }
                return $0.sortOrder < $1.sortOrder
            }

        return try enabled.map { configuration in
            let provider = try resolve(configuration: configuration)
            return ResolvedProvider(provider: provider, configuration: configuration)
        }
    }
}