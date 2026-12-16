// ABOUTME: The words the sign-in service and its routes reserve: second-factor options, refusal reasons, a number match.
// ABOUTME: Named once for AccountSignInModel, as the web's sign-in names them in dravr-platform `shared-constants`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI

/// What the server's sign-in steps reserve, by the names the web's sign-in sends and reads.
enum SignInServiceTerms {
    /// The second-factor option ids the sign-in service reserves.
    enum Option {
        /// Asks again whether a number match moved on.
        static let poll = "poll"
        /// Leaves a number match for the provider's other methods (`SCIOTTE_ANOTHER_WAY_OPTION`).
        static let anotherWay = "another_way"
        /// Approve on the phone, which the provider waits for before answering.
        static let phoneApproval = "app"
    }

    /// `details.reason` of a step whose sign-in lapsed (`LOGIN_FLOW_EXPIRED_REASON`).
    static let expiredReason = "login_flow_expired"
    /// `details.reason` of a step a cancel stopped (`LOGIN_CANCELLED`).
    static let cancelledReason = "login_cancelled"
    /// `details.reason` of a session handed over without the provider's "Remember Me" cookie
    /// (``BrowserSignIn/rememberCookie``): it would end within hours, so the server keeps none.
    static let notRememberedReason = "sign_in_not_remembered"
    /// `details.reason` of the `409` a step gets while another step runs on the same sign-in
    /// (`SCIOTTE_STEP_IN_PROGRESS`): nothing failed, and the same step can be sent again shortly.
    static let stepInProgressReason = "sign_in_step_in_progress"
    /// How long a number match waits between two polls (`SCIOTTE_NUMBER_MATCH_REPOLL_MS`), and a
    /// step that lost its answer waits before it looks again.
    static let numberMatchRepoll: Duration = .seconds(2)
    /// How long a sign-in keeps looking again after a step that waits on the phone lost its answer,
    /// counted from the first loss (`SCIOTTE_RESUME_WINDOW_MS`). Longer than the longest step the
    /// server holds, so the look after it reads how that step ended.
    static let resumeWindow: Duration = .seconds(360)
    /// The statuses of a hop in front of the API that gave up waiting for the step's answer.
    private static let gatewayGaveUp: Set<Int> = [502, 504]
    /// What a number the provider shows looks like: two or three digits.
    private static let matchNumberLengths = 2...3

    /// Whether a step that waits on the person's phone, or the hand-over of the provider's page,
    /// lost its answer rather than failed: the request never got one (the phone drops it when the
    /// person leaves the app to answer the prompt), a hop in front of the API gave up waiting, or
    /// the server said another step still runs on the sign-in. The step may still be running, or have ended, on the server; the
    /// sign-in looks again to find out. A cancelled request is not a loss: whoever cancelled it
    /// is gone. Mirrors the web's `signInAnswerLost`.
    static func answerLost(_ error: AccountError) -> Bool {
        guard let error = error.apiError else {
            return false
        }
        if error.serverReason == stepInProgressReason {
            return true
        }
        if let status = error.status {
            return gatewayGaveUp.contains(status)
        }
        guard case .transport(let failure) = error else {
            return false
        }
        switch failure {
        case .offline, .timedOut, .connection:
            return true
        case .cancelled, .invalidResponse:
            return false
        }
    }

    /// Whether the provider showed a number to tap, not a placeholder in its place.
    static func isMatchNumber(_ number: String) -> Bool {
        matchNumberLengths.contains(number.count) && number.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
