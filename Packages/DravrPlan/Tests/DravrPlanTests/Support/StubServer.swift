// ABOUTME: A URLProtocol that answers requests from memory, so the live URLSession transport and session are exercised.
// ABOUTME: Each test owns one stub host and a SessionManager signed in as the captured athlete, pointed at it.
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
    /// The body as text; empty for a request that sends none.
    let body: String

    /// A header by case-insensitive name.
    func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}

/// What the stub server answers with.
enum StubResponse: Sendable {
    /// A JSON response.
    case json(Int, String)
    /// A response with its own headers, such as the `ETag` a conditional read comes back with.
    case headed(Int, headers: [String: String], body: String)
    /// No response: the load fails with a URL loading error.
    case failure(URLError.Code)
}

/// Answers requests from a handler registered per host.
///
/// A test double, kept in the test target. It exists to reach what a real server does not
/// produce on demand: a refused span, a body that does not decode, a dropped connection. It
/// replaces only the wire. Everything above it is the live code: `URLSessionTransport` builds
/// the real ephemeral `URLSession`, `APIClient` builds the request and reads the status, and
/// `SessionManager` adds the bearer token. It is installed through
/// `URLSessionConfiguration.protocolClasses`, the supported extension point.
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
            // A body that is not UTF-8 is recorded as empty: every request the app sends is JSON.
            body: String(bytes: Self.body(of: request), encoding: .utf8) ?? ""
        )
        switch handler(recorded) {
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .json(let status, let body):
            respond(status: status, headers: [:], body: body, to: url)
        case .headed(let status, let headers, let body):
            respond(status: status, headers: headers, body: body, to: url)
        }
    }

    private func respond(status: Int, headers: [String: String], body: String, to url: URL) {
        guard
            let response = HTTPURLResponse(
                url: url, statusCode: status, httpVersion: "HTTP/1.1",
                headerFields: headers.merging(["Content-Type": "application/json"]) { given, _ in given })
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession hands a custom protocol a JSON body as a stream rather than as `httpBody`.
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

/// A `SecureStore` held in memory.
///
/// A test double. It exists so these tests start signed in without writing a token to the login
/// keychain of the machine that runs them. It behaves like the Keychain: a missing item reads as
/// `nil`, a write replaces, removing a missing item succeeds. DravrAPI's `KeychainStoreTests`
/// exercises the live `KeychainStore`.
final class InMemorySecureStore: SecureStore, Sendable {
    private let items: Mutex<[SecureStoreKey: Data]>

    init(_ items: [SecureStoreKey: Data]) {
        self.items = Mutex(items)
    }

    func data(for key: SecureStoreKey) throws(SecureStoreError) -> Data? {
        items.withLock { $0[key] }
    }

    func set(_ data: Data, for key: SecureStoreKey) throws(SecureStoreError) {
        items.withLock { $0[key] = data }
    }

    func remove(_ key: SecureStoreKey) throws(SecureStoreError) {
        items.withLock { $0[key] = nil }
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
    /// The access token the signed-in session presents.
    static let accessToken = "access-1"

    let host: String
    private let log = RequestLog()

    /// Starts answering for a fresh host with `handler`.
    init(_ handler: @escaping @Sendable (RecordedRequest) -> StubResponse) {
        let host = "stub-\(UUID().uuidString.lowercased()).test"
        self.host = host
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

    /// A session that is signed in as the captured athlete, on the live transport routed to this
    /// server.
    func signedInSession() throws -> SessionManager {
        let configuration = try AppConfiguration(source: StubConfigurationSource(baseURL: "https://\(host)"))
        let client = APIClient(
            configuration: configuration,
            locale: ClientLocale(preferredLanguages: ["fr-CA", "en"], appLanguage: "fr"),
            transport: URLSessionTransport(protocolClasses: [StubURLProtocol.self]))
        let store = InMemorySecureStore([
            .accessToken: Data(Self.accessToken.utf8),
            .refreshToken: Data("refresh-1".utf8),
            .user: Data(try Fixture.capture("athlete.user").utf8),
        ])
        return SessionManager(
            client: client, store: store,
            evidence: DeviceEvidenceProvider(service: DeviceCheckAppAttest(), store: store))
    }
}
