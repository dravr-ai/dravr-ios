// ABOUTME: One data source in Settings: a connected card's section with its status, consents and actions, or a connect row.
// ABOUTME: Plain views over a SourceRow; every decision about the card was made by DravrAccount before it got here.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// What a source section asks its screen to do.
enum SourceIntent {
    /// Run the row's action.
    case act(SourceAction)
    /// Ask before disconnecting.
    case disconnect
    /// Give or withdraw the AI-use consent.
    case aiConsent(Bool)
    /// Give or withdraw the workout-transfer consent.
    case transferConsent(Bool)
}

/// The section of a card that is connected or asks for attention.
struct SourceCardSection: View {
    let row: SourceRow
    let perform: (SourceIntent) -> Void

    private var provider: String { row.card.displayName }

    var body: some View {
        Section {
            header
            if row.offersAIConsent {
                Toggle(isOn: binding(row.card.aiConsent, SourceIntent.aiConsent)) {
                    Text(L10n.Providers.AiConsent.label(provider: provider)).borealText(.subheadline)
                }
            }
            if row.offersTransferConsent {
                Toggle(isOn: binding(row.card.transferConsent, SourceIntent.transferConsent)) {
                    Text(L10n.Providers.TransferConsent.label(provider: provider)).borealText(.subheadline)
                }
            }
            if let action = row.action {
                Button {
                    perform(.act(action))
                } label: {
                    Text(SettingsWording.actionLabel(action, row: row))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.filled))
            }
            if row.canDisconnect {
                Button(role: .destructive) {
                    perform(.disconnect)
                } label: {
                    Text(L10n.Companion.Sources.disconnect(provider: provider))
                        .borealText(.subheadline)
                        .foregroundStyle(BorealTokens.Colors.error)
                }
            }
        }
        .settingsRow()
    }

    private var header: some View {
        AvatarRow {
            SourceTile(provider: provider)
        } content: {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: provider)
                    .borealText(.body)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                if !row.card.description.isEmpty {
                    Text(verbatim: row.card.description)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
                if let status = SettingsWording.status(of: row) {
                    StatusLine(String(localized: status.text), tone: status.tone)
                }
                if let delegation = row.delegation {
                    Text(SettingsWording.delegation(delegation))
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
        }
        .padding(.vertical, BorealTokens.Spacing.extraSmall)
        .accessibilityElement(children: .combine)
    }

    private func binding(_ value: Bool?, _ intent: @escaping (Bool) -> SourceIntent) -> Binding<Bool> {
        Binding {
            value ?? false
        } set: { granted in
            perform(intent(granted))
        }
    }
}

/// A card with no connection: its tile, its name and one line, and a chevron. A tap opens the
/// card's connect flow.
struct SourceConnectRow: View {
    let row: SourceRow
    let connect: (SourceAction) -> Void

    private var provider: String { row.card.displayName }

    var body: some View {
        if let action = row.action {
            Button {
                connect(action)
            } label: {
                HStack(spacing: BorealTokens.Spacing.smMd) {
                    content
                    Spacer(minLength: BorealTokens.Spacing.small)
                    Image(systemName: "chevron.forward")
                        .imageScale(.small)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                        .accessibilityHidden(true)
                }
                .contentShape(.rect)
            }
            .accessibilityLabel(Text(L10n.Companion.Sources.connectProvider(provider: provider)))
        } else {
            content
        }
    }

    private var content: some View {
        AvatarRow {
            SourceTile(provider: provider)
        } content: {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.extraSmall) {
                Text(verbatim: provider)
                    .borealText(.body)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                if let delegation = row.delegation {
                    Text(SettingsWording.delegation(delegation))
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                } else if !row.card.description.isEmpty {
                    Text(verbatim: row.card.description)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A provider's rounded tile with its initial.
private struct SourceTile: View {
    let provider: String

    var body: some View {
        BorealAvatar(.initials(Initial.of(provider)), shape: .roundedSquare, size: .list)
    }
}
