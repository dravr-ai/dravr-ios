// ABOUTME: The helpers every account route uses: the standing check, send-and-decode, a JSON body, a checked path.
// ABOUTME: A segment that could change the route (a slash, an empty id) is refused before any request.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation

/// Sends account requests through the session and reads their answers.
enum Wire {
    /// Sends `request` as the signed-in person and decodes the answer as `type`.
    ///
    /// - Throws: ``AccountError/notSent(_:)`` when `admission` refuses the account's standing,
    ///   else the request's ``AccountError/api(_:)``.
    static func read<Value: Decodable>(
        _ type: Value.Type,
        _ request: APIRequest,
        admission: RouteAdmission,
        through session: SessionManager
    ) async throws(AccountError) -> Value {
        let response = try await send(request, admission: admission, through: session)
        do {
            return try response.decode(type)
        } catch {
            throw .api(error)
        }
    }

    /// Sends `request` as the signed-in person, for a route whose answer carries nothing to read.
    ///
    /// - Throws: as ``read(_:_:admission:through:)``.
    static func perform(
        _ request: APIRequest,
        admission: RouteAdmission,
        through session: SessionManager
    ) async throws(AccountError) {
        _ = try await send(request, admission: admission, through: session)
    }

    /// Encodes `value` as a JSON request body.
    ///
    /// - Throws: ``AccountError/api(_:)`` carrying `APIError.encoding` when it cannot be.
    static func body(_ value: some Encodable) throws(AccountError) -> RequestBody {
        do {
            return try RequestBody.json(encoding: value)
        } catch {
            throw .api(error)
        }
    }

    private static func send(
        _ request: APIRequest,
        admission: RouteAdmission,
        through session: SessionManager
    ) async throws(AccountError) -> APIResponse {
        if case .signedIn(_, let standing) = await session.state, !admission.admits(standing) {
            throw .notSent(standing)
        }
        do {
            return try await session.send(request)
        } catch {
            throw .api(error)
        }
    }
}

/// Builds paths that carry an id.
enum Route {
    /// What an id on these routes is made of: a UUID, a provider or card key, a consent class.
    private static let segmentCharacters = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")

    /// Returns `prefix` + `segment` + `suffix`.
    ///
    /// - Throws: ``AccountError/api(_:)`` carrying `APIError.invalidRequest`, naming the route
    ///   and not the value, when `segment` is empty or holds a character that could redirect the
    ///   request to another route.
    static func path(_ prefix: String, _ segment: String, _ suffix: String = "") throws(AccountError) -> String {
        guard !segment.isEmpty, segment.unicodeScalars.allSatisfy(segmentCharacters.contains) else {
            throw .api(.invalidRequest(path: prefix))
        }
        return prefix + segment + suffix
    }
}
