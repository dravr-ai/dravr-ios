// ABOUTME: Deleting the account from the app: what it erases and what blocks it, the typed confirmation, then one last ask.
// ABOUTME: A deleted account's session ends here at once, which closes Settings and returns the app to sign-in.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The account deletion: the preview first, then the confirmation.
struct AccountDeletionScreen: View {
    @State private var model: AccountDeletionModel
    @State private var form = DeletionForm()
    @State private var isConfirming = false
    @State private var refusal: DeletionRefusal?
    @State private var failed = false
    @FocusState private var focused: Field?
    @Namespace private var passwordPair

    /// The fields the confirmation asks for.
    private enum Field {
        case email
        case password
    }

    /// The id of the last field typed in, scrolled to the top when the deletion does not go
    /// through, so the field, the button and the line under them that says why are in view. The
    /// list resolves only its rows: an id on the line in the section's footer sent the form back
    /// to its top at the largest text size.
    private static let failureAnchorID = "account-deletion-failure"

    /// The email row's id while a password row follows it and takes the failure anchor.
    private static let emailID = "account-deletion-email"

    init(app: AppModel) {
        _model = State(initialValue: app.makeAccountDeletionModel())
    }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                if let preview = model.preview.value {
                    about(preview)
                    if preview.blockers.isEmpty {
                        confirmation(preview)
                    } else {
                        blockers(preview)
                    }
                } else if let error = model.preview.error {
                    LoadFailedRow(text: SettingsWording.failure(error, otherwise: L10n.AccountDeletion.failed)) {
                        await model.load()
                    }
                } else {
                    LoadingState(String(localized: L10n.AccountDeletion.loading))
                        .listRowBackground(Color.clear)
                }
            }
            .settingsForm()
            // A refused delete is said under the fields, where the keyboard of the field just typed
            // in would cover it: the keyboard goes, the last field rises to the top with the line
            // under it, and VoiceOver says it, since its focus stays where the confirmation was given.
            .onChange(of: refusal) { _, refused in
                if let refused {
                    sayFailure(SettingsWording.refusal(refused), proxy: proxy)
                }
            }
            .onChange(of: failed) { _, didFail in
                if didFail {
                    sayFailure(L10n.AccountDeletion.failed, proxy: proxy)
                }
            }
        }
        .navigationTitle(Text(L10n.AccountDeletion.title))
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
        .refreshable { await model.load() }
        .alert(Text(L10n.AccountDeletion.confirmTitle), isPresented: $isConfirming) {
            Button(role: .destructive, action: delete) {
                Text(L10n.AccountDeletion.confirmAction)
            }
            Button(role: .cancel) {
            } label: {
                Text(L10n.AccountDeletion.cancel)
            }
        } message: {
            Text(L10n.AccountDeletion.confirmBody)
        }
    }

    private func about(_ preview: AccountDeletionPreview) -> some View {
        Section {
            Text(L10n.AccountDeletion.description)
                .borealText(.subheadline)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            if !preview.providers.isEmpty {
                Text(
                    L10n.AccountDeletion.providersLine(
                        providers: model.providerNames.formatted(.list(type: .and, width: .standard)))
                )
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .settingsRow()
    }

    private func blockers(_ preview: AccountDeletionPreview) -> some View {
        Section {
            ForEach(Array(preview.blockers.enumerated()), id: \.offset) { _, blocker in
                Label {
                    Text(SettingsWording.blocker(blocker))
                        .borealText(.subheadline)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(BorealTokens.Colors.error)
                        .accessibilityHidden(true)
                }
            }
        } header: {
            SectionHeader(String(localized: L10n.AccountDeletion.blockedTitle))
        } footer: {
            SettingsFooter(L10n.AccountDeletion.blockedBody)
        }
        .settingsRow()
    }

    private func confirmation(_ preview: AccountDeletionPreview) -> some View {
        Section {
            // The prompt is one short word, which a one-line field shows whole at every text size;
            // the address to type is said in the footer, which wraps.
            TextField(text: $form.email, prompt: .fieldPrompt(L10n.Common.email)) {
                Text(L10n.AccountDeletion.emailLabel)
            }
            .borealText(.body)
            .textContentType(.emailAddress)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focused, equals: .email)
            .accessibilityLabel(Text(L10n.AccountDeletion.emailLabel))
            .id(preview.requiresPassword ? Self.emailID : Self.failureAnchorID)
            if preview.requiresPassword {
                password
                    .id(Self.failureAnchorID)
            }
            Button(role: .destructive) {
                isConfirming = true
            } label: {
                if model.deleting.isSaving {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Text(L10n.AccountDeletion.action))
                } else {
                    DeleteLabel()
                }
            }
            .environment(\.isEnabled, form.canSubmit(against: preview) && !model.deleting.isSaving)
        } header: {
            SectionHeader(String(localized: L10n.AccountDeletion.emailLabel))
        } footer: {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.small) {
                // Resolved to a plain string first: as a resource, Text reads it as Markdown and
                // turns the address into a mail link.
                // The address to type is said until it is typed, and then says nothing more.
                if !form.confirmsEmail(of: preview) {
                    SettingsFooter(verbatim: String(localized: L10n.AccountDeletion.emailHint(email: preview.email)))
                }
                if let refusal {
                    FailureLine(text: SettingsWording.refusal(refusal))
                } else if failed {
                    FailureLine(text: L10n.AccountDeletion.failed)
                }
            }
        }
        .settingsRow()
    }

    /// The password, named over its field. A prompt names an empty field only, and a filled one
    /// is a row of dots that the system keeps out of screenshots: a refused password's line then
    /// pointed at a row that said nothing. So the name sits over the field, and the prompt says
    /// what the name does not, that the password is required, as the Settings app's own password
    /// fields do. The name and the field are paired, so VoiceOver reads them as one field.
    private var password: some View {
        VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
            Text(L10n.AccountDeletion.passwordLabel)
                .borealText(.footnote)
                .fontWeight(BorealTokens.Weight.semibold)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                .accessibilityLabeledPair(role: .label, id: Field.password, in: passwordPair)
            SecureField(text: $form.password, prompt: .fieldPrompt(L10n.Companion.Deletion.passwordPrompt)) {
                Text(L10n.AccountDeletion.passwordLabel)
            }
            .borealText(.body)
            .textContentType(.password)
            .focused($focused, equals: .password)
            .accessibilityLabeledPair(role: .content, id: Field.password, in: passwordPair)
        }
    }

    private func sayFailure(_ text: LocalizedStringResource, proxy: ScrollViewProxy) {
        focused = nil
        withAnimation {
            proxy.scrollTo(Self.failureAnchorID, anchor: .top)
        }
        AccessibilityNotification.Announcement(String(localized: text)).post()
    }

    private func delete() {
        guard let preview = model.preview.value else {
            return
        }
        refusal = nil
        failed = false
        Task {
            switch await model.delete(confirmEmail: form.trimmedEmail, password: form.passwordToSend(for: preview)) {
            case .refused(let reason):
                refusal = reason
            case .failed:
                failed = true
            case .deleted, .alreadyDeleting:
                break
            }
        }
    }
}

/// The delete button's words: the error ink while the delete can be sent, the muted ink while
/// the confirmation is incomplete, so a tap that does nothing does not look like one that would.
private struct DeleteLabel: View {
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Text(L10n.AccountDeletion.action)
            .borealText(.body)
            .fontWeight(BorealTokens.Weight.semibold)
            .foregroundStyle(isEnabled ? BorealTokens.Colors.error : BorealTokens.Colors.onSurfaceVariant)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
    }
}
