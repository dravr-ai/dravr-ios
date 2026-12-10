// ABOUTME: A URLProtocol that answers from memory, so the account routes run through the live URLSession transport.
// ABOUTME: Each test owns one host; its handler answers every request, and every request is recorded.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrFoundation
import Foundation
import Synchronization

/// A request as the stub received it.
struct RecordedRequest: Sendable {
    let method: String
    let path: String
    let query: [String: String]
    let headers: [String: String]
    let body: Data
    /// How long the request may stay idle, as the transport sent it.
    let timeout: TimeInterval

    /// `METHOD /path`, the key the handlers answer on.
    var route: String {
        "\(method) \(path)"
    }

    /// The body as a JSON object, or `nil` when it is not one.
    var jsonBody: [String: Any]? {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
    }

    /// A header by case-insensitive name.
    func header(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }
}

/// What the stub answers with.
struct StubResponse: Sendable {
    let status: Int
    let body: Data

    /// A response carrying a captured body.
    static func capture(_ status: Int, _ fixture: Fixture) throws -> Self {
        Self(status: status, body: try fixture.data())
    }

    /// A response with no body, for a route whose answer the test does not read.
    static func status(_ status: Int) -> Self {
        Self(status: status, body: Data())
    }
}

/// Answers requests from a handler registered per host.
///
/// A test double, kept in the test target. It exists because the server's answers for a chosen
/// account (a pending one, one whose session check is refused) cannot be produced on demand, and
/// because the local stack is not running when `swift test` runs. It replaces only the wire:
/// `URLSessionTransport` builds the real `URLSession`, and this class is installed through
/// `URLSessionConfiguration.protocolClasses`, the supported extension point. Its bodies are the
/// responses captured from a live server (`Fixtures/`).
final class StubURLProtocol: URLProtocol {
    typealias Handler = @Sendable (RecordedRequest) -> StubResponse

    private static let handlers = Mutex<[String: Handler]>([:])

    static func register(host: String, handler: @escaping Handler) {
        handlers.withLock { $0[host] = handler }
    }

    static func unregister(host: String) {
        handlers.withLock { $0[host] = nil }
    }

    override static func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host() else {
            return false
        }
        return handlers.withLock { $0[host] != nil }
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let host = url.host(),
            let handler = Self.handlers.withLock({ $0[host] })
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var query: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            query[item.name] = item.value ?? ""
        }
        let recorded = RecordedRequest(
            method: request.httpMethod ?? "GET", path: url.path(), query: query,
            headers: request.allHTTPHeaderFields ?? [:], body: Self.body(of: request),
            timeout: request.timeoutInterval)
        let answer = handler(recorded)
        guard
            let response = HTTPURLResponse(
                url: url, statusCode: answer.status, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/json"])
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: answer.body)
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

/// One test's server: a unique host, its handler, and what it received.
final class StubServer: Sendable {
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

    /// The routes received so far, as `METHOD /path`, in order.
    var routes: [String] {
        requests.map(\.route)
    }

    /// A client on the live transport, routed to this server. `wrap` puts a test double around
    /// that transport when a test has to change when an answer arrives.
    func client(wrap: (URLSessionTransport) -> any HTTPTransport = { $0 }) throws -> APIClient {
        APIClient(
            configuration: try AppConfiguration(source: StubConfiguration(baseURL: "https://\(host)")),
            locale: ClientLocale(preferredLanguages: ["en"], appLanguage: "en"),
            transport: wrap(URLSessionTransport(protocolClasses: [StubURLProtocol.self])))
    }
}

/// A configuration source naming one stub host.
private struct StubConfiguration: ConfigurationSource {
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
