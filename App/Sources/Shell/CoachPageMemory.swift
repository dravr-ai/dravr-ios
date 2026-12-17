// ABOUTME: The coach's two pages, and the one this device showed last, which the app reopens on.
// ABOUTME: The page's name is all that is kept, in the app's own defaults, declared in the privacy manifest.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation

/// A page of the coach's shell, in the order they lie side by side. The raw value is what
/// ``CoachPageMemory`` keeps.
enum CoachPage: String, CaseIterable, Sendable {
    /// The coach's day and their roster.
    case athletes
    /// The coach's own thread and training.
    case own
}

/// Remembers the page last shown on this device.
protocol CoachPageMemory {
    /// The page last shown, `nil` before any was.
    func lastPage() -> CoachPage?
    /// Records that `page` is shown.
    func remember(_ page: CoachPage)
}

/// The page in the app's standard defaults: it is the device's, whoever signs in, and nothing
/// about the account.
struct DefaultsCoachPageMemory: CoachPageMemory {
    /// The defaults key, which the UI tests set from the launch arguments to choose where a run starts.
    static let key = "coachPage"

    func lastPage() -> CoachPage? {
        UserDefaults.standard.string(forKey: Self.key).flatMap(CoachPage.init)
    }

    func remember(_ page: CoachPage) {
        UserDefaults.standard.set(page.rawValue, forKey: Self.key)
    }
}
