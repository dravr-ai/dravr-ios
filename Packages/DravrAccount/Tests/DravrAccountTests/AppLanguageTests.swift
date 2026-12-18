// ABOUTME: Tests the name of the app's language on the Settings row: each shipped language named in itself.
// ABOUTME: A name the language writes in lower case starts with a capital, as a value standing alone in a list.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import Foundation
import Testing

@Suite("App language")
struct AppLanguageTests {
    @Test(
        "each language the app ships is named in itself, with a capital",
        arguments: [
            ("en_US", "English"),
            ("en", "English"),
            ("fr_CA", "Français"),
            ("es_ES", "Español"),
            ("de_DE", "Deutsch"),
            ("pt_PT", "Português"),
        ])
    func names(identifier: String, name: String) {
        #expect(AppLanguage.name(of: Locale(identifier: identifier)) == name)
    }

    @Test("a locale with no language has no name to show")
    func noLanguage() {
        #expect(AppLanguage.name(of: Locale(identifier: "")) == nil)
    }
}
