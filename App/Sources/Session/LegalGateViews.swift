// ABOUTME: The accept screen for the Terms and Privacy Policy: the blocking gate, and the notice period's dismissible prompt.
// ABOUTME: One required box with both documents linked; the button sends only once it is ticked, and sign-out stays reachable.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// The blocking gate: the account is refused until it accepts, so this screen is all it sees.
/// When the acceptance lands, the session's standing changes and the root opens the product.
struct LegalGateScreen: View {
    let user: UserInfo
    /// What to accept; `nil` until a session read says it.
    let required: LegalRequirement?
    @State private var acceptance: LegalAcceptanceModel
    private let signOut: () -> Void

    init(user: UserInfo, required: LegalRequirement?, acceptance: LegalAcceptanceModel, signOut: @escaping () -> Void) {
        self.user = user
        self.required = required
        _acceptance = State(initialValue: acceptance)
        self.signOut = signOut
    }

    var body: some View {
        LegalAcceptView(
            isUpdate: user.legal?.accepted != nil || acceptance.outcome == .versionsChanged,
            showsEffectiveDay: false, required: required, isAgreed: $acceptance.isAgreed,
            isAccepting: acceptance.isAccepting, failure: LegalWording.failure(acceptance.outcome),
            accept: { required in Task { await acceptance.accept(required) } },
            reload: { Task { await acceptance.reload() } },
            exit: {
                Button(action: signOut) {
                    Text(L10n.Account.signOut).frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.neutral))
            }
        )
        .task {
            // A refusal that named no versions, over a stored user that has none either: the
            // session read says what to show.
            if required == nil {
                await acceptance.reload()
            }
        }
    }
}

/// The notice period's prompt: the same box over a product that stays usable, closed with
/// ``close`` until the next session check brings it back.
struct LegalNoticeSheet: View {
    let required: LegalRequirement
    @State private var acceptance: LegalAcceptanceModel
    private let close: () -> Void

    init(required: LegalRequirement, acceptance: LegalAcceptanceModel, close: @escaping () -> Void) {
        self.required = required
        _acceptance = State(initialValue: acceptance)
        self.close = close
    }

    var body: some View {
        // A notice period is only ever for new versions of what the account accepted.
        LegalAcceptView(
            isUpdate: true, showsEffectiveDay: true, required: required, isAgreed: $acceptance.isAgreed,
            isAccepting: acceptance.isAccepting, failure: LegalWording.failure(acceptance.outcome),
            accept: { required in Task { await acceptance.accept(required) } },
            reload: {},
            exit: {
                Button(action: close) {
                    Text(L10n.Common.close).frame(maxWidth: .infinity)
                }
                .buttonStyle(BorealPillButtonStyle(.neutral))
            }
        )
        .interactiveDismissDisabled(acceptance.isAccepting)
    }
}

extension View {
    /// Offers `user` the notice period's prompt over this view while an acceptance is owed and
    /// does not refuse the account yet; ``LegalNotice`` decides when.
    func legalNotice(for user: UserInfo, app: AppModel) -> some View {
        modifier(LegalNoticeModifier(user: user, app: app))
    }
}

/// Presents ``LegalNoticeSheet`` when ``LegalNotice`` says it is due.
private struct LegalNoticeModifier: ViewModifier {
    let user: UserInfo
    let app: AppModel
    @State private var notice = LegalNotice()

    func body(content: Content) -> some View {
        let check = app.session.sessionChecks
        let due = notice.due(for: user, check: check)
        content.sheet(
            isPresented: Binding(
                get: { due != nil },
                set: { isPresented in
                    // Swiped away: the same as closing it.
                    if !isPresented {
                        notice.dismiss(at: check)
                    }
                })
        ) {
            if let due {
                LegalNoticeSheet(required: due, acceptance: app.makeLegalAcceptance()) {
                    notice.dismiss(at: check)
                }
            }
        }
    }
}

/// The accept screen's page: a heading, why it is asked, the date new versions start refusing
/// when there is one, the required box, and the actions at the foot.
struct LegalAcceptView<Exit: View>: View {
    /// Whether the account accepted earlier versions, which changes why the screen asks.
    let isUpdate: Bool
    /// Whether to say the day new versions start refusing: during the notice period only, since
    /// on the blocking gate that day has passed.
    let showsEffectiveDay: Bool
    /// What to accept; `nil` shows a retry that reads the session for it.
    let required: LegalRequirement?
    @Binding var isAgreed: Bool
    let isAccepting: Bool
    let failure: LocalizedStringResource?
    let accept: (LegalRequirement) -> Void
    let reload: () -> Void
    @ViewBuilder let exit: Exit

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BorealTokens.Spacing.medium) {
                Image(systemName: "checkmark.shield")
                    .font(BorealTextStyle.largeTitle.font)
                    .foregroundStyle(BorealTokens.Colors.primary)
                    .accessibilityHidden(true)
                Text(L10n.Legal.gateTitle)
                    .borealText(.title2)
                    .fontWeight(BorealTokens.Weight.semibold)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(isUpdate ? L10n.Legal.gateUpdatedIntro : L10n.Legal.gateIntro)
                    .borealText(.callout)
                    .foregroundStyle(BorealTokens.Colors.onSurfaceVariant)
                if showsEffectiveDay, let notice = required.flatMap(LegalWording.acceptBy) {
                    Text(notice)
                        .borealText(.callout)
                        .foregroundStyle(BorealTokens.Colors.onSurface)
                }
                if let required {
                    LegalAgreementBox(required: required, isAgreed: $isAgreed)
                        .environment(\.isEnabled, !isAccepting)
                }
                if let failure {
                    Text(failure)
                        .borealText(.footnote)
                        .foregroundStyle(BorealTokens.Colors.error)
                }
            }
            .padding(.horizontal, BorealTokens.Spacing.large)
            .padding(.vertical, BorealTokens.Spacing.extraExtraLarge)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: BorealTokens.Spacing.small) {
                primaryAction
                exit
            }
            .padding(.horizontal, BorealTokens.Spacing.large)
            .padding(.bottom, BorealTokens.Spacing.medium)
        }
        .background(BorealTokens.Colors.surface)
    }

    @ViewBuilder private var primaryAction: some View {
        if let required {
            Button {
                accept(required)
            } label: {
                Text(isAccepting ? L10n.Common.loading : L10n.Legal.acceptButton)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.filled))
            .environment(\.isEnabled, isAgreed && !isAccepting)
        } else {
            Button(action: reload) {
                Text(L10n.Common.retry).frame(maxWidth: .infinity)
            }
            .buttonStyle(BorealPillButtonStyle(.filled))
        }
    }
}

/// The required box: a square that ticks, and beside it the sentence whose two document names
/// open their pages. The sentence stays outside the square's button so its links stay tappable.
private struct LegalAgreementBox: View {
    let required: LegalRequirement
    @Binding var isAgreed: Bool
    private static let hitTarget: CGFloat = 44

    var body: some View {
        HStack(alignment: .top, spacing: BorealTokens.Spacing.small) {
            Button {
                isAgreed.toggle()
            } label: {
                Image(systemName: isAgreed ? "checkmark.square.fill" : "square")
                    .font(BorealTextStyle.title2.font)
                    .foregroundStyle(BorealTokens.Colors.primary)
                    .frame(minWidth: Self.hitTarget, minHeight: Self.hitTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: LegalWording.agreementLabel))
            .accessibilityAddTraits(isAgreed ? [.isToggle, .isSelected] : .isToggle)
            .accessibilityIdentifier(LegalWording.checkboxIdentifier)
            Text(LegalWording.agreement(required))
                .borealText(.body)
                .foregroundStyle(BorealTokens.Colors.onSurface)
                .padding(.top, BorealTokens.Spacing.smPlus)
        }
    }
}

/// The accept screen's words, all from the shared catalogue.
enum LegalWording {
    /// The accessibility identifier of the box, which the UI tests tick.
    static let checkboxIdentifier = "legal.agree"

    /// The day new versions start refusing the account, in the person's language, when the
    /// server sent one. The day is a civil date, formatted in UTC as it was parsed.
    static func acceptBy(_ required: LegalRequirement) -> LocalizedStringResource? {
        guard let day = required.effectiveDay else {
            return nil
        }
        return L10n.Legal.acceptBy(date: day.formatted(Date.FormatStyle(date: .long, time: .omitted, timeZone: .gmt)))
    }

    /// The box's sentence, its two document names linked to the pages the server named.
    static func agreement(_ required: LegalRequirement) -> AttributedString {
        let terms = String(localized: L10n.Hosted.LegalAccept.terms)
        let privacy = String(localized: L10n.Hosted.LegalAccept.privacy)
        var sentence = AttributedString(localized: L10n.Hosted.LegalAccept.label(value0: terms, value1: privacy))
        link(terms, to: required.termsPage, in: &sentence)
        link(privacy, to: required.privacyPage, in: &sentence)
        return sentence
    }

    /// The box's sentence as plain text, for VoiceOver on the square.
    static var agreementLabel: String {
        String(
            localized: L10n.Hosted.LegalAccept.label(
                value0: String(localized: L10n.Hosted.LegalAccept.terms),
                value1: String(localized: L10n.Hosted.LegalAccept.privacy)))
    }

    /// What the last attempt left the screen saying.
    static func failure(_ outcome: LegalAcceptanceModel.Outcome) -> LocalizedStringResource? {
        switch outcome {
        case .none: nil
        // The screen's intro says the documents changed, over the versions now shown.
        case .versionsChanged: nil
        case .failed(let error):
            if case .transport = error.apiError {
                L10n.Errors.offline
            } else {
                L10n.Legal.acceptFailed
            }
        }
    }

    private static func link(_ name: String, to page: URL?, in sentence: inout AttributedString) {
        guard let page, let range = sentence.range(of: name) else {
            return
        }
        sentence[range].link = page
        sentence[range].underlineStyle = .single
    }
}

#if DEBUG
    private let previewRequirement = LegalRequirement(
        termsVersion: "2026-12-01", privacyVersion: "2026-12-01", minAge: 16, termsURL: "https://dravr.ai/terms",
        privacyURL: "https://dravr.ai/privacy", effectiveAt: "2027-01-07")

    #Preview("Gate, first agreement") {
        @Previewable @State var agreed = false
        LegalAcceptView(
            isUpdate: false, showsEffectiveDay: false, required: previewRequirement, isAgreed: $agreed,
            isAccepting: false, failure: nil,
            accept: { _ in }, reload: {},
            exit: {
                Button(String(localized: L10n.Account.signOut)) {}
                    .buttonStyle(BorealPillButtonStyle(.neutral))
            })
    }

    #Preview("Notice, new versions") {
        @Previewable @State var agreed = true
        LegalAcceptView(
            isUpdate: true, showsEffectiveDay: true, required: previewRequirement, isAgreed: $agreed,
            isAccepting: false,
            failure: L10n.Legal.acceptFailed, accept: { _ in }, reload: {},
            exit: {
                Button(String(localized: L10n.Common.close)) {}
                    .buttonStyle(BorealPillButtonStyle(.neutral))
            })
    }

    #Preview("Gate, requirement unknown") {
        @Previewable @State var agreed = false
        LegalAcceptView(
            isUpdate: false, showsEffectiveDay: false, required: nil, isAgreed: $agreed, isAccepting: false,
            failure: nil,
            accept: { _ in }, reload: {},
            exit: {
                EmptyView()
            })
    }
#endif
