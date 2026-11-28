// ABOUTME: The live HTTP transport: an ephemeral URLSession with no cookie, cache or credential storage.
// ABOUTME: Redirects are never followed, so a bearer token is only ever sent to the configured server.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// ``HTTPTransport`` on `URLSession`'s async APIs.
///
/// The session keeps nothing between requests. Cookies matter most: the server reads its
/// `auth_token` cookie before the `Authorization` header, and both `/oauth/token` and
/// `/api/auth/session` set that cookie, so a session that stored it would let a stale cookie
/// outrank the bearer token on the next request.
public struct URLSessionTransport: HTTPTransport {
    /// How long a request may wait for the next byte. A chat turn streams a keep-alive comment
    /// every 15 seconds, so an idle minute means the connection is dead.
    public static let idleTimeout: TimeInterval = 60
    /// How long one request may take in total. A coaching reply can run for minutes.
    public static let resourceTimeout: TimeInterval = 300

    private let session: URLSession

    /// Creates a transport.
    ///
    /// - Parameter protocolClasses: `URLProtocol` subclasses consulted before the system's
    ///   loaders. Empty in the app; the tests install one that answers from memory.
    public init(protocolClasses: [AnyClass] = []) {
        let configuration = Self.makeConfiguration()
        if !protocolClasses.isEmpty {
            configuration.protocolClasses = protocolClasses + (configuration.protocolClasses ?? [])
        }
        self.session = URLSession(configuration: configuration, delegate: RedirectRefuser(), delegateQueue: nil)
    }

    /// The session configuration every transport uses: ephemeral, and with every store switched
    /// off so no cookie, cached response or credential outlives a request.
    public static func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = idleTimeout
        configuration.timeoutIntervalForResource = resourceTimeout
        configuration.waitsForConnectivity = false
        return configuration
    }

    /// Sends `request` and returns the whole response body.
    public func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw TransportError.invalidResponse
            }
            return (data, http)
        } catch let error as TransportError {
            throw error
        } catch {
            throw TransportError(error)
        }
    }

    /// Sends `request` and returns the response body as it arrives.
    public func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse)
    {
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw TransportError.invalidResponse
            }
            return (bytes, http)
        } catch let error as TransportError {
            throw error
        } catch {
            throw TransportError(error)
        }
    }
}

/// Answers every redirect with "do not follow".
///
/// The API answers JSON and never redirects a client that sent a bearer token, so a 3xx is
/// returned to the caller as the response it is. Following it would replay the request, body and
/// headers included, at an address this client did not choose.
private final class RedirectRefuser: NSObject, URLSessionTaskDelegate {
    @concurrent
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
