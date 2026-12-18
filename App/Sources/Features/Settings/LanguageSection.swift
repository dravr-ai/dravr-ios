// ABOUTME: Settings' language row: the language Dravr is shown in, opening Dravr's page in the iPhone's Settings.
// ABOUTME: The app never sets its language itself; iOS resolves it, and lets a person pick one for Dravr alone there.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrAccount
import DravrDesign
import DravrStrings
import SwiftUI
// For `openSettingsURLString`, the one address that opens the app's own page in the Settings app.
// SwiftUI has no equivalent; nothing here draws with UIKit.
import UIKit

/// The language section of Settings: one row naming the language the screen is written in, which
/// opens Dravr's page in the Settings app, where iOS offers the language for Dravr alone, and the
/// footer saying what follows the language.
struct LanguageSection: View {
    @Environment(\.locale) private var locale

    var body: some View {
        Section {
            if let settings = URL(string: UIApplication.openSettingsURLString) {
                Link(destination: settings) {
                    SymbolRowLabel(
                        String(localized: L10n.Settings.language), symbol: "globe",
                        value: AppLanguage.name(of: locale))
                }
                // The row's own words, title then value, rather than the label's merged reading.
                .accessibilityLabel(Text(L10n.Settings.language))
                .accessibilityValue(Text(verbatim: AppLanguage.name(of: locale) ?? ""))
                .accessibilityHint(Text(L10n.Companion.Settings.languageRowHint))
            }
        } footer: {
            SettingsFooter(L10n.Companion.Settings.languageHint)
        }
    }
}

#if DEBUG
    #Preview("Language") {
        Form {
            LanguageSection()
        }
        .settingsForm()
    }

    #Preview("Language, French") {
        Form {
            LanguageSection()
        }
        .settingsForm()
        .environment(\.locale, Locale(identifier: "fr_FR"))
    }
#endif
