// ABOUTME: The network boundary: one protocol that sends a request and returns a body or a byte stream.
// ABOUTME: TransportError names why no HTTP response arrived, without carrying the URL or a header.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation

/// Sends HTTP requests. The only way DravrAPI reaches the network.
///
/// The live conformance is ``URLSessionTransport``. Everything above it (``APIClient``,
/// ``SessionManager``) receives a transport in its initializer.
public protocol HTTPTransport: Sendable {
    /// Sends `request` and returns the whole response body.
    ///
    /// - Throws: ``TransportError`` when no HTTP response arrived. An HTTP error status is a
    ///   response, not a thrown error.
    func data(for request: URLRequest) async throws(TransportError) -> (Data, HTTPURLResponse)

    /// Sends `request` and returns the response body as it arrives.
    ///
    /// - Throws: ``TransportError`` when no HTTP response arrived.
    func bytes(for request: URLRequest) async throws(TransportError) -> (URLSession.AsyncBytes, HTTPURLResponse)
}

/// Why a request produced no HTTP response.
///
/// None of these ends a session: the server never saw, or never answered, the request.
public enum TransportError: Error, Equatable, Sendable {
    /// The device has no usable network connection.
    case offline
    /// The server did not answer in time.
    case timedOut
    /// The calling task was cancelled.
    case cancelled
    /// The connection failed for the given URL loading reason (DNS, TLS, refused connection).
    case connection(URLError.Code)
    /// The response was not an HTTP response.
    case invalidResponse

    /// Classifies an error thrown by `URLSession`.
    init(_ error: any Error) {
        if error is CancellationError {
            self = .cancelled
            return
        }
        guard let urlError = error as? URLError else {
            self = .connection(.unknown)
            return
        }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            self = .offline
        case .timedOut:
            self = .timedOut
        case .cancelled:
            self = .cancelled
        default:
            self = .connection(urlError.code)
        }
    }
}
