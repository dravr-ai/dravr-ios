// ABOUTME: A URLProtocol that answers requests from memory, so the real URLSession transport is exercised.
// ABOUTME: Each test owns one stub host; the handler it registers decides every response for that host.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrFoundation
import Foundation
import Synchronization

/// A request as the stub server received it.
struct RecordedRequest: Sendable {
    let method: String
    let path: String
    let query: String?
    let headers: [String: String]
    let body: Data
    /// How long the request may stay idle, as the transport sent it.
    let timeout: TimeInterval

    /// The body as text.
    var bodyText: String {
        String(bytes: body, encoding: .utf8) ?? ""
    }

    /// The form fields of the body, percent-decoded.
    var form: [String: String] {
        var fields: [String: String] = [:]
        for pair in bodyText.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let name = parts.first?.removingPercentEncoding else {
                continue
            }
            fields[name] = parts.count > 1 ? (parts[1].removingPercentEncoding ?? "") : ""
        }
        return fields
    }

    /// The bearer token of the `Authorization` header, if any.
    var bearer: String? {
        guard let value = header("Authorization"), value.hasPrefix("Bearer ") else {
            return nil
        }
        return String(value.dropFirst("Bearer ".count))
    }

    /// A header by case-insensitive name.
    func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}

/// What the stub server answers with.
enum StubResponse: Sendable {
    /// An HTTP response whose body is delivered in the given pieces.
    case http(status: Int, headers: [String: String] = [:], chunks: [Data])
    /// A redirect, announced to the session the way the HTTP loader announces one.
    case redirect(status: Int, location: String)
    /// No response: the load fails with a URL loading error.
    case failure(URLError.Code)

    /// A JSON response.
    static func json(_ status: Int, _ body: String, headers: [String: String] = [:]) -> Self {
        var all = headers
        all["Content-Type"] = "application/json"
        return .http(status: status, headers: all, chunks: [Data(body.utf8)])
    }
}

/// Answers requests from a handler registered per host.
///
/// A test double, kept in the test target. It exists to reach conditions a real server does not
/// produce on demand: a timeout, a dropped connection, a 401 at a chosen moment, a refused
/// refresh, a rate limit, a body split at a chosen byte. It replaces only the wire. Everything
/// above it is the live code: `URLSessionTransport` builds the real ephemeral `URLSession` and
/// this class is installed through `URLSessionConfiguration.protocolClasses`, the supported
/// extension point. The live suite (`DravrAPILiveTests`) runs the same code against a real server.
final class StubURLProtocol: URLProtocol {
    typealias Handler = @Sendable (RecordedRequest) -> StubResponse

    private static let handlers = Mutex<[String: Handler]>([:])

    static func register(host: String, handler: @escaping Handler) {
        handlers.withLock { $0[host] = handler }
    }

    static func unregister(host: String) {
        handlers.withLock { $0[host] = nil }
    }

    private static func handler(for request: URLRequest) -> Handler? {
        guard let host = request.url?.host else {
            return nil
        }
        return handlers.withLock { $0[host] }
    }

    override static func canInit(with request: URLRequest) -> Bool {
        handler(for: request) != nil
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.handler(for: request), let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let recorded = RecordedRequest(
            method: request.httpMethod ?? "GET",
            path: url.path,
            query: url.query(percentEncoded: true),
            headers: request.allHTTPHeaderFields ?? [:],
            body: Self.body(of: request),
            timeout: request.timeoutInterval
        )
        switch handler(recorded) {
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .redirect(let status, let location):
            guard let target = URL(string: location),
                let response = HTTPURLResponse(
                    url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Location": location])
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            // The HTTP loader asks the session whether to follow, and delivers the redirect
            // itself as the response when the answer is no. A session that follows instead
            // abandons this load and requests the target.
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: target), redirectResponse: response)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        case .http(let status, let headers, let chunks):
            guard
                let response = HTTPURLResponse(
                    url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
            else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            for chunk in chunks {
                client?.urlProtocol(self, didLoad: chunk)
            }
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}

    /// URLSession hands a custom protocol the body as a stream, never as `httpBody`.
    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return Data()
        }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let capacity = 4096
        var buffer = [UInt8](repeating: 0, count: capacity)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: capacity)
            guard read > 0 else {
                break
            }
            data.append(buffer, count: read)
        }
        return data
    }
}

/// A configuration source for one stub host.
private struct StubConfigurationSource: ConfigurationSource {
    let baseURL: String

    func string(forKey key: ConfigurationKey) -> String? {
        switch key {
        case .environment: "deployed"
        case .apiBaseURL: baseURL
        // The server's configuration only: the push identity is the app's.
        case .apnsEnvironment, .bundleIdentifier: nil
        }
    }
}

/// The requests a stub server received, shared between the server and its handler.
private final class RequestLog: Sendable {
    private let received = Mutex<[RecordedRequest]>([])

    var all: [RecordedRequest] {
        received.withLock { $0 }
    }

    func append(_ request: RecordedRequest) {
        received.withLock { $0.append(request) }
    }
}

/// One test's server: a unique host, the handler that answers for it, and what it received.
final class StubServer: Sendable {
    let host: String
    let baseURL: String
    private let log = RequestLog()

    /// Starts answering for a fresh host with `handler`.
    init(_ handler: @escaping @Sendable (RecordedRequest) -> StubResponse) {
        let host = "stub-\(UUID().uuidString.lowercased()).test"
        self.host = host
        self.baseURL = "https://\(host)"
        StubURLProtocol.register(host: host) { [log] request in
            log.append(request)
            return handler(request)
        }
    }

    deinit {
        StubURLProtocol.unregister(host: host)
    }

    /// Every request received so far, in order.
    var requests: [RecordedRequest] {
        log.all
    }

    /// The requests received for `path`.
    func requests(to path: String) -> [RecordedRequest] {
        requests.filter { $0.path == path }
    }

    /// The validated configuration pointing at this server.
    func configuration() throws -> AppConfiguration {
        try AppConfiguration(source: StubConfigurationSource(baseURL: baseURL))
    }

    /// The live transport, routed to this server.
    var transport: URLSessionTransport {
        URLSessionTransport(protocolClasses: [StubURLProtocol.self])
    }

    /// A client on the live transport, or on `transport` when a test wraps the live one.
    func client(
        locale: ClientLocale = ClientLocale(preferredLanguages: ["fr-CA", "en"], appLanguage: "fr"),
        transport: (any HTTPTransport)? = nil
    ) throws -> APIClient {
        APIClient(configuration: try configuration(), locale: locale, transport: transport ?? self.transport)
    }
}
