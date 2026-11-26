import Foundation

/// Endpoint construction and validation shared by HTTP providers.
enum EndpointBuilder {
    static func chatCompletionsURL(
        baseURL: URL,
        allowLoopbackHTTP: Bool = true
    ) throws -> URL {
        try validateBaseURL(baseURL, allowLoopbackHTTP: allowLoopbackHTTP)

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        var path = components?.path ?? ""
        if path == "/" {
            path = ""
        }
        while path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }

        if !path.hasSuffix("/chat/completions") {
            if path.range(of: #"/v[0-9]+$"#, options: .regularExpression) != nil {
                path += "/chat/completions"
            } else {
                path += "/v1/chat/completions"
            }
        }

        components?.path = path
        components?.fragment = nil
        guard let url = components?.url else {
            throw ProviderError.invalidEndpoint("could not build chat completions URL")
        }
        return url
    }

    static func messagesURL(
        baseURL: URL,
        allowLoopbackHTTP: Bool = true
    ) throws -> URL {
        try validateBaseURL(baseURL, allowLoopbackHTTP: allowLoopbackHTTP)

        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        var path = components?.path ?? ""
        if path == "/" { path = "" }
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }

        if !path.hasSuffix("/messages") {
            if path.range(of: #"/v[0-9]+$"#, options: .regularExpression) != nil {
                path += "/messages"
            } else {
                path += "/v1/messages"
            }
        }

        components?.path = path
        components?.fragment = nil
        guard let url = components?.url else {
            throw ProviderError.invalidEndpoint("could not build messages URL")
        }
        return url
    }

    static func validateBaseURL(_ url: URL, allowLoopbackHTTP: Bool) throws {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw ProviderError.invalidEndpoint("only http and https are allowed")
        }
        guard url.host != nil else {
            throw ProviderError.invalidEndpoint("host is missing")
        }
        guard url.user == nil, url.password == nil else {
            throw ProviderError.invalidEndpoint("user information is not allowed")
        }

        if scheme == "http" {
            guard allowLoopbackHTTP, isLoopback(url) else {
                throw ProviderError.insecureEndpoint
            }
        }

        if let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            let forbidden = ["key", "token", "api_key", "apikey", "access_token", "authorization"]
            for item in queryItems where forbidden.contains(item.name.lowercased()) {
                throw ProviderError.invalidEndpoint("credentials must not appear in the URL query")
            }
        }
    }

    static func isLoopback(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1"
    }
}