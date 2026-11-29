import CoreKit
import Foundation

/// A model catalog is the source of truth for the wire identifier. Legacy
/// settings may contain a display name (or a repeated display name) in the
/// `model` field; that value must never reach an HTTP body.
public enum ProviderModelSelectionError: Error, LocalizedError, Equatable {
    case notFound(String)
    case ambiguous(String)

    public var errorDescription: String? {
        switch self {
        case let .notFound(selection):
            return "The saved model \"\(selection)\" is not in the provider catalog. Choose a model again."
        case let .ambiguous(selection):
            return "The saved model \"\(selection)\" matches more than one API model. Choose a model again."
        }
    }
}

public struct ProviderModelSelectionNormalizer {
    /// Display names may have been pasted several times, separated by blank
    /// lines. Treat identical candidates as one; never join distinct candidates.
    public static func candidates(from selection: String) -> [String] {
        let lines = selection
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        var result: [String] = []
        for line in lines {
            let key = normalized(line)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            result.append(line)
        }
        return result
    }

    public static func normalized(_ value: String) -> String {
        value
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    public static func resolve(
        selection: String,
        in models: [ProviderModelDescriptor]
    ) throws -> ProviderModelDescriptor {
        let trimmed = selection.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ProviderModelSelectionError.notFound("empty selection")
        }
        if let exact = models.first(where: { $0.id == trimmed }) {
            return exact
        }

        let candidates = candidates(from: trimmed)
        let normalizedCandidates = Set(candidates.map(normalized))
        var matches: [String: ProviderModelDescriptor] = [:]
        for model in models {
            let display = normalized(model.displayName)
            let identifier = normalized(model.id)
            if normalizedCandidates.contains(display) || normalizedCandidates.contains(identifier) {
                matches[model.id] = model
            }
        }

        switch matches.count {
        case 1:
            return matches.values.first!
        case 0:
            throw ProviderModelSelectionError.notFound(trimmed)
        default:
            throw ProviderModelSelectionError.ambiguous(trimmed)
        }
    }
}

/// Verifies and repairs a persisted model selection against the live catalog
/// before a request is sent. Providers without a catalog are passed through.
public protocol ProviderModelIdentityResolving: Sendable {
    func resolve(_ configuration: ProviderConfig) async throws -> ProviderConfig
}

public actor ProviderModelIdentityResolver: ProviderModelIdentityResolving {
    private let catalog: any ProviderCatalogProviding
    private let cacheLifetime: TimeInterval
    private var cache: [String: (models: [ProviderModelDescriptor], date: Date)] = [:]

    public init(
        catalog: any ProviderCatalogProviding,
        cacheLifetime: TimeInterval = 300
    ) {
        self.catalog = catalog
        self.cacheLifetime = cacheLifetime
    }

    public func resolve(_ configuration: ProviderConfig) async throws -> ProviderConfig {
        let type = configuration.options["providerType"] ?? configuration.id
        guard type == AlibabaModelStudioProvider.providerID
                || type == CommandCodeProvider.providerID else {
            return configuration
        }
        guard let selection = configuration.model?.trimmingCharacters(in: .whitespacesAndNewlines),
              !selection.isEmpty else {
            return configuration
        }

        // New configurations carry both fields. Only a value that still equals
        // its display name needs repair; all other values are already IDs.
        if let displayName = configuration.options["modelDisplayName"],
           !displayName.isEmpty,
           ProviderModelSelectionNormalizer.normalized(displayName)
                != ProviderModelSelectionNormalizer.normalized(selection),
           !selection.contains("\n") {
            return configuration
        }

        let models = try await models(for: configuration)
        let model = try ProviderModelSelectionNormalizer.resolve(selection: selection, in: models)

        var repaired = configuration
        repaired.model = model.id
        repaired.options["modelDisplayName"] = model.displayName
        if let format = model.apiFormat {
            repaired.options["apiFormat"] = format.rawValue
        }
        if model.supportedEndpoints.isEmpty {
            repaired.options.removeValue(forKey: "supportedEndpoints")
        } else {
            repaired.options["supportedEndpoints"] = model.supportedEndpoints.joined(separator: ",")
        }
        return repaired
    }

    private func models(for configuration: ProviderConfig) async throws -> [ProviderModelDescriptor] {
        let key = [
            configuration.id,
            configuration.baseURL?.absoluteString ?? "",
            configuration.options["providerType"] ?? "",
            configuration.options["region"] ?? "",
            configuration.options["workspaceID"] ?? ""
        ].joined(separator: "|")
        if let cached = cache[key],
           Date().timeIntervalSince(cached.date) < cacheLifetime {
            return cached.models
        }
        let models = try await catalog.listModels(configuration: configuration)
        cache[key] = (models, Date())
        return models
    }
}