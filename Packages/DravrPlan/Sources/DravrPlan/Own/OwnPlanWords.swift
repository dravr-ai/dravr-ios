// ABOUTME: The words of the athlete's edits to their plan: what the last one did, and why one wrote nothing.
// ABOUTME: A move's new date and a session's title come from the edit; the sentences are the web Plan tab's own.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrStrings
public import Foundation

/// How an edit of the athlete's own plan reads.
public enum OwnPlanWords {
    /// What an edit did.
    public static func change(_ change: OwnPlanModel.Change, locale: Locale) -> String {
        let words: LocalizedStringResource =
            switch change {
            case .moved(let title, let date):
                L10n.Plan.SelfStrings.moved(session: title, date: day(date, locale: locale))
            case .rested, .rewritten:
                L10n.Plan.SelfStrings.Editor.savedNoSend
            case .removed(let title, let date):
                L10n.Plan.SelfStrings.Editor.removed(workout: title, date: day(date, locale: locale))
            }
        return PlanWords.resolve(words, locale: locale)
    }

    /// A date named in a sentence: « Friday, January 2 ».
    public static func day(_ date: CivilDate, locale: Locale) -> String {
        PlanFormat.date(date, .dateTime.weekday(.wide).day().month(.wide), locale: locale)
    }
}
