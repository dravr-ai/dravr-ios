// ABOUTME: Sends one APIRequest to the configured server and returns a decoded-on-demand response.
// ABOUTME: Stateless: the caller supplies the access token; SessionManager adds refresh and retry.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrFoundation
public import Foundation

/// A successful response.
public struct APIResponse: Equatable, Sendable {
    /// The 2xx status.
    public let status: Int
    /// The body.
    public let data: Data
    /// The server's id for the request.
    public let requestID: String?
    /// The answer's `ETag`, to send back as ``APIRequest/ifNoneMatch``; `nil` when the route sends none.
    public let entityTag: String?

    /// Whether the server said the answer the caller holds is still current: a `304` to a request
    /// that sent ``APIRequest/ifNoneMatch``. The body is empty then.
    public var isNotModified: Bool {
        status == HTTPStatus.notModified
    }

    /// Decodes the body as `type` with the wire's coding rules.
    ///
    /// - Throws: ``APIError/decoding(type:requestID:)`` when the body is not a `type`.
    public func decode<Value: Decodable>(_ type: Value.Type) throws(APIError) -> Value {
        do {
            return try WireCoding.makeDecoder().decode(type, from: data)
        } catch {
            throw .decoding(type: String(describing: type), requestID: requestID)
        }
    }
}

/// A successful response whose body is read as it arrives.
public struct APIStream: Sendable {
    /// The 2xx status.
    public let status: Int
    /// The server's id for the request.
    public let requestID: String?
    /// The body bytes.
    public let bytes: URLSession.AsyncBytes

    /// The body as Server-Sent Events, or as one document when the server answered without
    /// streaming. See ``EventStreamBody``.
    public var body: EventStreamBody<URLSession.AsyncBytes> {
        EventStreamBody(bytes)
    }
}

/// The API layer's entry point for one request.
///
/// DravrAPI is the network layer. It depends on DravrFoundation (configuration, logging) and is
/// used by the feature packages and the app target. `APIClient` knows the server and the headers;
/// it holds no session. Calls that need the signed-in person go through ``SessionManager``, which
/// owns the tokens and wraps this client with refresh and retry.
public struct APIClient: Sendable {
    /// The server this client talks to.
    public let configuration: AppConfiguration
    /// The language preferences sent with each request.
    public let locale: ClientLocale
    private let transport: any HTTPTransport

    /// Creates a client.
    public init(configuration: AppConfiguration, locale: ClientLocale, transport: any HTTPTransport) {
        self.configuration = configuration
        self.locale = locale
        self.transport = transport
    }

    /// Sends `request` and reads its whole body.
    ///
    /// - Parameters:
    ///   - request: what to send.
    ///   - accessToken: the bearer token, or `nil` for a public route.
    /// - Returns: the 2xx response.
    /// - Throws: ``APIError`` for a transport failure or any status outside 2xx.
    public func send(_ request: APIRequest, accessToken: String?) async throws(APIError) -> APIResponse {
        let urlRequest = try urlRequest(for: request, accessToken: accessToken)
        let (data, response) = try await perform(urlRequest) { request throws(TransportError) in
            try await transport.data(for: request)
        }
        let isRevalidated = response.statusCode == HTTPStatus.notModified && request.ifNoneMatch != nil
        guard HTTPStatus.success.contains(response.statusCode) || isRevalidated else {
            throw ResponseInterpreter.failure(response: response, body: data)
        }
        return APIResponse(
            status: response.statusCode, data: data, requestID: ResponseInterpreter.requestID(of: response),
            entityTag: response.value(forHTTPHeaderField: HTTPHeader.entityTag))
    }

    /// Sends `request` and hands back its body as a byte stream.
    ///
    /// An error status is read to its end and thrown, exactly as ``send(_:accessToken:)`` does.
    ///
    /// - Parameters:
    ///   - request: what to send.
    ///   - accessToken: the bearer token, or `nil` for a public route.
    /// - Returns: the 2xx response, its body unread.
    /// - Throws: ``APIError`` for a transport failure or any status outside 2xx.
    public func open(_ request: APIRequest, accessToken: String?) async throws(APIError) -> APIStream {
        let urlRequest = try urlRequest(for: request, accessToken: accessToken)
        let (bytes, response) = try await perform(urlRequest) { request throws(TransportError) in
            try await transport.bytes(for: request)
        }
        guard HTTPStatus.success.contains(response.statusCode) else {
            throw ResponseInterpreter.failure(response: response, body: await Self.collect(bytes))
        }
        return APIStream(
            status: response.statusCode, requestID: ResponseInterpreter.requestID(of: response), bytes: bytes)
    }

    private func urlRequest(for request: APIRequest, accessToken: String?) throws(APIError) -> URLRequest {
        guard
            let urlRequest = RequestBuilder.urlRequest(
                for: request, baseURL: configuration.baseURL, locale: locale, accessToken: accessToken)
        else {
            throw .invalidRequest(path: request.path)
        }
        return urlRequest
    }

    /// Runs one exchange and logs how it ended.
    private func perform<Body>(
        _ urlRequest: URLRequest,
        exchange: (URLRequest) async throws(TransportError) -> (Body, HTTPURLResponse)
    ) async throws(APIError) -> (Body, HTTPURLResponse) {
        let method = urlRequest.httpMethod ?? HTTPMethod.get.rawValue
        // `urlRequest(for:accessToken:)` always sets the URL; the base URL stands in if
        // Foundation ever reports otherwise, so the line still names the server.
        let url = urlRequest.url ?? configuration.baseURL
        do {
            let (body, response) = try await exchange(urlRequest)
            NetworkLog.record(
                method: method, url: url, outcome: .status(response.statusCode),
                requestID: ResponseInterpreter.requestID(of: response))
            return (body, response)
        } catch {
            NetworkLog.record(method: method, url: url, outcome: .transport(error), requestID: nil)
            throw .transport(error)
        }
    }

    /// The largest error body read from a stream. An error envelope is a few hundred bytes; the
    /// cap keeps a misbehaving server from filling memory.
    private static let maximumErrorBodyBytes = 64 * 1024

    /// Reads an error body off a stream. A stream that breaks mid-body yields what arrived,
    /// which then fails to decode and is reported by status alone.
    private static func collect(_ bytes: URLSession.AsyncBytes) async -> Data {
        var data = Data()
        do {
            for try await byte in bytes {
                data.append(byte)
                if data.count >= maximumErrorBodyBytes {
                    break
                }
            }
        } catch {
            return data
        }
        return data
    }
}
