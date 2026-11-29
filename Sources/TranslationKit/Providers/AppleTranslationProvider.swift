import CoreKit
import Foundation
#if canImport(Translation)
import Translation
#endif

/// The three states exposed by the system translation language database.
/// `supported` means the pair can be downloaded but is not installed; this
/// adapter deliberately never starts a download.
public enum AppleTranslationAvailability: String, Sendable, Equatable {
    case installed
    case supported
    case unsupported
}

/// Availability lookup abstraction so the provider can be tested without
/// touching the system language database or translation assets.
public protocol AppleLanguageAvailabilityChecking: Sendable {
    func availability(
        from source: Locale.Language,
        to target: Locale.Language
    ) async -> AppleTranslationAvailability
}

/// A minimal session abstraction around `TranslationSession`. It intentionally
/// exposes no download API.
public protocol AppleTranslationSession: Sendable {
    func translate(_ text: String) async throws -> String
}

public protocol AppleTranslationSessionFactory: Sendable {
    func makeSession(
        source: Locale.Language,
        target: Locale.Language
    ) throws -> any AppleTranslationSession
}

#if canImport(Translation)
@available(macOS 15.0, *)
public struct SystemAppleLanguageAvailability: AppleLanguageAvailabilityChecking {
    public init() {}

    public func availability(
        from source: Locale.Language,
        to target: Locale.Language
    ) async -> AppleTranslationAvailability {
        let status = await LanguageAvailability().status(from: source, to: target)
        switch status {
        case .installed:
            return .installed
        case .supported:
            return .supported
        case .unsupported:
            return .unsupported
        @unknown default:
            return .unsupported
        }
    }
}

@available(macOS 26.0, *)
public struct SystemAppleTranslationSessionFactory: AppleTranslationSessionFactory {
    public init() {}

    public func makeSession(
        source: Locale.Language,
        target: Locale.Language
    ) throws -> any AppleTranslationSession {
        SystemAppleTranslationSession(
            session: TranslationSession(installedSource: source, target: target)
        )
    }
}

@available(macOS 26.0, *)
private struct SystemAppleTranslationSession: AppleTranslationSession, @unchecked Sendable {
    let session: TranslationSession

    func translate(_ text: String) async throws -> String {
        let response = try await session.translate(text)
        return response.targetText
    }
}
#endif

/// Apple's on-device Translation framework. A session is created only after the
/// language pair reports `installed`; `supported` is reported as an actionable
/// typed error rather than silently downloading a language pack.
@available(macOS 15.0, *)
public struct AppleTranslationProvider: TranslationProvider {
    public let descriptor = ProviderDescriptor(
        id: "apple-translation",
        displayName: "Apple Translation",
        capabilities: [.nonStreaming, .local, .credentialOptional]
    )

    private let availability: any AppleLanguageAvailabilityChecking
    private let sessionFactory: any AppleTranslationSessionFactory

    public init(
        availability: any AppleLanguageAvailabilityChecking,
        sessionFactory: any AppleTranslationSessionFactory
    ) {
        self.availability = availability
        self.sessionFactory = sessionFactory
    }

    #if canImport(Translation)
    @available(macOS 26.0, *)
    public init() {
        self.init(
            availability: SystemAppleLanguageAvailability(),
            sessionFactory: SystemAppleTranslationSessionFactory()
        )
    }
    #endif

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
        guard let source = request.source else {
            throw ProviderError.invalidConfiguration("source language is required")
        }

        let state = await availability.availability(from: source, to: request.target)
        switch state {
        case .unsupported:
            throw ProviderError.unsupported("Apple Translation does not support this language pair")
        case .supported:
            throw ProviderError.unsupported("Apple language pack is not installed; open System Settings to install it")
        case .installed:
            break
        }

        do {
            let session = try sessionFactory.makeSession(source: source, target: request.target)
            let translated = try await session.translate(request.text)
            try Task.checkCancellation()
            guard !translated.isEmpty else {
                throw ProviderError.emptyResponse
            }
            return TranslationResult(
                providerID: descriptor.id,
                text: translated,
                detectedSource: source,
                isStreaming: false
            )
        } catch is CancellationError {
            throw ProviderError.cancelled
        } catch let error as ProviderError {
            throw error
        } catch {
            #if canImport(Translation)
            if let translationError = error as? TranslationError {
                throw ProviderError.unsupported(translationError.localizedDescription)
            }
            #endif
            throw ProviderError.unsupported(L10n.appleTranslationFailed)
        }
    }

    public func stream(
        _ request: TranslationRequest,
        configuration: ProviderConfig
    ) throws -> AsyncThrowingStream<ProviderEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let result = try await translate(request, configuration: configuration)
                    continuation.yield(.completed(result))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

}