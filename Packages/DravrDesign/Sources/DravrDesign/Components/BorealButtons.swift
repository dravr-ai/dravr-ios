// ABOUTME: The buttons of the component layer: the pill buttons that sit in content, and the round glass button of the chrome.
// ABOUTME: Every one is at least 44 pt in both directions; the glass button is the system's, never a drawn blur.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import SwiftUI

/// A pill button that sits in content: under an agent turn, in a card, in an error state.
///
/// It is content, so it is flat Boreal colour and not glass. A view has at most one `.filled`.
///
/// ```swift
/// Button(retryLabel, action: retry).buttonStyle(BorealPillButtonStyle(.filled))
/// ```
public struct BorealPillButtonStyle: ButtonStyle {
    /// How much the button asks for attention.
    public enum Kind: Sendable, Equatable, CaseIterable {
        /// The one call to action of a view: the primary fill.
        case filled
        /// A second action that still belongs to the brand: a primary outline.
        case tonal
        /// The action that keeps things as they are: a neutral outline.
        case neutral
        /// The action that ends something the person granted: a neutral outline in the error ink,
        /// as the web words its `text-error` buttons. It asks no more attention than `.neutral`.
        case destructive
    }

    private let kind: Kind

    /// Creates the style.
    public init(_ kind: Kind) {
        self.kind = kind
    }

    /// The label on a capsule at least 44 pt high, dimmed while pressed and greyed while disabled.
    public func makeBody(configuration: Configuration) -> some View {
        PillButtonBody(kind: kind, configuration: configuration)
    }
}

/// The body of a pill button; a view of its own so it can read whether the button is enabled.
struct PillButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled
    let kind: BorealPillButtonStyle.Kind
    let configuration: ButtonStyleConfiguration

    /// A pressed pill keeps its colour and loses weight, in step with the system's own dimming.
    private static let pressedOpacity = 0.7
    /// A disabled outline pill fades its border only: its label keeps the full ink, so it stays readable.
    private static let disabledBorderOpacity = 0.4

    var body: some View {
        configuration.label
            .borealText(.subheadline)
            .fontWeight(isOutlineOnly ? BorealTokens.Weight.normal : BorealTokens.Weight.semibold)
            .multilineTextAlignment(.center)
            .foregroundStyle(Self.ink(for: kind, isEnabled: isEnabled).opacity(pressWeight))
            .padding(.vertical, BorealTokens.Spacing.small)
            .padding(.horizontal, BorealTokens.Spacing.medium)
            .frame(minWidth: ComponentMetrics.minimumHitTarget, minHeight: ComponentMetrics.minimumHitTarget)
            .background {
                if let fill = Self.fill(for: kind, isEnabled: isEnabled) {
                    outline.fill(fill.opacity(pressWeight))
                }
            }
            .overlay {
                if kind != .filled {
                    outline.strokeBorder(
                        Self.border(for: kind).opacity(isEnabled ? pressWeight : Self.disabledBorderOpacity),
                        lineWidth: ComponentMetrics.hairline)
                }
            }
            .contentShape(outline)
    }

    /// How much of its ink and fill a pressed pill shows; a disabled pill is never pressed.
    private var pressWeight: Double {
        isEnabled && configuration.isPressed ? Self.pressedOpacity : 1
    }

    /// A pill that keeps things as they are, or ends a grant, is set in the regular weight.
    private var isOutlineOnly: Bool {
        kind == .neutral || kind == .destructive
    }

    private var outline: RoundedRectangle {
        RoundedRectangle(cornerRadius: ComponentMetrics.chromeRadius, style: .continuous)
    }

    /// The label's ink. A disabled filled pill is set in the secondary ink on its grey fill, at full
    /// strength: faded, its label fell to 1.4:1 against the surface and could not be read.
    static func ink(for kind: BorealPillButtonStyle.Kind, isEnabled: Bool) -> Color {
        switch kind {
        case .filled: isEnabled ? BorealTokens.Colors.onPrimary : BorealTokens.Colors.onSurfaceVariant
        case .tonal: BorealTokens.Colors.primary
        case .neutral: BorealTokens.Colors.onSurface
        case .destructive: BorealTokens.Colors.error
        }
    }

    /// The capsule's fill: the primary for the filled pill, an opaque grey while it is disabled, and
    /// none for the outline kinds. The grey is opaque, so a pill pinned over a scrolling body never
    /// lets the body show through its label.
    static func fill(for kind: BorealPillButtonStyle.Kind, isEnabled: Bool) -> Color? {
        guard kind == .filled else {
            return nil
        }
        return isEnabled ? BorealTokens.Colors.primary : BorealTokens.Colors.surfaceContainerHigh
    }

    /// The outline kinds' border.
    static func border(for kind: BorealPillButtonStyle.Kind) -> Color {
        kind == .tonal ? BorealTokens.Colors.primary : BorealTokens.Colors.ghostBorderStrong
    }
}

/// A round glass button of the chrome that floats over content: send, stop, close.
///
/// The glass is the system's button style, so Reduce Transparency and Increase Contrast are the
/// system's to honour. The symbol is the whole label, so the spoken label is required.
///
/// ```swift
/// GlassCircleButton(symbol: "arrow.up", accessibilityLabel: sendLabel, isProminent: true, action: send)
/// ```
public struct GlassCircleButton: View {
    private let symbol: String
    private let accessibilityLabel: String
    private let isProminent: Bool
    private let action: () -> Void

    /// Creates a round glass button.
    ///
    /// - Parameters:
    ///   - symbol: The SF Symbol it shows.
    ///   - accessibilityLabel: What VoiceOver calls it.
    ///   - isProminent: Fills the glass with the primary tint, for the one action a bar is about.
    ///   - action: What a tap does.
    public init(symbol: String, accessibilityLabel: String, isProminent: Bool = false, action: @escaping () -> Void) {
        self.symbol = symbol
        self.accessibilityLabel = accessibilityLabel
        self.isProminent = isProminent
        self.action = action
    }

    /// The view, laid out for the text size, the appearance and the layout direction it is drawn in.
    public var body: some View {
        if isProminent {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.glass)
        }
    }

    private var button: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(BorealTextStyle.body.font.weight(BorealTokens.Weight.semibold))
                .frame(
                    minWidth: ComponentMetrics.minimumHitTarget - 2 * Self.systemInset,
                    minHeight: ComponentMetrics.minimumHitTarget - 2 * Self.systemInset)
        }
        .buttonBorderShape(.circle)
        .tint(BorealTokens.Colors.primary)
        .frame(minWidth: ComponentMetrics.minimumHitTarget, minHeight: ComponentMetrics.minimumHitTarget)
        .accessibilityLabel(Text(verbatim: accessibilityLabel))
    }

    /// The glass button styles pad their label; the label asks for the target less that padding so
    /// the button is 44 pt at the default size and only grows with the symbol.
    private static let systemInset: CGFloat = BorealTokens.Spacing.small
}

#if DEBUG
    #Preview("Buttons") {
        ComponentSamples.buttons.padding().background(BorealTokens.Colors.surface)
    }
#endif
