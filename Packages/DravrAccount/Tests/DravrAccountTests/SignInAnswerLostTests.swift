// ABOUTME: Tests which failures of a step that waits on the phone are a lost answer, and which are a refusal.
// ABOUTME: The cases are the web's `signInAnswerLost` in dravr-platform's apiError.test.ts, each one both ways.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

/// A refusal in the API's envelope at `status`, with `reason` as its `details.reason`.
private func refused(_ status: Int, _ code: ServerErrorCode, reason: String? = nil) -> AccountError {
    .api(.server(ServerError(status: status, code: code, message: "refused", reason: reason)))
}

@Suite("Sign-in: a lost answer")
struct SignInAnswerLostTests {
    @Test(
        "a step that never got an answer, a gateway that gave up, or a step still running is a lost answer",
        arguments: [
            refused(409, .resourceLocked, reason: SignInServiceTerms.stepInProgressReason),
            AccountError.api(.unexpectedStatus(status: 502, requestID: nil, retryAfter: nil)),
            AccountError.api(.unexpectedStatus(status: 504, requestID: nil, retryAfter: nil)),
            refused(502, .externalServiceError),
            AccountError.api(.transport(.offline)),
            AccountError.api(.transport(.timedOut)),
            AccountError.api(.transport(.connection(.networkConnectionLost))),
            AccountError.api(.transport(.connection(.cannotConnectToHost))),
        ])
    func lost(error: AccountError) {
        #expect(SignInServiceTerms.answerLost(error))
    }

    @Test(
        "a refusal the server gave, a request this app cancelled or never sent is not a lost answer",
        arguments: [
            refused(400, .invalidInput, reason: SignInServiceTerms.expiredReason),
            refused(409, .resourceLocked, reason: SignInServiceTerms.cancelledReason),
            refused(409, .resourceLocked),
            refused(500, .internalError),
            refused(503, .resourceUnavailable, reason: SignInServiceTerms.stepInProgressReason.uppercased()),
            AccountError.api(.unexpectedStatus(status: 500, requestID: nil, retryAfter: nil)),
            AccountError.api(.unexpectedStatus(status: 503, requestID: nil, retryAfter: nil)),
            AccountError.api(.transport(.cancelled)),
            AccountError.api(.transport(.invalidResponse)),
            AccountError.api(.decoding(type: "AccountSignInStep", requestID: nil)),
            AccountError.api(.signedOut),
            AccountError.notSent(.pending),
        ])
    func notLost(error: AccountError) {
        #expect(!SignInServiceTerms.answerLost(error))
    }
}
