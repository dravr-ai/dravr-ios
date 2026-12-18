// ABOUTME: A data provider's tile: the provider's own mark where its brand rules allow one, else its initial.
// ABOUTME: Maps DravrAccount's ProviderMark to the vector marks of the app's asset catalog (Assets.xcassets/Providers).
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import SwiftUI

/// A provider's rounded tile: its mark in the text colour, or its initial when the app has no mark
/// it may draw (``ProviderMark``). It is decoration beside the provider's name, which is always
/// written out, so VoiceOver skips it.
struct ProviderTile: View {
    let mark: ProviderMark?
    /// The provider's name, whose initial stands in for a missing mark.
    let provider: String
    var size: BorealAvatar.Size = .list

    var body: some View {
        BorealAvatar(content, shape: .roundedSquare, size: size)
    }

    private var content: BorealAvatar.Content {
        guard let mark else {
            return .initials(Initial.of(provider))
        }
        return .image(Self.resource(of: mark))
    }

    /// The asset that draws `mark`. Each is a vector SVG kept as vector data, so it stays sharp
    /// as the tile grows with the text size, and a template the tile draws in its own ink.
    private static func resource(of mark: ProviderMark) -> ImageResource {
        switch mark {
        case .strava: .providerStrava
        case .trainingPeaks: .providerTrainingPeaks
        case .coros: .providerCoros
        case .whoop: .providerWhoop
        case .intervalsICU: .providerIntervals
        }
    }
}

#Preview("Every provider") {
    let providers: [(ProviderMark?, String)] = [
        (.strava, "Strava"), (nil, "Garmin"), (.trainingPeaks, "TrainingPeaks"), (.coros, "COROS"),
        (.whoop, "WHOOP"), (.intervalsICU, "Intervals.icu"), (nil, "Wahoo"),
    ]
    HStack {
        ForEach(providers, id: \.1) { mark, name in
            ProviderTile(mark: mark, provider: name)
        }
    }
    .padding()
}
