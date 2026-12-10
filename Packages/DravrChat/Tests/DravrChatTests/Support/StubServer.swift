// ABOUTME: A URLProtocol that answers the chat routes from captures, so LiveChatService runs on the real URLSession.
// ABOUTME: With an in-memory secure store holding a session, the live SessionManager signs every request as in the app.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrChat
import DravrFoundation
import Foundation
import Synchronization

/// A request as the stub server received it.
struct RecordedRequest: Sendable {
    let method: String
    let path: String
    let query: [String: String]
    let headers: [String: String]
    let body: Data

    /// A header by case-insensitive name.
    func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    /// The body as a JSON object of strings; empty for a body that is not one, which is what a
    /// test comparing it then reports.
    var json: [String: String] {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: String] ?? [:]
    }
}

/// What the stub server answers with: a status, a content type and a body in pieces.
struct StubResponse: Sendable {
    let status: Int
    let contentType: String
    let chunks: [Data]

    /// A JSON body, from a capture.
    static func json(_ status: Int, _ fixture: Fixture) throws -> Self {
        Self(status: status, contentType: "application/json", chunks: [try fixture.data()])
    }

    /// A JSON body built by the test.
    static func json(_ status: Int, _ body: Data) -> Self {
        Self(status: status, contentType: "application/json", chunks: [body])
    }

    /// An event-stream body from a capture, delivered in pieces of `size` bytes.
    static func eventStream(_ fixture: Fixture, chunkSize size: Int) throws -> Self {
        let data = try fixture.data()
        let chunks = stride(from: 0, to: data.count, by: size).map { data[$0..<min($0 + size, data.count)] }
        return Self(status: 200, contentType: "text/event-stream", chunks: chunks.map { Data($0) })
    }

    /// No content.
    static let noContent = Self(status: 204, contentType: "application/json", chunks: [])
}

/// Answers requests from a handler registered per host.
///
/// A test double, kept in the test target. It replaces only the wire: `URLSessionTransport`
/// builds the real `URLSession`, `SessionManager` signs the request, and this class is
/// installed through `URLSessionConfiguration.protocolClasses`, the supported extension point.
/// It exists so the chat routes can be exercised on the live code path without a server, with
/// bodies split at chosen bytes and answered from wire captures.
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
        guard let handler = Self.handler(for: request), let url = request.url,
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let query = Dictionary(
            (components.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })
        let answer = handler(
            RecordedRequest(
                method: request.httpMethod ?? "GET", path: url.path, query: query,
                headers: request.allHTTPHeaderFields ?? [:], body: Self.body(of: request)))
        guard
            let response = HTTPURLResponse(
                url: url, statusCode: answer.status, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": answer.contentType])
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for chunk in answer.chunks {
            client?.urlProtocol(self, didLoad: chunk)
        }
        client?.urlProtocolDidFinishLoading(self)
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

/// A `SecureStore` held in memory.
///
/// A test double. It keeps the tests from writing a session into the login keychain of the
/// machine that runs them. It behaves like the Keychain: a missing item reads as `nil`, a write
/// replaces, removing a missing item succeeds. DravrAPI's own tests exercise `KeychainStore`.
final class InMemorySecureStore: SecureStore, Sendable {
    private let items = Mutex<[SecureStoreKey: Data]>([:])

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

/// One test's server and the live chat service signed in against it.
final class ChatServer: Sendable {
    /// The access token the stored session holds.
    static let accessToken = "access-1"

    let host: String
    private let log = RequestLog()
    let service: LiveChatService
    /// The signed-in session the service sends through, for the other live services of a test.
    let session: SessionManager

    /// Starts answering for a fresh host with `handler`, behind a signed-in session.
    init(_ handler: @escaping @Sendable (RecordedRequest) -> StubResponse) throws {
        let host = "stub-\(UUID().uuidString.lowercased()).test"
        self.host = host
        let store = InMemorySecureStore()
        try store.set(Data(Self.accessToken.utf8), for: .accessToken)
        try store.set(Data("refresh-1".utf8), for: .refreshToken)
        let stored = try JSONSerialization.jsonObject(with: Fixture.session.data()) as? [String: Any]
        try store.set(JSONSerialization.data(withJSONObject: stored?["user"] ?? [:]), for: .user)
        let client = APIClient(
            configuration: try AppConfiguration(source: StubConfigurationSource(baseURL: "https://\(host)")),
            locale: ClientLocale(preferredLanguages: ["en"], appLanguage: "en"),
            transport: URLSessionTransport(protocolClasses: [StubURLProtocol.self]))
        let manager = SessionManager(
            client: client, store: store,
            evidence: DeviceEvidenceProvider(service: DeviceCheckAppAttest(), store: store))
        self.session = manager
        service = LiveChatService(session: manager)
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
}
