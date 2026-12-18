// ABOUTME: Tests which provider mark a data-source tile draws, from the cards a live server serves.
// ABOUTME: A provider whose brand rules leave no mark keeps its initial, and no two tiles of the list read alike.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAPI
import Foundation
import Testing

@testable import DravrAccount

private struct CardList: Decodable {
    let providers: [ProviderCard]
}

@Suite("Provider marks")
struct ProviderMarkTests {
    @Test(
        "each card names its provider's mark",
        arguments: [
            ("sciotte", ProviderMark.strava), ("sciotte_trainingpeaks", .trainingPeaks), ("sciotte_coros", .coros),
            ("whoop", .whoop), ("intervals_icu", .intervalsICU),
        ])
    func mark(cardKey: String, mark: ProviderMark) {
        #expect(ProviderMark(cardKey: cardKey) == mark)
    }

    @Test(
        "Garmin, Wahoo and a card this build does not know keep their initial",
        arguments: ["sciotte_garmin", "garmin", "wahoo", "terra", "synthetic", ""])
    func noMark(cardKey: String) {
        #expect(ProviderMark(cardKey: cardKey) == nil)
    }

    @Test("the rows of the athlete's cards draw five marks, and WHOOP's never stands in for Wahoo's initial")
    func rows() throws {
        let list = try WireCoding.makeDecoder().decode(CardList.self, from: Fixture.providersAthlete.data())
        let rows = list.providers.map(SourceRow.init)
        let marks = rows.compactMap(\.mark)
        #expect(marks.count == ProviderMark.allCases.count)
        #expect(Set(marks).count == marks.count)
        #expect(rows.first { $0.id == "whoop" }?.mark == .whoop)
        #expect(rows.first { $0.id == "wahoo" }?.mark == nil)
        #expect(rows.first { $0.id == "sciotte_garmin" }?.mark == nil)
    }
}
