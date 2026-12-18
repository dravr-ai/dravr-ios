// ABOUTME: Which provider's own mark a data-source tile may draw, decided from the card's key.
// ABOUTME: Only providers whose published brand rules let a connected app show their mark have one.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

/// The provider mark a data-source tile draws, in one colour, where the provider's published
/// brand rules let a third-party app show it to name its connection.
///
/// A provider with none keeps the tile with its initial, so no two tiles of the list read alike:
/// Garmin's API brand guidelines keep its tag logo out of avatars and badges and give the official
/// connection the Garmin Connect app tile alone, and Wahoo's marks come only from its partner
/// media kit. The marks themselves are the app's assets; this type only says which one a card
/// draws.
///
/// ```swift
/// if let mark = ProviderMark(cardKey: row.card.provider) { Image(resource(for: mark)) }
/// ```
public enum ProviderMark: CaseIterable, Equatable, Sendable {
    /// Strava's logomark, the chevron.
    case strava
    /// TrainingPeaks' icon, its four bars.
    case trainingPeaks
    /// COROS' logomark.
    case coros
    /// WHOOP's icon, the ring around its W.
    case whoop
    /// Intervals.icu's waveform, from its logo.
    case intervalsICU

    /// The keys of the cards that are not an account sign-in's.
    private enum CardKey {
        static let whoop = "whoop"
        static let intervals = "intervals_icu"
    }

    /// The mark of the card whose key is `cardKey` (``ProviderCard/provider``); `nil` for a
    /// provider with no mark the app may draw, and for a card this build does not know.
    public init?(cardKey: String) {
        switch cardKey {
        case AccountSignInTarget.strava.cardKey: self = .strava
        case AccountSignInTarget.trainingpeaks.cardKey: self = .trainingPeaks
        case AccountSignInTarget.coros.cardKey: self = .coros
        case CardKey.whoop: self = .whoop
        case CardKey.intervals: self = .intervalsICU
        default: return nil
        }
    }
}
