// ABOUTME: The words the sign-in service and its routes reserve: second-factor options, refusal reasons, a number match.
// ABOUTME: Named once for AccountSignInModel, as the web's sign-in names them in dravr-platform `shared-constants`.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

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
    /// How long a number match waits between two polls (`SCIOTTE_NUMBER_MATCH_REPOLL_MS`).
    static let numberMatchRepoll: Duration = .seconds(2)
    /// What a number the provider shows looks like: two or three digits.
    private static let matchNumberLengths = 2...3

    /// Whether the provider showed a number to tap, not a placeholder in its place.
    static func isMatchNumber(_ number: String) -> Bool {
        matchNumberLengths.contains(number.count) && number.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
