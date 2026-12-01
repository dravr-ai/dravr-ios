// ABOUTME: A loopback HTTP/1.1 server the UI tests run inside their own runner, answering the app as a scripted Pierre.
// ABOUTME: Network framework's structured listener, one request per connection; event streams are written frame by frame.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import Network
import Synchronization

/// A request as the scripted server read it off the socket.
struct ServedRequest: Sendable {
    let method: String
    let path: String
    let query: [String: String]
    let body: Data
    /// The request's headers, by lower-cased name.
    let headers: [String: String]

    /// The body as UTF-8 text, or empty when it is not.
    var text: String {
        String(bytes: body, encoding: .utf8) ?? ""
    }

    /// The body as a JSON object, or empty when it is not one: a route reading a field it does
    /// not find answers as if the field were absent, which the test then reports.
    var json: [String: Any] {
        (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
    }
}

/// One frame of an event stream, or a pause the test controls.
enum StreamStep: Sendable {
    /// Writes an event frame: `event: <name>` and its JSON `data` line.
    case frame(event: String, data: String)
    /// Waits this long before the next step.
    case pause(Duration)
    /// Waits until the test opens the gate.
    case gate(Gate)
}

/// What the scripted server answers.
enum ServedResponse: Sendable {
    /// A JSON body with a status.
    case json(Int, Data)
    /// A 200 JSON body held by an entity tag, which a later request sends back as `If-None-Match`.
    case tagged(Data, etag: String)
    /// `304 Not Modified`: the entity tag the request sent is still current.
    case notModified(etag: String)
    /// A redirect to `location`.
    case redirect(String)
    /// No content.
    case noContent
    /// An event stream, written step by step and closed after its last step.
    case eventStream([StreamStep])
    /// An HTML page with a status: the hosted sign-in page as the server serves it.
    case html(Int, Data)
    /// No answer at all: the connection is closed as a network that drops it would, which the
    /// app reads as being offline.
    case drop
}

/// A one-shot latch the test opens to let a scripted stream go on.
final class Gate: Sendable {
    private let stream: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        (stream, continuation) = AsyncStream<Void>.makeStream()
    }

    /// Lets every step waiting on the gate go on.
    func open() {
        continuation.finish()
    }

    /// Returns once the gate is open.
    func wait() async {
        for await _ in stream {}
    }
}

/// The loopback server.
///
/// A test double, kept in the UI test target. CI runs no Dravr server, and the screens behind
/// sign-in show only what the server answers. A thread's end-to-end behaviour also turns on what
/// the server streams and when: a reply held before its first frame, a reply streaming while the
/// reader has scrolled back, a turn that fails; a local Pierre answers a turn only through a paid
/// LLM tier and decides its own timing. So the runner answers the app itself on the wire the
/// app's live `URLSession` transport reads, with bodies of the server's own shapes: the routers
/// (``ScriptedPierre``, ``ScriptedAccount``) mirror captured server bodies.
final class ScriptedServer: Sendable {
    typealias Router = @Sendable (ServedRequest) async -> ServedResponse

    /// The largest read taken off the socket at once.
    private static let readSize = 65_536
    private static let headerEnd = Data("\r\n\r\n".utf8)

    /// Where the listener stands, as its state updates report it.
    private enum Listening {
        case starting
        case ready
        case failed(String)
    }

    /// The listener's state, shared with its update handler and its task.
    private final class ListeningBox: Sendable {
        let state = Mutex(Listening.starting)

        func set(_ value: Listening) {
            state.withLock { $0 = value }
        }

        var current: Listening {
            state.withLock { $0 }
        }
    }

    private let task: Task<Void, any Error>
    private let listening = ListeningBox()

    /// Starts listening on `127.0.0.1:port` and answers every request through `router`. Tests
    /// use ``start(port:timeout:router:)``, which waits until it listens.
    private init(port: UInt16, router: @escaping Router) throws {
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
            throw ScriptedServerError.invalidPort(port)
        }
        let listening = listening
        let listener = try NetworkListener(
            using: .parameters { TCP() }
                .localEndpoint(.hostPort(host: "127.0.0.1", port: endpointPort))
                .localEndpointReuseAllowed(true)
        )
        .onStateUpdate { _, state in
            switch state {
            case .ready: listening.set(.ready)
            case .failed(let error), .waiting(let error): listening.set(.failed("\(error)"))
            case .setup, .cancelled: break
            @unknown default: break
            }
        }
        task = Task {
            do {
                try await listener.run { connection in
                    guard let request = try await Self.read(connection) else {
                        return
                    }
                    try await Self.write(await router(request), to: connection)
                }
            } catch {
                listening.set(.failed("\(error)"))
                throw error
            }
        }
    }

    /// Waits on the run loop until the listener accepts connections, and throws when it could not
    /// bind its port, so a test never launches the app against a server that is not there.
    ///
    /// - Throws: ``ScriptedServerError/notListening(_:)`` with the listener's error, or after `timeout`.
    private func waitUntilListening(timeout: TimeInterval) throws {
        let deadline = Date.now.addingTimeInterval(timeout)
        while Date.now < deadline {
            switch listening.current {
            case .ready:
                return
            case .failed(let reason):
                throw ScriptedServerError.notListening(reason)
            case .starting:
                RunLoop.current.run(until: .now.addingTimeInterval(Self.pollInterval))
            }
        }
        throw ScriptedServerError.notListening("not ready after \(timeout) s")
    }

    /// Starts a server on `port` and waits until it listens. The listener of the previous test
    /// lets go of the port a moment after it is stopped, and a bind in that moment is refused
    /// (`EADDRINUSE`), so a refused start is tried again until `timeout`.
    ///
    /// - Throws: the last ``ScriptedServerError`` once `timeout` has passed.
    static func start(port: UInt16, timeout: TimeInterval, router: @escaping Router) throws -> ScriptedServer {
        let deadline = Date.now.addingTimeInterval(timeout)
        while true {
            let server = try ScriptedServer(port: port, router: router)
            do {
                try server.waitUntilListening(timeout: max(deadline.timeIntervalSinceNow, pollInterval))
                return server
            } catch {
                server.stop()
                guard Date.now < deadline else {
                    throw error
                }
                RunLoop.current.run(until: .now.addingTimeInterval(retryInterval))
            }
        }
    }

    /// How long a refused start waits before it binds again.
    private static let retryInterval: TimeInterval = 0.25

    /// How often ``waitUntilListening(timeout:)`` looks at the listener's state.
    private static let pollInterval: TimeInterval = 0.05

    /// Stops listening; a connection still open is cancelled with it.
    func stop() {
        task.cancel()
    }

    private static func read(_ connection: NetworkConnection<TCP>) async throws -> ServedRequest? {
        var buffer = Data()
        while buffer.range(of: headerEnd) == nil {
            let chunk = try await connection.receive(atLeast: 1, atMost: readSize).content
            guard !chunk.isEmpty else {
                return nil
            }
            buffer.append(chunk)
        }
        guard let split = buffer.range(of: headerEnd),
            let head = String(data: buffer[..<split.lowerBound], encoding: .utf8)
        else {
            return nil
        }
        var body = Data(buffer[split.upperBound...])
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.first?.split(separator: " ") ?? []
        guard requestLine.count >= 2 else {
            return nil
        }
        let length =
            lines.dropFirst().compactMap { line -> Int? in
                let parts = line.split(separator: ":", maxSplits: 1)
                guard parts.count == 2, parts[0].lowercased() == "content-length" else {
                    return nil
                }
                return Int(parts[1].trimmingCharacters(in: .whitespaces))
            }.first ?? 0
        while body.count < length {
            let chunk = try await connection.receive(atLeast: 1, atMost: readSize).content
            guard !chunk.isEmpty else {
                return nil
            }
            body.append(chunk)
        }
        let headers = Dictionary(
            lines.dropFirst().compactMap { line -> (String, String)? in
                let parts = line.split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else {
                    return nil
                }
                return (parts[0].lowercased(), parts[1].trimmingCharacters(in: .whitespaces))
            }, uniquingKeysWith: { _, last in last })
        let components = URLComponents(string: String(requestLine[1]))
        let query = Dictionary(
            (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })
        return ServedRequest(
            method: String(requestLine[0]), path: components?.path ?? "", query: query, body: body, headers: headers)
    }

    private static func write(_ response: ServedResponse, to connection: NetworkConnection<TCP>) async throws {
        switch response {
        case .json(let status, let body):
            try await connection.send(
                head(status: status, headers: ["Content-Type": "application/json", "Content-Length": "\(body.count)"])
                    + body)
        case .tagged(let body, let etag):
            try await connection.send(
                head(
                    status: 200,
                    headers: ["Content-Type": "application/json", "Content-Length": "\(body.count)", "ETag": etag])
                    + body)
        case .notModified(let etag):
            try await connection.send(head(status: 304, headers: ["ETag": etag, "Content-Length": "0"]))
        case .redirect(let location):
            try await connection.send(head(status: 302, headers: ["Location": location, "Content-Length": "0"]))
        case .noContent:
            try await connection.send(head(status: 204, headers: [:]))
        case .html(let status, let body):
            try await connection.send(
                head(
                    status: status,
                    headers: ["Content-Type": "text/html; charset=utf-8", "Content-Length": "\(body.count)"])
                    + body)
        case .drop:
            break
        case .eventStream(let steps):
            try await writeStream(steps, to: connection)
        }
        try await connection.send(Data(), endOfStream: true)
    }

    private static func writeStream(_ steps: [StreamStep], to connection: NetworkConnection<TCP>) async throws {
        try await connection.send(
            head(status: 200, headers: ["Content-Type": "text/event-stream", "Cache-Control": "no-cache"]))
        for step in steps {
            switch step {
            case .frame(let event, let data):
                try await connection.send(Data("event: \(event)\ndata: \(data)\n\n".utf8))
            case .pause(let duration):
                try await Task.sleep(for: duration)
            case .gate(let gate):
                await gate.wait()
            }
        }
    }

    private static func head(status: Int, headers: [String: String]) -> Data {
        var lines = ["HTTP/1.1 \(status) \(HTTPURLResponse.localizedString(forStatusCode: status))"]
        lines += headers.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
        lines.append("Connection: close")
        return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
    }
}

/// Where the app under test calls: the server address it was built with, which the UI test
/// bundle's Info.plist carries from the same `DRAVR_API_BASE_URL` setting.
struct ScriptedAddress: Sendable {
    /// The local Pierre server's port (AGENTS.md): never taken by anything else.
    static let pierrePort: UInt16 = 8081
    private static let infoKey = "DravrAPIBaseURL"

    /// The address as the app is configured with it, which is also its OAuth issuer.
    let baseURL: String
    /// The loopback port the scripted server listens on.
    let port: UInt16

    /// Reads the address from `bundle`'s Info.plist.
    ///
    /// - Throws: ``ScriptedServerError/noAddress(_:)`` when it is not a loopback `http` address
    ///   with a port, ``ScriptedServerError/reservedPort`` when the port is the local Pierre server's.
    init(bundle: Bundle) throws(ScriptedServerError) {
        let value = bundle.object(forInfoDictionaryKey: Self.infoKey) as? String ?? ""
        guard let components = URLComponents(string: value), components.scheme == "http",
            components.host == "127.0.0.1", let port = components.port, let port16 = UInt16(exactly: port)
        else {
            throw .noAddress(value)
        }
        guard port16 != Self.pierrePort else {
            throw .reservedPort
        }
        var trimmed = value
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        baseURL = trimmed
        self.port = port16
    }
}

/// Why the scripted server could not start.
enum ScriptedServerError: Error, Equatable, CustomStringConvertible {
    /// The test bundle carries no usable server address.
    case noAddress(String)
    /// The app under test was built against the local Pierre server's port.
    case reservedPort
    /// The port is not one a listener can bind.
    case invalidPort(UInt16)
    /// The listener did not start accepting connections, and why.
    case notListening(String)

    var description: String {
        switch self {
        case .noAddress(let value):
            "the test bundle's DravrAPIBaseURL is not a loopback http address with a port: \(value)"
        case .reservedPort:
            "the app under test talks to 127.0.0.1:\(ScriptedAddress.pierrePort), the local Pierre server's port: "
                + "build it with DRAVR_API_BASE_URL on another loopback port, as scripts/ci/pre-push-validate.sh does"
        case .invalidPort(let port):
            "port \(port) cannot be bound"
        case .notListening(let reason):
            "the scripted server could not listen: \(reason)"
        }
    }
}
