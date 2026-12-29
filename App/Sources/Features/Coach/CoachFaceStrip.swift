// ABOUTME: The coach's athletes as a row of faces that scrolls sideways: those who need the coach, a line, then everyone who is fine.
// ABOUTME: A tap shows that athlete's card under the strip; the mark on a face says why they are there, and VoiceOver says it in words.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI

/// One face of the strip.
struct CoachFace: Identifiable, Equatable {
    /// Why the athlete is where they are.
    enum Mark: Equatable {
        /// They reported pain, illness or a pause.
        case alert
        /// A proposal waits on the coach's call.
        case decision
        /// The server gives a reason to look at them.
        case reason
        /// Nothing waits on the coach.
        case calm

        var symbol: String {
            switch self {
            case .alert: "exclamationmark"
            case .decision: "questionmark"
            case .reason: "eye"
            case .calm: "checkmark"
            }
        }

        var fill: Color {
            switch self {
            case .alert: BorealTokens.Colors.errorContainer
            case .decision: BorealTokens.Colors.warning
            case .reason: BorealTokens.Colors.surfaceContainerHighest
            case .calm: BorealTokens.Colors.primaryContainer
            }
        }

        var ink: Color {
            switch self {
            case .alert: BorealTokens.Colors.onErrorContainer
            case .decision: BorealTokens.Colors.surface
            case .reason: BorealTokens.Colors.onSurface
            case .calm: BorealTokens.Colors.onPrimaryContainer
            }
        }
    }

    let id: String
    let name: String
    let mark: Mark
    /// What VoiceOver says after the name.
    let detail: String
    let hasUnread: Bool
}

/// The strip. It scrolls when the athletes are wider than the screen.
struct CoachFaceStrip: View {
    let needing: [CoachFace]
    let calm: [CoachFace]
    let selection: String?
    let choose: (String) -> Void

    @ScaledMetric(relativeTo: .footnote) private var width = Self.faceWidth
    @ScaledMetric(relativeTo: .caption) private var markSize = Self.markDiameter

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                // One list: an athlete whose reason was handled moves along it. In a list each for those who
                // need the coach and those who do not, a face that changed list kept its old mark.
                HStack(alignment: .top, spacing: BorealTokens.Spacing.extraSmall) {
                    ForEach(needing + calm) { face in
                        if face.id == calm.first?.id, !needing.isEmpty {
                            Divider().padding(.vertical, BorealTokens.Spacing.smMd)
                        }
                        self.face(face)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, BorealTokens.Spacing.medium)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selection) { _, chosen in
                if let chosen {
                    withAnimation { proxy.scrollTo(chosen) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(L10n.Companion.Coach.Today.strip))
    }

    private func face(_ face: CoachFace) -> some View {
        let isShown = face.id == selection
        return Button {
            choose(face.id)
        } label: {
            VStack(spacing: BorealTokens.Spacing.extraSmall) {
                BorealAvatar(.initials(Initial.of(face.name)), size: .row)
                    .overlay(alignment: .bottomTrailing) { mark(face.mark) }
                    .overlay(alignment: .topTrailing) {
                        if face.hasUnread {
                            Circle().fill(BorealTokens.Colors.primary)
                                .frame(width: BorealTokens.Spacing.smPlus, height: BorealTokens.Spacing.smPlus)
                        }
                    }
                Text(verbatim: face.name)
                    .borealText(.footnote)
                    .fontWeight(isShown ? BorealTokens.Weight.semibold : BorealTokens.Weight.normal)
                    .foregroundStyle(BorealTokens.Colors.onSurface)
                    .lineLimit(1)
            }
            .padding(.vertical, BorealTokens.Spacing.small)
            .padding(.horizontal, BorealTokens.Spacing.extraSmall)
            .frame(width: width)
            .background(
                isShown ? BorealTokens.Colors.surfaceContainerHigh : .clear,
                in: RoundedRectangle(cornerRadius: BorealTokens.Radius.extraExtraLarge, style: .continuous)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken(face)))
        .accessibilityAddTraits(isShown ? [.isButton, .isSelected] : .isButton)
    }

    private func mark(_ mark: CoachFace.Mark) -> some View {
        Image(systemName: mark.symbol)
            .font(BorealTextStyle.caption.font.weight(BorealTokens.Weight.bold))
            .foregroundStyle(mark.ink)
            .frame(width: markSize, height: markSize)
            .background(mark.fill, in: Circle())
            .overlay(Circle().strokeBorder(BorealTokens.Colors.surface, lineWidth: Self.ring))
            .accessibilityHidden(true)
    }

    private func spoken(_ face: CoachFace) -> String {
        [face.name, face.detail, face.hasUnread ? String(localized: L10n.Companion.Coach.Athletes.unreadRow) : ""]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private static let faceWidth: CGFloat = 76
    private static let markDiameter: CGFloat = 20
    /// The gap that lifts a mark off the avatar it sits on.
    private static let ring: CGFloat = 1.5
}
