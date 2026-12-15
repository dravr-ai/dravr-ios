// ABOUTME: Whether the product shows the notice period's accept prompt: owed but not yet refused, and not dismissed this check.
// ABOUTME: A dismissal lasts until the next session check, so the prompt comes back while the acceptance is still owed.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// The prompt offered during a notice period, when new Terms or Privacy Policy versions are owed
/// but do not refuse the account yet.
///
/// The product stays usable under it, and the person may close it. Closing it lasts until the
/// next session check (`SessionModel.sessionChecks`: the launch's, then one per return to the
/// foreground); while the acceptance is still owed, that check brings it back. Once the notice
/// period ends the server reports the account as blocking, and ``AccountGate/legal(_:_:)``
/// replaces the product with the accept screen instead.
///
/// ``RootSheets`` holds one and presents the prompt before any sheet the shell asks for:
///
/// ```swift
/// var notice = LegalNotice()
/// let due = notice.due(for: user, check: session.sessionChecks)
/// notice.dismiss(at: session.sessionChecks)   // closed: back at the next check
/// ```
public struct LegalNotice: Equatable, Sendable {
    /// The session check the person closed the prompt at, if they did.
    private var dismissedAtCheck: Int?

    /// Creates the state of a prompt nobody has closed.
    public init() {}

    /// The status to offer `user` at session check `check`, or `nil` when there is nothing to
    /// offer: no acceptance owed, one that already refuses the account (the gate's case), or a
    /// prompt closed at this same check. The status says what to accept and why it is asked.
    public func due(for user: UserInfo, check: Int) -> LegalStatus? {
        guard let legal = user.legal, legal.isNoticeDue, dismissedAtCheck != check else {
            return nil
        }
        return legal
    }

    /// Closes the prompt until the session check after `check`.
    public mutating func dismiss(at check: Int) {
        dismissedAtCheck = check
    }
}
