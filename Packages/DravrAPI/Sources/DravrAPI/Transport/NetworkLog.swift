// ABOUTME: The one place network activity is logged: method, redacted URL, status and request id.
// ABOUTME: Headers and bodies are never logged, so no token, code or personal data can reach the log.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import Foundation
import OSLog

extension LogCategory {
    /// HTTP requests and their outcomes.
    static let network = Self(rawValue: "network")
    /// Sign-in, session restore, refresh and sign-out.
    static let session = Self(rawValue: "session")
}

/// Writes network log lines.
///
/// The text is built by ``line(method:url:outcome:requestID:)`` from values that cannot hold a
/// secret: the URL goes through `Redaction.url`, which drops the query where OAuth codes travel,
/// and neither a header nor a body is ever passed in. That is what lets the line be public.
enum NetworkLog {
    /// What happened to a request.
    enum Outcome: Equatable {
        case status(Int)
        case transport(TransportError)
    }

    /// What is logged in the request id's place when the server sent none.
    static let noRequestID = "-"

    /// The text of one log line.
    static func line(method: String, url: URL, outcome: Outcome, requestID: String?) -> String {
        let result =
            switch outcome {
            case .status(let status): "\(status)"
            case .transport(let error): "failed (\(error))"
            }
        return "\(method) \(Redaction.url(url)) -> \(result) request_id=\(requestID ?? noRequestID)"
    }

    /// Logs the outcome of a request: a refusal or a failure at `error`, anything else at `debug`.
    static func record(method: String, url: URL, outcome: Outcome, requestID: String?) {
        let text = line(method: method, url: url, outcome: outcome, requestID: requestID)
        let logger = Log.logger(.network)
        switch outcome {
        case .status(let status) where HTTPStatus.success.contains(status) || status == HTTPStatus.notModified:
            logger.debug("\(text, privacy: .public)")
        case .status, .transport:
            logger.error("\(text, privacy: .public)")
        }
    }
}
