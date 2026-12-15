// ABOUTME: The account-deletion form's rules: when the delete can be sent, and which sentence each blocker takes.
// ABOUTME: The server checks the email and the password; this only keeps a send that cannot succeed from leaving.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// What the person typed on the deletion screen.
public struct DeletionForm: Equatable, Sendable {
    /// The email typed as the confirmation.
    public var email: String
    /// The password, when the preview asks for one.
    public var password: String

    /// Creates an empty form.
    public init(email: String = "", password: String = "") {
        self.email = email
        self.password = password
    }

    /// Whether the delete can be sent against `preview`: nothing blocks it, an email is typed,
    /// and a password is typed when one is asked. Whether the email is the account's is the
    /// server's to say (`DeletionRefusal.emailMismatch`).
    public func canSubmit(against preview: AccountDeletionPreview) -> Bool {
        preview.blockers.isEmpty && !trimmedEmail.isEmpty && (!preview.requiresPassword || !password.isEmpty)
    }

    /// Whether the typed email is the account's, as `preview` names it: trimmed, and in any case,
    /// since an address's case does not change whose it is. It decides only whether the screen still
    /// says which address to type; whether the delete can be sent stays ``canSubmit(against:)``'s,
    /// and the server's.
    public func confirmsEmail(of preview: AccountDeletionPreview) -> Bool {
        trimmedEmail.caseInsensitiveCompare(preview.email) == .orderedSame
    }

    /// The email as it is sent: without the spaces a keyboard adds around it.
    public var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The password as it is sent: `nil` when the preview asks for none.
    public func passwordToSend(for preview: AccountDeletionPreview) -> String? {
        preview.requiresPassword ? password : nil
    }
}

/// The kinds of ``DeletionBlocker`` this build has a sentence for.
public enum DeletionBlockerKind: Hashable, Sendable {
    /// A configuration change the admin made.
    case adminConfigAudit
    /// A configuration value the admin set.
    case adminConfigOverride
    /// An account the admin approved.
    case approvedUser
    /// An agent others use.
    case authoredAgent
    /// A subscription still live at the billing provider.
    case billingSubscription
    /// A group the person coaches.
    case coachesCoachingGroup
    /// An invite the person created.
    case createdGroupInvite
    /// AI credentials the person added.
    case llmCredentials
    /// A group the person owns.
    case ownsCoachingGroup
    /// A workspace the person is the only owner of.
    case ownsTenant
    /// Provider credentials the person configured for a workspace.
    case tenantOAuthCredentials
    /// A kind this build does not know.
    case other

    /// The kind `blocker` names.
    public init(_ blocker: DeletionBlocker) {
        self = Self.byWireName[blocker.kind] ?? .other
    }

    /// Each known kind by the name the server gives it.
    private static let byWireName: [String: Self] = [
        "admin_config_audit": .adminConfigAudit,
        "admin_config_override": .adminConfigOverride,
        "approved_user": .approvedUser,
        "authored_agent": .authoredAgent,
        "billing_subscription": .billingSubscription,
        "coaches_coaching_group": .coachesCoachingGroup,
        "created_group_invite": .createdGroupInvite,
        "llm_credentials": .llmCredentials,
        "owns_coaching_group": .ownsCoachingGroup,
        "owns_tenant": .ownsTenant,
        "tenant_oauth_credentials": .tenantOAuthCredentials,
    ]
}

/// A display name the profile route stores.
public enum DisplayName {
    /// The longest name the server stores, in characters.
    public static let maximumLength = 100

    /// The name as it is sent: trimmed, as the server trims it.
    public static func normalized(_ draft: String) -> String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether the server would store `draft`: not empty once trimmed, and not over the limit.
    public static func isValid(_ draft: String) -> Bool {
        let name = normalized(draft)
        return !name.isEmpty && name.count <= maximumLength
    }
}
