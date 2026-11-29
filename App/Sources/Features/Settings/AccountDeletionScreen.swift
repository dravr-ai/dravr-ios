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

    init(app: AppModel) {
        _model = State(initialValue: app.makeAccountDeletionModel())
    }

    var body: some View {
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
            if !preview.providers.isEmpty {
                Text(
                    L10n.AccountDeletion.providersLine(
                        providers: model.providerNames.formatted(.list(type: .and, width: .standard)))
                )
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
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
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(BorealTokens.Colors.error)
                        .accessibilityHidden(true)
                }
            }
        } header: {
            SectionHeader(String(localized: L10n.AccountDeletion.blockedTitle))
        } footer: {
            Text(L10n.AccountDeletion.blockedBody)
                .borealText(.footnote)
                .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
        }
        .settingsRow()
    }

    private func confirmation(_ preview: AccountDeletionPreview) -> some View {
        Section {
            TextField(text: $form.email, prompt: Text(L10n.AccountDeletion.emailHint(email: preview.email))) {
                Text(L10n.AccountDeletion.emailLabel)
            }
            .borealText(.body)
            .textContentType(.emailAddress)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if preview.requiresPassword {
                SecureField(text: $form.password, prompt: Text(L10n.AccountDeletion.passwordLabel)) {
                    Text(L10n.AccountDeletion.passwordLabel)
                }
                .borealText(.body)
                .textContentType(.password)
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
            if let refusal {
                FailureLine(text: SettingsWording.refusal(refusal))
            } else if failed {
                FailureLine(text: L10n.AccountDeletion.failed)
            }
        }
        .settingsRow()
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
            .frame(maxWidth: .infinity)
    }
}
