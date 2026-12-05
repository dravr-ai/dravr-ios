// ABOUTME: A request to the Dravr API as a value: method, path, query, body and what it accepts.
// ABOUTME: RequestBuilder turns it into a URLRequest with the headers every request carries.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// The HTTP methods the API uses.
public enum HTTPMethod: String, Equatable, Sendable {
    /// Read.
    case get = "GET"
    /// Create or act.
    case post = "POST"
    /// Replace.
    case put = "PUT"
    /// Remove.
    case delete = "DELETE"
}

/// One `name=value` pair of a form body or a query.
public struct FormField: Equatable, Sendable {
    /// The field name.
    public let name: String
    /// The field value, before encoding.
    public let value: String

    /// Creates a field.
    public init(_ name: String, _ value: String) {
        self.name = name
        self.value = value
    }
}

/// What a request sends as its body.
public enum RequestBody: Equatable, Sendable {
    /// No body.
    case none
    /// A JSON document, already encoded.
    case json(Data)
    /// An `application/x-www-form-urlencoded` body, as `/oauth/token` reads.
    case form([FormField])

    /// Encodes `value` as the JSON body of a request, with the wire's coding rules.
    ///
    /// - Throws: ``APIError/encoding(type:)`` when `value` cannot be represented as JSON.
    public static func json(encoding value: some Encodable) throws(APIError) -> Self {
        do {
            return .json(try WireCoding.makeEncoder().encode(value))
        } catch {
            throw .encoding(type: String(describing: type(of: value)))
        }
    }
}

/// What a request asks the server to answer with.
public enum AcceptedContent: Equatable, Sendable {
    /// One JSON document.
    case json
    /// A Server-Sent-Events stream, or one JSON document when the server answers without
    /// streaming (the chat send route does both).
    case eventStream

    var headerValue: String {
        switch self {
        case .json: "application/json"
        case .eventStream: "text/event-stream, application/json"
        }
    }
}

/// A request to the Dravr API, relative to the configured base URL.
///
/// ```swift
/// let request = APIRequest(.get, "/api/chat/conversations", query: [FormField("limit", "50")])
/// let conversations = try await session.send(request).decode(ConversationList.self)
/// ```
public struct APIRequest: Equatable, Sendable {
    /// The HTTP method.
    public var method: HTTPMethod
    /// The absolute path on the API, starting with `/`.
    public var path: String
    /// The query parameters, before encoding.
    public var query: [FormField]
    /// The body.
    public var body: RequestBody
    /// The content the caller reads.
    public var accept: AcceptedContent
    /// The `ETag` of the answer the caller holds, sent as `If-None-Match`. The server then answers
    /// `304 Not Modified` while that answer is current, and ``APIClient/send(_:accessToken:)``
    /// returns it as a response with status 304 and no body instead of throwing.
    public var ifNoneMatch: String?
    /// How long the request may wait for its answer, for a route the server holds open past the
    /// transport's limits (``URLSessionTransport/idleTimeout``); `nil` keeps those limits. The
    /// transport serves at most ``URLSessionTransport/extendedResourceTimeout``.
    public var timeout: Duration?

    /// Creates a request.
    public init(
        _ method: HTTPMethod,
        _ path: String,
        query: [FormField] = [],
        body: RequestBody = .none,
        accept: AcceptedContent = .json,
        ifNoneMatch: String? = nil,
        timeout: Duration? = nil
    ) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.accept = accept
        self.ifNoneMatch = ifNoneMatch
        self.timeout = timeout
    }
}

/// Percent-encoding for form bodies and query strings.
public enum FormEncoding {
    /// RFC 3986 unreserved characters. Everything else is escaped, `+` and `/` included: a
    /// standard base64 value (App Attest evidence) holds both, and a form parser reads a bare
    /// `+` as a space.
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    /// Returns `fields` as `name=value&name=value`, each side percent-encoded.
    public static func encode(_ fields: [FormField]) -> String {
        fields.map { "\(escape($0.name))=\(escape($0.value))" }.joined(separator: "&")
    }

    private static func escape(_ value: String) -> String {
        // Encoding against a set that is all ASCII cannot fail; the unescaped text is the
        // honest answer if Foundation ever reports that it did.
        value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
    }
}

/// The header names and fixed values the client sends.
enum HTTPHeader {
    static let authorization = "Authorization"
    static let accept = "Accept"
    static let acceptLanguage = "Accept-Language"
    static let contentType = "Content-Type"
    static let clientPlatform = "X-Client-Platform"
    static let requestID = "x-request-id"
    static let retryAfter = "Retry-After"
    static let ifNoneMatch = "If-None-Match"
    static let entityTag = "ETag"

    /// The value that labels a request as coming from Dravr's own mobile app. Anything else, or
    /// no header, is read by the server as the web app.
    static let mobilePlatform = "mobile"
    static let bearerPrefix = "Bearer "
    static let jsonContent = "application/json"
    static let formContent = "application/x-www-form-urlencoded"
}

/// Builds the `URLRequest` for an ``APIRequest``.
enum RequestBuilder {
    /// Returns the request to send, or `nil` when the path cannot be joined to the base URL.
    static func urlRequest(
        for request: APIRequest,
        baseURL: URL,
        locale: ClientLocale,
        accessToken: String?
    ) -> URLRequest? {
        guard let url = url(for: request, baseURL: baseURL) else {
            return nil
        }
        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.setValue(request.accept.headerValue, forHTTPHeaderField: HTTPHeader.accept)
        urlRequest.setValue(HTTPHeader.mobilePlatform, forHTTPHeaderField: HTTPHeader.clientPlatform)
        if let acceptLanguage = locale.acceptLanguage {
            urlRequest.setValue(acceptLanguage, forHTTPHeaderField: HTTPHeader.acceptLanguage)
        }
        if let ifNoneMatch = request.ifNoneMatch {
            urlRequest.setValue(ifNoneMatch, forHTTPHeaderField: HTTPHeader.ifNoneMatch)
        }
        if let timeout = request.timeout {
            urlRequest.timeoutInterval = seconds(timeout)
        }
        if let accessToken {
            urlRequest.setValue(HTTPHeader.bearerPrefix + accessToken, forHTTPHeaderField: HTTPHeader.authorization)
        }
        switch request.body {
        case .none:
            break
        case .json(let data):
            urlRequest.setValue(HTTPHeader.jsonContent, forHTTPHeaderField: HTTPHeader.contentType)
            urlRequest.httpBody = data
        case .form(let fields):
            urlRequest.setValue(HTTPHeader.formContent, forHTTPHeaderField: HTTPHeader.contentType)
            urlRequest.httpBody = Data(FormEncoding.encode(fields).utf8)
        }
        return urlRequest
    }

    /// `duration` in seconds, as `URLRequest` takes a timeout.
    private static func seconds(_ duration: Duration) -> TimeInterval {
        let (seconds, attoseconds) = duration.components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / attosecondsPerSecond
    }

    private static let attosecondsPerSecond: TimeInterval = 1e18

    /// Joins `request`'s path and query to `baseURL`, keeping any path prefix the base carries.
    static func url(for request: APIRequest, baseURL: URL) -> URL? {
        guard request.path.hasPrefix("/"),
            var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)
        else {
            return nil
        }
        var prefix = components.path
        while prefix.hasSuffix("/") {
            prefix.removeLast()
        }
        components.path = prefix + request.path
        components.percentEncodedQuery = request.query.isEmpty ? nil : FormEncoding.encode(request.query)
        return components.url
    }
}
