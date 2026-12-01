// ABOUTME: The seeded accounts the live suite signs in with, and the live stack's mode, read from the runner's environment.
// ABOUTME: scripts/e2e/live.sh fills them from the platform's own seed constants; nothing here holds a credential.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// One seeded account of the live stack, by the part it plays in the suite.
///
/// `scripts/e2e/live.sh` reads each password from the platform worktree it runs (the setup
/// script's `user create` lines and `DEMO_USER_PASSWORD`) and hands it to the test runner as
/// `TEST_RUNNER_DRAVR_LIVE_<ROLE>_EMAIL` / `_PASSWORD`, which the runner sees without the prefix.
struct LiveAccount: Sendable {
    /// What the account is seeded with, which decides what it can prove.
    enum Role: String, Sendable {
        /// `planathlete@pierre.dev`: no thread until the app opens one, and a live season.
        case athlete = "ATHLETE"
        /// `coach-home-00@pierre.dev`: a member of a group a human coach runs.
        case coached = "COACHED"
        /// `coach-home-01@pierre.dev`: another member of a coached group, whose room and personal
        /// thread the list test opens, so COACHED keeps the one thread its turns land on.
        case member = "MEMBER"
        /// `plancoach@pierre.dev`: a coach of one squad, whose athlete shares with no source connected, and no plan.
        case rooms = "ROOMS"
        /// `mobiletest@pierre.dev`: TrainingPeaks and COROS armed to ask for their exposure notice.
        case notice = "NOTICE"
    }

    let email: String
    let password: String

    /// The account the runner was given for `role`.
    ///
    /// - Throws: ``LiveSuiteError/missingEnvironment(_:)`` naming the variable live.sh sets.
    static func of(_ role: Role) throws(LiveSuiteError) -> Self {
        let environment = ProcessInfo.processInfo.environment
        let emailKey = "DRAVR_LIVE_\(role.rawValue)_EMAIL"
        let passwordKey = "DRAVR_LIVE_\(role.rawValue)_PASSWORD"
        guard let email = environment[emailKey], !email.isEmpty else {
            throw .missingEnvironment(emailKey)
        }
        guard let password = environment[passwordKey], !password.isEmpty else {
            throw .missingEnvironment(passwordKey)
        }
        return Self(email: email, password: password)
    }

    /// Whether the stack runs a model chain (`PIERRE_LLM_CHAIN` set for live.sh), or one that
    /// refuses every turn. live.sh runs the turn tests in the first case and the failed-turn
    /// tests in the second, so each class asserts the mode it was written for.
    static var stackRunsAModel: Bool {
        ProcessInfo.processInfo.environment["DRAVR_LIVE_MODEL"] == "yes"
    }
}

/// Why the live suite cannot run as it was started.
enum LiveSuiteError: Error, CustomStringConvertible {
    /// live.sh sets this variable; the suite was started some other way.
    case missingEnvironment(String)
    /// A live request failed before an answer could be compared.
    case request(String)

    var description: String {
        switch self {
        case .missingEnvironment(let name):
            "\(name) is not set: run the live suite through scripts/e2e/live.sh, which sets it (README, \"The live suite\")"
        case .request(let reason):
            reason
        }
    }
}
